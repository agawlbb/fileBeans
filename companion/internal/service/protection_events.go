package service

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"time"
)

// Ages change as time passes, but do not represent new activity. Imported peer
// activity is also deliberately absent: it must never echo back as local work.
func sameProtectionChange(a, b protectionSyncSnapshot) bool {
	return a.Boot == b.Boot && a.Sequence == b.Sequence && a.State == b.State &&
		a.Pending == b.Pending && a.Error == b.Error && sameEpochs(a.Epochs, b.Epochs)
}

// Called with b.mu held. Closing a generation's channel wakes every local
// subscriber without blocking a mount transition or queuing per-file events.
func (b *mountBroker) protectionChanged() {
	x := b.protectionSync
	if x == nil {
		return
	}
	next := b.protectionSyncSnapshot(time.Now())
	if sameProtectionChange(x.published, next) {
		return
	}
	x.published = next
	close(x.changed)
	x.changed = make(chan struct{})
}

func (b *mountBroker) protectionEvents(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		brokerFail(w, ErrUnsafe)
		return
	}
	controller := http.NewResponseController(w)
	encoder := json.NewEncoder(w)
	for {
		b.mu.Lock()
		if err := b.protectionSyncInit(); err != nil {
			b.mu.Unlock()
			brokerFail(w, err)
			return
		}
		value := b.protectionSyncSnapshot(time.Now())
		changed := b.protectionSync.changed
		b.mu.Unlock()
		// Bound a slow consumer's write, then leave the Unix connection silent
		// indefinitely. There are no heartbeat frames or periodic reconnects.
		if err := controller.SetWriteDeadline(time.Now().Add(5 * time.Second)); err != nil {
			return
		}
		w.Header().Set("Content-Type", "application/x-ndjson")
		if err := encoder.Encode(value); err != nil {
			return
		}
		if err := controller.Flush(); err != nil {
			return
		}
		if err := controller.SetWriteDeadline(time.Time{}); err != nil {
			return
		}
		select {
		case <-r.Context().Done():
			return
		case <-changed:
		}
	}
}

func (c *brokerClient) watchProtection(ctx context.Context, changed func(protectionSyncSnapshot)) error {
	client := *c.client
	client.Timeout = 0 // The request context owns the lifetime of this local stream.
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://broker/v1/protection-events", nil)
	if err != nil {
		return err
	}
	response, err := client.Do(req)
	if err != nil {
		return err
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return errVault
	}
	lines := bufio.NewScanner(response.Body)
	lines.Buffer(make([]byte, 1024), 8192)
	for lines.Scan() {
		var value protectionSyncSnapshot
		if err := json.Unmarshal(lines.Bytes(), &value); err != nil {
			return err
		}
		changed(value)
	}
	if err := lines.Err(); err != nil {
		return err
	}
	return errors.New("protection event stream closed")
}

func (s *Service) watchProtectionChanges(ctx context.Context, changed func()) {
	if s.vaults == nil || s.vaults.remote == nil {
		return
	}
	delay := time.Second
	for ctx.Err() == nil {
		_ = s.vaults.remote.watchProtection(ctx, func(value protectionSyncSnapshot) {
			if value.Group == s.config.ProtectionSync.Group && value.Server == s.config.ServerID {
				delay = time.Second
				changed()
			}
		})
		// Only a broken local Unix stream is retried here; peer DNS/network
		// traffic is driven exclusively by an initial snapshot or a real change.
		wait(ctx, delay)
		delay = min(2*delay, 30*time.Second)
	}
}
