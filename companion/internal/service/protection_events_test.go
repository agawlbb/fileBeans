package service

import (
	"bytes"
	"context"
	"errors"
	"net"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"
)

func TestProtectionNotificationsStaySilentAfterDelivery(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		changed := make(chan struct{}, 1)
		calls := 0
		go deliverProtectionChanges(ctx, changed, func(context.Context) error { calls++; return nil })
		synctest.Wait()
		if calls != 0 {
			t.Fatal("sent without a notification")
		}
		changed <- struct{}{}
		synctest.Wait()
		if calls != 1 {
			t.Fatal("notification not delivered", calls)
		}
		time.Sleep(24 * time.Hour)
		synctest.Wait()
		if calls != 1 {
			t.Fatal("idle session contacted peer", calls)
		}
		changed <- struct{}{}
		synctest.Wait()
		if calls != 2 {
			t.Fatal("later change not delivered", calls)
		}
	})
}

func TestProtectionNotificationsRetryOnlyPendingChangesWithBackoff(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		changed := make(chan struct{}, 1)
		var mu sync.Mutex
		var calls []time.Time
		var fail atomic.Bool
		fail.Store(true)
		attempts := func() []time.Time {
			mu.Lock()
			defer mu.Unlock()
			return append([]time.Time(nil), calls...)
		}
		go deliverProtectionChanges(ctx, changed, func(context.Context) error {
			mu.Lock()
			calls = append(calls, time.Now())
			mu.Unlock()
			if fail.Load() {
				return errors.New("peer offline")
			}
			return nil
		})
		changed <- struct{}{}
		synctest.Wait()
		// Repeated activity during an outage coalesces into the pending delivery
		// and cannot defeat its retry delay or start another retry loop.
		for range 4 {
			time.Sleep(time.Second)
			changed <- struct{}{}
			synctest.Wait()
		}
		if got := attempts(); len(got) != 1 {
			t.Fatal("activity bypassed backoff", got)
		}
		time.Sleep(time.Second)
		synctest.Wait()
		for _, delay := range []time.Duration{10, 20, 40, 80, 160, 300, 300} {
			count := len(attempts())
			time.Sleep(delay * time.Second)
			synctest.Wait()
			gotCalls := attempts()
			if len(gotCalls) != count+1 {
				t.Fatal("missing or extra retry", len(gotCalls), count)
			}
			if got := gotCalls[len(gotCalls)-1].Sub(gotCalls[len(gotCalls)-2]); got != delay*time.Second {
				t.Fatal("unexpected retry interval", got, delay)
			}
		}
		fail.Store(false)
		time.Sleep(5 * time.Minute)
		synctest.Wait()
		delivered := len(attempts())
		time.Sleep(24 * time.Hour)
		synctest.Wait()
		if len(attempts()) != delivered {
			t.Fatal("kept retrying after delivery")
		}
		fail.Store(true)
		changed <- struct{}{}
		synctest.Wait()
		time.Sleep(5 * time.Second)
		synctest.Wait()
		if got := len(attempts()); got != delivered+2 {
			t.Fatal("new delivery did not restart the short retry delay", got, delivered)
		}
	})
}

func protectionEventClient(t *testing.T, b *mountBroker) *brokerClient {
	t.Helper()
	runtime := t.TempDir()
	listener, err := net.Listen("unix", filepath.Join(runtime, "broker.sock"))
	if err != nil {
		t.Fatal(err)
	}
	handler := b.handler()
	server := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		r = r.WithContext(context.WithValue(r.Context(), brokerPeer{}, b.config.ControlUID))
		handler.ServeHTTP(w, r)
	}))
	server.Listener.Close()
	server.Listener = listener
	// A quiet stream must outlive both ordinary RPC and server deadlines.
	server.Config.ReadTimeout = 100 * time.Millisecond
	server.Config.WriteTimeout = 100 * time.Millisecond
	server.Config.IdleTimeout = 100 * time.Millisecond
	server.Start()
	t.Cleanup(server.Close)
	client := newBrokerClient(runtime, b.config.Roots)
	client.client.Timeout = 100 * time.Millisecond
	t.Cleanup(client.close)
	return client
}

func TestProtectionBrokerEventsExcludeAgesAndImportedActivity(t *testing.T) {
	b := syncBroker(t, "one", "two")
	client := protectionEventClient(t, b)
	ctx, cancel := context.WithCancel(t.Context())
	events := make(chan protectionSyncSnapshot, 16)
	done := make(chan error, 1)
	go func() {
		done <- client.watchProtection(ctx, func(value protectionSyncSnapshot) {
			select {
			case events <- value:
			case <-ctx.Done():
			}
		})
	}()
	t.Cleanup(func() { cancel(); <-done })
	next := func() protectionSyncSnapshot {
		t.Helper()
		select {
		case value := <-events:
			return value
		case <-time.After(2 * time.Second):
			t.Fatal("missing broker event")
			return protectionSyncSnapshot{}
		}
	}
	initial := next()
	if initial.State != "locked" || initial.Boot == "" {
		t.Fatal("missing initial reconciliation snapshot", initial)
	}
	b.mu.Lock()
	start := time.Now()
	b.protectionSyncActivity(start, start)
	b.mu.Unlock()
	local := next()
	if local.Sequence != initial.Sequence+1 {
		t.Fatal("local activity not published", local)
	}
	b.mu.Lock()
	remote := protectionSyncSnapshot{Group: "test-group", Server: "two", State: "unlocked", Boot: ID(), Sequence: 1, Epochs: cloneEpochs(local.Epochs)}
	err := b.protectionSyncImport(&remote, start.Add(time.Minute))
	b.protectionSyncActivity(start, start.Add(30*time.Minute))
	b.protectionChanged()
	b.mu.Unlock()
	if err != nil {
		t.Fatal(err)
	}
	select {
	case value := <-events:
		t.Fatal("age/remote activity produced an echo event", value)
	case <-time.After(50 * time.Millisecond):
	}
	remote.Epochs["two"]++
	b.mu.Lock()
	err = b.protectionSyncImport(&remote, time.Now())
	b.mu.Unlock()
	if err != nil {
		t.Fatal(err)
	}
	if value := next(); !value.Pending || value.Epochs["two"] != 1 {
		t.Fatal("durable missed lock not published", value)
	}
}

func TestProtectionBrokerEventAuthorization(t *testing.T) {
	b := syncBroker(t, "one", "two")
	out := brokerRequest(b, &b.config.ReaderUID, "GET", "/v1/protection-events", "")
	if out.Code != http.StatusForbidden {
		t.Fatal("reader subscribed to private session events", out.Code)
	}
	out = brokerRequest(b, &b.config.ControlUID, "POST", "/v1/protection-events", "")
	if out.Code != http.StatusBadRequest {
		t.Fatal("event route accepted mutation", out.Code)
	}
}

func TestProtectionSyncLoopDeliversEventsAndStaysIdle(t *testing.T) {
	one, two, a, b := protectionPair(t)
	code := recoveryCode(bytes.Repeat([]byte{0x42}, 32))
	protectionActionRequest(t, one, "unlock", code, ID())
	var requests atomic.Int64
	handler := two.Handler()
	peer := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests.Add(1)
		handler.ServeHTTP(w, r)
	}))
	t.Cleanup(peer.Close)
	one.config.Peers = []PeerConfig{testPeer(peer, "two", "disk", two.config.Token)}
	one.vaults = &vaultManager{remote: protectionEventClient(t, a)}
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() { defer close(done); one.protectionSyncLoop(ctx) }()
	t.Cleanup(func() { cancel(); <-done })
	await := func(predicate func() bool) {
		t.Helper()
		deadline := time.Now().Add(2 * time.Second)
		for !predicate() {
			if time.Now().After(deadline) {
				t.Fatal("notification did not reach peer")
			}
			time.Sleep(time.Millisecond)
		}
	}
	await(func() bool { return requests.Load() == 1 })
	// Exceed the former five-second polling period with an unlocked session.
	time.Sleep(5200 * time.Millisecond)
	if got := requests.Load(); got != 1 {
		t.Fatal("idle protection traffic", got)
	}
	a.mu.Lock()
	now := time.Now()
	a.protectionSyncActivity(now, now)
	sequence := a.protectionSync.sequence
	a.mu.Unlock()
	await(func() bool {
		b.mu.Lock()
		defer b.mu.Unlock()
		return b.protectionSync.remoteSequence == sequence
	})
	if got := requests.Load(); got != 2 {
		t.Fatal("activity should require one peer notification", got)
	}
	out, _ := syncBrokerCommand(t, a, protectionSyncCommand{Action: "lock", ID: ID(), Origin: "one"})
	if out.Code != 200 {
		t.Fatal(out.Code, out.Body.String())
	}
	await(func() bool {
		b.mu.Lock()
		defer b.mu.Unlock()
		return b.protectionSync.disk.Pending
	})
	b.mu.Lock()
	b.pollIdleVaults(map[string]*vaultIdleWatch{}, time.Now())
	state := b.protectionStatus().State
	b.mu.Unlock()
	if state != "locked" {
		t.Fatal("lock notification did not settle", state)
	}
}
