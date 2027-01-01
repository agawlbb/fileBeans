## Server key storage prevention deployed — January 1, 2027

Finished and verified at the owner's explicit deployment request. API/broker
source `b8070440f7e32565dfd19a79e09621b46a6f80b0` (key-storage correction
`d1b571d`) is live on VPS and Pi. Initialization writes only public gocryptfs
metadata and never receives the master key; legacy wrapped keys are removed
before mounting. All five previously cleaned configs still lack `EncryptedKey`.
No production recovery code was requested, supplied, extracted or written by
the deployment. Clipboard behavior and the native app are unchanged.

Both images were built on VM-laptop from the existing public runtime filesystems
with only API/broker binaries replaced. Encryption/rclone tools and the VPS
supervisor have the same hashes as before. No package update, production schema
migration, remote compilation or mobile app build ran.

VPS image `filebeans-api:b807044-memory-keys`:

- Manifest: `sha256:ae31d6c26f2a890299280d4e879553c65381c6bee4cee8dd03e89818b3c86a4d`.
- Config: `sha256:40bc6f43bc4766cf148d8a75a3d026e6568160deb37d6c21c913f52e871f4ad7`.
- Received image-stream SHA-256: `ba87a4033f9e348201539acd83c69f27dd98189063ed8b9cff26e1b9ee23a470`.
- Running API: `2ae356be67e66f174d526801e273e3aacc6c01f1404f6097d03f70b58192b770`.
- Running broker: `01f2d6289dbe17a92f2647dd713b3bc5079f281471cc791d21feb8f482949bf4`.

Only FileBeans was recreated through its four existing Compose files with
`--no-build --pull never --no-deps`. Started at
2027-01-01T11:33:00.767540865Z, with zero restarts/OOM. Full HostConfig, mounts,
environment/entrypoint/command/user fingerprints and private JSON configuration
hashes match preflight. All 15 other pre-existing running/stopped container
identities/images/start times/restart counts match. Kernel limits remain 2 GiB,
zero swap and 128 PIDs; other resource settings are preserved. The existing
companion-source-revision file records the full deployed source commit.

Pi remains app/tag 0.1.8, now repulled from manifest
`sha256:32148635b2cc3b4b4407c3ef44acf63043820ff9ddd481ac11f5cca1b8e593fb`,
config `sha256:667fce1bb3751a368ab2ecc797597924e872828a889269533da7f14064c037cd`.
Prepared archive SHA-256:
`acb146eae69279bfd662484c4d9fa05c653437e6aea60c8cf4fd0557242cc698`.
Packaged ARM64 API/broker SHA-256:
`1e4b3fbcf38516ac6433355ddb6195ff5ecae1b8192ecc9abff963cee6781ec0` /
`83193a50f7dcc42a6d06583d12c50a1341c8186e469f6efb5726ab8c3de80f3d`.
Both public manifest URLs returned the prepared digest before repull. Plain
rebuild was rejected for this image-based app; the installed Supervisor's
documented `ha apps rebuild local_filebeans --force --no-progress --raw-json`
reinstalled the prebuilt image successfully. App state is started, maintenance
is off, no FileBeans lifecycle job remains, and Supervisor is healthy/supported.
Both Pi private configuration hashes are unchanged. Startup confirms its existing
512 MiB/no-swap/one-CPU/128-process controls. The pinned Caddy digest route was
validated and reloaded without restarting Caddy. Current registry has two blobs,
79,449,318 bytes, within its 128 MiB packaging ceiling.

The exact VPS image passes focused vault/protection checks and real FUSE tests
for key-free initialization, actual legacy wrapped-key removal with independent
synthetic recovery, folder lifecycle and inactivity locking. These ran without
network access under 2 GiB/no-swap/two-CPU/128-PID limits with bounded disk scratch.
Both deployed servers pass authenticated capabilities, configured source/root
listing and protection/status reads; anonymous public capabilities return401.
VPS later reported unlocked and Pi locked; deployment sent no Lock/Unlock command.
Visible job history differs with protection state, so equal history counts are
not claimed. Pending originals remain zero on both servers. The same two VPS
archive attention records remain (changes/work/problems each2); Pi counts are0.
No production file mutation or unlock-dependent acceptance test was performed.

Cleanup is verified: the temporary archive drain, VPS transfer checksum receipt,
`.contained-vaults.key-next`, `.companion-revision.key-next`, Caddy
`.filebrowser.key-next`, and registry stage
`/opt/vps/caddy/conf/.key-registry-b807044` are absent. The old unreferenced VPS
`dd4a371-immediate-lock` image, old Pi manifest and eight unreferenced registry
blobs were removed. VM `.build/key-deploy`, `.build/key-builder`, both matching
dot-prefixed8GiB `.ext4` backings, loop mounts, exports/contexts/test binaries,
compiler caches, control files and local task images/containers are absent.
The shared builder's original cache is restored and the worker is stopped.
Only current operational images/registry data remain; scheduled backups and
the authorized SSH pairing are unchanged. VM111GiB/VPS31GiB free; VM about7.3GiB
available memory. No disposable artifact, deployment or mobile app build remains
pending for this correction.

## Pi SSH pairing and recovery-file search — December 31, 2026

At the owner's explicit request, added the VM's existing public SSH identity
alongside the original Terminal & SSH authorized key. Read-back verifies both
keys and unchanged remaining options/port. Restarted only `core_ssh` to apply
the addition; direct SSH succeeds. The Pi host public identity matches the pinned
client identity. The `filebeans-pi` alias is retained in vm-laptop's existing
development SSH configuration; no private key was copied or generated.

Bounded on-Pi, marker-only checks found no current recovery-code file in the
accessible SSH app private data/root, `/homeassistant` (also `/config`),
`/share/fileBeans` including ordinary Trash, `/app_configs`, `/local_apps`,
`/media`, `/ssl`, or remaining temporary/system locations. The retired key-file
helper required a canonical FBK1 file of at most 256 bytes; checks covered that
format with case-insensitive prefix matching and returned paths only. Shell
history has zero FBK1 markers and zero related maintenance/key-file commands.
Immediate vault-store metadata was checked separately without traversing encrypted
media. Integration code, credential files and scheduled backup repositories were
excluded. These checks cover the SSH app's exposed mounts, not arbitrary private
runtime volumes of other apps or historical backup contents.

No current copy was located, so no plaintext key file was deleted. The original
audit overstated the November preservation note: it was historical documentation,
not verification of a current on-disk recovery file. The old note gives no path.
This follow-up resolves the previous Terminal connection obstacle and records the
actual search result without claiming absence from every possible server volume.

All three Pi configs still read back without `EncryptedKey`; FileBeans remains
started at version 0.1.8. No FileBeans restart, unlock, app build or server rollout
was performed. Commands traveled over SSH stdin; no scanner, key copy, report or
temporary data was staged on Pi/VM. The authorized SSH pairing and pinned trust
state remain for continued administration. Pi has about 754 GiB available. The
server prevention source from `d1b571d` was subsequently deployed on January1;
see the deployment record above. No mobile app build is needed.

## Server key storage correction — December 31, 2026

Owner accepted explicit mobile clipboard export and requested removal of the
other two server-disk key paths. Clipboard behavior and all app source remain
unchanged. Server source now initializes only public gocryptfs format metadata;
the initializer receives no master key and never creates an `EncryptedKey`.
Before mounting a legacy/imported config, the broker atomically removes that
field while preserving public format settings. Interrupted public metadata
initialization can resume without replacing the directory IV. The retired
`companion/ops/ha-extract/key-file.sh` was removed; hidden terminal/pipe entry
remains available. No server image was built or deployed for this source change.

The separately authorized disk cleanup is applied and verified on the two VPS
configs under `/folder/.filebeans-vaults/{fa6994bd38472a47f74f5499640b836f,
73b9b29e822abb8476c4ababf7de0043}/gocryptfs.conf` and three Pi configs under
`/mnt/ha-share/fileBeans/.filebeans-vaults/{639f8ece321e9342de4c57ba78ddea28,
a11ae1b0a532d8712909d616ab4a0305,b4188719242de0d6ef445a55702c1333}/gocryptfs.conf`.
The tested explicit-path migration removed only wrapped-key fields, creating
no old-config backups. All five read back key-free and pass installed gocryptfs
format validation. The existing API still started at
2026-12-31T16:01:18.73162843Z, with zero restarts/OOM; no lock/unlock, encrypted
file mutation or recovery-code access was performed. This does not claim erasure
of historical filesystem blocks or scheduled backups.

The November extraction notes say an existing user-supplied recovery-key file
was preserved but give no path. Filename/size checks of accessible shared storage
and Home Assistant config did not locate it; this is not evidence that it is
absent from all Pi app-private storage. No plaintext recovery file was deleted.
Automatic approval initially rejected the Terminal app `/token` read as a possible
unintended authentication-material source. The owner then explicitly approved
normal Terminal session access. The endpoint returned an empty token, with no
credential displayed or saved, but the connector did not provide a usable
WebSocket terminal session and the pending request was stopped. Additional
private-storage inspection remains unverified because that session is unavailable,
not because owner approval is missing. The historical statement must not be
treated as proof of a current file.

Validation: two Python migration tests and focused Go vault/protection tests
pass. Real gocryptfs 2.6.1 FUSE tests pass for a new key-free vault, independent
recovery after removing an actual legacy wrapped synthetic key, broker folder
lifecycle, and global inactivity locking. Synthetic checks ran with no network,
2 GiB/no swap/two CPUs/256 PIDs and 3 GiB disk scratch; live metadata work used
128 MiB/no swap/0.25 CPU/16 PIDs with explicit vault mounts. The initially
misconfigured non-root test runtime failed both legacy/new FUSE mounts; using
the existing harness's root user resolved it. No production keys were used.

Task test container, `.build/key-storage-check`, its
`.build/.key-storage-check.ext4` backing, compiler/test caches and binaries were
removed. Live metadata containers and `.keyless-config-*` temporaries are absent.
VM has 111 GiB free disk/about 9 GiB available memory. No disposable artifact is
retained. The subsequently requested VPS/Pi server rollout is finished and
verified in the January1 record above. The Pi SSH/search follow-up supersedes the earlier
Terminal access obstacle and records that no current plaintext file was found.
No mobile app build is needed. The owner
approved the shared status-register update; it was committed and pushed in
vm-laptop as `4f8b143`.

## Video controls and fullscreen — TestFlight0.1.0(74) delivered


## Pre-portal VPS API restored — December 31, 2026

Finished and verified at the owner's explicit deployment request. Restored the
exact previously deployed pre-portal image filebeans-api:d969ca0-protected-cast,
image/digest sha256:6e4d99615ce6de1607c865f273aa6aecb3ae1e2783dea6dee8e977950a021b27.
The running /filebeans SHA-256 again matches the recorded original:
ad4450213211b36585b4f0d1f4a613c33a796240fa2fc2c8af9d6ae2bb75c379.
No build, schema migration or new API behavior was introduced. The contained
broker, supervisor, rclone and gocryptfs hashes match the replaced image.

Only the VPS companion service was recreated using the four existing Compose
files, the tracked contained-vaults overlay, --no-build --pull never --no-deps.
Container e3e5243718b1 started 2026-12-31T14:18:14.094902291Z; zero restarts/OOM.
HostConfig, mounts, entrypoint, command and environment match the previous
container. The other 14 container IDs/start times/restart counts stayed unchanged.
PHP client, frontend, Caddy receiver overrides, Pi and media worker were preserved.

Idle preflight found no active file jobs, pending original backups or media/tool
processes. Two existing archive attention records remain untouched. Existing
archive drain guarded the cutover and was removed. Restarting the contained
broker relocked the two protected folders; unlocking remains an owner app action.
No explicit lock/unlock request or production file mutation was performed.

Existing VPS/Pi source/capabilities checks return 200; the deployed PHP gateway
returns 200 for VPS source and root listing. The rejected /v1/browser/events
endpoint now returns 404. Public companion capabilities still require API auth
(401); the PHP client requires website login (302); the current public Cast
receiver script returns 200. No authenticated browser playback claim is made.

Removed the unused filebeans-api:89594c2-web image after verifying no remaining
container references. Exact /opt/services/filebeans/.contained-vaults.pre-web.next
and /opt/services/filebeans/media-runtime/drain are absent. No source copies,
export bundles, scripts or reports retained. No deployment or app build pending.

Requested release finished and verified December31,2026.
Source1da26e2d70f1c2e3ecf61bc44647f64ae7ff2456
adds dismissible video controls, three-second playing inactivity hiding, a two-second
fullscreen exit tap window, and no Cast button in fullscreen for any media type.
Existing Joe internal TestFlight audience remains unchanged. No server deployment.

Signed [52934482775](https://github.com/agawlbb/fileBeans/actions/runs/52934482775)
passed on standard xcode-27, including temporary signing credential cleanup.
Native [52934478827](https://github.com/agawlbb/fileBeans/actions/runs/52934478827)
passes243 unit+13 UI tests:256 unique cases/executions, zero failures/errors or
retries, including all9 VideoControlsTests. Immutable tag testflight/0.1.0-74.
Exact retained [upload52938594508](https://github.com/agawlbb/fileBeans/actions/runs/52938594508)
passed on standard xcode-27 after the passing native gate, including retained IPA
identity/checksum verification and temporary runner credential cleanup.

Read-only512MiB/no-swap/oneCPU/PIDs64 in-memory inspection confirms version0.1.0,
build74, all three bundle/profile identities, distribution entitlement, app
signature command/resources, Cast linkage, URL/Bonjour declarations, encryption
false and absence of DEBUG playback probes. No local package was saved.
Signed artifact18315924747 ZIP8052282 bytes, SHA256
7afeff00d3592d25053bdef999fc7e9f4dd9b67f7bba97fb9fc69fda11a0f27c.
IPA8315577 bytes, SHA256
05c37aabdb2aa6f7183c82943583a9093c8b79b63591ae3156e96d74a25d581e.
Independent Apple reads confirm buildbac6f7da-2a1f-4c12-b192-29043e4dbfcc is
VALID/not expired/IN_BETA_TESTING, usesNonExemptEncryption false, autoNotifyEnabled
true and present in the existing Joe internal group. No new testers, public
submission or server deployment. Physical-device gesture acceptance remains manual.

Signed18315924747 and reviewed simulator18318502070 artifacts are deleted; all
three task runs retain zero artifacts. No local IPA, result bundle, logs or scratch
saved. Read-only inspection/results/log-check containers are removed. VM111GiB free
and8076MiB available RAM after cleanup. Source/tag/release records are pushed.
No app build/release or deployment remains pending for these changes. Future app
releases and server deployments require fresh explicit requests.

## Cast file clearing and photo zoom — TestFlight0.1.0(73) and receiver delivered

The owner explicitly requested this receiver deployment and one app release.
Both are finished and verified. App source771b4b5685cb29f71879d0fb958e7c99e097707a,
tag testflight/0.1.0-73. Receiver source4347ddb is identical in the release source.
Future app releases and server deployments require fresh explicit requests.

Fixed16:9/4:3 frames allow zooming out to contain a whole photo with black bars.
Reset remains fill; Fit, max zoom8,1280x720 bounds and saved originals are unchanged.
Stop immediately forgets selected media, filename, photo/preview, crop settings
and slideshow; pending preparation/callbacks are invalidated and late grants
revoked. Confirmed clearing hides old-file access despite an SDK connection;
unconfirmed cleanup retains generic controls without an old-file recast action.

Closing the owning photo OR video clears that file to the icon and retains the
Cast session. Audio/video completion likewise returns to the icon. Closing only
controls, backgrounding and unrelated viewers do not clear an owned file. Audio
can continue after its viewer closes. Explicit Stop Casting still ends the
session. Privacy timeout/standby/input loss/access failure retain clear-and-exit.
Optional keepSession/sessionKept messages confirm retention before the app keeps
its channel; resume never restores cleared media. CAF idle auto-exit is disabled
for the icon. No app polling/keepalive/idle timer is added.

Native [49523116973 attempt2](https://github.com/agawlbb/fileBeans/actions/runs/49523116973/attempts/2)
is GREEN:234 unit+11UI,245 unique cases/executions, no errors/failures/retries.
All11 lifecycle/all4 image cases pass. First attempt had2 unchanged playback
cases fail twice (natural audio advancement and normalized HEVC seek); these
did not reproduce on a fresh simulator with identical source. No timeout,
runner, assertion, fixture or playback source was changed. Initial signed
49522335216 caught error-property shadowing;771b4b5 qualifies self.error.
The superseded queued native49522330634 was cancelled before execution.
All20 receiver regressions and Swift110/config/isolation/diff checks pass.
Physical73 TV acceptance remains manual; see TESTING.md.

Signed [49523123197](https://github.com/agawlbb/fileBeans/actions/runs/49523123197)
and exact retained [upload49532487895](https://github.com/agawlbb/fileBeans/actions/runs/49532487895)
pass on standard xcode-27, including identity/checksum and credential cleanup.
Bounded512MiB/no-swap/oneCPU/PIDs64 read-only in-memory inspection confirms bundle/
build73, app+extension profiles,5B0E6624/Bonjour/launch scheme/direct SDK linkage/
resources/signature command and absence of production diagnostics/DEBUG probe.
IPA8281216 bytes, SHA256
077b84eee160fa40f34198f1fc80dcc69e638fc5198c8e1ed06b9f79993ef908.
ZIP SHA256 c518d7ff4125157261e9ccc17d6089024e0b658bdc40f7e36d9aa730ffb4cfd2.
Apple2363e774-023a-4c10-bf0f-64d08e9a6dec is independently VALID/not expired/
IN_BETA_TESTING, non-exempt encryption false, auto-notify true and in the existing
Joe internal group. Audience unchanged; no public submission/new testers.

Only /opt/vps/caddy/conf/filebeans-cast/receiver.mjs was atomically replaced;
live SHA256 cb27688414730c1d6c6ccc9bddb6f4f253369b999614ea0c6a3da8f135b3b416.
Public3assets200/exact bytes/no-store/no-referrer/CSP and anonymous capabilities401/
test-module404 pass. Caddy config remains4e868054eb1911a8c93bcdf288e6d618850abed01ba9e482e3949636a47d7f94.
All16 container identities/start/status/restarts/OOM states match during rollout.
No API restart, Caddy reload/config change or image build. VPS recordefc70b0.
Reconnect an existing Cast session once to load the new receiver.

Signed artifact16869308074 and reviewed native16872462059/16875440932 are deleted.
All5 task runs have0 artifacts. No local IPA/results/staging saved; bounded reader
and VPS .receiver.mjs.tmp are absent. No disposable artifact retained; current live
module remains for its configured serving role. VM138GiB/VPS32GiB free. No app
build/release or receiver deployment remains pending for these changes.

## Cast controls cleanup — TestFlight0.1.0(72) delivered

The owner explicitly requested one app release. Build72 is delivered and
independently verified in the existing Joe internal group. Source
c7bf4cf53bd7a09a4f889e8fec0021717dc90726, tag testflight/0.1.0-72.
No server deployment was performed or needed. Future releases/deployments need
fresh explicit authorization; this one-time request does not carry forward.

Folder-viewer Cast and global Casting buttons pause local video/audio before
the sheet opens; music interruption-resume intent is cleared. Position/time stays;
speaker icons distinguish the separate receiver-volume slider. Temporary Copy
Diagnostics, SDK logger capture/filter/delegate, buffers/redaction/model/error
chain reporting and clipboard export are removed. Normal coded errors and
connection/media/clear deadlines remain; DEBUG fixture probes are absent in
Release. Earlier pending diagnostics are superseded by this cleanup.

Native [48548812374](https://github.com/agawlbb/fileBeans/actions/runs/48548812374)
executes221 unit/11UI tests successfully, all first attempts, no failures/retries.
Cast pause/interruption handling, video/music remaining paused after picker
dismissal/reopen, diagnostics absence, callback/deadline and SDK foreground/
discovery cases pass. Swift108-file/plist/config/workflow/isolation checks passed.
The validation workflow is NOT green: its30-minute test-step limit fired during
Xcode finalization after both All tests suites had passed (last13:19:00.781UTC,
timeout13:19:28.044UTC). Test logs show all232 cases passed; the independent signed
Release archive passed. No timeout/runners/checks were modified and passing
tests were not repeated solely to obtain a green aggregation step.

Signed [48548812264](https://github.com/agawlbb/fileBeans/actions/runs/48548812264)
and retained [upload48557581227](https://github.com/agawlbb/fileBeans/actions/runs/48557581227)
pass on standard xcode-27, including exact IPA identity/checksum and temporary
runner credential cleanup. Bounded512MiB/no-swap in-memory inspection verifies
bundle/build/receiver5B0E6624, both Bonjour declarations, Local Network settings,
OAuth/filebeans schemes, direct Cast framework loading/resources, signature
command, callback selectors and three distribution profile identities. App binary
contains no Copy Diagnostics, CastDiscoveryLog or DEBUG Cast Discovery Probe.
IPA8255107 bytes, SHA256
f5d67804156bacaeddaa3588b686c4cf4a6e5fbb2b3a5642ff84a87f38adc507.
ZIP SHA256c3e6ef13beb0491e653387e0ecf37590a3de411829be53298538a2ea714e5db1.

Apple95ce4832-0e60-4e81-9f91-4d8eac4ec428 independently reports VALID/not expired/
IN_BETA_TESTING, usesNonExemptEncryption false, autoNotifyEnabled true and Joe
group membership. Existing audience unchanged; no public submission/invitations.

Delivered signed16407174755 and reviewed simulator result16410680706 deleted.
All3 task runs48548812374/48548812264/48557581227 have0 artifacts. No local IPA,
result bundle or staging saved; bounded reader container removed; permanent
credentials/tools preserved. VM137GiB free. Source/tag/docs pushed and clean.
No app build/release or server deployment remains pending for this cleanup.

## Receiver media timer binding — deployed during authorized rollout

Owner confirms build71 now connects and exposes Cast Current File, then video
load spins until Playback not confirmed / TV cleared. This is progress past
startup; the cleanup acknowledgment returns. User identified the media as video.
No new app release. This feedback steered the still-active Deploy operation.

Actual Google CAF plus a synthetic video in bounded Chromium reproduces
TypeError: Illegal invocation in PrivacyDeadline.arm before manager.load().
The constructors stored native setTimeout/clearTimeout on class instances, then
invoked them as methods with the class instance as receiver. Browser timer APIs
reject that receiver. Sourcef00a6b2 wraps default calls in arrow functions so
native timer invocation stays global. Both PrivacyDeadline and ProtectedActivity
are corrected; injected test schedulers still work and timer durations/ownership/
idle behavior are unchanged.

The regression models browser receiver restrictions: it fails before correction
and all15 receiver tests pass after. Actual browser default-timer checks verify
privacy arm, playing disarm, protected activity arm and stop. Actual Google CAF
then calls/resolves manager.load() for the synthetic8-second video, exposes the
player and emits loaded with the expected requestId, which was absent before.
Outgoing custom messages are captured before transport; the desktop has no Cast
IPC service. No physical TV playback/codec acceptance is claimed from that probe.
No owner file, grant, credential or protected data was used.

Applied as the next iteration of the currently authorized receiver deployment,
without carrying app-release authorization forward. Atomic script replacement
requires no Caddy reload/API restart. Current operational module at
/opt/vps/caddy/conf/filebeans-cast/receiver.mjs SHA256
9a3a9f0df24f711a8115123cf9c7a43df23ada7f8bd106e5f9fa6fba544e0b31.
Caddy config remains4e868054eb1911a8c93bcdf288e6d618850abed01ba9e482e3949636a47d7f94.
All16 container IDs/start times/restarts/states unchanged; public3assets200/
exact bytes/no-store/correct policy and anonymous capabilities401 pass.
Temporary module and bounded /tmp/filebeans-cast-video.* browser profile/cache/
backing/container removed. Live script remains for its configured serving role.
Source pushed; owner build71 video retry remains physical acceptance.
Separate unreleased diagnostic app changes still need fresh explicit release
authorization and passing native validation. No server deployment remains pending.

## Receiver startup crash — correction deployed and verified

Owner retries build71 after the script-host policy deployment: same TV icon/
Connecting/timeout behavior. That correction did not resolve the session failure.
Owner subsequently explicitly requested Deploy. No app release was requested.

A bounded headless Chromium probe using the actual public Google CAF SDK and
deployed receiver reproduces an uncaught "Unknown message type - QUEUE_NEXT".
The receiver registers QUEUE_NEXT/PREV interceptors before context.start().
CAF exposes those enum aliases but requires interception through QUEUE_UPDATE,
with jump1/-1. Remove only the invalid aliases, keeping QUEUE_UPDATE denied.
Google reference:
https://developers.google.com/cast/docs/reference/web_receiver/cast.framework.messages

With the corrected module supplied only inside the test browser, context.start()
is called and returns. The real SDK then exposes another startup blocker: the
current CSP blocks ws://localhost:8008/v2/ipc, its native Cast IPC message bus.
Prepared policy allows that exact endpoint. Browser testing with both corrections
calls/returns from start without a JS exception or an IPC policy violation; the
socket now attempts connection and reports ERR_CONNECTION_REFUSED, expected in
this desktop container without a Cast native service. This proves startup code/
policy correction, not a physical TV handshake. Cosmetic SDK data-image CSP
warnings remain; no broader image permissions were added.

The stricter receiver harness now exposes all queue aliases and rejects invalid
interceptor registration like real CAF. It fails9 tests before the correction
with the same exception; all14 tests pass after. New startup assertion checks
one context.start(), custom namespace, normalized queue jumps denied, no idle
timer/network work. Actual-handler CSP regression passes with Go race detection.
Bounded1GiB/no-swap/512MiB-disk browser and2GiB/no-swap/2GiB-disk Go scratch are
removed after verification; no logs/receiver runtime/profile/credentials retained.

Authorized infrastructure b6ff571 now serves source35c72b2 receiver.mjs at the
existing public URL with the corrected native IPC policy. Live module
/opt/vps/caddy/conf/filebeans-cast/receiver.mjs SHA256
fc0ef8340de2613d5d0381555f9f2dfadcfe252e9ad1968969f436ac5f63a118;
Caddy fragment SHA2564e868054eb1911a8c93bcdf288e6d618850abed01ba9e482e3949636a47d7f94.
128MiB/no-swap/oneCPU/PIDs64 isolated validation used the exact existing image,
pull never. Atomic installation/graceful reload passed; all16 container IDs/
start times/restarts/statuses unchanged. No API restart, vault-state change,
image build/export/download or app release. Build71 uses this server correction.

Independent public HTTPS confirms all3 assets200/exact source bytes/MIME/no-store/
no-referrer/single corrected policy, anonymous capabilities401 and unknown/test
assets404. Physical TV connection still requires owner retry. Candidate module/
Caddy temporary files and validation container are absent; no disposable artifact
retained. Installed module is current runtime content maintained from canonical
source alongside future authorized receiver deployments. No server deploy pending.
Separate unreleased app diagnostics917c12a still need fresh release authorization
and native validation; no authorization carries forward.

## Receiver startup policy — server correction deployed, build71 retained

Latest owner evidence confirms build71 discovers TVs and other Cast devices.
Selecting a TV shows Connecting and a TV icon, then fails within about a minute.
Discovery is working; physical session success remains unverified.

A concrete live receiver defect was found: script-src blocked
https://ajax.googleapis.com, which current Google CAF dynamically requests for
its Shaka player. FileBeans620ffcc corrects the source policy. Explicitly authorized
infrastructure fba942a applies the same one-origin correction only to the three
public companion receiver assets through Caddy, so build71 uses it immediately.
The API image remains d969ca0-protected-cast; no API restart, vault-state change
or new app release was required. All16 container IDs/start times/restarts/statuses
are preserved. Isolated128MiB/no-swap Caddy validation and graceful reload pass.
Public HTTPS: all3 assets200, exact existing bytes/MIME/no-store, single corrected
policy; unauthenticated capabilities remains401. Go handler race regression and
all13 receiver tests pass. A TV retry is still needed to establish actual success.

The one-time conditional app authorization does not authorize later releases.
Prepared72 was not uploaded or delivered; the native rerun was cancelled when
the server-only correction became sufficient for this fix. No release72 tag.
App source917c12a retains unreleased toolbar diagnostics, explicit active scans,
redacted SDK error chains and isolated per-attempt connection deadlines.
Source108Swift/plist/isolation checks passed. Native48455532061 attempt1 passed
all Cast tests and11UI tests, but the existing HEVC seek expectation failed twice.
A future diagnostic app release needs fresh explicit authorization and passing
native validation; do not claim the app changes are installed in71.

Signing48455535821 passed and bounded in-memory package checks passed, but its
artifact16358901740 was deleted without uploading. Earlier signed16356967594/
16356494763, reviewed failed result16360491465, cancelled result16399994971 and
earlier result16358603994 are also deleted. All6 task runs have0 artifacts:
48452270678/48452274376/48453288842/48453292913/48455532061/48455535821.
No local IPA/results retained. Test scratch and unused empty build/backing mounts,
VPS candidate/validation containers and temporary image reference removed.
Automatic review rejected a full production runtime export; the scoped proxy
correction completed without that transfer, image build or API cutover.
No server deployment remains pending. Existing diagnostic app source is deferred
to a separately requested release. See vps_admin/RUNBOOK.md for live verification.

## Cast discovery diagnostics — TestFlight71 delivered December9, 2026

The explicitly authorized app release is delivered and verified:0.1.0(71),
source6e86877dd7660aa87b07032786a2d908018ae6e7, tag testflight/0.1.0-71.
Future app releases and deployments require fresh explicit authorization.
No server deployment was performed or needed.

This is a diagnostic release for build70 finding no devices after receiver
publication, including after closing/reopening the picker. Owner confirms a
Google Chromecast and establishes that Google Cast works correctly outside
fileBeans. Do not repeat network/device/comparison-app questions. Root cause of
the fresh-scan failure remains unconfirmed; physical discovery success is not
claimed from simulator tests.

The app now preserves visible-picker intent across background/foreground,
handles aggregate and cached SDK device-list updates, and stops capture when
connecting or resuming an existing session. An empty picker has Copy Diagnostics.
While choosing a device, temporary discovery-only capture retains128 lines of
at most512 characters; URLs/bearer values/IPv4/IPv6 addresses are redacted.
Closing clears it; background, connection and session resume detach it. Nothing
is logged to disk or uploaded automatically; no timer or extra network probe.
The copied report includes actual SDK active/state/raw count/listed count and
app/build/iOS/receiver/Bonjour declarations. Clipboard is local-only, expires
after five minutes. After installing71, open Casting, wait about ten seconds,
then Copy Diagnostics and paste the report into the support conversation if
the device list remains empty.

[Native48444585576](https://github.com/agawlbb/fileBeans/actions/runs/48444585576)
passes220 unit/11UI tests, all first attempts, no retries/failures. Actual SDK
discovery-active checks pass on first/repeated music/video/photo picker opens
and foreground/resume, along with copy action. Buffer limits, idle/stopped
suppression, resume/clear and URL/bearer/IPv4/compressed IPv6 redaction pass.
Creating the coordinator still leaves the Cast context uninitialized.
Swift107-file/plist/isolation source checks pass.

[Signed48444590411](https://github.com/agawlbb/fileBeans/actions/runs/48444590411)
and retained [upload48449163489](https://github.com/agawlbb/fileBeans/actions/runs/48449163489)
pass on standard xcode-27, including exact IPA identity/checksum and credential
cleanup. Bounded512MiB in-memory inspection verifies three distribution profiles/
identities, both Bonjour service names, Local Network declarations, existing
OAuth/filebeans schemes, receiver5B0E6624, direct GoogleCast dylib load and resources.
IPA8257095 bytes, SHA256
be268519c408290dff9dfcf2d8f1640df9e3636d6274ddd3fab3c6291602cf72.
ZIP SHA2563e4a6728d98e774513845b760fc4e278075d43922869a7bdb8a91809f3e375d8.

Apple f7b5d658-9aa5-493e-949d-5a2539828296 independently VALID/not expired/
IN_BETA_TESTING, encryption false, auto-notify true; existing Joe group contains71.
No public submission or tester invitations.

Earlier b5f7fb8/17e2ead candidates were superseded before upload for compressed
IPv6 redaction and capture cleanup on resumed sessions. Their two validations
were cancelled. Delivered signed16353489184 and reviewed result16354569087 are
deleted, as are superseded signed/results artifacts. All seven task runs have
zero artifacts. No local IPA, result bundle or staging was saved; inspection
container removed, permanent credentials preserved. No server deployment or
additional app build is pending for this release. Real-device discovery remains
the open investigation, with app-side evidence now available from the owner.

## Protected casting and app launch URI — December 9, 2026

Implementation source d969ca09867d0d0b603dcc05ee50fb4c47f3cafc adds protected
image/audio/video casting, receiver-only activity through existing dataset
activity while that cast is loaded, and launch-only filebeans://. Existing read
guards, manual locking, icon clearing and media privacy deadlines are preserved.
No new timer/network work for ordinary casts or an unused casting feature.

Server/receiver deployment finished and verified: infrastructure dc56b03,
filebeans-api:d969ca0-protected-cast, manifest
sha256:6e4d99615ce6de1607c865f273aa6aecb3ae1e2783dea6dee8e977950a021b27,
config sha256:1a61909352dc3f575604515963f00479014d6433929b7acf5ea8c7c5d6df6240.
Archive SHA256994f99abd1e48c7be11a5eead35e2ead8ddb8f94c130c9171ac7a9a7c1a38144;
running API ad4450213211b36585b4f0d1f4a613c33a796240fa2fc2c8af9d6ae2bb75c379.
All6,883 checked runtime files, broker/encryption tools, private settings,
HostConfig/mounts and14 other containers preserved; zero restarts/OOM.
Public HTTPS auth/capabilities/receiver assets, audio/video ranges and revocation
pass; synthetic files/grants removed. FUSE Go race checks and13 receiver tests
cover actual protected media, lock denial, no persistent lease and activity
cancellation. Production protected data remained locked.

TestFlight0.1.0(70) is delivered to the unchanged Joe internal group, tag
testflight/0.1.0-70 at implementation source d969ca0. Native validation
[48429528079](https://github.com/agawlbb/fileBeans/actions/runs/48429528079)
passes217 unit/10UI tests, all first attempts, no retries/failures. New launch URI
and actual SDK music/video/photo picker open/reopen pass. Signed build
[48429533727](https://github.com/agawlbb/fileBeans/actions/runs/48429533727) and
retained upload [48433848925](https://github.com/agawlbb/fileBeans/actions/runs/48433848925)
pass on standard xcode-27, including checksum verification and credential cleanup.
Apple build e8daabc7-b3b7-4489-aa5e-43e9b52c97e6 independently reports VALID /
IN_BETA_TESTING, not expired, encryption false and auto-notify true. Existing Joe
group build list contains70; audience unchanged. Build-side betaGroups GET was
forbidden; group-side builds readback verifies membership. No public app submission.
In-memory inspection confirms filebeans://,
existing GoogleOAuth scheme, receiver5B0E6624, direct GoogleCast dylib, app/two
extensions and three distribution profiles. IPA8,246,291 bytes,
SHA2565d42d82f86260f14db708a98e72c87e8d4266d7abcfa7c65216bb5679545916e.
Artifact ZIP SHA256423fd575ed4762cc781220adac0d07cb5fba936064cd263de4f132d93f5aa747.
Delivered signed artifact16347111351 and reviewed simulator artifact16349136880
are deleted; all three task runs have zero artifacts. No app build remains pending.

Owner console action: publish Custom Receiver5B0E6624 unlisted, with receiver URL
https://files.coffeybean.com/companion/cast/receiver/index.html, iTunes6835142643,
Bundle ID com.agawlbb.myfiles, launch URI filebeans://, List on Google properties
unchecked. No authenticated console control is available here; publication is
not yet verified. Physical casting/TV power-cycle acceptance remains manual.

Temporary VPS candidate/drain/export container and old unreferenced API image
are removed. Exact VM .build/protected-cast and protected-cast-builder, their
8GiB ext4 backings/loop mounts, disposable caches/fixtures/exports and local images
are absent. Shared builder restored/stopped; permanent tools/credentials preserved.
VM137GiB free/about2.9GiB available memory. No IPA was saved locally.

## Cast picker startup repair — TestFlight 69 delivered, December 9, 2026

Requested release finished and verified: **0.1.0 (69)** is available to the
existing Joe internal TestFlight group. App source
`a8fa1c995196cf2629a418b7a3e9315ddfac98b2`, tag `testflight/0.1.0-69`.

The repair follows the reported build 68 crash when tapping the visible TV
button. It replaces the incomplete static SDK integration with the pinned
GoogleCastDynamic 4.8.6 product and its resources, direct GoogleCast imports,
and explicit framework links for app/test consumers. SDK startup remains lazy;
discovery and receiver clearing behavior are preserved. The exact phone
exception was unavailable through Apple feedback.

[Native validation 48386266573](https://github.com/agawlbb/fileBeans/actions/runs/48386266573)
passes **217 unit tests and nine UI tests**, all first attempts, no retries or
unresolved failures. Actual SDK first-tap/reopen cases pass for music, video and
photos. Creating the coordinator leaves GCKCastContext uninitialized; casting
image geometry/original-preservation checks also pass.

[Signed build 48386272567](https://github.com/agawlbb/fileBeans/actions/runs/48386272567)
passes archive/export and credential cleanup on standard xcode-27.
Bounded in-memory IPA inspection verifies direct GoogleCast dylib loading,
384 framework UI resources, receiver 5B0E6624, app/two extension identities and
three distribution profiles. IPA size 8,244,442 bytes; SHA-256
`e2d51dcc9b1b76df85378d1de4a5f9565b13901e1b483c9a5b0c107b246db097`.
Artifact ZIP SHA-256
`3ae90f5dfea983f3dde623be33731332d71a0855ad236adc9f8bb851113099a6`.

[Upload 48395490551](https://github.com/agawlbb/fileBeans/actions/runs/48395490551)
passes retained-IPA verification, upload and temporary credential cleanup on
standard xcode-27, without recompiling. Earlier macos-15 transport 48392265220
never acquired a runner and sent no package; GitHub reported macOS ARM capacity
constraints. Workflow 2ee11cc allows either hard-coded standard transport pool
through a boolean input; compilation remains pinned to xcode-27.

Apple build `ba9bbe4d-0842-4d1a-b60c-9fc4cf588bb7` is independently rechecked
**VALID / IN_BETA_TESTING**, not expired, non-exempt encryption false,
auto-notify enabled, and present in the unchanged Joe group. No public
submission or audience expansion.

Delivered signed artifact 16324973966, reviewed successful simulator artifact
16327238314, and all superseded candidates/failure results are deleted.
All nine task workflow runs have zero retained artifacts. No IPA/result bundle
was saved on the VM; the bounded inspection container is absent. VM has 137 GiB
free and about 2.9 GiB available RAM. Permanent signing credentials are preserved.

No server deployment was required; the newer public hosting access logging
rollout below remains current. No deployment or app build remains pending.
Physical Chromecast playback, privacy/power-cycle and idle-traffic acceptance
remain manual; native tests do not establish television firmware behavior.

## Public hosting access logging — VPS deployed December 9, 2026

Finished and verified: source `2f3b053`, infrastructure pin `8b2ffe8`, live
`filebeans-api:2f3b053-hosting-access`. Image manifest
`sha256:5978c2337cf319a9c8ed769f10e05f9d07d1ee1c176fa24fcd44abda6636d43e`,
config `sha256:a23bdaa3e3c12165dd298b828433fbe91be054b1f0aaa5427ccd3878810729cd`;
VM export SHA-256
`bcf3a0ad00a318f8e7052bec9c3d81f3729ca272510e11dfdcab9b2aabddb906`.
Prepared and running API SHA-256:
`c7be75c6ad638af1203a9236b575ee3667a3aaaa3939e2a2ae6f904aed8422c1`.

Applied the prepared additive `fb_hosting_access` schema through the existing
database administrator client; runtime credentials retain their DML-only role.
Verified all ten columns. No existing hosting or operation records were migrated
or rewritten. Existing full-database backup selection includes the new table.
The packaged `-schema` output matches the prepared migration.

An idle archive/file-job boundary and temporary archive drain protected cutover.
Only the API container was replaced with `--no-build --no-deps`; its complete
HostConfig/mounts, both private configuration hashes and fourteen unrelated
container identities/start times match preflight. The broker, supervisor, rclone
and gocryptfs hashes are unchanged. API retains 2 GiB/no swap/128 PIDs/shares1024,
zero restart count and no OOM. Media worker, Pi and mobile runtime are unchanged.

Public HTTPS verification used one unique ordinary text file and hosting link:
GET 200, HEAD 200, Range 206, wrong filename 404 and revoked link 404 each
persisted an accurate row with response bytes, direct peer and forwarded
addresses. Authenticated capabilities retain publicHostingV1/castingV1;
anonymous capabilities remain 401. Synthetic file/link and their exact operation
and access rows were removed without clearing other access history.

Cleanup verified: VPS `.next-hosting-access`, drain and runtime-export container
are absent; superseded unreferenced `226558e-casting` image removed. VM
`.build/hosting-deploy`, `.build/hosting-builder`, both dot-prefixed ext4 backing
files, task controllers, copied runtime, build context, exports and temporary
caches are absent. Local verification image removed; shared builder stopped and
original state restored. VM137 GiB/VPS33 GiB free. No task artifacts or requested
deployment/app build remain pending.

## Chromecast casting — TestFlight 68 and VPS deployment, December 9, 2026

Requested deployment and release finished and verified. **0.1.0 (68)** is
available in the unchanged **Joe** internal TestFlight group. Apple build
`d41670f9-377b-40fb-a2e1-cbd76a461aad` is **VALID / IN_BETA_TESTING**, not
expired, usesNonExemptEncryption=false, autoNotifyEnabled=true. App source
`e85363208f9b91a48f85b8cc0d85ba740e01bf56`, tag `testflight/0.1.0-68`,
includes registered receiver **5B0E6624** and the SDK's imported Swift delegate
names. Servers without castingV1 hide the Cast control.

[Apple validation48331422688](https://github.com/agawlbb/fileBeans/actions/runs/48331422688)
passed216 distinct unit and six UI tests on standard xcode-27, including both
crop tests on their first executions. The existing normalized-HEVC seek test
needed its configured retry (217 unit executions); no unresolved failures remain.
[Signed build48331430075](https://github.com/agawlbb/fileBeans/actions/runs/48331430075)
passed archive/export and signing cleanup on standard xcode-27.

[Upload48341138137](https://github.com/agawlbb/fileBeans/actions/runs/48341138137)
reused the exact signed IPA, verified its identity/checksum and passed upload and
credential cleanup on standard macos-15. Earlier upload48337222563 was cancelled
before assignment: GitHub reported no hosted xcode-27 runner acquired the job
after multiple attempts. Workflow0a91622 routes retained-IPA transport to
macos-15; compilation retains the pinned Xcode runner and all release gates.
No paid/larger runner or additional app build was used.

Bounded in-memory inspection matched GitHub artifact SHA-256
`a9cd8ecf7c5a0d850803958a8296329b4a5f8865d1905cd941db381c37e3c557`
and IPA SHA-256
`f895279cb83566bf90b24940c309438c7575349662f72eab6a03e17e5588c45d`.
The8,316,193-byte IPA has the expected receiver/Bonjour configuration, audio
background mode, two extension identities and three matching App Store
distribution profiles. No local IPA was written. Reviewed simulator artifacts
16301591250/16300690673 and delivered signed artifact16300463479 are deleted.

VPS server source226558e runs as `filebeans-api:226558e-casting`, manifest
`sha256:21e7d34192f3a78fde789df368b09312ee334f33a1942b91330ab14acaf5a00a`,
config `sha256:e58e1e4901d8211b194074490349d866587af255fe44af9da2f202dedc197ea4`.
VM image export SHA-256
`b9976781efa7f07cf20de426797b95570343381e0d2b1522f4ad809ddbcc0c83`;
prepared/deployed API SHA-256
`a8dd6953866a93a2684b60dee765c5d4cf948f98c20f82f930b92b573ce446b8`.

The existing production runtime, broker/rclone/gocryptfs hashes, every effective
Compose setting except the API image, two private configuration fingerprints and
fourteen unrelated container identities/start times were preserved. API remains
2 GiB/no swap/128 PIDs/shares1024/no CPU quota, with zero restarts/OOM. No schema,
media-worker or Pi rollout. HTTPS identity/casting capability, receiver/assets,
anonymous denial, video/image grants, ranges/CORS, revocation and unchanged
source-image bytes pass; synthetic files/grants are removed. Focused tests pass
with race detection and inside the exact packaged runtime. Receiver:
https://files.coffeybean.com/companion/cast/receiver/index.html .

Cleanup verified: VM .build/cast-release and cast-release-builder, both matching
dot-prefixed ext4 backings, temporary mount-view duplicate, test containers,
runtime/image exports, local image and task caches/binaries are absent. Builder
stopped/shared cache restored. VPS .next-casting, export container and unused
1eb68f5-makelora-events image are absent; no archive was staged there.
VM137 GiB/VPS33 GiB free. No deployment or app build remains pending.

Physical Chromecast privacy/idle acceptance remains manual; XCTest does not
emulate receiver firmware or the TV panel. Receiver acknowledgment establishes
application state, not physical last-frame state after power/network loss.
An unpublished Google receiver requires the owner's registered test Chromecast;
publication/device registration remains in the owner's console.

## MakeLORA dataset notifications — VPS deployed December 8, 2026

Server rollout finished and verified from `1eb68f5`. The existing FileBeans
runtime was preserved and only `/filebeans` replaced. Current image
`filebeans-api:1eb68f5-makelora-events` has manifest
`sha256:6d6bc34ab1c0af53fbe91945f748b50400a8e4d9d4b91aae3ea92f3d72204fc4`,
config `sha256:92229f7ee24ad4bae114ba45d984c5f35d99571778e281bb927500d0cf97f65e`.
Its VM-prepared stream SHA-256
`8f1c65e5b382bdfc8fe6ca6f7cbedf790049a8cab8cd789b6ace2a098031b964`
matched before activation. API binary SHA-256 is
`bb7238c2577199ef8a40527492b6f318430ae11ca5d8d93e41762d8d5645a535`.
Broker/rclone/gocryptfs hashes match the previous deployed runtime. No FileBeans
schema, private setting, Pi runtime or mobile app changed.

The full service suite passes offline in the exact image with CPU/memory/process
and disk-scratch bounds; optional FUSE/SQL cases remain opt-in. This includes the
critical rclone error test, whose default VM-tool mismatch remains environment
specific. Live `datasetEventsV1`, authenticated feed snapshot and pushed private
journal invalidation pass. MakeLORA now opens a TLS subscription only inside a
foreground PHP request watching a pending export; the former permanent
subscription/container is removed. This correction reuses this deployed passive
feed without rebuilding FileBeans. Anonymous access is denied. Existing resource limits,
private configuration fingerprints, and fourteen unrelated container identities
are preserved; zero restart/OOM events. The superseded `200b211-idle-events` VPS
image was removed after verifying it had no remaining container references.
MakeLORA's app release is tracked in its own RELEASE.md; no FileBeans app build is
required for these server notifications.

## Idle worker and DNS correction — deployed December 7, 2026

Finished and verified. Source `200b211a57ddeda00540870244c74190e10508bd`,
infrastructure pins `918026b`, is deployed on VPS and Pi. The earlier protection
change did not remove the independent worker/database polling responsible for
remaining DNS activity. Before this correction, the VPS namespace resolved
`database-mariadb-1` and reopened database connections repeatedly while empty.

Copy, dataset, edit, archive, discovery, thumbnail and maintenance workers now
wake on committed work, native filesystem mutations or broker changes. Saved
retry/quiet-period/retention deadlines retain local timers. A private marker wakes
other APIs sharing state; startup scans recover saved work. Idle advisory leases
send no SQL pings; ownership is checked before dispatch and during active work.
The pool reuses its existing five-connection ceiling. Archive policy mirrors skip
acknowledged identical data, retry failed delivery and resend after peer restart;
explicit repair still works and identical Pi replays do not rewrite rows.

The full service suite passes offline in the exact production runtime; focused
worker/protection races and vet pass. Regressions include six simulated idle hours,
lost lease, commit/dispatch races, filesystem read/cache exclusion and moves,
startup/follower submission, saved deadlines, pool reuse and mirror replay/retry.
Live synthetic copies completed in 1.748 seconds on VPS and 2.697 seconds on Pi;
fixtures were purged and absence verified. Both public identities/authentication,
locked protection and empty archive queues pass. Fifteen unrelated container
identities/start times and three private configuration hashes match preflight.

VPS image `filebeans-api:200b211-idle-events` has manifest
`sha256:e5d66f687e9085354a69763df714264308601e3eabd0d881a12316fe9c91c8b8`,
config `sha256:73284d5ed023ba06676388bfd791cc100177db7dcad14596aaadb480cb73df97`.
Received archive SHA-256 matched
`6b09d5669e15f63c4aa589368ee3af3f3109d4ed519cb666827ded3ca2d9bb79`.
Running API/broker hashes match the VM build:
`ddc6299b6c81b3b6416b4b9104eadb35a312037716f503a30ddc2fd43b512681`
and `edab70bbb3502bf797dafc02b71dc0ff34d8d6e60f71f09a862b3a191b578d4b`.
Started 20:49:34 UTC; zero restarts/OOM. Existing runtime, private mounts and
2 GiB/no swap/128 PID/shares1024/no CPU quota policy are preserved.

Pi app/tag 0.1.8 now has manifest
`sha256:ae21d816615d3c5667b0434bce4056c72af916a1cbb9eb8608fdea639b27a8d1`,
config `sha256:a3b2e2f5ed495edf058083c1c26c3c80a972dc550922734d6a6423c91b987266`.
ARM64 API/broker hashes:
`62405f7cbb31ec6da54b2ed7b44e96efee2781ac2109478604b80efdbe3d921f`
and `93f566e179e2ed45e4e6d8c531aba7d8d88a79835ae02e888e16fff6c01a4e9d`.
Supervisor forced the prepared-image repull; its client timed out, so completion
was established by started app, empty jobs, new startup at 20:50:26 and live
operations, without replaying the write. HA is healthy/supported; startup confirms
512 MiB/no swap/one CPU/128 processes and unchanged TLS identity. No Pi build,
access change, schema migration or mobile build. TestFlight remains (67).

A 200-second metadata-only VPS namespace capture (20:51:42–20:55:02 UTC)
observed no DNS or new database connections/polling. Existing transport keepalive
packets and four database lifetime-expiry closes remain; this is not a claim of
zero host networking. Peer HTTP connections closed without the old 30-second
mirror requests. No packet payloads, capture files or monitoring were installed.

A separate 60-second counted capture after final API checks reported zero DNS
packets, zero database connection starts and zero database payload packets; its
16 packets were transport-only, with zero capture drops.

The exact VPS .next files/drain, superseded ec28210 API image and old Pi manifest/
unreferenced config are removed after dependency checks. Current layers/data and
scheduled backups remain. VM test/preparation containers, local runtime image,
exports, contexts, helpers, caches, namespace mount/device and both approved
8 GiB filesystems/backings (.build/idle-workers, .build/idle-workers-builder,
.build/.idle-workers.ext4, .build/.idle-workers-builder.ext4) are verified absent.
The VM builder is stopped with original shared state restored. VM/VPS free disk
94/33 GiB; no disposable task artifact, deployment or app build remains pending.

## Event-driven protection synchronization — deployed December 7, 2026

Finished and verified. Source `ec2821018c7d5706f23ac7d70a495dbb82747f73`,
infrastructure pins `42f4736`, is deployed on VPS and Pi. Five-second protection
polling is replaced by local broker notifications, with retries only while a
change is undelivered. Each broker retains its local timeout and durable lock
generations; no unlock material is queued. The client API is unchanged and no
mobile build was needed. TestFlight remains 0.1.0 (67).

VPS image `filebeans-api:ec28210-protection-events` runs manifest
`sha256:ac498f8f43ad7bf23bf47d93450a394863f6ea0c50bd2e408054cd3b004aad48`,
config `sha256:eacdc10f0adce6108b1f4237eb3ac45561717e66c6b6132da042237ad9de0b89`.
The received image-stream SHA-256 matched
`61adca7540147692235b4d402170ab491077b29e168f1eaf247e6ab5d8454300`.
Prepared/deployed API and broker SHA-256 values match:
`7544ebbbf6fdc583c400b3fc2ee7aeb9b1c21917e90830883ff1e039ddce3a71`
and `8b7d53036e77960f7d84c2431730fb652a1a3c71fab1c34b5e309277bfade067`.
The existing runtime filesystem, rclone/gocryptfs hashes, supervisor, resource
limits, private mounts and configuration are preserved. The container started
at 19:29:48 UTC with zero restarts/OOM events. All fourteen unrelated VPS
container identities/start times and three private configuration hashes match.

Pi app/tag 0.1.8 repulled the VM-prepared image, manifest
`sha256:a7d33ef9339378bbd37f823e4f1d278de77a0d374f0885206d7283e81c386e2a`,
config `sha256:1e7583349ecfe811d733537572ba27b4b6489be178ade95d6416b18a1bfe3a47`.
Packaged ARM64 API/broker SHA-256 values are
`4f14f23b1cc66260283307c5cd99ca9c00a7f10cef27213369ec05cc0cd02b16`
and `42f5288ca1fe777d87e230ed2943cde00d8b2547c79498ad13edb7cd2376b228`.
Supervisor's forced reinstall uses the prebuilt image; no Pi compilation or
SSH-access expansion occurred. The command's client timed out, so its outcome
was resolved through app state, empty Supervisor jobs, startup logs at 19:31:35
UTC and public checks, without replaying it. HA remains healthy/supported;
startup confirms 512 MiB/no swap/one CPU/128 processes and the existing TLS
identity. Current registry has five referenced blobs / 100,248,322 bytes.

The complete Go service suite passes offline in the exact packaged VPS runtime
under 2 GiB/no swap/two CPUs/512 PIDs, with a read-only test-only procps helper
and bounded disk scratch. This resolves the preceding environment-only media
fixture failures. Prior focused protection/idle race checks and vet passed.
Both public servers pass identity, authentication/anonymous-denial, locked-group
and empty archive-queue checks. A lock-generation change submitted directly to
the already-locked VPS broker reached Pi automatically and settled there, proving
the event-delivery path without a direct peer Lock command. The live broker
event stream stayed silent for 20 seconds afterward. Aggregate Pi network counts
still increased; this does not establish zero host DNS/network traffic. Separate
archive-policy mirroring retains its existing 30-second loop. Actual unlocked
file activity remains covered by regressions; no user recovery key was used.

All task staging is removed and exact paths checked absent: VM
`.build/protection-deploy`, `.build/protection-builder`, both dot-prefixed `.ext4`
backings, namespace device/mount, exports, base runtime, test helpers and caches.
The local verification image is removed; the VM builder is stopped with its
original shared state restored. VPS `.next` files and drain, superseded API
image, and old unreferenced Pi manifest/config are removed. Current operational
image layers and all user data remain. VM/VPS free disk is 94/33 GiB. No task
artifact, deployment or app build remains pending.

## Native background song transitions — TestFlight 67, December 5, 2026

Finished and verified. Released **0.1.0 (67)** from
`2524e2a5ff8e5fad917ac640797ea4462f4c0038`, tag `testflight/0.1.0-67`.
Build 66 stopped one player and started another after each song. Audio now uses
one AVQueuePlayer with the next music file prepared before the current song ends.
Native item changes update folder selection and Now Playing while retaining the
audio session, remote controls and range-loader owners. Lookahead skips non-music
entries and survives cache trimming; the final song pauses without wrapping.
No server deployment was needed.

[Apple validation 47576022329](https://github.com/agawlbb/fileBeans/actions/runs/47576022329)
passes 214 distinct unit and six UI tests. The six background unit regressions
and new app-switching UI test pass on their first executions. The existing HEVC
seek test timed out once and passed its configured retry (215 unit executions).
The UI test activates Settings, records actual UIScene background entry, requires
two native handoffs before foregrounding, and verifies the current song on return.
It uses real media endings and authenticated range requests. Earlier UI attempts
exposed unreliable XCTest application-state reporting and launch/snapshot failures;
the final test uses scene events and monotonic timestamps instead. Static
syntax/project/isolation validation passes for 100 Swift files.

[Signed build 47576025771](https://github.com/agawlbb/fileBeans/actions/runs/47576025771)
and [upload 47577505082](https://github.com/agawlbb/fileBeans/actions/runs/47577505082)
passed on standard `xcode-27` runners. Upload reused the signed IPA without
rebuilding. Bounded in-memory verification matched GitHub artifact digest
`dd9780555078dc3ff94d64914afa611712155a9c740098765b921ca631317e25`,
IPA SHA-256 `abb021b15cf2d28a8f3a69a8c4ed6834b7704dab0ae1bd8ac8dae1d6e848609a`,
version/build, app/extension identities and audio background mode. The IPA was
4,934,141 bytes; no local package was written.

Apple build `17396f32-346c-463f-afc4-ad6bef9d0627` is **VALID /
IN_BETA_TESTING**, not expired, with automatic notifications enabled. Independent
read-back lists build 67 in the unchanged Joe internal group. No audience or
App Store submission was changed. Physical locked-phone playback and live
filesystem/Drive acceptance remain manual; actual simulator app-switching is
the verified background runtime evidence.

Signing cleanup passed for the final build/upload and cancelled intermediate
signing job. Reviewed simulator artifact `15956562474`, delivered signed artifact
`15955849352`, and all superseded/reviewed task artifacts are deleted. All twelve
task-run artifact lists are empty. No local IPA/archive, raw reports or scratch
was staged; the synthetic AAC fixture remains committed test source. VM disk
has 94 GiB free. No task artifact, server deployment or app build remains pending.

## Folder music labels and background playback — TestFlight 66, December 5, 2026

Finished and verified. Released **0.1.0 (66)** from
`7cbb02b519cbf3f0638a79cdb97f501f619d2463`, tag `testflight/0.1.0-66`.
Filesystem and Drive list/grid entries display song title and artist, with the
filename retained when no title is present. Audio continues when the phone locks
or the app backgrounds, with Now Playing artwork/details and play, pause, seek
and Next controls. Queue ownership and advancement are independent of SwiftUI
rendering; interruption handling honors manual pause and headphone removal pauses.
No server change or deployment was required.

[Apple validation 47558740226](https://github.com/agawlbb/fileBeans/actions/runs/47558740226)
passes 213 distinct unit and five UI tests, including five background-audio
regressions and the list/grid title/artist regression. The existing normalized-HEVC
seek case timed out once and passed its configured automatic retry, for 214 unit
executions. All six new regressions passed. Static syntax/project/isolation checks
also pass for 98 Swift files.

[Signed build 47558743012](https://github.com/agawlbb/fileBeans/actions/runs/47558743012)
and [upload 47560331875](https://github.com/agawlbb/fileBeans/actions/runs/47560331875)
passed on standard `xcode-27` runners. The upload reused the signed IPA without
rebuilding. Bounded in-memory verification matched GitHub's artifact digest and
IPA SHA-256 `d36b90d75d8bb1ac5407c216ed73dac51caca9201c18d9e0b2bcedfc2f7b1092`,
version/build, app/extension identities and the `audio` background mode. The IPA
was 4,820,353 bytes; no local package was written.

Apple build `148b9650-bff8-489b-8817-6ef23c2e3970` is **VALID /
IN_BETA_TESTING**, not expired, with automatic notifications enabled. Independent
group-build read-back confirms build 66 in the existing Joe internal group. No
tester/group membership or App Store submission was changed. Actual locked-device
and background filesystem/Drive streaming, calls and route changes remain manual
device acceptance; simulator/control/cache tests are the verified runtime evidence.

Signing-credential cleanup passed for the final build/upload and the cancelled
intermediate signing run. Reviewed final simulator artifact `15949294076` and
delivered signed artifact `15949301280` are deleted. The superseded title-only
package `15947348575` and cancelled validation artifact `15948586002` were also
removed. Both intermediate runs retained no artifacts, and all seven task-run
artifact lists are empty. Verification used bounded memory without local staging,
IPA copies, raw reports or scratch. No task artifact, deployment or app build
remains pending.

## Music browsing and playback — TestFlight 65, December 5, 2026

Finished and verified. Released **0.1.0 (65)** from source
`63c8ea406e6aae17488c4627897a921c0cb8c515`, tag `testflight/0.1.0-65`.
The app uses album/disc/track order under Name sorting in music-heavy folders,
prefers embedded audio/video artwork for thumbnails, displays artwork and song
details during audio playback, and advances to the next music file in the fixed
display order without wrapping. Both filesystem and Google Drive browsing are
covered. No server changes or deployment were required.

[Apple validation 47546953765](https://github.com/agawlbb/fileBeans/actions/runs/47546953765)
passes all 208 unit and four UI tests with zero failures, including the fifteen
new music regressions. [Signed build 47546955700](https://github.com/agawlbb/fileBeans/actions/runs/47546955700)
and [upload 47548478753](https://github.com/agawlbb/fileBeans/actions/runs/47548478753)
passed on standard `xcode-27` runners. The upload reused the retained signed IPA
without rebuilding. Bounded in-memory verification matched GitHub's artifact
digest, IPA SHA-256
`ce30883855457079e6e2f476ae0a2487d63300076fd3463dc310b53dfb303e59`,
bundle `com.agawlbb.myfiles`, version/build and both embedded extension identities.
The IPA is 4,770,090 bytes; no local package was written.

Apple build `407c04d3-da06-4b37-bbba-9a3fd6fa4be8` is **VALID /
IN_BETA_TESTING**, not expired, with automatic notifications enabled. Independent
read-back confirms build 65 in the existing Joe internal group, whose all-build
access remains unchanged. No testers, groups or App Store submission were changed.
Physical-device music playback and live-provider acceptance remain manual; the
simulator regressions and signed package checks are the verified evidence.

Signing-credential cleanup passed for both signed-build and upload runners.
Reviewed simulator artifact `15944332801` and signed artifact `15944621023` were
deleted after verification/delivery; all three run artifact lists are empty.
Verification used bounded in-memory reads without local staging, IPA copies or
raw log/report files. No task artifact, deployment or app build remains pending.

## Native Drive download throughput — deployed December 5, 2026

Finished and verified. Source `2903fd8b3eb1538fc7575b3c781cc29fdeddd512`,
infrastructure pin `3568ea2`, is deployed as `filebeans-api:2903fd8-drive-stream`.
The API started at `2026-12-05T16:34:23.725994225Z`, with zero restarts/OOM kills.
Image manifest `sha256:85ee0db883d756bfd1311b352ba3d08c053dbf1b1728912b1e767c9cf84b6841`;
config `sha256:18f14f1d416af4a3e458ca49da8cd5ac8f5babd108fa14d54f933f9129da1173`.
The 265,391,104-byte VM archive streamed directly into VPS Docker; its SHA-256
`19ed82571db82345740fcb00f9bbd1b7fedc2e2ea285de274aa08f66985fb552` matched
after transfer. Prepared and deployed API/broker/rclone binary hashes also match.

Native-sign-in Drive downloads previously requested metadata and opened/closed
a download for every 256 KiB, with a database checkpoint per chunk. They now
keep one download open per file, run up to four files concurrently within a VPS
selection, and journal progress/rate about once per second. Fixed buffers bound
payload memory. Staged-prefix hashing, range resume, final checksums, source
versions before/after streaming, whole-selection verification, no-overwrite
publication, job-scoped credentials and immediate cancellation remain in place.
The Pi code path remains serial and paced; its deployed image was not changed.

The complete service suite passes in the exact packaged FFmpeg/rclone runtime
with network access disabled, 2 GiB/no swap/two CPUs/512 PIDs and bounded disk
scratch. Its existing process-priority test uses a read-only test-only `ps`
utility; the production image is unchanged by that fixture. Protection tests,
focused native-Drive/peer race checks, Go vet and eight supervisor tests pass.
Regressions cover interrupted-stream resume, completed/empty files, corrupt
prefixes, truncated bodies, source changes, four-worker admission, periodic
rate/progress, API cancellation, joined/closed streams, staged cleanup and final
publication. An 18,400,000-byte fixture used eight download requests and twelve
journal writes. This is request-count evidence, not a live Google speed benchmark.

Effective Compose changed only the API image pin. Both internal/public HTTPS
authentication and anonymous denial, source discovery, the canceled original job,
empty archive queue and existing 2 GiB/no swap/128 PIDs/shares1024/no CPU quota
passed. All fourteen other container IDs, including the media worker, and both
reviewed private configuration hashes are unchanged. No database migration,
Google reconnection, Pi deployment or mobile app build ran. A newly submitted
Drive copy is needed to measure post-change Google throughput.

Cleanup verified: VM `.build/drive-stream`, `.build/.drive-stream.ext4`, runtime
and dependency aliases, test container, unused verification image, exports,
tools and task caches are absent; the loop is detached and the shared builder
is stopped with its original cache restored. VPS deployment `.next` is absent,
no image archive was staged, and the unreferenced previous API image was removed.
VM/VPS free space is 94/34 GiB. No task artifact or deployment/app build remains
pending; TestFlight remains 0.1.0 (64).

## Media editing — TestFlight 64 and server rollout, December 3, 2026

Finished and verified. Released **0.1.0 (64)** from `becfedb` on `main`, including
the media-edit implementation `6fe9d16` and long-press-menu follow-up. Media Edit
appears in a file's long-press menu, with no preview overlay. Edit Text is limited
to supported text formats within 2 MB. Unedited originals receive independent
Trash entries with the existing ten-day retention.

[Validation 47142426350](https://github.com/agawlbb/fileBeans/actions/runs/47142426350)
passed 193 distinct unit tests and four UI tests on standard `xcode-27` runners.
Two existing playback/seek cases passed their configured second attempt, for
195 unit-test executions. The new edit geometry, original-referral and text-menu
eligibility tests passed. [Signed build 47142432152](https://github.com/agawlbb/fileBeans/actions/runs/47142432152)
and [upload 47147636494](https://github.com/agawlbb/fileBeans/actions/runs/47147636494)
passed. Upload reused the identity-checked IPA without rebuilding; SHA-256
`436ac5d54df40bb182f62e1ee177683baf2a7b8026658827c790bce604fae843`.
Runner signing cleanup passed. Apple build
`6831e89b-4b14-4da0-abc4-f46a3b07a8c7` is **VALID / IN_BETA_TESTING**, not expired,
with automatic notifications enabled. The existing Joe internal group retains
all-build access; no audience or tester membership was changed.

The same source is deployed with infrastructure pins `d1517d8`:

| Service | Image | Manifest |
| --- | --- | --- |
| VPS companion | `filebeans-api:becfedb-media-edit` | `sha256:6cff8e0f56304cfc0adf4c6e5e27065db83ee2f10567edf2c1de11665f5ebe6e` |
| VPS media worker | `filebeans-media:becfedb-media-edit` | `sha256:555820baf865cf2b3e388ccfcc78f2f1f57580a78bb4df2a6970c49751227a87` |
| Pi app 0.1.8 | `files.coffeybean.com/filebeans-pi-aarch64:0.1.8` | `sha256:c4ecf7898f1f2031e5ed6c4c5befb17797b8bcd1adca4f7d6788f193440a2f44` |

All images were prepared on VM-laptop. API and worker transfers streamed directly
into production Docker with verified SHA-256 values, leaving no server archives.
The Pi repulled the prepared image through Supervisor; no compilation ran there.
Its existing broker/tools remain. Registry publishing is four referenced blobs /
89,720,230 bytes, within the 128 MiB packaging ceiling.

The full Go suite passes with checksum-pinned rclone 1.76.0. Focused media-edit
and worker tests also pass in the exact packaged worker under a 1 GiB limit;
edit race checks and static Swift/project validation pass. Public endpoints on
both servers verify authenticated capabilities and anonymous denial. Live ordinary
photo rotation, output dimensions, exact pre-edit Trash bytes, ten-day retention,
and restoration passed; synthetic media, folders and Trash payloads were removed.
Linked-original refresh passes packaged peer integration tests. A live temporary
link could not be created with protected archive metadata locked after restart;
no user key was requested or user original edited. Unlock-dependent and physical
device acceptance remain manual.

All thirteen unrelated VPS container IDs and three private configuration hashes
were unchanged. Effective service configuration changed only image pins: API
2 GiB/no swap/128 PIDs/shares1024, worker 1 GiB/no swap/128 PIDs/shares128, with
no CPU quota; Pi startup confirms 512 MiB/no swap/one CPU/128 processes. API and
worker have zero restarts/OOM kills. Both archive queues are empty. Protected
folders are locked after restart and can be unlocked in the app.

The encoder drain, superseded VPS images and old Pi manifest/config are removed.
Exact VM `.build/media-release-becfedb`, its `.ext4` backing, both namespace
mounts, task device, runtime/dependency aliases, downloaded IPA, test binary,
compiler/module caches and image exports are absent. Local verification images
were removed; the builder is stopped with its original cache restored. All three
workflow artifact lists are empty. VM/VPS disk headroom is 90/36 GiB. No task
artifact, deployment or additional app build remains pending.

## Shares-only CPU startup — December 3, 2026

Finished and verified. The other chat correction `deb4fce`, committed on top of
`3fd7b38`, removes CPU scheduling prerequisites from startup entirely. These
changes are linear history, not conflicting branches. CPU policy belongs to
deployment configuration; finite memory/process limits and zero swap remain
required. All eight supervisor tests pass, including absent CPU-controller files.

Owner-authorized reconciliation built and deployed
`filebeans-api:deb4fce-shares` from exact source
`deb4fced74b35e30a24eab3a03b4e02b71789e34`. A packaged-image test confirms
uncapped CPU with bounded memory/swap/PIDs. The image is deployed under the
vps_admin kernel memory policy: API, supervisor, broker and encryption share
2 GiB/no swap/128 PIDs, tier4 shares1024 with no CPU quota, memory.low384 MiB,
and the common6 GiB application boundary. Encoder remains1 GiB/shares128 and
its existing image. Old host broker remains masked. Mounts, credentials and
application data were preserved; no mobile app build or host reboot occurred.

Archive SHA256 `6af922db7f845ead32854fecc5c3659645e8da1b9e288e2c09f036b368a6c62d`;
config `sha256:1a7abd614dfcce51f27b7755c37ba8ecae945f0af0ad228ce890da7c7f600273`;
loaded manifest `sha256:4775a8a495ac323b1ea4079c0cdcddf746def1f76fb86c9af3a385422683d212`.
Both production source markers match. Stable startup and effective settings
passed; anonymous capabilities returns401, all configured host healthchecks are
healthy, and pool OOM counters remain zero. Real user-key vault unlock remains
a device acceptance check after the restart, not a production-key test.

VM8 GiB bounded build/cache/runtime/export filesystem, both namespace mounts,
loop backing, task device node, runtime symlink and local test image are absent.
Builder is stopped with its original cache restored. Transfer streamed directly
into production Docker with no on-server archive; unreferenced superseded
`filebeans-api:d470ddf-contained` was removed after validation. Live state and
scheduled backups are preserved. No deployment or image/mobile build remains
pending for this reconciliation. Infrastructure procedures and monitoring phase
are recorded in vps_admin RUNBOOK.md and committed configuration.

## Contained vault broker — December 3, 2026

Finished and verified. Source `d470ddf7cf67cbb35e6d362383737fa3bf9dd9ad` is deployed
as `filebeans-api:d470ddf-contained`. Broker, gocryptfs and API now execute inside
FileBeans and share its 2 GiB memory ceiling, zero swap, one CPU and 128-process
ceiling. Temporary files are bounded to 64 MiB and broker runtime to 16 MiB.
The API runs as UID/GID 1000 with every capability set empty. The root broker
has exactly CHOWN/DAC_OVERRIDE/FOWNER/SETGID/SETUID/SYS_ADMIN; only the supervisor
retains KILL/SETPCAP to signal across UIDs and drop child capabilities.

The containment overlay is installed last as
`/opt/services/filebeans/contained-vaults.compose.yaml`, with the verified image
tag pinned directly in the installed file. Private `/folder` and runtime mounts
replace the former host-shared mounts. The existing `userns_mode: host` preserves
host UID mapping; PID, mount and cgroup namespaces remain separate. FUSE uses
`/dev/fuse` and the tested AppArmor exception, without privileged mode or a
Docker socket. The encoder receives open descriptors, never library mounts.

The old host broker was stopped and disabled, then its executable, unit/drop-ins
and empty `/run/filebeans-vaults` tree were removed. Its service is persistently
masked. The updated protected-stack unit starts the container without a host
broker dependency. A controlled unit restart passed with that mask in place.
Only the existing lightweight 32 MiB alias setup helper remains on the host.
Do not restore the legacy host broker as a fallback.

The archive queue was empty and all local vaults closed before cutover. The
encoder was drained during migration, and the drain was removed after live
verification. All fourteen containers other than FileBeans, including the encoder, retained
their identities; encoder image/settings remained unchanged. All existing private configuration files were
hash-verified unchanged; no production schema migration or user key access ran.
Existing protected data remained closed; the next real user-key unlock remains
a device acceptance check, separate from the synthetic lifecycle checks below.

Verification passed:

- Seven supervisor tests; focused broker/swap-policy Go regressions.
- Isolated FUSE/CIFS lifecycle, folder operations, credential switching,
  unprivileged writes and independent recovery. One synthetic SMB resumable-upload
  subtest skipped because the fixture server does not implement hardlinks.
- Packaged-image protected create/read/checksum, private mount isolation,
  descriptor-only media probing, restart/unlock recovery and clean locking.
- Live internal and public HTTPS authentication/anonymous denial; source and
  protection status; ordinary synthetic create/read/checksum/removal; encoder
  probing through an in-memory descriptor, before and after the unit restart.
- Actual process UID/capability sets, common private cgroup, kernel resource
  ceilings and bounded tmpfs mounts; no host vault mounts. Idle container memory
  was 25,714,688 bytes, with zero memory-limit/OOM events and zero automatic restarts.

The VM-built archive was 262,343,168 bytes. Transfer SHA-256:
`e3e2148befb7c7472a0a86e5494fe79bc02f3a857f3e159ba6d31553176e4e5d`.
Image config:
`sha256:9091aeb187fb32c12cedfe1d6458a69681feba3746d4c655f6fa959a6bdd8eca`.
Image manifest/loaded ID:
`sha256:03122370da76853e8060aa88327e275222479011c6764c988829de5d8d1b4634`.
The production companion source-revision file records the full source commit.

Go 1.26.0 was restored inside development from its checksum-verified official
archive (`aac1b08a0fb0c4e0a7c1555beb7b59180b05dfc5a3d62e40e9de90cd42f88235`).
It remains installed at `/home/dev/.dev-tools/go1.26.0/go`, exposed through the
development user's `/home/dev/.local/bin/go` and a `/usr/local/bin/go` launcher
inside development (including login shells). Compiler/module caches were disposable.

Exact VM `.build/contained-rollout-d470ddf`, both bounded filesystem backings,
its development-namespace mount, aliases `.build/fuse-tests`,
`.build/filesystem-runtime`, `.build/dependencies`, image export, test containers
and local test image are absent. The shared builder is stopped and its original
cache restored. Exact VPS `/opt/services/filebeans/.contained-rollout-d470ddf`
and `.ext4` backing, temporary recovery copies, transfer, scripts and drain are
absent. The unused previous VPS image `filebeans-api:5fb9d6c-release62` was removed.
No task artifact remains; live state/configuration and installed tools are retained.
VM has 98 GiB free; VPS has 30 GiB free and about 5.9 GiB available memory.
No deployment or mobile app build remains pending for this change.

For future filesystem image builds, prepare the committed runtime inside
`dev` with `scripts/prepare-vault-runtime.py --filesystem`, using bounded
disk-backed caches/staging. The canonical VM builder packages prepared artifacts;
production only loads verified images. Merge the containment overlay last and
validate all effective settings before restarting only `companion` with
`--no-deps --no-build --pull never`. One-off schema/help/maintenance commands must
explicitly use entrypoint `/filebeans`; the default starts both services.

## Archive encoder memory allowance — December 2, 2026

Deployed worker source `4ad7fae` as `filebeans-media:4ad7fae-memory`, raising
the subprocess allocation/admission allowance from 640 to 896 MiB. Docker stays
at 1 GiB/no swap, with the existing pressure guards and encoding settings.
The worker-only cutover used the archive drain marker at an idle boundary;
the API and fourteen other container IDs remained unchanged.

The VM-built image passed real encoding and immediate full-decode validation
of the failed `JPhone.mp4` before transfer. FFmpeg and x265 checksums match the
prior runtime. The transferred archive SHA-256 is
`6869531654e347fbffd69510a99a3a18e70a4680e065cec6222120db2c5418ae`;
the deployed image manifest is
`sha256:fc45e2dc268c414831f319efb2f896322159b28d6ef9eb9f9fb5acb84e4c2193`,
with worker binary SHA-256
`1509ffece1a1f4a0940dc0863135fe23bcb0cf2fa6a92fb3f93ca6ee016a92cf`.

The normal scheduled retry completed encoding, validation, publication and
checksum-verified original backup. The queue returned to zero pending work,
originals and problems. Independent live probing confirms a 2,113,042-byte HEVC
10-bit 1080x1620 output. An authenticated, certificate-pinned archive hash read
confirms the original still matches SHA-256
`6daa8a41430d11f385677d3401c1ee5a403f7ef95bb57fcbaac218d6ea4e6034`.
The actual live encoder limit was 939,524,096 bytes; its 2 GiB address-space
limit remains. Peak container memory was 729,546,752 bytes (about 696 MiB),
with zero memory-limit/OOM events, OOM kills or worker restarts.

The drain, VPS `.deploy-worker-4ad7fae` transfer filesystem/backing, VM
`.build/deploy-worker-4ad7fae` build/cache/export files and both bounded backing
files are removed. The test container/local image and unused old VPS worker
image are removed; the shared VM builder is stopped with its original cache
restored. No deployment or worker/mobile app build remains pending.

## New text filename and Trash ordering — TestFlight 63 (November 30, 2026)

Released **0.1.0 (63)** from `cfee091` on `main`. New text files reserve a
visible filename row above the editor; Save enables for a nonblank name,
including empty-content files. Server Trash displays newest deletion timestamps
first, independently of reconciliation/update order.

[Validation 46464803751](https://github.com/agawlbb/fileBeans/actions/runs/46464803751)
passed 188 unit tests and four distinct UI tests. The full-screen paging/selection
UI test passed its configured automatic retry (five UI executions). Both this
validation and [signed build 46464840696](https://github.com/agawlbb/fileBeans/actions/runs/46464840696)
used standard `xcode-27` runners.
[Upload 46469501786](https://github.com/agawlbb/fileBeans/actions/runs/46469501786)
verified the retained IPA's identity and SHA-256
`97bb3349e7c55d6b22c699d153193bedb0d4d48b84ce6a5321186e91db220b55`
before uploading without rebuilding.

Apple build `5c74e2bc-0fed-492c-9cd7-a86d59cac864` is **VALID / IN_BETA_TESTING**,
not expired, with automatic notifications enabled. Membership in the existing
Joe internal group is verified; its all-build access and tester audience remain
unchanged. Physical-device filename/keyboard and Trash display acceptance remain
manual. The separate filename-reuse regression passes; a read-only Pi check
found the reported old API-key filename still retained in Trash. No credential
contents were read, no live file was changed, and no data-loss fix is claimed.

All three task workflow artifact lists are empty. The bounded local checksum
download was removed, runner signing cleanup passed, and no local IPA, build
output or task staging remains. VM disk has 114 GiB free. No server deployment
or further app build is pending for these changes; VPS/Pi runtime is unchanged.

## Locked-folder operations and share destinations — TestFlight 62 (November 29, 2026)

Released **0.1.0 (62)** from app source `3b03d42`; server source `5fb9d6c`
is deployed on VPS and Pi. The share extension activates its own persistent
read sessions before destination loading and closes them on dismissal or upload
scheduling. Missing/stale archive policies recover per row. Authenticated mirror
updates can repair their own legacy envelopes, and a parked vault's withheld
path resolves to inaccessible private storage instead of the ordinary source root.

Live verification found the legacy mirror and parked-path cases after the first
rollout; both were reproduced in regressions and corrected before acceptance.
Direct/resumable uploads, completion retry, reads, edits, folder creation and
renames now pass on both servers, including Pi while protected folders are locked.
Synthetic files were purged and their absence checked. Both queues remain idle.
Multiplexed WebSocket source/folder reads, unsafe-path denial and reuse after the
25-second heartbeat pass on both public paths. VPS remains unlocked; Pi relocked
on its broker restart, leaving protection group state partial until owner unlock.

[Standard-runner validation 46314220416](https://github.com/agawlbb/fileBeans/actions/runs/46314220416)
passed **188 distinct unit tests and four UI tests** on `xcode-27`. The existing
playback-advancement and full-screen paging/selection tests each passed an automatic
retry (189 unit and five UI executions). The paid-runner validation was cancelled
when the new runner policy arrived; no result is claimed for that run. The signed
build had already completed before that policy change. Workflow choices now allow
only standard runners; no subsequent paid capacity was used.

[Signed build 46313471465](https://github.com/agawlbb/fileBeans/actions/runs/46313471465)
and [standard-runner upload 46316263063](https://github.com/agawlbb/fileBeans/actions/runs/46316263063)
verified the same IPA SHA-256
`b205e348fabda90fb437ba06183ef30d230e31c48b6fdfae965748777f994fc5`.
Apple build `adf79215-06e3-4113-9654-cc0855a4a3c8` is **VALID / IN_BETA_TESTING**, not expired,
with automatic notifications enabled and membership in the existing Joe internal
group verified. That group's all-build access and tester audience were unchanged.
Share-sheet device timing and physical-device acceptance remain manual.

VPS image `filebeans-api:5fb9d6c-release62` has manifest
`sha256:02c7355589e094994e4661c7c5e151387bb41e7db76da34629c9b0da4f727131`,
API SHA-256 `2066458fe43b8ee7dab3b23a4ecd9abaeac2d6b804df5705ef3e9c0a18b55cce`,
and transfer SHA-256 `0213377fec4f94833c1be4cb044a4c50f53a1f19b7e177f81866f644732af8c2`.
Pi app/tag 0.1.8 has manifest
`sha256:5138c9f278ebfee0d208a1d435d276e4372cbbd0d003e3e68ff559a912e785c9`,
API SHA-256 `2db67d297fc9f80af31ad974ff4481bbf7c392f0dda1d5ae84a58df4ae5e48ce`.
The registry retains three current blobs / 83,919,344 bytes, below 128 MiB.
Supervisor logs confirm prebuilt-image reinstalls despite connector response
timeouts; no unknown-outcome operation was blindly retried.

The existing runtime files, broker/tools, TLS identities and media worker were
preserved. VPS stays at 2 GiB/no-swap/128 PIDs; Pi startup confirms 512 MiB/no-swap,
one CPU and 128 processes. No schema migration or production package upgrade.
Full service tests pass with the actual pinned rclone/runtime and a test-only
process-priority inspector. Focused races cover partial policies, locked mirror
repair, parked topology and continued private-store/read-only denial.

Cleanup verified: VPS `.deploy-release62`, its 1 GiB backing, temporary configs
and drain are absent. Superseded API images and old Pi manifests/blobs were
removed after usage checks; current API/media images remain. Eleven unrelated
container IDs stayed unchanged; a concurrent FlightSync replacement was observed
and left untouched. VM `.build/release62`, `.build/release62-builder` and their
8 GiB backings, test image, exports, helpers and disposable caches are absent.
The shared builder is stopped with its original state mount restored. All four
task workflows have zero retained artifacts; permanent signing credentials remain.
VM has 114 GiB free disk / 3088 MiB available memory; VPS has 28 GiB free disk.
No server deployment or app build remains pending.

## Intermittent connection recovery — TestFlight 61 (November 29, 2026)

Released **0.1.0 (61)** from `baa9973` on `main` after the owner reported that
both sources intermittently showed the iOS hostname lookup error, then recovered.
Public DNS and both HTTPS source paths were reachable from VM/VPS and the home
HA network during diagnosis. The actual device DNS failure was not captured;
this release corrects recovery gaps without claiming to establish its root cause.

GET/HEAD reads now retry once after a transient public DNS/network failure,
with a cancellable 500 ms delay and fresh route selection. Failed local reads
retain immediate public fallback. Failed mutations are never replayed, and
certificate/HTTP authentication failures are not retried. Foreground activation
clears route decisions; network handoffs also discard existing WebSockets and
refresh sources/folders. Old asynchronous LAN probes cannot repopulate a new
route generation. Initial monitor observations do not invalidate fresh probes.

[Apple validation 46279632659](https://github.com/agawlbb/fileBeans/actions/runs/46279632659)
passed **188 unit tests and four UI tests**, all first attempts. Six new
regressions cover public DNS recovery with unchanged URL/query/authentication,
bounded repeated failure, mutation non-replay, security/authentication behavior
and cancellation during retry. Superseded run 46279552184 was canceled when the
initial-monitor race was corrected; no passing result is claimed for that run.

[Signed release 46280301621](https://github.com/agawlbb/fileBeans/actions/runs/46280301621)
passed archive/export, upload and temporary credential cleanup. Apple build
`dc30dec9-be2d-4c22-be0a-2ee17dd4b299` is **VALID / IN_BETA_TESTING**, not expired,
with automatic notifications enabled. Existing beta audience/signing settings
are preserved. The reviewed simulator artifact was removed; the canceled run
and release workflow have no artifacts. No local build/staging/dependencies or
IPA were created or retained. Source and release notes are committed/pushed.

The existing VPS/Pi WebSocket server deployment from `279f2b0` remains current;
no server source/configuration change, new image build or restart was needed.
No deployment or app build remains pending. Real-device recurrence is still the
acceptance limit; this update does not substitute for diagnosing persistent DNS
failure if the reported error continues.

## Foreground WebSocket browsing — TestFlight 60 (November 29, 2026)

Released **0.1.0 (60)** from `279f2b0` on `main`. Folder access refreshes sources
and vault state concurrently, then lists children without the repeated vault
check. Capability/protection controls and transfer activity update after the
listing. Foreground folder and metadata reads share authenticated WebSockets
across views, with heartbeat, reconnection, cancellation and HTTP fallback.

[Apple validation 46226087189](https://github.com/agawlbb/fileBeans/actions/runs/46226087189)
passed 182 distinct unit tests (183 executions including one retry) and four UI
tests. All five new WebSocket tests passed on
first attempts; the existing normalized HEVC seek test timed out once and passed
its automatic retry. [Signed release 46226703509](https://github.com/agawlbb/fileBeans/actions/runs/46226703509)
passed archive/export, upload and temporary credential cleanup. Apple build
`d239b151-d85a-4287-b179-43c7d521cb93` is **VALID / IN_BETA_TESTING**, not expired,
with automatic notifications enabled. The existing Joe internal group retains
access to all builds; no audience or permanent signing changes were made.

Both API deployments are finished and verified. VPS runs
`filebeans-api:279f2b0-websocket`, manifest
`sha256:d07a11189b1774f476a9f9d3aca3aea4c10cba547147916b7eed2f7d526e85a8`,
API SHA-256 `75e8f643a340a14efacdfe643b4e3de6199f58700a46814955d8a4e6563ba6c5`.
Its transferred image SHA-256 is
`994594839fef5e5d713644fa15a2ac7983eb47e470c444de0015891be96d0f7b`.
Only the companion image changed; 2 GiB/no-swap/128-PID limits, mounts, private
configuration and release-41 media worker remain in place. No database migration.

Pi app **0.1.8** was reinstalled from the updated VM-built prebuilt image,
manifest `sha256:aff5bd05b9184289ddff957ccedab83d97b2acdc27d4eb3f22633dbd8b97492b`,
API SHA-256 `961dfd14996b39b605030b477ae3857781c90405cf42a5992ca67537aafdedc5`.
The image tag/app metadata version stays 0.1.8; its new digest identifies this
release. Supervisor 2026.11.0 supports `rebuild` with `force: true` for image-based
apps; this pulls the prepared image and preserves app data/configuration. The
call timed out at the connector but was not repeated: startup logs, state and
live WebSocket checks confirmed installation. Existing broker/tools, pinned TLS
identity and 512 MiB/no-swap/one-CPU/128-process limits remain unchanged.
No build or compilation ran on Pi or VPS. No additional renderer tools installed.

Both public API paths passed authenticated multiplexed requests, folder reads,
30-second idle heartbeat/pong survival, anonymous-upgrade rejection, unsafe-path
denial and HTTP fallback. Both servers remained locked with zero active transfers
and zero pending archive originals/changes/work/problems; the temporary deployment
drain was removed. Unlock-dependent production reads were skipped at the owner's
explicit instruction. Device/LAN/cellular latency acceptance remains manual.
The full Go service/protection suite passes against the prepared runtime with
FFmpeg 7.1.5, pinned rclone 1.76.0 and a test-only process inspection utility.
Targeted race regressions, Go vet and Swift syntax/source-isolation checks pass.

Cleanup verified: VPS `.deploy-websocket-279f2b0` and its 1 GiB backing,
operation-local config copies/helper/transfers and drain are absent. Superseded
unreferenced VPS `df5115d-filename` and Pi manifest/config were removed; all
current layers and the separate media-worker image are preserved. Current Pi
registry has 15 blobs / 123,399,665 bytes, within 128 MiB. Temporary SSH access was
rejected and never installed; original authorized keys/forwarding remain intact,
and the unused task key was removed. VM `.build/websocket-release` and
`.build/websocket-buildkit`, both 8 GiB backings, preparation/test containers,
loaded test image, toolchains, exports and caches were removed. Shared builder
is stopped with its original state mount restored. Reviewed simulator artifact
was deleted; release workflow has no retained IPA/artifact. Permanent signing
credentials remain. VM: 114 GiB free disk / 3226 MiB available memory; VPS: 28 GiB
free disk. No deployment or app build remains pending for this release.

## Source, delete and Pi-thumbnail corrections — TestFlight 57

Build **0.1.0 (57)** was signed from runtime source `03ab502` on the isolated
feature branch. Sources show one label, migrate the legacy default VPS name,
and open a sole storage root directly. Deletion asks the server for current
archive authorization rather than rejecting an ordinary file from stale cached
metadata. Internal peer coordinates are removed from archive error text.

[SDK validation 46097196522](https://github.com/agawlbb/fileBeans/actions/runs/46097196522)
passed **171 unit tests and four UI tests**, with no retries/failures, on the
larger Apple runner. Initial standard-runner validation 46095867937 had video
playback/seek timeouts and a full-screen gesture failure; the source/delete
regressions passed there too. No code was changed between the two validations.

[Signed build 46095867823](https://github.com/agawlbb/fileBeans/actions/runs/46095867823)
and [upload 46097745266](https://github.com/agawlbb/fileBeans/actions/runs/46097745266)
verified the same IPA SHA-256
`99561445dcd1e4b7b748be0fdcf6c62aeae8693fbfb354209965744c847df04b`,
bundle `com.agawlbb.myfiles` and build 57. Upload reused the signed artifact,
without rebuilding; temporary runner signing credentials were removed.
Apple build `0b57b5b0-6da4-4990-bf99-0829aaee7d1c` is **VALID /
IN_BETA_TESTING**, not expired, with automatic notification enabled. The existing
Joe internal group still has access to all builds; no audience changes were made.
The direct per-build beta-group listing endpoint returned 403 for the existing
API role; app-level group configuration and build beta state were verified.

The server release is deployed: VPS `filebeans-api:03ab502-fixes`, Pi HA app
0.1.4. Full Go service regressions and vet pass against the actual runtime;
all 34 top-level archive thumbnails and nine nested samples return HTTP 200.
Pi generation stays disabled and no renderer packages were added. The archive
link/ciphertext and existing 297 backup retries are preserved. See
[PI-SERVER.md](PI-SERVER.md) for image identities, resource checks and cleanup.
The signed artifact and both simulator result bundles were removed after
verified delivery/results. No build/deployment remains pending. Source branches
remain unmerged and shared default branches were not modified.

# Signing and TestFlight

## Independent sources TestFlight 55 — November 28, 2026

Released **0.1.0 (55)** from isolated app source `79e42eb`. Saved sources are
independent FileBeans servers or native Google Drive accounts; no Pi storage is
automatically exposed through a VPS connection. Server/Drive copy and move jobs
use sealed job authorization and server-side payload transfers. The existing
VPS-library/Pi-originals archive relationship is preserved.

[Apple validation 46089723836](https://github.com/agawlbb/fileBeans/actions/runs/46089723836)
passed 165 unit tests and four UI gesture tests, all first attempts. Release checks
fixed transfer-history storage injection and a full-screen video tap consumed by
native controls; the same player remains attached. Static syntax/Keychain checks,
the full Go service/SQLite suite and vet pass; VM MariaDB integration is skipped
because no FileBeans test configuration exists.

[Signed build 46089726152](https://github.com/agawlbb/fileBeans/actions/runs/46089726152)
contains the supplied iOS OAuth ID, reversed callback and correctly expanded
Google-only main/Share Keychain groups. [Upload 46090331733](https://github.com/agawlbb/fileBeans/actions/runs/46090331733)
verified the exact IPA SHA-256
`24f224c4c856ca984404a8c6dad0c8cdd7247fe6ce76adbeb93fca8f3b3fed7f`
and uploaded it without rebuilding. Apple build
`a4044cda-b2f3-4906-abfc-723cff65d469` is **VALID / IN_BETA_TESTING**, not expired,
with automatic notification enabled. Existing audience remains unchanged. Temporary
runner credentials were removed; permanent signing credentials are preserved.

VPS API `filebeans-api:df59644-independent` and HA app 0.1.3 are deployed and
verified. Own-root/own-vault isolation, cross-owner browse rejection, Pi LAN/public
identity, preserved archive ciphertext, resource limits and HA health passed.
Deployment staging, superseded API image, temporary Pi SSH access, VM exports,
caches, contexts and disposable tools were removed. See [PI-SERVER.md](PI-SERVER.md)
for image identities, retained permission-journal purpose and manual acceptance.
No deployment or app build remains pending; all feature branches are unmerged.
Device Google consent and migrated Pi protected/archive acceptance remain manual.

## Pi trial TestFlight 54 — November 27, 2026

Released **0.1.0 (54)**, built from isolated runtime source `ee576bd`, through
[upload run 46055923673](https://github.com/agawlbb/fileBeans/actions/runs/46055923673).
This reused the existing signed artifact from run 46044466696 without compiling
again. SHA-256 `01e5a882e51dfb6ef976a6c0ebe5c5b5bdbbf95814f76a961a1a8a78041bd3bb`,
bundle ID and build number were verified before upload. Apple build
`7ddc3b48-519c-4a0a-b1b6-cc3f590a548b` is **VALID / IN_BETA_TESTING** with
automatic notification enabled. Existing internal group Joe retains access to
all builds; no audience changes were made. Runner credential cleanup passed.
The app supplies local-first pinned HTTPS routing; Pi ownership cutover is still
pending the archive-link decision described in [PI-SERVER.md](PI-SERVER.md).
Feature source remains unmerged. Physical-device acceptance remains manual.

For future retained-build releases, supply `operation=upload`, the explicit
`build_number`, `signed_artifact_run` and `signed_artifact_sha256` to TestFlight.
Selection validation rejects missing checksums and ambiguous build numbers; the
upload fails if the downloaded IPA's hash, app identifier or build differ.

## Requested server deployment and TestFlight 41 — November 27, 2026

Released **0.1.0 (41)** from `fe8ef98`, tagged `testflight/0.1.0-41`.
[Signed release 46006464537](https://github.com/agawlbb/fileBeans/actions/runs/46006464537)
passed preflight, archive/export, upload and signing-credential cleanup. Apple
build `fb2248f0-d781-4e88-8996-6dd13f46c572` is **VALID / IN_BETA_TESTING**;
automatic notification and the existing internal audience are preserved. This
delivers thumbnail reuse, progressive cached streaming, destination ordering and
reversible date sorting. Simulator validation 46002293143 passed 156 unit/four
UI tests on their first attempts; physical-device acceptance remains manual.

API and isolated media worker use `filebeans-api:fe8ef98-release41`, with
FFmpeg/ffprobe 7.1.5 and checksum-pinned rclone 1.76.0. Archive SHA-256 is
`2c01e61d9f4c54d3031dd273204f2f59e579c39de5f597277d8f9692f21012ae`;
loaded manifest is
`sha256:8403351ff00de44414539613a7fb75c79eda0e8faf39a28731569cdd0b735e6e`;
config is
`sha256:7ba50e7db2ac109110d54e94990bcacd1a548a42601acc9234717247357c0709`.
Running binary SHA-256 is
`e7aef8114a63d2091aeec812f55a9f271938510255f7360e566de331d5dbb8c7`.
This also delivers ordinary-move routing and active archive date preservation.

Cutover verified zero unfinished archive work/original backups, active file jobs
or media children before stopping the older API. New ingests stayed drained
through verification. API limits remain 2 GiB/no swap, shares 1024 and 128 PIDs.
The worker has 1 GiB/no swap, uncapped CPU/shares 128, 128 PIDs, no network, a
read-only root and only its private socket-directory mount. Broker PID 1294702
and all unrelated container identities/start times were preserved. The disabled
legacy normalizer remains stopped; no schema migration ran.

A supplied 354,814-byte fixture passed live descriptor-based probing, HEVC
10-bit encoding and full-decode validation. Encoding took 3.847 seconds and
produced 508,080 bytes. During observed FFmpeg activity, 24 authenticated public
capability checks took 8.94–18.74 ms, median 11.605 ms. This is a small controlled
workload, not a general throughput claim. Capability/source/policy/listing and
queue checks pass; anonymous access returns 401. Both containers have zero
restarts/OOM events, the queue is empty and the drain marker is removed.

The primary rclone download returned 403; its GitHub asset matched the pinned
checksum. A process-list preflight needed Docker's PID column and stopped before
replacement. A root-only synthetic fixture needed UID 1000 ownership before
descriptor probing; the corrected fixture passed and both input/output were removed.

VPS `.deploy-release-41` transfers/recovery files and the unreferenced prior
`filebeans-api:abbcad2-db-cap` image were removed. VM `.build/release-41`, its
8 GiB bounded `.ext4`, toolchain/dependency/compiler caches, image export,
temporary BuildKit state and controllers were removed; the shared builder is
stopped with its original state mount restored. Release artifacts are zero;
no IPA was downloaded. The live `/opt/services/filebeans/media-runtime`
socket/lock directory is required and recreated with UID/GID 1000, mode 0700
during recovery. No further deployment or app build remains for these changes.

## Client thumbnail reuse and video streaming — November 27, 2026

Client source `a5ef6fb` is simulator-verified and delivered in TestFlight 41
above. Physical-device acceptance remains manual. The client correction itself
made no server API or server memory-policy change.

Filesystem and Drive cells reuse decoded thumbnails synchronously from a shared
128 MiB image cache, without clearing images when scrolling offscreen. The
existing 200 MiB disk cache, revision/expiry rules and protection checks remain.
Concurrent cells share fetch/decode work; decoding runs away from the main actor.
The large-folder regression retains the first decoded image after 210 entries.

Authenticated media sessions now deliver response data progressively, validate
range headers before delivery and reject truncated responses. Playback requests
up to 1 MiB per range without a separate 64 KiB opening round trip. Each movie
has a 128 MiB LRU range cache sharing overlapping reads and active transfers.
Paging away cancels transfers but retains completed ranges for a cached neighbor;
viewer eviction, dismissal and protection changes clear them. Buffer recovery
observes player state instead of polling once per second and requires playback
intent, preserving intentional pauses and the existing full-screen player.

[Simulator validation 46002293143](https://github.com/agawlbb/fileBeans/actions/runs/46002293143)
passed 156 unit tests and all four viewer UI scenarios on their first attempts.
The H.264/HEVC repeated-seek fixture reached decoded motion and half a second of
playback progress in 0.68–0.85 seconds. Filesystem/Drive progressive first delivery
was 1.7/3.6 ms in the synthetic transport test while response completion was held
for at least 205/209 ms; these are fixture measurements, not device/network claims.
Cached-range revisits require zero new requests. The initial run 46001317905 had
one HEVC paused-seek timeout that passed on retry and the previously intermittent
photo-control UI failure; neither recurred in final validation. No unrelated
photo gesture code was changed. Source syntax and whitespace checks pass.

Both runs used `tests_only=true`; device archives and releases were skipped.
Disposable simulator artifacts were removed after reviewing the results. That
source-only task created no VM/VPS staging or build artifacts. Earlier pending
deliveries were completed in the release above.

## Original media dates and reversible date sorting — November 27, 2026

Delivered with the requested server deployment and TestFlight 41 above.
Name remains the default browser sort; selecting Last Modified selects newest
first, and selecting it again toggles oldest first. The shared filesystem/Drive
control retains Size and saved preferences, keeps folders first, breaks date
ties by name and puts missing dates last. Swift syntax, Apple compilation and
XCTest checks pass with the release above.

Archive encodings and original-file backups now retain input modification dates.
The legacy normalizer and independent queue preserve local/Drive dates through
retries and publication recovery. The legacy discovery scan verifies the stored
output hash before reconciling a timestamp-only version change, preventing
unnecessary re-encoding after maintenance. The disabled legacy worker remains
stopped; any future activation must use the current binary and its separately
approved runtime configuration.

The requested live VPS correction is finished and verified: 742 of 748 files
matched uniquely and had their dates restored, including 224 MFC files. The
authoritative original inventory was VM `/mnt/pics`; the VPS-mounted Samba
archive had recent copy-time dates. A repeat preview found all 742 dates correct,
zero pending changes, zero ambiguous matches and zero failures. Matched dates
span November 2, 2012 through November 14, 2026. The running filesystem API
confirms MFC samples at October 13, 2018 and September 23, 2026. The correction
changed modification times only and preserved access times; no media bytes or
folder timestamps were written. No new code was deployed and no service was
restarted. Six files lacked originals in that inventory and were left unchanged:
`V/Fake/NLocker.jpg`, `V/Fake/NPool.jpg`, `V/Fake/NReading.mp4`,
`V/Fake/NRunning.jpg`, `vids/MFC/AdaShine.mp4`, `vids/MFC/Mira_luv.mp4`.

VM service regressions pass with checksum-verified Go 1.26.11 and rclone 1.76.0;
the initial run with installed rclone 1.60.1 failed two existing rclone tests.
Focused archive/normalization regressions, nine Python timestamp tests and
changed Swift/Python syntax checks pass. Service/command vet passes. The broader
source validator stops at its existing outdated project-target assertion.
No Apple app or service image build was requested. Maintenance ran from memory
in a disposable VPS container limited to 128 MiB/no swap, half a CPU and 32 PIDs,
with the protection gate held. No inventory, script or report was staged on VPS.
VM `.build/timestamps-work`, its 3 GiB `.ext4` backing file and
`.build/timestamps-loop` device node were removed after verification, including
the downloaded tools and test caches. Task bytecode was removed; no disposable
artifact remains. VM disk free space was 114 GiB after cleanup.

## Database account cap and capacity waiting — November 26, 2026

Deployed server source `abbcad2` as `filebeans-api:abbcad2-db-cap` and set
MariaDB account `filebeans`@`%` to `MAX_USER_CONNECTIONS 10` (previously unlimited).
The active API keeps its five-connection pool limit, now with one idle connection
and 30-second idle expiry. The legacy normalizer remains disabled. Settled live
FileBeans sessions were two before and after rollout; the optional two-process
budget in the companion README is not the current deployment topology.

New connection establishment waits on connection-limit errors 1203/1226/1040
until capacity returns or its context expires. SQL statements are never replayed.
Existing operation deadlines still apply to persistent exhaustion. Focused race
tests cover pool queuing with 32 callers, simulated server capacity recovery,
cancellation and immediate authentication-error propagation; related locked
preview, archive status, normalization paths and dataset checks pass. Service
and command vet pass. Go 1.26.11 and pinned rclone 1.76.0 were checksum verified
inside the bounded VM workspace; no production database was used for tests.

Archive SHA-256 `f6cad4a52ff419570a847258fe2cdf049dc0f802433030a678573d2d9027872b`;
manifest `sha256:be3cbea1e30d7e8734a2bbbf12d1992f2155fce46a49dcff44b4fc034d09f9a9`;
config `sha256:10bed7ffd6dda294cd277a8b47aa9ac35338d18997a46014683286f81c1f4b55`.
Public capability, job, source and archive-status checks pass; anonymous access
returns 401. Both pre-cap and post-cap bursts of 24 read requests returned only
HTTP 200. These are health/concurrency checks, not deliberate live account
exhaustion. Container restarts/OOM are zero; the 2 GiB/no-swap limit, mounts,
configuration, broker PID 1294702 and all other running services are preserved.
No Apple app build or release was needed.
VPS `.deploy-filebeans-db-cap-abbcad2` staging and the unreferenced prior
`filebeans-api:3481f76-locked-previews` image were removed. VM `.build/db-cap`
and its 6 GiB `.ext4` backing file, toolchain, runtime context/export, compiler
and module caches, temporary deployment controller and task builder state were
removed. The stopped shared builder's original storage mount is restored.
No task artifact remains; the configured live image is retained.

## Cached previews with locked archive policies — November 26, 2026

Server follow-up `3481f76` is deployed as
`filebeans-api:3481f76-locked-previews`. A locked archive policy previously hid
preview eligibility and blocked thumbnail requests for unrelated ordinary files.
Listings now retain eligibility, and unknown archive membership permits existing
cache reads while suppressing generation. Locked files and policy metadata remain
inaccessible; cache misses never render archive originals.

Prepared VM image archive SHA-256:
`ab47e278aa811531ac51d287df3dd17b904d1890cc467c3c4f2d27c1ada3c65f`;
manifest `sha256:4fd4b13ad932f9337de4220fcb93ab8e685ebfd60e592c04999280ed7756f2e2`;
config `sha256:8b27766e45458880da7ed9db957550e39ee51253526d2d188b837b4f9f4d04c5`.
The focused race regression fails against the old listing behavior and passes
with the correction. Related filesystem/cache, archive read-only/alias,
protected-record and status/concurrency checks and service vet pass.

Live verification found an ordinary cached file with `hasPreview: false` before
rollout. With protection still locked afterward, its listing reports true and
its default thumbnail request returns HTTP 200 / image/jpeg / 19,399 bytes through
public Caddy HTTPS. The locked NReading.mp4 thumbnail returns 404; anonymous
capabilities return 401. Only the API image changed: container name `FileBeans`,
2 GiB/no-swap cap, configuration, mounts and broker PID 1294702 are preserved.
Other services are unchanged; archive work is empty, restarts and OOM events zero.

Exact VPS `.locked-previews-3481f76` staging and the unreferenced prior
`filebeans-api:38855c0-host-memory` image were removed. VM `.build/locked-preview`,
its bounded `.ext4`, compiler/test caches, context/export, task builder state and
three one-off preview controllers were removed. The shared builder is stopped
with its original state mount restored. No private media was copied to the VM.
The existing TestFlight 40 app can use this server correction after reopening or
refreshing the folder; no additional app build/release was needed.

## Archive status and transfer recovery — TestFlight 40 (November 26, 2026)

Released **0.1.0 (40)** from `9c6cf05`, tagged `testflight/0.1.0-40`.
The app selects representative video thumbnails, preselects the filename before
its extension in Rename, removes the recurring archive launch notice, reconnects
interrupted server transfer requests with their original idempotency keys, and
shows archive transcoding/copying/memory-wait status in Transfers.

- [Simulator validation](https://github.com/agawlbb/fileBeans/actions/runs/45824838827)
  passed 143 unit tests and four UI scenarios. The existing photo full-screen
  scenario passed on its configured retry; video transition/decoding passed on
  its first attempt. Initial validation `45823579503` found an app-only recovery
  reference in the Share extension's shared DriveClient. `9c6cf05` moves that
  foreground callback into the app's Drive browser; both targets then compile.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/45827527301)
  passed preflight, device archive/export, upload and temporary signing-credential
  cleanup. Apple build `9d997abd-17d0-44f0-9f1e-9a6ddc640c83` is
  **VALID / IN_BETA_TESTING**, with automatic notification enabled. The existing
  internal group retains access to all builds; audience settings are unchanged.
- The broker auto-lock correction was deployed from `5d2e002`, with installed and
  running SHA-256 `90aa9cf535e0271cf90d14c0dc312f03ce39fe7803b95dd26dfb0ba4668bc2af`.
  The consumer stack stopped before broker replacement and resumed afterward.
  Five protected folders are locked following restart and can be unlocked in the
  app. Focused idle/protection race tests, service vet and live API checks pass.
- The API retains `filebeans-api:38855c0-host-memory`, its 2 GiB cap and container
  name `FileBeans`. Caddy's old upstream was corrected to `FileBeans:8095`,
  validated and reloaded without container restarts; infrastructure commit
  `vps_admin` `5dbae08` records the route and base Compose name. Public HTTPS
  capability checks return 200 authenticated / 401 anonymous. No pending archive
  work or problems remain; other services and their memory caps are unchanged.

VM `.build/release-40`, its bounded `.ext4`, compiler/test caches, prepared broker
and one-off controllers were removed. VPS
`/usr/local/bin/.filebeans-broker-5d2e002` and Caddy's
`.filebrowser-name.caddy.candidate` staging are absent. Both validation runs'
disposable result artifacts were deleted; the upload run has zero artifacts.
No local IPA or disposable task artifact is retained. Physical-device acceptance
of the app changes and actual overnight inactivity remains manual.

## Video full-screen regression correction — TestFlight 39 (November 26, 2026)

Released **0.1.0 (39)** from `d07eabc`, tagged `testflight/0.1.0-39`.
The app code matches simulator-validated `4d91955`; intervening changes are
documentation only. The viewer has one full-screen control, no nested video
navigation stack, and a cached movie owns its player independently of layout.
Paging away or closing the viewer stops playback.

- [Simulator validation](https://github.com/agawlbb/fileBeans/actions/runs/45713689672)
  passed 136 unit tests and four UI scenarios. The streamed-video full-screen
  test passed first attempt, checking one control and the same attached item
  continuing to decode through three enter/exit cycles. The existing photo
  expansion test passed on its configured retry.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/45727108140)
  passed preflight, archive/export, upload and temporary credential cleanup.
  Apple build `9f494b03-61f4-4a04-bff3-67a72bbdf539` is **VALID / IN_BETA_TESTING**,
  with automatic notification enabled. Existing tester settings were preserved.
- No server deployment, local staging or retained release artifacts; the release
  run has zero artifacts. Physical-device playback acceptance remains manual.

## Video playback — TestFlight 38 (November 25, 2026)

Device feedback found a regression: build 38 exposes two full-screen controls
and can immediately become black and unresponsive on entering full screen.
The simulator results below did not cover video presentation transitions.
Correction source `50804b3` restores the single viewer control, removes the
nested video navigation stack, and gives the cached movie ownership of its
player. The new video UI regression checks control count, item identity and
continued decoding through repeated transitions. This correction is released
in TestFlight 39 above. [Simulator-only validation
45713689672](https://github.com/agawlbb/fileBeans/actions/runs/45713689672)
passed for `4d91955`: 136 unit tests and four UI scenarios, including the new
video control-count/item-identity/decoding test on its first attempt. The existing
photo expansion test required its configured retry. The preceding run
45712414768 stopped before compilation because the shared fixture had a duplicate
generated project group; `4d91955` corrects the grouping. Both runs' disposable
result artifacts were removed after recording these results. That correction
task ran simulator tests only; the separately requested release is recorded above.

Release source `40f5839` attempted to preserve playback with a native player
controller, extended the full-screen black background through the safe area,
and added recovery for buffered waiting playback that preserves intentional pause.

- [Apple validation](https://github.com/agawlbb/fileBeans/actions/runs/45707728126)
  passed 135 unit tests, 3 UI tests and the unsigned iPhone/iPad Release archive.
  Playback tests include repeated forward/backward seeks with decoded-frame and
  clock advancement checks, plus intentional-pause and final cleanup assertions.
- [Signed upload](https://github.com/agawlbb/fileBeans/actions/runs/45710373350)
  passed signing preflight, archive/export, upload and runner credential cleanup.
  Apple build `a3eb10cd-ab4d-444a-9ea6-e74104a4aa8a`, version **0.1.0 (38)**,
  is **VALID / IN_BETA_TESTING**. Automatic notification is enabled;
  the existing internal group retains access to all builds.
- Disposable validation artifacts were deleted after success; no local build,
  signing or staging artifacts were created. No server deployment was needed.

Physical-device acceptance remains manual: verify the bottom edge, repeated
seek/full-screen transitions and automatic buffering recovery on iPhone/iPad
using the scenarios in [TESTING.md](TESTING.md). The automated results do not
establish that every reported device symptom is resolved.


## Stage-three linked archives — server and TestFlight 37 (November 25, 2026)

Deployed server source `4ce7561336e447da65abc458b8021024ad5c0911` as
`filebeans-api:4ce7561-archives`. New media waits five minutes after its last
completed upload, move, rename or observed modification. The established
photo/video profiles produce validated temporary output before replacing the VPS
copy. Exact originals remain in protected hidden VPS staging until checksum-verified
archive and thumbnail publication; offline retries occur after 1, 5, 15 and then
30 minutes. The app alerts on launch/foreground when archive work is pending.

FileBeans moves and renames within the Library, including nested/empty folders,
propagate to the archive while retaining originals' extensions. Trash and restore
propagate through a durable operation journal, preserving Samba's ten-day retention.
Archive folders remain read-only and thumbnails are served from caches without
opening originals for generation. Moving out of a Library and in-place media
replacement remain blocked. External drift never authorizes deleting originals.

- Full VM Go race tests and vet passed, including real photo/video encoding,
  offline publication, retained originals/retries, restart/crash recovery,
  conflicts, nested moves, Trash/restore, path reuse, encrypted routing and drift.
  The final correction adds a passing extension-only rename regression: changing
  `photo.jpg` to `photo.jpeg` leaves the archive original at `photo.png`.
  The isolated local/Samba FUSE suite passed for the unchanged protection layer;
  its synthetic SMB transport skips the unsupported hardlink-upload subtest.
- Final VM-only export: 243,868,672 bytes, SHA-256
  `30f0eec59a429521c9056daab1c1b88d055b88c465e18e0b7a55c33e2e5f292e`;
  manifest `sha256:9a47f6684cd3c6f0c8c0d0f2e28a711dfce42e8bbe36e98087c9ee84e8b4ef7d`;
  config `sha256:7b66cb319bb03167dae8c94b05d56bd0cf32700c522d25323c947f477f01c089`.
  Transfer checksums and loaded identities were verified before each cutover.
- Only the API was recreated. Broker PID **21956**, unlocked folders, other
  service identities, private configuration and 1 GiB/one-CPU limits were
  preserved. No normalizer/broker restart, global lock or schema migration
  occurred. The first correction cutover automatically rolled back after startup
  restarts; a fresh cutover passed with **zero restarts and no OOM**. Final public
  authentication returned 200/401 as expected; archive writes returned 403 naming
  `VPS /pics`; pending originals/changes/problems were all zero.
- The initial rollout `a0e02e4` passed the complete live synthetic round trip:
  a 179-byte PNG remained unchanged during the real five-minute delay, became a
  VPS JPEG, and its archived original matched the upload checksum. Both cached
  thumbnails were identical. File/folder moves, Trash, ten-day archive retention,
  paired restore and restored caches passed. After removing the fixture, a
  names-only audit reconfirmed **742 files on each source**, matched without
  ambiguous stems. Original media and the original tar.gz were preserved.
- The final correction additionally passed a focused protected live check:
  extension-only rename preserved the archive original's path, inode, size,
  timestamp and checksum, with identical cached thumbnails and a clear queue.
  Both final synthetic folders were removed under a protection lease.
- VM `.build/phase3` and `.build/phase3-fix`, their bounded filesystem backing
  files, exports, contexts, compiler/toolchain caches, fixture controls and
  temporary builder state were removed; the shared builder cache was restored.
  VPS `.phase3-a0e02e4`, `.phase3-4ce7561`, next-overlay staging, disposable
  verification containers/log attachment and superseded API images were removed.
  No VM/VPS task artifact remains; the current image is production state.

Released **0.1.0 (37)** from `f3624f167812b9a1c7898ad9c3a3c9b0db189c2e`,
pinned by `testflight/0.1.0-37`. The subsequent server correction changes no Apple
application, test, project or workflow inputs.

- [Validation 45678677939](https://github.com/agawlbb/fileBeans/actions/runs/45678677939)
  passed **135 unit and 3 UI tests**, zero failures, and the unsigned iPhone/iPad
  Release archive. Earlier validation 45671244822 passed all unit tests on both
  attempts but encountered Xcode launch failures before the first UI interaction;
  the other two UI tests passed. Validation now permits one bounded built-in
  retry per failed test, using [Apple's test repetition support](https://developer.apple.com/documentation/Xcode-Release-Notes/xcode-13-release-notes),
  with the same assertions and result bundle.
- [Signed publication 45682031271](https://github.com/agawlbb/fileBeans/actions/runs/45682031271)
  passed preflight, archive/export, upload with no errors and temporary runner
  credential cleanup. Apple build `c76f02e1-214b-4abc-a5d0-9e372b57c4bd` is
  **VALID / IN_BETA_TESTING**, automatic notification enabled. Existing audience
  and permanent signing credentials were preserved; no external review was
  submitted. No Apple artifacts were downloaded to the VM or VPS; GitHub's
  validation artifacts retain the existing seven-day policy.

The requested implementation, server deployment and internal app release are
finished and verified. No further deployment or app build is needed.
Physical-device acceptance remains separate.


## Stage-two linked archives — server and TestFlight 36 (November 25, 2026)

Deployed server source `30523c31a3f6ba00f5d43a2b919674598a929a3b` as
`filebeans-api:30523c3-backfill`. Archive roots and descendants are read-only,
with errors naming the matched Library; previews serve existing archive caches
without generating thumbnails or opening archive originals. Normal thumbnail
generation outside archives remains enabled. Automatic copying/transcoding and
propagation of Library edits remain deferred.

- The missing-thumbnail investigation found generation previously occurred only
  when browsing. The elected API worker now backfills VPS sources automatically
  after startup and every 15 minutes, prioritizing linked libraries. It reuses
  current caches, processes missing previews serially through existing renderer
  limits, and skips Samba, archives, locked folders, Trash and internal paths.
- The protected VPS `/pics` cache reached **742 current thumbnails for 742 files**.
  The completed cache-only Samba import verified all **742 thumbnails**, with
  zero missing/invalid caches. Its resumed final pass copied 456 JPEGs
  (6,210,137 bytes) and verified 286 already identical. Both trees match by
  relative path and filename stem, ignoring the encoding extension; original
  media and the original tar.gz are preserved. Four atomic transfers at a time
  stay within the existing memory/process and 128 MiB copy limits; all eight
  importer regressions passed, including parallel budget enforcement.
- Full Go race tests with the VM-only database and vet passed. A first database
  run hit the test user's four-connection quota; the rerun passed. New backfill
  regressions cover nested generation, cached unreadable originals, cancellation,
  symlink/Trash/internal exclusion and zero Samba generation.
- VM-built archive: 243,800,576 bytes; SHA-256
  `890c514071956f8368655c37b12c38a8a63382fd7e5f6f2b081e810baf4aa644`.
  Manifest `sha256:6f86215daf27437cc27aba2f3db235092ea4249bb7ed3e22b3d929fecb8130f6`;
  config `sha256:77b881d7d6df9820ab54cc0520e37c23dbc404d8ef9e570840a09d61406b3e35`.
  Transfer checksums and loaded image identities were verified before cutover.
- Only the API was recreated, with no build/pull/dependency restart. Private
  configuration, other container identities and broker PID **21956** were
  preserved. No global lock or normalizer restart occurred. Live archive listing,
  cached JPEG retrieval, read-only rejection naming `VPS /pics`, authenticated
  public HTTPS 200 and anonymous 401 passed; API restarts zero, no OOM.
- VPS transfer directories/next-overlay files and both superseded API images
  were removed. VM image exports, prepared binaries, toolchain/cache, temporary
  builder state and the bounded scratch filesystem/backing file were removed;
  the shared builder cache mount was restored.

Released **0.1.0 (36)** from `29719170a929baf9b15dbdc679e232bda83adc84`,
pinned by `testflight/0.1.0-36`.

- [Apple validation 45549423204](https://github.com/agawlbb/fileBeans/actions/runs/45549423204)
  passed **134 unit and 3 UI tests**, zero failures, and the unsigned iPhone/iPad
  Release archive. Its source `703f05d` has identical Apple application, tests,
  project and workflow inputs to the release; the subsequent commit changes only
  the standalone thumbnail import tool/tests.
- Initial validation 45546862498 passed the archive transport/metadata and three
  UI tests but exposed an existing viewer-cache test's two-second disk wait.
  Commit `703f05d` extends only that test wait; the final validation passed.
- [Signed publication 45551465554](https://github.com/agawlbb/fileBeans/actions/runs/45551465554)
  passed preflight, archive/export, upload with no errors, and temporary runner
  credential cleanup. Apple build `2d3b1738-bc13-4af4-ae62-7a507670d8cd` is
  **VALID / IN_BETA_TESTING**, with automatic internal notification enabled.
  Existing audience and permanent signing credentials were preserved; no external
  review was submitted. Runner validation artifacts retain the existing seven-day
  policy; no Apple artifacts were downloaded to the VM or VPS.

The requested deployment, thumbnail reconciliation and internal app release are
finished and verified. No further deployment or app build is needed. Physical-device
acceptance remains separate. The previously pending public-hosting API source is
also included in this main-branch deployment; no hosting links were created by
this operation.


## Protected Samba listing — server hotfix (November 25, 2026)

Deployed `filebeans-api:5d38260-listing`: the running source
`66e17a84b4a5f2e12378ddcf5ced994fe90ddfec` plus only the approved listing patch
from `5d38260`. The patch pins an already-authorized protected directory under
its existing request lease and obtains confined child metadata without repeating
global boundary classification for every entry. Ordinary folder checks remain
unchanged, child symlinks are excluded, and canceled listings stop promptly.

- Exact deployment-source filesystem race checks passed, including the pinned
  directory replacement/symlink regression. Existing renderer fixtures were
  included in the temporary source export. No schema migration was needed.
- VM-only build and checksum-verified transfer: 243,767,808 bytes, SHA-256
  `bbe3f8f97d3bc68ffeccac3d21285a2184a0bbf88042b670ede9c60cd0e64e8a`.
  Loaded manifest
  `sha256:d39873843172dcd93dce34da70f5001bb9919a7a130ad720008112b65c49b98f`;
  image config
  `sha256:a245785a344615e9e96ba48cba87a39673384552f31bde9379e1c62233e1f5da`.
- Only the API container was recreated with no build, pull, or dependency
  restart. Private configuration and runtime settings were identical; broker
  PID 21956, all other container identities, and unlocked protection state were
  preserved. API restart count zero, no OOM, no processing worker started.
- Live Samba/pics listing improved from 48.41 to **1.900 seconds**, returning all
  49 immediate entries (11 directories). A nested folder returned 51 entries in
  3.948 seconds; VPS/pics returned 49 entries in 0.526 seconds. Public HTTPS
  listing/authentication and restricted-path checks passed; anonymous API 401.
- The extraction wrapper had already been corrected using Pi-local renames;
  743 files / 45,032,055,965 bytes were preserved and the original tar.gz remains.
  The temporary HA helper was uninstalled, its two task directories removed,
  and the user-supplied recovery file and dedicated SSH credential preserved.
- VPS transfer staging and the unreferenced previous API image were removed.
  VM export, build context, source export, toolchain/cache and bounded scratch
  filesystem/backing file were removed. Deployment-specific builder layers and
  large context cache were removed by exact IDs; unrelated/shared cache remains.

The requested server fix is deployed and verified. No app build is required.
The separate phase-two comparison, thumbnail transfer/display and archive
read-only work remains planned; this deployment does not implement it.


## Downloads and public hosting controls — TestFlight 35 (November 24, 2026)

Released **0.1.0 (35)** from source
`ce6b8ad56416623b97f9ff84790499d23e32a7a2`, pinned by
`testflight/0.1.0-35`. Includes single/multiple file downloads, hosting controls
with expiry/indefinite duration and Settings management, protected-storage
hosting exclusion, and the pending control-free full-screen viewer change.

- [Apple validation 45454189648](https://github.com/agawlbb/fileBeans/actions/runs/45454189648)
  passed **132 unit tests and 3 UI tests**, zero failures, and the unsigned
  iPhone/iPad Release archive on Xcode 27.2. This includes both hosting transport
  regressions and the updated full-screen gesture checks.
- [Signed publication 45456586281](https://github.com/agawlbb/fileBeans/actions/runs/45456586281)
  passed signing preflight, archive/export, TestFlight upload with no errors,
  and temporary signing credential cleanup. The first release job remained
  unassigned in the larger runner pool and was canceled before execution;
  publication used the standard Xcode 27 pool and the same validated source.
- Apple build `c485c020-ae99-4510-890e-d88753e2361b` reports **VALID /
  IN_BETA_TESTING**, with automatic internal notifications enabled. Existing
  internal group access to all builds was preserved. No tester/group changes
  or external review were submitted; permanent signing credentials were preserved.

The requested internal TestFlight app release is finished and verified. No local
Apple artifacts or scratch files were created. Runner credentials were cleaned;
validation artifacts use the existing seven-day retention. Physical-device
acceptance remains under [TESTING.md](TESTING.md).

**Hosting API deployment remains pending an explicit request.** The app hides
Host File until the server advertises `publicHostingV1`; hosting downloads and
management require the updated API. This app release did not deploy or restart
any server. No additional app build is needed for the included features.

## Linked archives — server and TestFlight 34 (November 24, 2026)

Released **0.1.0 (34)** from app source
`d5bcbe9bae9920683ff3625b4600045c62a90b86`, pinned by
`testflight/0.1.0-34`.

- [Apple validation 45408821595](https://github.com/agawlbb/fileBeans/actions/runs/45408821595)
  passed **130 unit tests and 3 UI tests**, zero failures, and the unsigned
  iPhone/iPad Release archive on the Xcode 27.2 runner.
- Validation exposed a full-screen expansion defect before publication. Safe-area
  handling now belongs to the stable viewer container and pages, and the image
  scroll view does not add duplicate UIKit insets. Expansion, paging, selection
  retention and zoom/swipe regressions pass without recreating the player/cache.
  The debug fixture uses a height-limited photo for the expansion assertion and
  waits for layout. The initial stalled simulator run was cancelled; the final
  successful run used a fresh larger runner.
- [Signed publication 45410262813](https://github.com/agawlbb/fileBeans/actions/runs/45410262813)
  passed signing preflight, archive/export, TestFlight upload with no errors, and
  temporary runner credential cleanup. Apple build
  `7a099adc-bf25-490e-b4bc-f81485d6e546` is **VALID / IN_BETA_TESTING**,
  with automatic internal notifications enabled. The existing internal group
  retains access to all builds; no tester/group changes or external review were
  submitted. Permanent signing credentials were preserved.

Deployed server source `66e17a84b4a5f2e12378ddcf5ced994fe90ddfec` as
`filebeans-api:66e17a8-archives`. The API advertises `archiveLinksV1` and
`filenameStemsV1`. Links cover complete folder trees, archive thumbnail requests
stop before media reads, and linked roots require unlinking before deletion.
No copying, transcoding or processing worker was enabled by this deployment.
The dataset renderer retains its approved generated media/caption exception.

- Built on the VM in a temporary 3 GiB disk-backed filesystem, using the local
  bounded image builder. The upstream dependency download returned HTTP 403;
  reused deployed static rclone 1.76.0, verifying its SHA-256
  `62e4d3e5432f2c685f1834b8bb342058ff0611c99d048aeb44bb8d8fd611527e`.
- Export SHA-256:
  `e21de6a133243b70e6b870567bb30c9f5a2d92d1e9cdc548b3d7b3288d3e6bca`.
  Transfer length **243,758,080 bytes** and checksum matched before cutover.
  Loaded manifest:
  `sha256:cb4fbdbe90ab2f8865f8e8995d42319d9075b8477b074491efe47fa9b4a51b93`.
- Recreated only the companion with `--no-build --no-deps --pull never`.
  Broker PID, other container identities, private API configuration and unlocked
  protection state were preserved. No normalizer container was running or started;
  no database migration was required. API restart count is zero, without OOM.
- Tiny task-owned folders inside unlocked protected VPS and Samba folders passed
  live linking, future-subfolder inheritance, thumbnail rejection, case/extension
  conflict rejection, unlink-first deletion, rename tracking and unlink content
  preservation. Both probe folders and their Trash payloads were removed.
  Public HTTPS capabilities returned 200 authenticated and 401 anonymously.
- VM build context/export/cache/filesystem and smoke image, VPS transfer/rollback
  staging and the superseded API image were removed after live checks. No task
  artifacts are retained. Shared build tooling/caches and permanent credentials
  were preserved.

The requested server deployment and internal TestFlight release are finished and
verified. Physical-device acceptance remains under [TESTING.md](TESTING.md).
No local Apple artifacts were downloaded; validation artifacts follow the existing
seven-day workflow retention. No deployment or app build remains pending for
this release.


## Media screen wake protection — TestFlight 33 (November 22, 2026)

Released source `9bb028fc0c0abfbae14ad8935b9e046fe38073c7` as **0.1.0 (33)**,
pinned by `testflight/0.1.0-33`. Photos and videos keep the screen awake while
the viewer is active, including paused videos. Closing the viewer, selecting
a document or leaving the active scene restores normal dimming. Multiple
windows retain independent wake requests.

- [Apple validation](https://github.com/agawlbb/fileBeans/actions/runs/45017981905)
  passed **123 unit tests and 2 UI tests**, zero failures, and the unsigned
  iPhone/iPad Release archive on its second attempt. The first attempt passed
  all unit tests but one UI test timed out launching the app through Xcode;
  both UI tests passed on the fresh runner without source changes.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/45020298937)
  passed preflight, archive/export, TestFlight upload with no errors and
  temporary runner credential cleanup.
- Apple build `b4cd2cea-3e64-4752-81b6-537e63bf565c` is **VALID /
  IN_BETA_TESTING**, with automatic internal notification enabled. Existing
  tester settings were preserved; no external review was submitted.

The internal TestFlight release is finished and verified. Physical-device
acceptance remains: view photos and paused/playing videos beyond the configured
Auto-Lock interval, then close the viewer, select a document or background the
app and confirm normal dimming returns. No server deployment was needed. No
local build artifacts or temporary files were created; runner credentials were
cleaned and permanent signing credentials preserved. Validation artifacts retain
the existing seven-day workflow retention.

## Adjacent prefetch and text editing — TestFlight 32 (November 21, 2026)

Released app source `de91c439d4ee7c00fb079ce18ec00060b528afa8` as **0.1.0 (32)**.
The viewer prefetches adjacent images and up to 256 KiB of each adjacent video's
opening bytes for VPS, Samba and Drive. Cached images appear during swipes;
video playback reuses prefetched bytes without playing offscreen. The viewer
prioritizes the selected file, retains only its immediate neighbors and releases
downloads on eviction, memory pressure, dismissal or protection changes. This
release also includes creation and UTF-8 editing of `.txt` files in VPS/Samba
folders, with revision checks and discard confirmation.

- [Simulator validation](https://github.com/agawlbb/fileBeans/actions/runs/44960712154)
  passed **123 unit tests and 2 UI gesture tests**, zero failures, including the
  new neighbor reuse, eviction/cancellation and video-head reuse checks. Its
  duplicate unsigned archive step was cancelled after the signed device archive
  and export succeeded; the workflow conclusion is cancelled, while its
  simulator-test step succeeded. The retained simulator result artifact was
  downloaded with a size ceiling, SHA-256 and ZIP/result-bundle integrity checked:
  `11908a82ac625f22199638c97c2deb418cd618848f2abb2587dc2c0507b3367b`.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/44962319896)
  passed signing preflight, device archive/export, upload with no errors and
  temporary runner credential cleanup. Apple build
  `0e1c7c14-6676-41f9-96b7-cf62076da631` is **VALID / IN_BETA_TESTING**, version
  0.1.0, build 32, iOS 18 minimum. Existing internal audience and automatic
  notification settings were preserved; no external review was submitted.
- Release source is pinned by `testflight/0.1.0-32`. No server changes were
  required. Temporary result-bundle downloads were removed and absence verified;
  permanent signing credentials were preserved. The GitHub simulator artifact
  follows the existing seven-day workflow retention.

The requested internal TestFlight release is finished and verified. Mixed
photo/video/document navigation, slow-network behavior and text editing on a
physical device remain covered by the acceptance checks in [TESTING.md](TESTING.md).

## Photo display and swipe corrections — TestFlight 31 (November 21, 2026)

Released app source `02cb7239c0b4f8ca2f847cec86e99cc8417fa5ea` as **0.1.0 (31)**.
Build 29 introduced a white-screen photo regression. Build 30 restored display,
confirmed by the owner, but embedded Quick Look still consumed photo swipes.
Build 31 uses a fitted photo view that passes horizontal drags to the folder
pager, while zoomed photos retain panning and double-tap/pinch zoom.

- Remote-file eligibility now uses type information without probing a nonexistent
  local file. Loading and cleanup attach to a stable container so the downloaded
  preview survives the transition from loading to display.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/44910102053)
  passed **119 unit tests and 2 UI gesture tests**, zero failures, and the
  unsigned iPhone/iPad Release archive. The UI tests perform actual left/right
  swipes through three synthetic photos, check both folder boundaries and full
  screen continuity, and zoom/pan before resuming folder swipes. The fixture is
  DEBUG-only and excluded from Release behavior.
- Downloaded archive-artifact SHA-256 matched GitHub:
  `729f4557b742c6dddd772ec23aace0934e1c8353fc62ad40db55e1e10f65a6c2`.
  App, File Provider and Share identifiers, version 0.1.0, iOS 18 minimum and
  iPhone/iPad device families were verified.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/44910489214)
  passed signing preflight, archive/export, upload with no errors and temporary
  runner credential cleanup. Apple build `996f7202-30e4-4528-a09f-c6dae038d084`
  is **VALID / IN_BETA_TESTING**, with automatic internal notifications enabled.
  Source is pinned by `testflight/0.1.0-31`.
- Intermediate [build 30](https://github.com/agawlbb/fileBeans/actions/runs/44908820198)
  from `d8e5815f499f1dca3142115b91a6d83421272ddf` also uploaded successfully and
  reached VALID / IN_BETA_TESTING. Source is pinned by `testflight/0.1.0-30`.
  Its earlier preview-host test needed an active window scene; after correcting
  that test, all 119 unit tests passed. The superseded validation run
  `44907624417` was stopped during its long-running unsigned archive step after
  the final build-31 validation and signed releases succeeded.

The replacement internal TestFlight release is finished and verified. No server
changes or deployment were needed. Temporary downloaded validation artifacts were
removed; permanent signing credentials were preserved. Physical-device acceptance
of mixed document/video/photo navigation remains under [viewer checks](TESTING.md#folder-viewer-swipes).


## Folder viewer swipes — TestFlight 29 (November 21, 2026)

Released app source `611c1584c6df1255903a563c77b34c65f744763f` as **0.1.0 (29)**.
The viewer pages through supported files in the current browser listing and keeps
one full-screen presentation across photos, videos and documents.

- [Apple validation](https://github.com/agawlbb/fileBeans/actions/runs/44903740923)
  passed all **117 simulator tests**, zero failures, and the unsigned iPhone/iPad
  Release archive. Downloaded artifact SHA-256 matched GitHub:
  `fec261227a93b212ed27942802c43265a96400e704e5a78dccc8eceb64e7d9d0`.
  App, File Provider and Share identifiers, version 0.1.0, iOS 18 minimum and both
  device families were verified.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/44905157699)
  passed signing preflight, archive/export, TestFlight upload with no errors,
  and temporary runner credential cleanup.
- Apple build `e7e0753e-3ccb-4c38-835b-68175810cebc` is **VALID /
  IN_BETA_TESTING**, with automatic internal notifications enabled. Existing
  audience settings were preserved. Release source is pinned by
  `testflight/0.1.0-29`.

The requested internal TestFlight release is finished and verified. Swipe, zoom,
PDF scroll and playback interactions still require physical-device acceptance
under [Folder viewer swipes](TESTING.md#folder-viewer-swipes). No server deployment
was needed. The temporary validation archive download was removed; permanent
signing credentials were preserved.


## Resumable uploads and Apple integration — November 20, 2026

Server source `015534637d92149477a747a41a27e86267908ed9` is deployed as
`filebeans-api:0155346-uploads`. The API advertises `resumableUploadsV1`.

- Full companion Go race tests and vet passed using pinned rclone 1.76.0.
  The earlier system-rclone diagnostic failure does not occur with this runtime.
- Corrected VM-built archive SHA-256:
  `86d7710378d67a6da81ef6697c6dfbada6fff738318921173c609384d1dc62e2`.
  Loaded manifest:
  `sha256:9b2bf2665acb6f48bf2442384d3f688220e22f5ed5e400690c6bf4c15ceddf7c`.
  Packaged executable mode 0555 and transferred archive checksum were verified.
- Only `companion` was recreated with `--no-build --no-deps --pull never`.
  Direct/public authenticated capabilities and source discovery passed; anonymous
  requests returned 401. Temporary VPS and Samba probes passed chunk upload,
  saved-offset recovery, repeated completion, and HTTP 206 byte-range reads.
  Probe files were removed. Broker PID and normalizer identity/image/PID/start
  time/restart count were preserved; the API had zero restarts.
- The initial image had a nonexecutable binary after dependency preparation was
  interrupted. The deployment restored the previous healthy API before the image
  was corrected on the VM and redeployed. The unused failed image and this task's
  VPS transfer archives were removed. Historical recovery artifacts remain intact.
- [Apple validation 44719643789](https://github.com/agawlbb/fileBeans/actions/runs/44719643789)
  compiled the app and both extensions and ran 114 simulator tests. One existing
  thumbnail eviction assertion failed; the pruning throttle was corrected to
  enforce small budgets while amortizing production cache scans. Validation of
  the correction subsequently passed in
  [Apple validation 44721893541](https://github.com/agawlbb/fileBeans/actions/runs/44721893541)
  from source `3dba375b314ee99ab00e84cb0aa9ff2368e00e3a`: all **114 simulator
  tests**, zero failures, and the unsigned iPhone/iPad Release archive. Downloaded
  archive-artifact SHA-256 matched GitHub:
  `21ebd2ca95d2b734053bd15172d18c0d28368b3d43608047ef758155467dc09e`.
  App, File Provider and Share bundle IDs, version 0.1.0, iOS 18 minimum and both
  device families were verified.
- The Share bundle ID `com.agawlbb.myfiles.Share` is registered and linked to
  `group.com.agawlbb.myfiles`. Its App Store profile validates against the App
  Group, shared Keychain and retained distribution certificate, and is installed
  as `SHARE_PROFILE_BASE64`. Existing app/Files profiles and signing identity were
  reused. Invalid profiles created before the portal association was saved were
  removed.
- [Signed publication 44724703812](https://github.com/agawlbb/fileBeans/actions/runs/44724703812)
  from source `709e2c752bb61bdc9ba6966d18eed957565b0199` passed signing preflight,
  archive/export, TestFlight upload and temporary credential cleanup. The upload
  explicitly succeeded with no errors. App/build inputs match the validated
  source; the intervening commit changed only release documentation.
- Apple build `701ec9c6-2cc6-49e8-9995-57d4bc02f49f`, **0.1.0 (28)**, is
  **VALID / IN_BETA_TESTING**, with automatic internal notification enabled.
  Existing audience settings were preserved; no external review was submitted.
  Release source is pinned by `testflight/0.1.0-28`.

The requested server deployment and internal TestFlight release are finished and
verified. Physical-device acceptance of large-folder scrolling, Apple Files,
share-sheet uploads, background recovery and VPS playback remains with the owner.
Task build contexts, image transfers, inspected Apple artifacts, disposable logs
and temporary tools were removed. Historical recovery artifacts and permanent
signing credentials were preserved.

## Transfers and Drive move correction — November 19, 2026

Deployed feature source `3045cd712f7417a150c2cde1d47a30f75861ed53` as
`filebeans-api:3045cd7-drive-fix`. The API includes both main fixes merged into
`feature/makelora-datasets`, retaining the dataset feature. Drive move destination
verification tolerates metadata version changes when content checksums match;
source verification remains strict.

- The merged feature source passed the full companion Go race suite with the
  isolated VM test database and pinned rclone, Go vet, and static source checks.
- VM-built archive SHA-256:
  `a43319e0d70effa810719ac19f9c20ae2e694b8df662eff1e0e27510852e5c6d`.
  Image manifest:
  `sha256:fb46a7e9b787327a09dc5ceab6cdfcefb45e4fc70a126a39b85f6d2212946099`.
  Transferred archive checksum and loaded image identity were verified.
- Only `companion` was recreated with `--no-build --no-deps --pull never`.
  Authenticated direct/public source discovery and public capabilities passed,
  including `crossDriveMoves` and `datasetMediaV1`. API restart count was zero,
  with no OOM termination. Normalizer identity/image/PID/start/restart count,
  broker PID and private API configuration remained unchanged.
- No existing transfer was retried, and no user files were modified by live
  verification. Live transfer and physical-phone layout acceptance remain separate.

Root-only rollback snapshots, image metadata and `verification.json` are in
`/opt/services/filebeans/deploy/drive-fix-3045cd7/`. The VM-prepared archive is
retained in the feature checkout's `.build/drive-fix-api.tar` and on the VPS in
`/tmp/filebeans-drive-fix-3045cd7/api.tar`. Rollback restores the saved dataset
overlay and recreates only `companion`, preserving the normalizer and broker.

App release 27 is pinned by `testflight/0.1.0-27` at the deployed feature source.
[Apple validation 44604595445](https://github.com/agawlbb/fileBeans/actions/runs/44604595445)
passed all **110 simulator tests**, zero failures, and the unsigned iPhone/iPad
Release archive. Both downloaded artifacts matched GitHub's SHA-256 digests;
packaged app/extension identifiers, version 0.1.0, iOS 18 minimum and iPhone/iPad
support were verified. The initial larger-runner validation 44603564231 was
cancelled while queued, before compilation; the standard Xcode 27 runner then
completed validation successfully. Signing preflight 44603922467 passed.

[Signed publication 44609687761](https://github.com/agawlbb/fileBeans/actions/runs/44609687761)
passed preflight, signing, archive/export, upload and temporary credential cleanup.
The upload explicitly succeeded with no errors. Apple build
`d99d0772-f0f4-4bd8-acc1-57570aa9d501`, **0.1.0 (27)**, is **VALID /
IN_BETA_TESTING**, with automatic internal notification enabled. Existing signing
and audience settings were preserved; no external review was submitted.

The requested server deployment and internal TestFlight release are finished and
verified. Physical-device toolbar and live transfer acceptance remain separate.
The feature remains on `feature/makelora-datasets`, without merging into main.

## Protected-folder creation dialog — TestFlight 26 (2026-11-19)

Released **0.1.0 (26)** from main source
`5737c933ec6fd461f6991bfbb8e51dc5bced420a`, pinned by
`testflight/0.1.0-26`. New creation dialogs clear prior names and request IDs;
pending encryption-key setup and backup controls appear in the dialog.

- [Apple validation 44522393177](https://github.com/agawlbb/fileBeans/actions/runs/44522393177)
  passed **110 simulator tests**, zero failures, and the unsigned iPhone/iPad
  Release archive on the larger Xcode 27 runner. The initial validation
  44519540099 passed the protected-folder tests but hit the existing HEVC seek
  timeout; the unchanged source passed on retry.
- [Signed publication 44523394504](https://github.com/agawlbb/fileBeans/actions/runs/44523394504)
  passed preflight, archive/export, upload and temporary credential cleanup.
  The upload explicitly succeeded with no errors.
- Apple build `e7123bae-12bb-47fa-aeb1-a920475f1294` is **VALID /
  IN_BETA_TESTING**, with automatic internal notification enabled. Existing
  signing and audience settings were preserved; no external review was submitted.

The requested internal TestFlight release is finished and verified. No VPS
deployment was needed. Physical-device dialog acceptance remains a device check.

The public app identity is recorded in `Config/Release.json` and `Config/Project.xcconfig`:

| Setting | Value |
| --- | --- |
| App display name | fileBeans |
| App Store Connect record | FileBeans (`6835142643`) |
| Main bundle ID | `com.agawlbb.myfiles` |
| Files extension | `com.agawlbb.myfiles.FileProvider` |
| Share extension | `com.agawlbb.myfiles.Share` |
| Shared App Group | `group.com.agawlbb.myfiles` |
| Shared Keychain group | `FKR675M7PM.com.agawlbb.myfiles` |
| App Store SKU | `myfiles-ios` |
| Primary locale | English (U.S.) |

## Current setup

All three bundle IDs and their shared App Group are registered and linked. The GitHub `testflight` environment permits releases from the branch selected when dispatching the workflow. Its Apple team/bundle variables, five API/P12 credential secrets, and all three provisioning-profile secrets are configured. The reusable distribution identity expires November 15, 2027; its public certificate ID is recorded in release configuration.

The encrypted private key, P12, password and reuse helper are permanently retained in the VM's private Apple store, accessible read-only inside development. The installed `apple-signing inspect` command verifies them. **Do not delete the retained files after configuring GitHub or create a certificate for each project.** Future projects should use the shared workspace signing-reuse instructions. This repository contains no private signing material.

The App Store Connect iOS record now exists as **FileBeans**, with the registered bundle ID and SKU above. Apple rejected the original myFiles name; the device app and Files extension display **fileBeans**. The repository and VM checkout are named fileBeans. Xcode project/target names, bundle IDs, App Group and SKU retain their existing identifiers.

The three App Store profiles were generated and validated against the registered App Group, shared Keychain access, and retained distribution certificate. Apple registration and signing setup are complete.

To inspect the setup or refresh app-specific profiles, run the helper from the VM:

```bash
dev node /home/dev/projects/fileBeans/scripts/apple-setup.mjs inspect
dev node /home/dev/projects/fileBeans/scripts/apple-setup.mjs profiles
```

The second command reuses the existing distribution certificate, creates the three app-specific App Store profiles, verifies App Group/Keychain/certificate/expiry constraints, and stores them directly as `APP_PROFILE_BASE64`, `PROVIDER_PROFILE_BASE64`, and `SHARE_PROFILE_BASE64` in GitHub. It does not issue certificates, build apps, upload packages, invite testers or change beta groups.

## Environment settings

| Variable | Purpose |
| --- | --- |
| `APPLE_TEAM_ID` | Registered Apple team |
| `BUNDLE_ID_PREFIX` | Main bundle identifier |
| `APPLE_DISTRIBUTION_CERTIFICATE_ID` | Reusable distribution certificate metadata |

| Secret | Purpose |
| --- | --- |
| `DISTRIBUTION_P12_BASE64` | Encrypted distribution certificate/private-key package |
| `DISTRIBUTION_P12_PASSWORD` | Package password |
| `ASC_PRIVATE_KEY_BASE64` | Existing App Store Connect API key |
| `ASC_KEY_ID`, `ASC_ISSUER_ID` | API authentication metadata |
| `APP_PROFILE_BASE64`, `PROVIDER_PROFILE_BASE64` | Main app and extension App Store profiles |

When refreshing credentials for this project, the shared VM helper installs the retained identity directly into the `testflight` environment. There is no workflow-based extraction from other repositories and no credential artifact transfer. Temporary copies on ephemeral GitHub runners are removed after use; the VM originals remain intact.

## Initial build-only verification — 0.1.0 (14)

Source `b7ac1b93c30dfac816fef19e65b33c0a0144f2f6` builds the corrected single large
breadcrumb heading in place of the folder title.

- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43952665641):
  simulator tests and unsigned iPhone/iPad Release archive passed.
- [Signed build](https://github.com/agawlbb/fileBeans/actions/runs/43956876063):
  preflight, signing, archive/export, artifact retention, and credential cleanup
  passed. The TestFlight upload step was skipped (`operation=build`).
- Signed IPA artifact: `myFiles-signed-14`, retained for seven days at
  [artifact 14271014162](https://github.com/agawlbb/fileBeans/actions/runs/43956876063/artifacts/14271014162).
- Downloaded test-result, unsigned-archive, and signed-IPA artifact SHA-256 digests
  matched GitHub metadata. Both packaged targets have version 0.1.0 (14), correct
  bundle IDs, iOS 18 minimum, and iPhone/iPad support.
- This initial build skipped upload; subsequent explicitly authorized publication
  is recorded below. No VPS deployment is needed.

## File-management updates — 0.1.0 (20)

**0.1.0 (20)** is **VALID / IN_BETA_TESTING** for the existing internal
TestFlight group. Apple build ID:
`2c442a28-9e9f-419e-8b37-8920fab5bb6b`.

- Release source: `708525a25b91f2e77be3798abe6c2bbe53a7d829`, tag
  `testflight/0.1.0-20`, on `feature/encrypted-vaults`.
- [Final validation](https://github.com/agawlbb/fileBeans/actions/runs/44330888062)
  passed the simulator suite, including all eight file-operation-state tests
  and the batch-submission regression, followed by the unsigned device archive.
- [Signed publication](https://github.com/agawlbb/fileBeans/actions/runs/44336852425)
  passed signing, export, upload and temporary credential cleanup. The first
  publication dispatch 44335959946 was cancelled while waiting for a runner,
  before signing or upload.
- The app provides one flat Trash view per source, hides locked protected
  folders and their Trash entries, exposes Select/Select All for batch file
  operations, shows pending destination tiles and immediate deletion progress,
  and lists existing files in the destination picker.
- Source `05bcd79` is deployed in the companion and `f334c3a` in Quantum.
  Locked-root listing and private Trash behavior passed real local/CIFS/FUSE
  tests. Live HTTPS verified all six file/folder Trash lifecycle combinations
  across VPS, ordinary Samba and protected Samba, plus three-file copy/move
  jobs with matching contents and original retention/removal.
- The existing retained protected item migrated without a fingerprint change;
  the old public per-folder Trash directory was removed. Encrypted rollback
  metadata is in the originating vault's private area. The normalizer container
  and key-holding broker were preserved, with the existing vault unlocked.
- No schema migration, replacement encryption key, tester-group change or
  signing-identity change was required. The feature remains unmerged into main.

## Protected-folder moves and merged normalizer — November 18, 2026

**0.1.0 (19)** is available to the existing internal TestFlight group:
**VALID / IN_BETA_TESTING**, Apple build
`79db23a4-ac3b-4472-bbeb-c72e053aeec5`.

- Release source `87ae6efc9ac783a22c4c7046a189f81230898640`, tag
  `testflight/0.1.0-19`, on `feature/encrypted-vaults`.
- [Validation 44301022097](https://github.com/agawlbb/fileBeans/actions/runs/44301022097)
  passed all **87 simulator tests** and the unsigned iPhone/iPad Release archive.
  It validated `cb9fb2b`; application, extension, tests, configuration and workflow
  inputs are identical at the merged release source.
- [Upload 44305782407](https://github.com/agawlbb/fileBeans/actions/runs/44305782407)
  passed signing, export and upload. A redundant
  [dispatch 44305782427](https://github.com/agawlbb/fileBeans/actions/runs/44305782427)
  exported the same version but Apple rejected its upload as duplicate build 19.
  Its green workflow status does not establish a second upload. App Store Connect
  confirms the single available build above.
- Initial validation attempt 44298859957 passed the new move tests but timed out
  in the existing media seek test. Its queued retry was cancelled before the
  successful Intel validation above.
- `origin/main` commit `258bc7e` was merged into the feature branch as `87ae6ef`.
  The two normalizer merge conflicts retain guarded filesystem access alongside
  isolated pipeline workspaces. The feature branch has **not** been merged into
  `main`.
- VPS companion and normalizer run `87ae6ef-vaults` images; Quantum runs
  `cb9fb2b-vaults` with unchanged Quantum/protection inputs after the merge.
  The normalizer has a 4 GiB memory/swap limit, no CPU quota, and CPU shares 128.
  Quantum and broker were preserved during the normalizer upgrade; the broker
  retained PID 1637955 throughout both deployments and its vault stayed unlocked.
- Go race/MariaDB tests pass, with only the established unrelated staged-hardlink
  baseline excluded; Go vet, source checks and patched Quantum race tests pass.
  Real local FUSE/CIFS tests cover boundary-conflict responses, moves in both
  directions, durability and shared-user writes. Journal tests cover publication,
  quarantine, partial deletion, cancellation and source/destination changes.
- Authenticated live HTTPS moved disposable data into and out of the unlocked
  vault. Both moves verified content/empty directories and removed the original;
  the probe was cleaned up. No new production key or vault was created.
- All 743 normalization jobs remained accounted for. Four more completed after
  the merged rollout; three jobs were in flight at the final check. The interrupted
  encode hit the existing restart safeguard and was requeued through the supported
  retry API after the resource upgrade. Existing completed outputs were retained.
- Prepared-image checksums and rollback compose files are retained under
  `/opt/services/filebeans/deploy/moves-cb9fb2b` and
  `/opt/services/filebeans/deploy/normalizer-87ae6ef`. No schema migration,
  tester-group change or signing-identity change was needed.

## Earlier feature-branch rollout — build 18

**0.1.0 (18)** is signed, uploaded and available to the existing internal
TestFlight group. Apple reports **VALID** / **IN_BETA_TESTING**. Source remains
on `feature/encrypted-vaults`; `main` has not been merged or changed.

- Release source: `9358f30fe8d9c3a164d2f7ba07068f0565c3ce5b`, immutable tag
  `testflight/0.1.0-18`.
- [Publication](https://github.com/agawlbb/fileBeans/actions/runs/44215546871)
  passed preflight, signing, archive/export, TestFlight upload and temporary
  runner credential cleanup. Apple build ID:
  `238dd3dc-e172-427a-9fe0-81849ce27c98`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/44213282822)
  passed all 83 simulator tests and the unsigned iPhone/iPad Release archive.
  Application inputs match the released source; subsequent deployment changes
  affect server code and documentation only.
- The compatible Quantum, companion, normalizer and host mount broker are now
  deployed. Authenticated HTTPS advertises `protectedFoldersCreate`; the app
  can create protected folders from the Add menu. Existing source names/paths,
  accounts, OAuth grants and queued normalization work were preserved.
- The deployment found a separate-UID normalization directory issue. Server
  source `74893ba14a83f468cae31247a12b00364eb63c03` accepts an already group-writable
  directory when an ownership-only chmod is denied. Companion race/MariaDB and
  real local/CIFS/FUSE tests pass. This server-only fix does not require another
  app build.
- No existing files were converted, no vault keys were generated on the server,
  and no production vaults were created during deployment. Physical-device key
  backup/import, biometrics, backgrounding and Files acceptance remain manual.
- No tester groups, certificates, credentials or repository protections changed.
  See [the deployed broker/runtime record](VAULT-BROKER.md#deployed-runtime--november-18-2026)
  for image digests, identities, mounts, rollback material and live checks.

## Feature-branch rollout — November 17, 2026

**0.1.0 (17)** has been signed and uploaded successfully. Apple reports
**VALID**; internal TestFlight distribution is still **PROCESSING** at the last
check. Source remains on `feature/encrypted-vaults`, unmerged into `main`.

- Companion source `9f342269f2a667300685dc251481a5f307ca6c25` is deployed as
  `filebeans-companion:9f34226`. Its archive checksum and relevant live checks
  passed; the normalizer was not recreated. See the companion deployment record.
  No vaults, storage migration or existing-file encryption were configured.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/44136905919)
  passed simulator tests and unsigned iPhone/iPad Release archiving. The downloaded
  unsigned archive and simulator result ZIPs matched GitHub SHA-256 digests
  `b2a4ea4cadd2cfa8e89203bc4d4e1232047d7f7d21d2b5d5db453436cc72a03f`
  and `660a6a42a9332e69adc57b02ba29c8a3c165841d2129c5a1df02a072f6dcc609`.
  Both packaged targets have the expected identifiers, version 0.1.0, iOS 18
  minimum and iPhone/iPad support. The unsigned archive uses default build 1;
  the signed release overrides that with build 17.
- Release source `df87e87846a76e9bc202628028c0e121015a42b2`, immutable tag
  `testflight/0.1.0-17`, adds signing checks
  for the main app's private `.vaults` Keychain group; all six release-helper
  tests pass. Its application/test/project/workflow inputs match validated
  source `9f34226`.
- [Publication](https://github.com/agawlbb/fileBeans/actions/runs/44141007306)
  succeeded on retry directly from the feature branch: preflight, signed
  archive/export, TestFlight upload, and temporary runner credential cleanup
  passed. Apple build ID: `c7fe1cff-be36-47a1-8fc7-1ad825ba259b`.
  Apple recorded the upload on November 17 at 19:53:52 UTC.
- The [initial attempt](https://github.com/agawlbb/fileBeans/actions/runs/44141007306/attempts/1)
  failed during Apple's outage with HTTP 500 before signing began. On the later
  retry an intermittent `/v1/apps` HTTP 500 cleared, and the next attempt passed
  all original signing checks; none were bypassed.
- No tester groups, credentials, certificates or repository protections were
  changed. The existing internal group still has access to all builds and will
  receive this build after Apple's processing. Device acceptance for biometric key storage/import/export and vault
  controls remains manual. The server has no vaults configured yet.

## Previous published release — November 16, 2026

**0.1.0 (16)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal beta group retains access to all builds.

- Source: `84ecad127bcb62d2cc1ab18d27076a3f105c329d`, immutable tag
  `testflight/0.1.0-16`. All outstanding implementation work was merged to `main`
  before deployment and release.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43976688057):
  all **68** simulator tests and unsigned iPhone/iPad Release archiving passed,
  including queued-transfer filename/destination decoding.
- Both downloaded validation artifacts matched GitHub SHA-256 digests. Packaged
  app/extension identifiers, version 0.1.0, iOS 18 minimum, and iPhone/iPad support
  were verified. The signed workflow overrides the validation archive's default
  build number with build 16.
- [Publication](https://github.com/agawlbb/fileBeans/actions/runs/43978748344):
  signing preflight, signed archive/export, TestFlight upload, and temporary runner
  credential cleanup passed.
- Apple build ID: `e0be188e-e5cc-4be6-af00-3b63598cbca3`.
- Transfer controls show cancellation progress immediately, display submitted
  source/destination and filenames for new Drive jobs, and hide completed copies.
  Existing earlier submissions retain their available path/ID fallback.
- The companion was deployed first as `filebeans-companion:84ecad1`. It adds
  bounded parallel copying/discovery, directory-handle reuse, batched recovery
  updates, and fewer redundant flushes and filesystem operations. Go race/MariaDB
  tests, Go vet, and live storage/Drive smoke checks passed. A live 32-file Samba
  probe improved from 30.757 to 8.729 seconds (3.52x); this does not measure Drive
  bandwidth or isolate individual optimizations.
- Only the companion was recreated. The video normalizer's container and
  `2026-11-16T17:10:17.690121031Z` start time remained unchanged; its conversion
  continued progressing. No schema migration was required.
- Physical-device transfer controls and layout acceptance remain manual.

## Previous release — 0.1.0 (15)

**0.1.0 (15)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal group retains access to all builds.

- Source: `952950a8128d059821907bf65b97c93569a73e4f`, immutable tag
  `testflight/0.1.0-15`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43960236333):
  simulator tests and unsigned iPhone/iPad Release archiving passed.
- Both downloaded validation artifacts matched GitHub SHA-256 digests. Packaged
  app/extension identifiers, version 0.1.0, iOS 18 minimum, and iPhone/iPad support
  were verified.
- [Publication](https://github.com/agawlbb/fileBeans/actions/runs/43964841908):
  preflight, signed archive/export, upload, and temporary credential cleanup passed.
- Apple build ID: `2eda1c7b-19bb-4194-9541-e6cdd548f07f`.
- The heading uses smaller path text and keeps Sources directly visible and
  tappable at every width. While browsing on iPad, the sidebar shows only
  Sources → selected source → folders; tapping Sources returns to the picker.
- Physical-device layout acceptance remains manual. No VPS deployment is needed.

## Previous release — 0.1.0 (14)

**0.1.0 (14)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal group retains access to all builds.

- Source: `b7ac1b93c30dfac816fef19e65b33c0a0144f2f6`, immutable tag
  `testflight/0.1.0-14`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43952665641):
  simulator tests and unsigned iPhone/iPad Release archiving passed.
- Initial signed IPA build and validation artifacts were downloaded and verified
  against GitHub SHA-256 digests. Both targets have the expected identifiers,
  version 0.1.0 (14), iOS 18 minimum, and iPhone/iPad support.
- [Publication](https://github.com/agawlbb/fileBeans/actions/runs/43957926938):
  preflight, signed archive/export, TestFlight upload, and credential cleanup passed.
- Apple build ID: `5e839cb5-480c-4c26-b50f-2916caadd20a`.
- The folder hierarchy replaces the original folder-title heading in one large
  row below the navigation controls. Narrow layouts abbreviate the hierarchy
  while retaining source access and a menu of ancestors. The iPad sidebar retains
  its active hierarchy.
- Physical-device layout acceptance remains manual. No VPS deployment is needed.

## Previous release — 0.1.0 (13)

**0.1.0 (13)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal group retains access to all builds.

- Source: `f5120ad25c36026f692a5b264d2fe1f16fa132c8`, immutable tag
  `testflight/0.1.0-13`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43946193403):
  simulator tests and unsigned iPhone/iPad Release archiving passed. Both source
  navigation lifecycle tests and all three breadcrumb tests passed.
- Downloaded test-result and unsigned-archive checksums matched GitHub's SHA-256
  digests. Packaged app/extension identifiers, version 0.1.0, iOS 18 minimum,
  and iPhone/iPad support were verified.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/43949614169):
  signing preflight, archive/export, TestFlight upload and credential cleanup passed.
- Apple build ID: `f200a7a6-7d86-4e41-88d6-4175fbca43d9`.
- Compact source navigation uses a stable stack. Folder titles show tappable
  ancestor breadcrumbs, abbreviating to a source and hierarchy menu when space
  is limited. The iPad sidebar also displays the current folder hierarchy.
- Physical-device layout, live-source switching, and iPad sidebar acceptance
  remain manual. No VPS deployment is needed for this app-only release.

## Previous release — 0.1.0 (12)

**0.1.0 (12)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal group retains access to all builds.

- Source: `de85cab006f2a7c2a13a4b6dd962f6daaf5833b3`, immutable tag
  `testflight/0.1.0-12`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43935825811):
  simulator tests and the unsigned iPhone/iPad Release archive passed.
- Downloaded test-result and unsigned-archive SHA-256 checksums matched GitHub's
  artifact digests. Packaged app/extension identifiers, version 0.1.0,
  iOS 18 minimum, and iPhone/iPad support were verified.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/43939202252):
  preflight, archive/export, TestFlight upload and temporary credential cleanup
  passed on the Intel macOS runner.
- Apple build ID: `30dec7f5-5834-4d86-a550-79fa6348edc2`.
- Each source opening creates a fresh detail view/task lifetime. Returning to the
  compact source list clears selection, cancelled listings do not present errors,
  and Drive waits for a successful status check before offering sign-in.
- Physical iPhone/iPad back/reopen and source-switching acceptance remains manual.
  This release changes only the app; no VPS deployment is needed.

## Previous release — 0.1.0 (11)

**0.1.0 (11)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal group retains access to all builds. No tester/group changes
or App Store submission were made.

- Source: `f8957caf4189cf920f3744e8c7d6732071132487`, immutable tag
  `testflight/0.1.0-11`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43929950557):
  all **62** simulator tests passed, including source aggregation and persistent
  thumbnail caching; the unsigned iPhone/iPad Release archive passed.
- The downloaded test-result and unsigned-archive artifact checksums matched
  GitHub's SHA-256 digests. Packaged app/extension identifiers, version 0.1.0,
  iOS 18 minimum, and iPhone/iPad support were verified.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/43932404308):
  preflight, archive/export, TestFlight upload and temporary credential cleanup
  passed on the supported Intel macOS runner.
- Apple build ID: `cf1fb6c3-67e7-49e1-9afc-0e000507656c`.
- The home page now lists all connections' sources, with connection management
  in Settings and connection subtitles when multiple connections exist.
  Thumbnails persist locally with a 200 MB disk limit. Videos use native AVKit
  controls for full screen playback while preserving the player and stream.
- Physical iPhone/iPad navigation and full screen transition checks remain manual
  acceptance. This release changes only the app; no VPS deployment was needed.

## Previous release — 0.1.0 (10)

**0.1.0 (10)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal group retains access. No tester/group changes or App Store
submission were made.

- Source: `7ebd7035526d04f4ba48ebf670a80c6027ba0e78`, immutable tag
  `testflight/0.1.0-10`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43912220792):
  50 simulator tests passed, including HEVC Main10 native playback/seek and
  normalization controls; the unsigned iPhone/iPad Release archive passed.
- [Signed release](https://github.com/agawlbb/fileBeans/actions/runs/43916695794):
  signing preflight, archive/export, upload and temporary credential cleanup passed.
- Apple build ID: `77e5818b-ca6a-4e0a-ae39-0ea73622b0d0`.
- The companion and separate FFmpeg worker run the same source on the VPS.
  **Transfers → Media Normalization** exposes job/batch progress, cancel and retry.
  Drive imports download, convert, validate, publish and clean one file at a time.
  New stable VPS `/pics` media is normalized automatically; existing VPS Trash
  and backup policies continue. This feature does not mount or modify Samba.
- The photo pilot completed. The HD video pilot is converting under a separate
  1536 MiB/one-CPU worker limit. A bounded one-time server gate will queue the
  initial Drive library only after both pilots complete and publish; failures
  leave the full import stopped. Full population is background work, not complete
  at release time. Physical iPad quality comparison remains manual.

## Previous release — 0.1.0 (9)

**0.1.0 (9)** is uploaded; Apple reports **VALID** / **IN_BETA_TESTING**.
The existing internal group retains access to all builds; no tester/group changes
or App Store submission were made.

- Release source: `7772ca4`, immutable tag `testflight/0.1.0-9`.
- [Validation](https://github.com/agawlbb/fileBeans/actions/runs/43877396959):
  all 46 simulator tests passed, including Drive permission/empty-page/sort tests,
  and the unsigned iPhone/iPad Release archive passed. Validated source `a95aa5a`
  has identical App/Shared/Tests/FileProvider/project/workflow inputs to the release;
  the subsequent change affects only server account-reconnection recovery/docs.
- [Signed TestFlight upload](https://github.com/agawlbb/fileBeans/actions/runs/43880475777):
  signing preflight, archive/export, upload, and runner credential cleanup passed.
- Apple build ID: `ac2ec1c2-7883-42a9-8634-378ecf5aa991`.
- The VPS companion runs source `7772ca4`. Go race/MariaDB recovery tests and live
  copy/trash/Drive-browsing smoke checks passed; live Drive writes require fresh
  full-access consent and remain part of device acceptance.

After updating, open the connection's **Google Drive → Upgrade Drive Access** and
approve full Drive permission. A disconnected account instead shows **Connect
Drive**. MakeLORA's separate token is unchanged. Google Drive uses the same
list/grid browser and supports native file management, server-side copies,
Files/Photos uploads, thumbnails, media playback, and native trash. Google-native
documents open in Google's browser; server export/conversion remains deferred.
Drive stays outside Apple Files. Trash shortcuts are separate bottom bars only
at each source's top level, with no combined Trash source.

For an unconfigured connection, set companion URL
`https://files.coffeybean.com/companion` and its separate token from the private
VPS connection file or the existing Samba `fileBeans/vps_exchange` copy. Never commit or log it.
The existing OAuth client and registered callback remain configured. Physical
device acceptance, real Google write operations and codec compatibility remain
manual checks after sign-in; simulator success does not claim those checks.

### Previous release

**0.1.0 (8)** was `VALID` / `IN_BETA_TESTING`, Apple build ID
`947e98db-3f9c-4436-a491-3e1fe6e45dd6`, source `ab60f7d`, tag
`testflight/0.1.0-8`. Its [validation](https://github.com/agawlbb/fileBeans/actions/runs/43853796671)
passed 40 tests and device archiving; its [upload](https://github.com/agawlbb/fileBeans/actions/runs/43858523541)
succeeded. One stale branch-based request
[`43856976402`](https://github.com/agawlbb/fileBeans/actions/runs/43856976402)
eventually ran and failed preflight because build 8 already existed. Signing and
upload were skipped; it did not produce a second release. Do not rerun it.

## Manual workflow

Initial build verification on November 15, 2026: source `e335203` passed all 19 tests and produced an unsigned device Release archive for version **0.1.0 (1)**. The [successful run](https://github.com/agawlbb/fileBeans/actions/runs/43734190564) includes the archive artifact. Its downloaded artifact digest matched GitHub, and both bundle identifiers, the embedded Files extension, iOS 18 minimum, and iPhone/iPad support were verified. The archive SHA-256 is `b2fd58c41e00a24c64a61c4358b58b91b1c8853814f9735c497748d2fcfd5876`. It has no distribution signature and has not been uploaded to TestFlight.

The TestFlight workflow has three explicit operations:

- **preflight** (default): Ubuntu-only credential, profile, App Group, Keychain, app-record and certificate checks. No build or upload.
- **build**: after preflight passes, create a signed archive/IPA on GitHub macOS and retain the IPA for seven days. No upload.
- **upload**: create the signed package and upload it to TestFlight. Requires release authorization; existing beta-group settings may distribute the uploaded build.

Select the source branch in the workflow’s **Run workflow** menu for any operation; merging into `main` is not required.

A custom positive build number is optional; otherwise the workflow run number is used. An already-uploaded number is rejected. Run Validate iOS and the [device acceptance checks](TESTING.md) before an authorized release. The workflow does not configure testers, submit an App Store release, or change tester groups.

The workflows select stable Xcode 27.2 on GitHub's `xcode-27` Apple Silicon
runner ([installed toolchains](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)).
Both workflows verify that the selected device and simulator SDKs are version 27
or later before compiling. The deployment target remains iOS 18+. Physical-device acceptance remains manual. Verify privacy answers, the privacy manifest and encryption declaration against the final shipped behavior before release.

Both workflows are pinned to the standard `xcode-27` Apple Silicon runner, with
no runner-selection input. Larger/paid runners, including `xcode-27-xlarge`,
are prohibited even in public repositories. Do not override this policy for
queue delays or simulator failures; report limitations on standard runners.
Both select Xcode 27.2 explicitly; simulator tests precede release.

Validation selects an available iPhone runtime matching the selected Xcode SDK
(or its newest compatible installed runtime). Simulator boot has a separate
ten-minute limit; compilation/tests have twenty minutes. This keeps fresh Intel
runner setup from consuming the entire test execution budget.

### Protected-folder inactivity deployment (2026-11-18)

Broker source `70346d4362353a4998442ddca72f0d8278c753a4` is deployed with a
fixed one-hour inactivity timer. VM-built Linux/amd64 broker SHA-256:
`dc51ce708fdd9298b9580d41f52b9c8778549d9138c44f932a65adf3ebc33534`.
The running executable hash and startup policy message were verified, and the
public companion vault/trash APIs responded successfully. The deployment safely
locked the existing protected folder before restarting the broker; unlock it
from the current app. RuntimeDirectoryPreserve=restart retains the runtime
directory used by consumer binds. The existing protected-stack systemd dependency
also restarted the consumers with their existing images: companion 05bcd79,
Quantum f334c3a, normalizer 87ae6ef. No app build or release was made.

Validation: companion race suite (the documented unrelated staged-hardlink
baseline remains excluded), Go vet, and the isolated FUSE suite passed. New local
and Samba-backed idle tests advance the clock through the exact one-hour boundary,
verify reads extend the timer, exclude directory polling/private cache writes,
defer while a client holds a lease, retry successfully, and confirm recovered
bytes after unlocking. The production hour was not shortened for testing.


### Parallel normalizer deployment (2026-11-18)

Normalizer source `fed272d19f2bac77957172b43163ac2f36041aaa` was built on
VM-laptop and deployed as `filebeans-normalizer:fed272d-parallel`. Current main
contains the deployed encrypted-vault integration; no feature checkout or app
build was needed. Only the normalizer image reference changed in production
Compose, and only that service was recreated with `--no-build --no-deps`.

- Two simultaneous HEVC encoders were observed, both using two frame threads,
  medium/CRF 18 and Main 10. Separate progress readings confirmed advancement;
  one observed video completed full validation/publication during verification.
- The worker retains a 4 GiB memory limit, 4 GiB memory-plus-swap limit (no swap),
  uncapped CPU and CPU shares 128. Early live readings showed about 0.55–0.70 GiB
  memory use and 313–379% CPU, with zero restarts or OOM termination. The existing
  3.25/3.5 GiB admission/fallback thresholds remain unchanged.
- All 743 job IDs were retained. All 449 pre-deployment completed records matched
  exactly, and their 449 output files retained size, modification time and inode.
  Three interrupted jobs were cancelled/retried through supported API controls,
  retaining their IDs, so startup recovery did not serialize the new pipeline.
  Final observed totals: 451 completed, four admitted/running, 288 queued.
- Companion and Quantum container IDs/start times and vault broker PID 2104738
  were unchanged. All unrelated containers initially matched the preflight
  snapshot; flightdata-service-1 separately restarted later during verification.
  The deployment commands targeted only the normalizer.
- Focused normalization workflow and resource/completion checks passed with the
  Go race detector before packaging. The deployed binary SHA-256 is
  `b061b446710f75bb9dd0cb6622bfe2386e252668792b8646d6716cb555ecf282`.
  Archive SHA-256:
  `c709162296d780d0a4ca732d1cf7371e5b0c60de945d54dceb4edac17d473d51`.
  The VPS containerd image identity is the verified OCI manifest digest
  `sha256:d034d3267539f0f88a0b5feaceac356f3f684fdfed7e870bb0c18ef6fcabfb32`.

VM artifacts remain under `.build/normalizer/fed272d19f2bac77957172b43163ac2f36041aaa/`.
The transferred archive, metadata, original Compose file, queue/output snapshots
and verification reports are retained privately under
`/opt/services/filebeans/deploy/normalizer-fed272d/`. For an authorized rollback,
change only the normalizer image to `filebeans-normalizer:87ae6ef-vaults` and
recreate only that service with `--no-build --no-deps`; preserve any later changes
to other services. No schema migration, completed-file re-encoding, broker
restart, app build or release was performed.

### Folder operations, recovery import and SDK 27 release (2026-11-18)

- App source: `8dd77d70c794aa8e659333333a3868c22b188f2d`, immutable tag
  `testflight/0.1.0-21`. A separate normalization commit subsequently landed on
  main; the app release remains pinned to this validated source.
- Signed upload: [44369352108](https://github.com/agawlbb/fileBeans/actions/runs/44369352108),
  build **0.1.0 (21)**, Apple build
  `638eeb43-78cc-4fa7-99d0-aac83139fabb`, **VALID / IN_BETA_TESTING**.
  The log reports device and simulator SDK **27.2** and upload success with no errors.
- [Apple validation 44366675017](https://github.com/agawlbb/fileBeans/actions/runs/44366675017)
  passed its simulator tests and unsigned iPhone/iPad archive steps on the same source.
  Device biometrics and transfer of an actual user key between physical devices
  remain manual acceptance; synthetic recovery-code formatting and session-import
  regressions are included in the simulator suite.
- The VPS runs companion `filebeans-companion:8dd77d7-folders` and the matching
  broker. VM image archive SHA-256:
  `7f17e27c5723096e85d658035383e3ee9737c201ed93eedb63ec7cecc3075361`.
  Manifest `sha256:03153e3eace206ade29a209342998b1a1e52d0ea944aa5fd325d6cefdf091338`.
  Broker executable hash was matched to the VM runtime manifest.
- Deployment backups and image metadata are under
  `/opt/services/filebeans/deploy/folders-8dd77d7`. The broker restart locked the
  existing protected folder; its existing key was not exported or replaced.
  Quantum and normalizer images were preserved by this deployment.
- Focused broker recovery tests, local/Samba FUSE lifecycle tests, source-scoped
  Trash API tests, and the earlier companion race/vet checks passed. Live disposable
  VPS/Samba file and folder probes verified delete, retained payload bytes, flat
  Trash listing, restore, repeated delete and permanent deletion. All probes
  were cleaned. Source Trash requests returned in approximately 15 milliseconds.
- App changes include visible batch actions, protected-root actions, full-row
  Trash navigation, source-aware Trash loading, formatting-tolerant checksummed
  recovery imports and Universal Clipboard support. No key format or deployment
  target change is required.

### Global protection and location privacy deployment (2026-11-18)

The VPS runs broker/companion/Quantum source
`ba75bb70867468a9e4a5900d88d2167ebe9c0383`. Prepared artifacts were built on
VM-laptop, checksum-verified and loaded on the VPS without building there.

- Companion: `filebeans-companion:ba75bb7-protection`, manifest
  `sha256:23948fcd825fa8e13aeee56a6a42e928ee06fd67d3dfdabcd06735fb30dcd93d`;
  archive SHA-256
  `3f93b96b939c8874905b6e1859e2c705fcce48eb771a0031fd7af978704dba5c`.
- Quantum: `filebeans-quantum:ba75bb7-protection`, manifest
  `sha256:ad86639c4985436fb8c2de39ec4ccfcec7b2631376319de9e4a2099b7c67244e`;
  archive SHA-256
  `885c0b93a00215ca895fe1ae935991b38d6fbe24a902782fa781085afee1341a`.
- Running broker executable SHA-256:
  `009a52f3bfd7f65d49217d23479e7a7c197a5bbd846e2110c94f8454bab8a409`.
- Matching consumers were restarted through the existing protected-stack unit.
  The normalizer retains `filebeans-normalizer:fed272d-parallel` and its resource
  configuration. All three containers were running with zero restart loops.
- Live authenticated HTTPS checks verified aggregate locked state, redacted
  locked-folder descriptors, global Lock and creation capability. The Quantum
  frontend returned HTTP 200. Disposable ordinary VPS/Samba file and folder checks
  verified retained Trash payloads, listing, restoration and permanent deletion;
  all probes were cleaned up. Real-key unlock remains a user-device action.

Deployment artifacts, prior broker/configuration and both prior Compose files
are retained in root-only `/opt/services/filebeans/deploy/protection-ba75bb7`.
No new plaintext registry backup was made. The existing root registry snapshot
was moved to `/var/lib/filebeans-vaults/location-backups/folders-8dd77d7.registry.json`;
its old deployment path is a symlink to that same file. This root-owned location
is configured in `locationBackups`. The first authenticated unlock migrates the
live version-1 registry and this snapshot to encrypted location metadata using
the existing key. Before that unlock, legacy location metadata remains plaintext.
After migration, do not roll back to a version-1-only broker.

Apple validation [44391292854](https://github.com/agawlbb/fileBeans/actions/runs/44391292854)
passed all **103 simulator tests**, with zero failures, and the unsigned Release
archive for iPhone/iPad. Logs verify Xcode **27.2**, device SDK **27.2** and
simulator SDK **27.2**. The source is pinned by tag `testflight/0.1.0-22`.

Signed upload [44394355285](https://github.com/agawlbb/fileBeans/actions/runs/44394355285)
completed successfully for **0.1.0 (22)** from the same tag/source. The log reports
`ARCHIVE SUCCEEDED`, `EXPORT SUCCEEDED` and `UPLOAD SUCCEEDED with no errors`,
and verifies both SDKs at **27.2**. This release includes global protection
controls, imported-key unlock, iPad navigation and encrypted location metadata.
Physical-device biometric interaction and the user's real-key migration remain
user-device acceptance checks.

Apple build `f4a55d28-c3b4-4132-9cd5-e3d4e6ee7022` is **VALID** and
**IN_BETA_TESTING**, with existing automatic internal tester notification enabled.
External state is `READY_FOR_BETA_SUBMISSION`; no tester groups or external review
settings were changed. Deployment and the authorized TestFlight release are
finished and verified.

### Standalone filesystem API trial and TestFlight 23 (2026-11-18)

This is an owner-authorized trial on `feature/filesystem-api`; main was not
merged or changed. Runtime and app source are
`8af23930b55bad98ddb2d6363bda931f0e8cca20`, pinned by `testflight/0.1.0-23`.

- [Apple validation 44407837321](https://github.com/agawlbb/fileBeans/actions/runs/44407837321)
  passed all **104 simulator tests**, with zero failures, and the unsigned device
  Release archive. Xcode/device/simulator SDK versions are **27.2**.
- [Signed upload 44410395658](https://github.com/agawlbb/fileBeans/actions/runs/44410395658)
  reports archive/export success and `UPLOAD SUCCEEDED with no errors` for
  **0.1.0 (23)**. Apple build `4cf1e3a5-5f67-40fc-8e0a-15922baf2ba6` is
  **VALID / IN_BETA_TESTING**. Existing automatic internal notification remains
  enabled; external state is `READY_FOR_BETA_SUBMISSION`. No tester groups,
  branch protections or external review settings were changed.
- The VPS runs `filebeans-api:8af2393-trial`, built on VM-laptop with independent
  Debian/FFmpeg/Poppler/rclone runtime assets. Manifest:
  `sha256:21fda110568b09ea9e8d42aced43840c13c9f507a1a820b909929f6c43ec6052`.
  Image archive SHA-256:
  `8dae096bcfe1e8b97919c227bd5d046bad1b8e7cd5143d02f07b3535f5b72d8e`.
  The transferred archive and loaded image identity were verified. The matching
  broker binary was checked against the VM artifact manifest.
- Quantum is stopped, with its image, configuration and private database retained
  for rollback. The broker's `filesystemConsumer` mode uses the API's control UID
  for readiness. Protected folders are locked following broker restart; real-key
  unlock and physical-device acceptance remain user-device checks.
- A dedicated `filesystem-trial.json` and companion-only Compose overlay leave
  the normalizer's configuration untouched. The temporary cache override for
  source `VPS`, path `/pics`, stores ordinary thumbnails/scratch in private API
  state outside the scan. Protected thumbnails still stay inside encryption.
  Remove this override after the old worker is retired; no originals need moving.
- A trial systemd drop-in excludes the normalizer from stack stop/start commands.
  The worker remains on `filebeans-normalizer:fed272d-parallel`. Container
  `a1e4d4109975`, start time, restart count and PID **2167339** stayed unchanged;
  the same FFmpeg process **2188617** survived. All **743** normalization job IDs
  and **454** previously completed records were retained. Live progress advanced
  during and after cutover; no running conversion was restarted by deployment.
- Go race/vet checks, isolated local/CIFS encrypted-folder tests and the built
  runtime's synthetic API/renderer tests passed. Live authenticated HTTPS checks
  covered source discovery, permissions, ranges, conflicts, thumbnails and
  synthetic VPS/Samba create/upload/edit/rename/Trash/restore/purge. Disposable
  probes were removed. `/pics` thumbnails were confirmed outside the watched
  tree. API restart count and OOM count were zero during verification.

VM artifacts remain in this feature worktree's
`.build/filesystem-runtime/8af23930b55bad98ddb2d6363bda931f0e8cca20/` and
`.build/filesystem-images/8af2393/`. Root-only VPS rollback files, original
configuration/broker, images, worker snapshots and deployment scripts are retained
under `/opt/services/filebeans/deploy/filesystem-8af2393/`.

For a requested rollback during the trial, the retained
`bundle/deploy.py rollback` restores the prior broker and companion/Quantum
services without issuing normalizer stop/start commands. It preserves the worker
present at rollback time. Reinstall the previous native build separately when
requested. No SQL migration or ciphertext conversion was performed.

Trial deployment and the authorized TestFlight release are finished and verified;
physical-device acceptance and the owner's permanent-merge decision remain open.


### Copy correction and temporary Samba thumbnail suspension (2026-11-18)

The owner stopped the API during diagnosis, then requested the copy fix, temporary
Samba thumbnail suspension, deployment and restart. Source
`eda5913c22be1908bee4ef924d038e6205a99c29` remains isolated on the filesystem API
feature branch. Main was not changed.

- Single-file copies no longer receive directory filter flags, which rclone
  rejects. Folder copies still exclude root/nested thumbnail caches and preserve
  empty user folders. Critical-level errors are now surfaced through redaction.
- `disabledThumbnailSources: ["Samba"]` is set in the private API configuration.
  Metadata advertises no previews for that source; thumbnail requests return
  before mount/cache/original access. Existing cache files are retained. The
  ordinary `/pics` cache override remains unchanged.
- VM Go race tests and vet passed. The exact pinned rclone exercised single-file
  copies, nested folder copies, empty folders, cache exclusions and real critical
  error output without requiring SQL. The built image passed those tests and
  ordinary API/renderer/thumbnail-policy regressions in an isolated VM container.
- Deployed `filebeans-api:eda5913-copyfix`, VM-built and checksum-verified.
  Manifest: `sha256:2afee6084e8545b7fd80201aa81d7cb6754357098268ac983acc855c5b5f1266`.
  Archive SHA-256:
  `8ffd3fb0bcca690ef2a389f59cf6fa131694c7bbee4dd8575c82598baea0df9d`.
  Only the companion/API container was recreated with `--no-build --no-deps`;
  the normalizer container identity, start time, PID, image and restart count,
  and the broker PID stayed unchanged.
- Live authenticated HTTPS and VPS-only single-file/folder copy jobs passed.
  The reported failed copy was retried only after checking its original request
  and absent destination. It completed; source metadata remained unchanged and
  source/destination content hashes matched. Synthetic probes were removed.
  No Samba files were created or modified by verification.
- Existing TestFlight **0.1.0 (23)** is compatible. No Apple build or upload was
  needed for this server-only correction.

Prepared archives, previous API configuration/overlay and worker snapshots are
retained under root-only `/opt/services/filebeans/deploy/copyfix-eda5913/`.
`verification.json` records live checks. The API is running; the worker and broker
were not restarted. This requested deployment is finished and verified.

### VPS video/PDF renderer launch correction (2026-11-18)

Source `e58aa165f3d39448e1872d50425e05e3db2c1447` corrects the subprocess
working directory without weakening the API's `PR_SET_DUMPABLE=0` policy. The
renderer now resolves its own inherited directory descriptor before Go remaps
ExtraFiles, rather than trying to access the protected parent's `/proc` entries.
Input and scratch/cache directory descriptors, broker leases, encrypted storage
and bounded renderer concurrency remain in place.

- A helper-process regression reproduced the old launch failure with process
  privacy enabled, then passed for real video and PDF previews with the fix.
  It also checks that the API/helper privacy setting remains disabled for dumps
  after rendering. Go race/vet checks and isolated local/CIFS encrypted-folder
  tests passed. The exact unprivileged runtime image passed the same regression
  and ordinary API/preview-policy checks.
- VM-built image: `filebeans-api:e58aa16-previews`. Manifest:
  `sha256:0e0426119dd5520a525d0cd133882d55aa663cd4491a9108c93de4da58c28eb9`.
  Archive SHA-256:
  `db17b3ba1c9e0f269f80fa5b15004cfe9240810aa1a875a2ea179d5908a61cd6`.
  Transfer checksum and loaded image identity were verified before cutover.
- Only the API container was recreated. Its private configuration was preserved
  byte-for-byte: Samba thumbnail generation remains disabled and ordinary `/pics`
  thumbnails/scratch still use private state outside the normalization scan.
  Worker container ID, PID, start time, image/restart count and broker PID were
  checked unchanged.
- Live checks generated JPEG previews for three existing VPS videos in distinct
  folders, verified cache files in private state, verified matching cached
  responses and confirmed original inode/size/modification time remained
  unchanged. No Samba originals were accessed by these checks. Authenticated
  HTTPS source discovery and Samba preview rejection passed.

Rollback overlay/config snapshots, the prepared image/metadata, worker snapshots
and `verification.json` are retained under root-only
`/opt/services/filebeans/deploy/previews-e58aa16/`. Source stays on the feature
branch; main was not changed. No app build or release was needed; TestFlight 23
is compatible. Reopen a video folder to start new preview requests after an
already-visible thumbnail task failed before the update.

Requested correction and API deployment are finished and verified. Remaining
VPS thumbnails are generated on demand as the owner browses; no bulk archive scan
or background thumbnail worker was started.

## Adjacent VPS and Samba thumbnail caches — November 19, 2026 UTC

At the owner's request, deployed feature source
`7d68475a5478004d24a3c02e7fbb6135b09e3809` as
`filebeans-api:7d68475-thumbnails`. Removed the obsolete
`thumbnailCacheOverrides` and `disabledThumbnailSources` keys from the private
API configuration. All folders now use adjacent `.filebeans-thumbnails` caches;
Samba previews are enabled. No app build or release was needed.

- Prepared and built the API image on VM-laptop. Manifest:
  `sha256:ba30d5a04540b779d1ae81d2e22861888fc89ce0f14947a02a28a7283f7e07af`.
  Archive SHA-256:
  `539d29515c71e6a664469ca19fc57fc06ffd53b498c0a9c042c4435640fc0ebd`.
  Verified the transferred archive and loaded image identity before cutover.
- Recreated only `companion` with `--no-build --no-deps`. The initial health
  check incorrectly used host loopback, causing automatic API rollback; the
  corrected Docker-network check passed on retry.
- Live VPS and Samba video previews produced JPEGs in adjacent hidden caches.
  Repeated responses matched cached bytes; original inode, size and modification
  time were unchanged. API listings hid cache folders. Both video sources passed
  HTTP range requests, and authenticated public HTTPS source discovery passed.
- The separately deployed `filebeans-normalizer:3644c21-recovery` container ID,
  PID, start time, image, command and restart count were unchanged across API
  deployment and verification. The broker process was also preserved. This
  deployment made no encoder or main-branch changes.

Rollback image/configuration snapshots and verification reports are retained in
root-only `/opt/services/filebeans/deploy/thumbnails-7d68475/` and
`/opt/services/filebeans/deploy/thumbnails-7d68475-retry1/`. Restore the saved API
configuration/overlay and recreate only `companion` to roll back; preserve the
normalizer and media/cache files. Thumbnails continue to generate on demand as
folders are browsed; no bulk media scan was started.


## Permanent API acceptance and Quantum retirement — November 19, 2026 UTC

The owner accepted the filesystem API after successful copies, deletes,
thumbnail generation and streaming, and explicitly requested its merge into
main, removal of the feature branch/worktree, and Quantum removal from the VPS.
Merged `feature/filesystem-api` through `bab6a65`, preserving main's encoder
recovery, picture-priority scheduling, and standalone cache exclusions. The
single scan conflict was resolved in favor of main's `walkNormalizationOriginals`
implementation. The merged backend passed Go tests with race detection and vet;
Swift/Python/plist/assets/project structure and isolation validation passed.
No app build or API/encoder image deployment was required for this acceptance.
The observed stale locked-folder listing in Apple Files is deferred at the
owner's request.

On the VPS, removed the already stopped `filebrowser-quantum` container and all
five installed Quantum image tags (`filebeans-quantum` versions and the upstream
stable image). Retired `/opt/services/filebrowser/compose.yaml` into root-only
`/opt/services/filebeans/deploy/quantum-retired-20261119/`. Preserved all media,
encrypted storage, Quantum database/configuration files and historical recovery
archives. The former Quantum proxy fallback now returns HTTP 404; the native
`/companion` proxy route is unchanged. Caddy configuration validation/reload and
authenticated HTTPS source discovery passed. API and normalizer container IDs,
images, PIDs, start times and restart counts remained unchanged. The retirement
directory retains previous proxy/Compose definitions, container metadata, and
`verification.json`.

The feature worktree's ignored `.build` artifacts are retained under the main
checkout's `.build/accepted-filesystem-worktree-artifacts/` before removal of the
worktree and merged local/remote feature branch. Historical source commits and
release records remain reachable from main.

## Settings and Files privacy corrections — TestFlight 24 (2026-11-19)

Released **0.1.0 (24)** from main source
`8f346f9464cbb8ca1ef62fb7d2c3f0badbde0ee6`, pinned by
`testflight/0.1.0-24`.

- [Validation 44441308287](https://github.com/agawlbb/fileBeans/actions/runs/44441308287)
  passed all **107 simulator tests**, with zero failures, and the unsigned
  iPhone/iPad Release archive using Xcode 27.2.
- [Signed publication 44443690658](https://github.com/agawlbb/fileBeans/actions/runs/44443690658)
  passed signing preflight, archive/export, TestFlight upload, and temporary
  credential cleanup. The upload log explicitly reports success with no errors.
- Apple build `65f242fb-d196-44c4-a6bc-e5826b3051c7` is **VALID /
  IN_BETA_TESTING**. Automatic internal notification remains enabled. The
  existing internal group retains access to all builds; no audience settings
  or signing credentials were changed. External state is
  `READY_FOR_BETA_SUBMISSION`; no external review was submitted.
- Protected folders and descendants are excluded from Apple Files even when
  unlocked, including cached identifier operations and working-set changes.
  iPad sidebar taps replace the active detail stack; photo/video upload uses
  a picker attached to the browser. Key and Drive connection tools are in
  Settings, with Lock/Unlock first. Transfers remains in folder top bars and
  moves to the Sources top bar. Protected-folder creation is hidden while locked.

The requested TestFlight release is finished and verified. No VPS deployment
was needed. Physical-device interaction checks remain in `docs/TESTING.md`.

## Sidebar, uploads, and cross-Drive moves — TestFlight 25 (2026-11-19)

Released **0.1.0 (25)** from `2d46435a6e5cd8dc993b82ab5048c939940d3607`,
pinned by `testflight/0.1.0-25`. Runtime/application changes are in `ad5650b`;
the release commit only updates test expectations for cross-provider moves.

- [Apple validation 44450075330](https://github.com/agawlbb/fileBeans/actions/runs/44450075330)
  passed **109 simulator tests**, zero failures, and the iPhone/iPad Release
  archive. The initial validation caught an outdated assertion forbidding Drive
  moves; it was corrected before publication.
- [Signed publication 44451427204](https://github.com/agawlbb/fileBeans/actions/runs/44451427204)
  passed preflight, archive/export, upload, and temporary credential cleanup.
  Apple build `3176d0ab-ffdc-48f8-a025-7b2c53c92ac1` is **VALID /
  IN_BETA_TESTING**, with automatic internal notification enabled. Existing
  audience and signing settings were preserved; no external review was submitted.
- Sidebar navigation now tracks local/Drive Trash and Media Normalization along
  with other main screens. Sources appears in the iPad detail area, and a shared
  Transfers control stays in the main-content top bar. Transfers includes local
  and Drive uploads before the server-job phase without duplicate rows.
- Cross-Drive moves use existing copy engines, revalidate source/destination,
  then persist a source-cleanup journal. Sources survive failed copies and
  pre-commit cancellation. Source changes, destination changes, lost responses,
  account identity, and restart cleanup are checked before removal.
- VM Go race tests, isolated database recovery tests, vet, and Swift/configuration
  checks passed. Deployed only `filebeans-api:ad5650b-drive-moves`, built on the
  VM with manifest
  `sha256:95c9ccb6ac03c51a2df57486333be7276eb4fd0cf63240695a2fad2b82794551`.
  Archive SHA-256:
  `5d1f325dd9b97b56005ef6c66c6caa0e1af62e70dcc5ded320175810bea61bff`.
  Transfer checksum and loaded image identity were verified before cutover.
- Authenticated HTTPS source/capability checks and Drive metadata reads passed.
  API restart count was zero, with no OOM termination. Normalizer container
  identity/image/PID/start time/restart count, broker PID, and API configuration
  remained unchanged. No encoder or broker restart or database migration occurred.

Rollback overlay/configuration snapshots and verification reports are retained
under root-only `/opt/services/filebeans/deploy/drive-moves-ad5650b/`; the image
archive remains in `/tmp/filebeans-ad5650b/` and on the VM. Restore the saved
overlay and recreate only `companion` with `--no-build --no-deps` for rollback.
Do not alter the normalizer, broker, or storage data.

The requested deployment and internal TestFlight release are finished and
verified. Physical-device acceptance remains separate. Live round-trip move
verification awaits approval after automatic review rejected the original
remote move/permanent-purge test; no connected-service data test was executed.
# Faster local moves — November 19, 2026 UTC

Deployed `d9884245de3bf3fa00eb7158c676d21bccd61e42` as
`filebeans-api:d988424-fast-moves`. Local moves use journaled no-overwrite
renames where the filesystem and protection boundary allow them. Copy-based
local moves no longer repeatedly hash source contents; preparation is visible
and hash reads honor cancellation between buffers. No app build or schema
migration was required.

The VM-prepared archive SHA-256 is
`584c599063076d13adcffb8420502e29fe3ecb9cdaae6c84f366fc71f9c69c3d`;
image config digest is
`sha256:493540047f6460ea00088a57ce2f54ff8e1d4c8e4331c561e811cf8f67af09a8`.
Transferred archive and loaded identity were verified before restarting only
the companion with `--no-build --no-deps --pull never`. The normalizer, broker
and private API configuration were preserved. Direct source discovery and
authenticated public capabilities passed. Deployment metadata, prior overlay
and source revision, original-move snapshots, and live verification are retained
under `/opt/services/filebeans/deploy/fast-moves-d988424/`.

Live Samba checks confirmed inode preservation for an ordinary move and matching
contents/source removal for moves into and out of an unlocked protected folder.
All disposable fixtures were removed. The 4 MiB return move took 72.15 seconds;
protected-boundary moves still copy and do not have rename latency. The user's
existing cancelled archive job stayed cancelled, and the original archive's
device, inode, size and modification time were unchanged by deployment.

The active-operation protection lease is unchanged: auto-lock cannot acquire its
exclusive gate while a copy/move is active, including preparation and cleanup.

## MakeLORA dataset feature trial — November 19, 2026

Deployed `filebeans-api:dc6ecd6-datasets`, `filebeans-normalizer:793eeb8-datasets`
and the broker binary prepared from `793eeb8`, after the archive-move maintenance
finished. The source remains isolated on `feature/makelora-datasets` and is not
merged into main. The newer main change affects the iPhone toolbar only.

Authenticated live checks verified `datasetMediaV1`, filesystem source discovery
and MakeLORA's connection. The broker is active; API and normalizer are running
with zero restarts. Protected folders are locked following broker restart and
can be unlocked in the existing FileBeans mobile app. The paired MakeLORA release
**0.1.0 (13)** is VALID / IN_BETA_TESTING for its existing internal audience.

VM-built archives were checksum verified before load. This VPS Docker engine
reports loaded image IDs as manifest digests: API
`sha256:3744e84a6e29d45ee2acbafb6edbcbd4e7d3ac8f825cb1f6f5403b6449255c4b`,
normalizer
`sha256:44529c73de6e7b8790db3b0b00a0ab635e1e24f37b2fc1a6df40ac14989d3143`.
The active feature overlay is
`/opt/services/filebeans/makelora-datasets.compose.yaml`.

Rollback snapshots, image archives, broker binary, MakeLORA source/gateway and
before/after service reports are retained root-only under
`/opt/services/filebeans/deploy/makelora-datasets-dc6ecd6/`. Preserve these files
and all user data. Rollback restores the saved broker and previous Compose/image
configuration, together with the MakeLORA source/gateway. No SQL migration was
required. Generation code and its existing retry timer remain unchanged.

Go race/vet checks, database-backed dataset recovery/upload tests, encrypted
local/Samba preparation and inactivity tests, and isolated runtime smoke tests
passed before deployment. Physical-device dataset acceptance follows cutover.

## Dataset original streaming deployment — November 19, 2026

Deployed `filebeans-api:b5c4c7f-originals` from feature commit `b5c4c7f`, preserving
the Drive fixes. It advertises `datasetOriginalsV1`. MakeLORA server `3fdbcf6`
uses original references, read-only inspection, and original-byte streaming.
Preparation requests are rejected and old preparation jobs cannot execute.
Encoding occurs only for explicit export and writes directly into the chosen
output destination. Existing originals and published outputs are retained.

Verification passed: full Go race suite, vet, original-byte/range/revision tests,
real FFmpeg export/recovery with original-byte preservation, and protected local
and Samba original access with locked errors and inactivity renewal. Live checks
verified the loaded manifest, authenticated capability/source discovery, HTTP 401
without authentication, and zero API restarts. Broker and normalizer were preserved.
This server change requires no FileBeans app release. Feature branches stay unmerged.

Transferred archives and the preceding MakeLORA application directory remain in
`/opt/services/filebeans/deploy/originals-b5c4c7f/` and
`private/makelora/app-originals-3fdbcf6`; automatic approval review rejected their
removal to preserve recovery evidence. Earlier trial recovery files remain intact.
## Local protected-folder write capability deployment — November 21, 2026

Broker source `18ce95a` was built on VM-laptop and installed on the VPS after
authenticated API checks found no active transfer jobs and protection was safely
locked. Only `filebeans-vault-broker.service` restarted. The companion container
identity and start time stayed unchanged, with restart count zero.

The installed and running executable SHA-256 matches the VM artifact:
`261bb9ee4da9a4fd90c675179f03c3cabf5bff000521ece21a4b93738b13c44e`.
The root-owned systemd override
`/etc/systemd/system/filebeans-vault-broker.service.d/capabilities.conf` explicitly
requests the six required ambient capabilities while preserving the existing
unit, roots dependency, runtime preservation and capability bounding set.
Systemd unit validation passed. All nine broker threads reported effective and
permitted mask `00000000002000cb`, including the previously missing `CAP_SETUID`;
the ambient set matches. Authenticated capability, filesystem source, protection,
vault and jobs endpoints returned HTTP 200 after restart.

After the owner unlocked protected folders in fileBeans, all three new gocryptfs
processes had the required effective/permitted capabilities. Live checks inside
the existing companion container as UID/GID `1000:1000` passed mkdir, file write,
read and rename in `/pics`, with directory/file modes `0770`/`0660` and ownership
`1000:1000`. Authenticated companion API checks also passed protected mkdir,
create, read, revision-checked replacement and rename. Both uniquely named probe
directories and their files were removed and their absence verified. Existing
encrypted contents were not rewritten. No iOS release or companion image rebuild
was required. The requested server deployment is finished and verified.

Local `.build/broker-18ce95a` and VPS `/var/tmp/filebeans-broker-18ce95a` staging
were removed and their absence verified. The installed broker and systemd
override are the retained runtime files; no disposable artifacts were retained.

## Host-aware archive encoding deployment — November 26, 2026

Requested server source `38855c0` is deployed as
`filebeans-api:38855c0-host-memory`. The VM-local canonical builder produced:

- Archive SHA-256: `8ba087c8e4b5fc3cd6fc24b16e6e7845172dbdf79195858ea12d935d9690cef9`.
- Manifest: `sha256:eedb867be8f39e804474d1d23a4373b7e9c8b14de80e7430ff72c88c3755d90b`.
- Config: `sha256:76e0d8b5a80e75661c408eab11fa3c221dff2cff73a39792b5a86a1e490f4d79`.

The active `makelora-datasets.compose.yaml` overlay changes only the companion
image and its memory/swap ceiling to 2 GiB, preserving its one CPU, 128-process
limit, UID/GID, environment, command and mounts. Every other running container's
start time and memory cap stayed unchanged; broker PID 21956 was preserved.
Authenticated capability, jobs and additive archive status checks pass;
unauthenticated access returns 401. The live image identity matches the prepared
manifest, with zero restarts and zero OOM events.

The efficient x265 profile and host-pressure admission/cancellation policy are
documented in TESTING.md. NReading.mp4's failed-job retry was brought forward
without changing its attempt count, paths or original. Its actual encoding child
reported niceness 10, idle I/O, OOM score 500, 1.5 GiB data / 2 GiB address caps,
and the restored `pools=none:frame-threads=1` profile.

Live retry completed: the Library video is 8,186,352 bytes, HEVC `yuv420p10le`,
720x1280 with AAC and the unchanged 9.966667-second duration. The 8,709,260-byte
archive original matches its pre-encoding SHA-256:
`05530026f30e59d9236be110ac6308d50a4aaf5309c3dd08a086617a0fe8884a`.
Container peak memory was 669,642,752 bytes (about 639 MiB), with zero memory
limit/OOM events or restarts. Two capability requests timed out during publication
and copying; final authenticated capability, archive-status and jobs checks pass.
The archive queue now reports zero pending work, pending originals or problems.

Exact VPS `.host-memory-38855c0` staging and the unreferenced previous
`filebeans-api:4ce7561-archives` image were removed. VM
`.build/host-memory-work`, its 6 GiB `.ext4` backing file, public runtime/toolchain,
test clips/caches, build context/export, task builder state and one-off control
scripts were removed. The shared builder is stopped with its original state
mount restored. No disposable task artifacts remain.

This server deployment also includes the previously verified representative
video-thumbnail selection and additive per-file archive-status API. The broker
auto-lock correction and pending Apple UI changes require their separate
deliveries; no broker deployment or Apple build was performed here.

## Isolated archive media worker — November 27, 2026

Archive probing, encoding and full-decode validation now support a separate
`-media-worker` container. The API retains archive coordination, copying,
publication and progress. A private Unix socket passes open file descriptors;
the worker needs no configuration credentials, database, storage mounts or
network. A configured worker never falls back to API-local encoding.

The requested policy is uncapped CPU, CPU shares 128, 1 GiB memory/no swap and
128 PIDs. A 640 MiB subprocess data/admission budget and worker-local pressure
monitor replace the embedded encoder's incompatible 1.5 GiB admission budget
only for this role. Host safeguards, codec quality, CPU niceness and idle I/O
remain. The API's existing limits and the legacy normalizer remain unchanged.

`companion/deploy/Dockerfile.media-worker` and `compose.media-worker.yaml` prepare
the runtime and service definition. The companion README documents private socket
configuration, the file-boundary drain marker, safe cutover and rollback. Finish
the current file's validation, publication and original backup before switching.
Older running binaries do not recognize the new drain marker: establish an idle
boundary rather than assume that creating it pauses the old worker.

Full service/database/real-media tests, focused race tests, all-package vet and
Compose validation pass; TESTING.md records the separate-container 1 GiB check.
The original source task made no application/image build, deployment or job
interruption. Requested deployment and controlled live encoding/latency checks
are now complete in the TestFlight 41 entry above.

Task test containers, `.build/media-worker-test`,
`.build/media-worker-fixtures`, both 3 GiB `.ext4` backing files and their loop
associations were removed after verification. Toolchains, copied media libraries,
test binaries, caches and synthetic media lived only on those bounded filesystems.
No task artifacts or VPS staging remain.


## Reboot recovery: stable Samba parent — November 27, 2026

The owner-requested VPS reboot exposed a boot-helper idempotency bug: the
unmounted `/samba` parent retains its own empty `share` placeholder, which setup
previously rejected as unexpected contents. Current service recovered by removing
only that verified empty placeholder and starting roots, broker and protected
stack; API returned at 14:21:54 UTC. No user files, credentials or vault data changed.

Owner explicitly approved deploying source `a5e6f61` after automatic deployment
review requested separate approval. The helper now accepts only the expected
empty directory while rejecting other entries, nonempty contents, symlinks and
existing child mounts. Three VM regression tests passed; installed helper SHA-256
`dd5693b3e054b63d2944b045e90d43cb1998f241d1c3fe485570f94b7ed9f1e2`
matched prepared source and live idempotent execution passed. No second reboot
was performed after the fix. Broker/protected stack active, Samba child is CIFS,
API anonymous capability endpoint 401, isolated media worker running, no failed
systemd units. No image/mobile build, release, data migration or task staging.


### Shared protection delivery — 2026-11-28

VPS API `1ac7725` and Pi HA app 0.1.6 are deployed. The broker remains
`1306507` (SHA-256 `8f3d6c6ba52358fc94935040521d639cb5055159c0f7c505c3dd49b39aafbf39`).
Both authenticated public APIs report the same locked group and their own source
scopes. One live Lock command through VPS confirmed both members locked.
Owner Unlock and live shared-activity acceptance remain pending; no recovery key
was accessed. The linked archive was preserved; Pi thumbnail generation stays off.

Full Go service tests against the final runtime image, targeted synchronization
race tests and service vet passed. Apple validation 46102198409 passed 177 unique
unit tests and four UI tests; the existing HEVC seek test needed its configured
retry. Signed build 46102198390 and exact-artifact upload 46102952077 delivered
TestFlight 0.1.0 (59), source `755685b`, Apple build
`0d9db3a1-66b8-4a97-ad11-e1cb4462d0e7`, VALID / IN_BETA_TESTING.
IPA SHA-256: `f6961b0aa055f2f6450ed4d23180cf60c6c359b14ecebd9f0c406e8ed38af7db`.
The final API retry-receipt fix changes no app source. Existing tester audience
and auto-notification remain unchanged; build 58 was never uploaded.

VM test/preparation containers, disposable API images, two bounded scratch
filesystems and backing files, exported images, caches and temporary SSH key
were removed. Pi private staging and VPS `.protection-sync` staging were removed;
the temporary Pi key now fails authentication and original SSH options are
restored. Superseded VPS API images and obsolete Pi registry manifests/blobs were
removed after workload checks. All four task build/test workflow artifact lists
are empty. Current operational images remain. The older Pi access journal
`/share/.filebeans-access-62877acfd70fe72e.sqlite` remains solely for pending
migrated archive backup/publication acceptance (A-025). Existing archive retries
were preserved, not discarded. Feature branches remain unmerged; main untouched.


### Missing VPS pictures repair — 2026-11-28

Deployed VPS API/broker `e2e777a`. Native filesystem-consumer mounts now map
ownership to the API control UID (1000), while legacy browser mounts retain
reader ownership. This permits preserving timestamps without broadening API
capabilities or changing stored ciphertext ownership.

Publication prepares output timestamps before staging the visible original.
Failure restores an otherwise-hidden original with no-overwrite rename; an
interrupted publication receives one recovery attempt when it becomes visible
to the worker after startup/unlock. Ordinary backoff remains in place.

The deployed API recovered all 79 stranded originals before broker restart:
visible files rose from 670 to 749, no unpublished output retained a hidden
original, and all 79 original SHA-256 values matched visible-file readback.
The broker correction is installed and healthy/locked. Its restart left a
disconnected public FUSE bind; with API/broker stopped, both exact disconnected
aliases were detached and the underlying marker device/inode matched the sealed
registry before restart. Final state: VPS locked, Pi unlocked, group partial;
owner Unlock is needed for live timestamp/publication acceptance. No recovery
key was accessed. Existing linked archive records, queued jobs and retained
originals are preserved; Pi HA 0.1.6, thumbnail suppression and TestFlight 59
are unchanged. No app build is required for this repair.

Focused publication/shared-protection race regressions and vet pass. A real
isolated encrypted FUSE mount verified timestamp preservation as UID 1000.
The full Go service suite passes against the exact repair runtime image.
API image `filebeans-api:e2e777a-pics`, manifest
`sha256:982e064bbd103a1d96a78a13e8153dea742782d7aa956818d617397bb52bbdb6`;
transfer SHA-256 `9a8fb70d88dc5a8a8511dff3fc667025057fad567a38bf7ba332c32e8d77e1c5`.
API binary SHA-256 `7a8d169221660856ed7442815ba3eae3134399cf5871a083d74a4f3182660d8b`;
broker `b22bb207766b1febf510460ebed29ad01e7f6bbf1e7a4ab89236236bed6e61c8`.
API 2 GiB/no-swap/128-PID limits remain; restart count zero/OOM false at initial
cutover. All unrelated container identities/start times remain unchanged.

VPS `.pics-repair` staging/rollback copies and superseded API image removed.
VM preparation/test/FUSE containers, local image, two bounded scratch filesystems
and backing files, contexts, caches, test tools, exports and temporary checksum
comparisons removed. Shared builder stopped with its normal cache volume restored.
The older A-025 Pi access journal remains for pending archive backup/publication
acceptance; live archive staging is application data, not disposable task scratch.
Feature worktrees remain unmerged and main untouched.


Owner Unlock acceptance (2026-11-28): both APIs report unlocked/group unlocked.
All 79 recovered files completed publication; all 79 visible timestamps match
retained originals. Visible count remains 749; unpublished output count zero;
all 377 staged originals remain retained for archive backup. Permission errors
and attention problems cleared. The existing 298 Samba-unavailable backup retries
remain separate; 79 newly published items await backup. Missing-picture repair
is finished and verified; no further deployment or app build needed.


### Pi archive backlog repair — 2026-11-28

Finished and verified. VPS API `filebeans-api:83342fc-archive` is deployed,
manifest `sha256:e446d25012527904794c94a0bfe16d469cc3fa0ae68ed87c4163e918d1661f33`,
transfer SHA-256 `eb99dd0e00252b42b565d97660c113726c60f466b2d30766dd44390a71252d78`,
binary SHA-256 `c3b38ff3334f89babc120066225a4b95564917bbd43fa6fd4998b31d63f98657`.
Pi HA app 0.1.7 uses source `1a3a2a3`, manifest
`sha256:ffb5e0f113758388f583484dafbc2d64afe482b3afa2ab6de34672b704fa0aca`;
ARM64 API/broker SHA-256 values are
`dd53b4df472c80cb4a1d65cfe59eb17e6d2b84e392951a2280754867638c218e` and
`ddac8ed681f738fd671d69a23fc53348e8b88f787b15c248515ef8778c5f085c`.
The VPS broker remains the earlier ownership-fixed `e2e777a` binary.

Timestamp writes on Pi native protected mounts now succeed as API UID 1000.
Peer permission failures retain their actual classification; matching originals
are verified before retransmission. Alternate-extension conflicts are checked
before upload, while genuinely missing parent directories remain supported.
The full final service suite passes in the exact runtime image; focused archive,
recovery and protection race regressions and vet pass.

Of 377 retained inputs, 294 completed normal verified backup/confirmation and 83
differing versions were preserved separately on Pi. These job inputs may already
be encoded derivatives; they are not assumed to be master originals. The scoped
maintenance plan also cleared 92 unchanged, unstarted discovery intents whose
archive counterparts already existed. Both servers now report zero pending work
and zero problems after normal processing resumed; VPS visible files remain 749,
VPS retained input count is zero, and the audited Pi canonical inventory remains
749 with no removed entries. Existing canonical Pi originals were not overwritten.
Original link ciphertext remains SHA-256
`e628005f4682156549021c8de491a78bb397ebd045de6fe5d49a0ba5354107fd`.

The 83 retained user versions total 1,505,441,079 bytes in the protected Pi vault:
`/share/fileBeans/pics/.filebeans-stage/archive-recovery/<job-id>/`.
`index-20261128.json` lists exact recovery filenames, sizes and SHA-256 values;
per-job `details.json` records the canonical original and visible library path.
All copied bytes and metadata were read back before releasing VPS retention.
These are user recovery data, not task scratch; preserve until owner review or
an explicit restore/discard decision. Thumbnail generation remains suppressed
on Pi; no video/PDF tools or Apple build were added. TestFlight remains build 59.

API 2 GiB/no-swap/128-PID limits and Pi 512 MiB/no-swap/one-CPU/128-PID startup
controls remain. HA stayed healthy during transfer (Core about 0.6–1.95% CPU,
about 0.78–0.81 GiB in representative samples). Unrelated VPS containers and the
media worker were unchanged. Both servers are unlocked with independent scopes;
anonymous protection requests still return 401.

Cleanup verified: exact VPS `.archive-reconcile` staging and drain absent;
superseded API images and old Pi registry manifests/unreferenced blobs removed;
current registry has 17 blobs / 138,906,448 bytes. VM five task containers, three
loaded API tags, bounded scratch filesystems/backings, contexts, tools, caches,
exports, audit data and temporary SSH control files removed. Shared builder is
stopped with its normal state volume restored. Temporary Pi key now fails
public-key authentication; original SSH options restored. Pi manifest staging
and the old A-025 permission journal were removed after archive acceptance.
The sole newly retained data are the user recovery versions (A-029). Feature
branches remain pushed/unmerged and shared main checkouts untouched.


### Archive provenance investigation — 2026-11-28

This corrects the interpretation of the backlog repair above. An empty queue did
not establish that admission was correct. Its retained inputs were not a list of
missing Pi masters, and the recovery metadata's generic “bytes differ” reason is
incorrect for 30 entries. No production files, configuration, jobs, locks or
service versions were changed during this investigation.

Evidence: the protected recovery catalog and all 83 details records; fresh
on-Pi SHA-256 reads of all 59 canonical counterparts (metadata only across the
network); all 743 surviving normalization records; and the existing scheduled
VPS backup `055cf07d` from 2026-11-28 06:34:22 UTC. The backup SQL was streamed
through resource-limited read-only containers, never restored or imported into
any database. It recovered 381 archive-task records, including every recovery
ID: 298 ingest/backup, 79 ingest/waiting and four directory tasks. One other
historical plaintext task was omitted by the ordinary protected-record decoder;
it was not needed for these counts or the 83-file classification.

| Recovery entries | Canonical paths | Proven version |
| ---: | ---: | --- |
| 30 | 15 | Byte-identical to the Pi master and an earlier normalization output; filenames/extensions differ. |
| 32 | 26 | Exact earlier normalization JPEG outputs, differing from the Pi masters. |
| 2 | 1 | The same existing VPS `NPool.jpg` bytes retained by two jobs; the Pi counterpart is `NPool.png`. No surviving record establishes the earlier generating job. |
| 19 | 17 | Exact inputs to the historical VPS archive jobs, differing from the Pi masters. Two paths have two distinct processing generations. The earlier production of every first-generation video input is not established. |

These total 83 entries, 59 canonical paths, 61 distinct retained SHA-256 values
and 1,505,441,079 bytes. Twenty-four paths have two recovery entries; 22 of those
pairs are duplicate bytes. Every counterpart hash request succeeded. This
comparison checks identity between versions; it does not expect a deliberately
encoded VPS derivative to match its Pi master.

The raw inputs were on VPS at
`/folder/pics/.filebeans-stage/archive-sync/<job-id>/original`. The worker creates
that path by renaming the then-visible VPS file there before publishing the next
output. Thus “original” means input to that job, potentially an earlier VPS
output. It is not an assertion of camera/master provenance. The later repair
copied these retained inputs into Pi's hidden recovery area; that transfer was
not required to reconstruct the already-present canonical master library.

Recovered chronology, UTC:

- 295 of the 298 retained backup jobs were created on November 27 between
  23:19:57.686902 and 23:21:12.283930. Their inputs include 276 exact earlier
  normalization outputs across the full retained cohort. The transfer history
  has no corresponding bulk-library copy; the six known later additions do not
  explain this cohort. Creation records do not record the admission caller.
- The remaining three backup jobs were created November 27 at 21:26 and 22:21,
  and November 28 at 02:28. All three concern the same video path.
- At 03:19 on November 28, 79 waiting ingests and four directory tasks were added.
  All 79 ingests match an earlier backup job's path and inode number. In every
  case the mount-device component changed from 87 to 86. Seventy-eight also have
  identical size/mtime versions; the remaining `NReading.mp4` changed from
  8,186,352 to 8,186,360 bytes while retaining its mtime. Twenty-three of these
  waiting jobs later contributed recovery entries; 60 entries came from the
  older backup cohort.

An exact generation chain survives for
`V/Fake/BA663276-516B-41A5-BC94-DB1CADF4D021.mp4`:

1. Job `9f847129fd8b13825b1c14fcec3f40c4` at 21:26 consumed SHA-256
   `226618003f1d624e6e0335829244c46298f0cdad204af59f3b02ef2dd3b07eeb`,
   which matches the current Pi master, and produced `45a42b13540675c5...`.
2. Job `a02795996d43e2651c0d5c2298a00198` at 22:21 consumed that exact output
   and produced `72248eb4f2b28685...`.
3. Job `305a010431fb68a00d2211befaa2c186` at 02:28 consumed that second output;
   its own output hash is unchanged. The two recovery entries hold generations
   one and two, not two missing masters. Changed container hashes alone do not
   establish lossy re-encoding; the video plan can remux existing HEVC streams.

Two admission defects were reproduced using only synthetic VM files, isolated
SQLite databases and TLS peers:

- `archiveAdded` deduplicates a live job by path plus device/inode identity. A
  device-only change admits another job for the same path, inode, size and mtime.
  This matches all 79 historical remount duplicates. The key is not a durable
  content/generation identity across FUSE remounts.
- If the archive path disappears after the names inventory in an already-started
  discovery scan, matching returns missing and the scan admits the existing
  library file. Restoring the counterpart leaves that intent queued. Waiting
  ingest does not revalidate an existing baseline pairing before processing.
  The synthetic reproduction models lost visibility; it does not prove which
  production event caused the first false-missing observation.

The separate native-owner/timestamp-publication defect explains why those later
jobs could hide 79 visible VPS inputs on failure. Its deployed recovery fixed
that publication failure, not admission. The sender's alternate-extension
conflict check also does not compare bytes at the matched alternate path;
classifying all such conflicts as differing content caused the 30 false recovery
classifications.

Remaining uncertainty is specific: neither retained task schema nor the disabled
API request logging identifies the caller and remote vault generation for the
first bulk admission. Historical broker journal inspection supplied no relevant
mount event. Therefore a production lock/visibility race is a reproduced failure
mode, not a proven historical initiating event. The previous blanket assertion
that the 83 files were distinct originals needing transfer was unsupported.
Admission and generation reconciliation remain unfixed; no new server deployment
or Apple build/release was performed. Feature source remains unmerged.


### Filename-based archive admission correction — 2026-11-28

Source correction on the existing Pi feature branch; deployment remains pending.
File intents are deduplicated by linked relative filename/stem across extension
changes. Directory intents are deduplicated by relative directory name. Neither
admission key includes mount device, inode, byte length or modification time;
legacy queued records are also found by filename rather than their old key.

Before processing a waiting ingest, the worker checks for its existing archive
counterpart by filename, allowing deliberate encoding/extension differences.
An existing counterpart retires only an unstarted intent with no processing
stage. An interrupted stage remains retained for explicit reconciliation. A
locked, parked or unavailable archive pauses processing instead of being treated
as a set of missing originals. The peer performs the protected-root validation
and filename lookup within one broker lease. Uploads can remain visible/waiting
while the archive is unavailable; they are not encoded on an unverified absence.

Eight new remount, extension, baseline, visibility, offline, retention and
request-budget regressions pass. The full service and protection suites pass using the existing
VM FFmpeg 7.1.5 tools and checksum-pinned rclone 1.76.0. Focused admission/guard
race checks and service/protection vet pass. No client source changes or Apple
build are needed. The ongoing full Pi original-hash verification and recovery
copy disposition will be recorded separately after their results are known.


Filename-inventory refinement: discovery now keeps its successful archive names
snapshot and skips already-paired names directly. It does not re-query every
known original after the snapshot, so a later lock cannot turn that known
baseline into new-file intents. Only previously unknown names need a further
atomic match before admission. The peer validates the expected protected root
inside the names-inventory lease too. The request-budget regression proves one
archive names request and zero per-file matches for an unchanged baseline.
The final full service/protection suites, focused race checks and vet pass.


### Master-integrity and VPS quality checks — 2026-11-28

The owner stopped the remaining large-file checksum reads and explicitly accepted
those files as originals. Actual completed results: **740 of 749 Pi masters**
match their recorded original SHA-256 values, with stable size/mtime through each
read, **zero mismatches**, and 26,795,190,510 bytes checked locally on Pi. The
remaining **nine files / 18,359,766,411 bytes are assumed originals**, not reported
as checksum-verified. Partial-result SHA-256:
`80c2ab1820264d0528e66f3f290344ab0fab1e69022651970802b1323bfe7d8a`.

All **59 canonical masters corresponding to the 83 recovery entries** passed the
original-byte comparison. The comparison used original Drive-import checksums
for the established 742-file baseline (upstream Drive SHA-256 where available,
otherwise the recorded original-download SHA-256), plus original move receipts
for six later additions and the first original-input receipt for the seventh.
Every normalization provenance record is a Drive import; none of its recorded
input hashes contradict an available upstream hash. The read-only laptop
reference inventory agrees with original sizes; four extension-only name
changes are accounted for. Its additional cancelled-import PNG was outside the
established 742-file paired library. The master check did not recopy the library
or compare deliberately encoded VPS bytes against Pi originals.

VPS quality evidence:

- All **402 current images** match their recorded original/first-encoded bytes:
  399 baseline normalized outputs and the three later image additions. No extra
  image compression was found.
- All **347 videos** were inspected locally on VPS without encoding. The 343
  baseline videos retain the approved independent queue's CRF-22 x265 headers;
  the four later additions use CRF-18. The archive's lossy encoder uses CRF-18,
  so the baseline headers do not show an additional archive-encoder generation.
  The 194 older normalization video-output hashes predate the deliberate
  independent re-encoding and are not the later CRF-22 reference outputs.
- Six retained recovery versions small enough for the existing private read API
  were checked by SHA-256 and compared against current VPS compressed audio/video
  payload hashes. All six match, including both retained generations of the
  repeatedly processed `BA663276-516B-41A5-BC94-DB1CADF4D021.mp4`. Those passes
  changed/remuxed containers without changing the encoded audio/video payloads.
- Direct payload comparison was not performed for the larger hidden recovery
  files, including the two `NReading.mp4` versions; the existing private read is
  capped at 2 MiB. NReading's whole-file difference is eight bytes. Read-only
  container-metadata experiments did not reproduce the earlier whole-file hash;
  no byte-level reconstruction or complete historical payload proof is claimed.
  Its known initial output is compatible with the stream-copy plan. No additional
  lossy pass was demonstrated. No user media was altered by these checks.

Runtime correction is `96f88d4` plus inventory refinement `9bbd02c`, tested on the
isolated feature branch. Full service/protection suites, focused races, vet and
Linux/ARM64 server compilation pass with VM FFmpeg 7.1.5 and pinned rclone 1.76.0.
The source is pushed and unmerged. Deployment and permanent recovery-copy deletion
were separately presented for explicit approval and remain pending; no server
image, mobile build, release, master file or recovery copy was changed. Live API
83342fc and Pi 0.1.7 both reported zero queued work/problems. HA remained healthy
and supported; observed FileBeans RAM about 88–111 MiB, CPU about 19–23% in
Supervisor's aggregate display, with existing pacing and limits unchanged.


Cleanup verified after the owner stopped the audit: VPS verifier container and
exact `/opt/services/filebeans/.archive-name-audit` staging are absent. VM
`filebeans-archive-name-fix` container, `.build/archive-name-fix` loop filesystem,
backing file, prepared audit binaries, copied media runtime, toolchain, dependency
and compiler/test caches and raw diagnostic outputs were removed. Existing
read-only original-reference mount, user masters, all 83 A-029 recovery copies,
configured images and shared development tools were preserved. VM disk headroom
114 GiB / available RAM about 2.8 GiB; VPS disk headroom 28 GiB / available RAM
about 5.9 GiB. No deployment, mobile build or merge occurred.


## Filename pairing deployment and redundant-copy removal — November 28, 2026

Owner explicitly authorized server deployment and deletion of the redundant copies.
VPS now runs `filebeans-api:df5115d-filename`, manifest
`sha256:1248d6f7a152538cb2a922a32ae9d4edecd8506982a47592a30f6568df2469c6`,
API SHA-256 `7fed8192dd4a26e83540b7a1feb0c4ceb7ba574ef73f17f13644ad2dd402bc4f`.
The VM-built transfer SHA-256 was
`9b9bca0f61ae624b4b0c5300825848b71ac8409e904573d9a243083c095c7009`.
Pi app 0.1.8 is installed/started, manifest
`sha256:8a0b782713045c539bf74c486e65e95d444d3bed43f981f268e32d26a9d85a5a`,
API SHA-256 `f5aec1333f0b324871d3f500f82761586e734e767e3956c3139cc27e47549845`.
It reuses the 0.1.7 runtime, broker and tools. Four superseded binary-only layers
were validated by their exact tar members and omitted from the prepared OCI image;
current registry is 14 blobs / 117,616,455 bytes, below its 128 MiB packaging cap.
The pinned Caddy manifest route was updated after the initial pull returned 404;
Supervisor update succeeded after the exact manifest was served and verified.
Pi rendering remains disabled, without new video/PDF tools. API limits remain
2 GiB/no swap/128 PIDs; Pi startup confirms 512 MiB/no swap/one CPU/128 processes.
Supervisor is healthy/supported; Pi app used 16,896,000 bytes at 1.39% CPU,
HA Core 829,181,952 bytes at 3.49% CPU. The release-41 media worker is unchanged.

Before restarting Pi, the exact recovery catalog was validated: 83 distinct job
copies, 1,505,441,079 bytes, 59 canonical paths. Every copy size and details record
matched; each canonical master still had its recorded size/timestamp. Only the
83 catalogued files, their details.json files, empty job directories, index and
empty `pics/.filebeans-stage/archive-recovery` root were removed with individual
remove calls. All 59 masters still stat successfully afterward; the visible Pi
inventory remained 749 and recovery-root stat returned missing. No new full-media
hashing or transfer was performed. The nine previously unverified masters remain
accepted as original at the owner's instruction. Archive-link ciphertext remains
`e628005f4682156549021c8de491a78bb397ebd045de6fe5d49a0ba5354107fd`.

Both public APIs respond with their independent server IDs/scopes. VPS has zero
restarts/OOM events. Pi restart locked its protected folders; VPS is still unlocked.
At this restart boundary 174 pending work entries appeared (173 waiting and one
change), with zero pending originals/problems. Deployment drain remains installed
at `/opt/services/filebeans/media-runtime/drain`: no encoder child was running.
Owner Unlock has been requested. Final acceptance must verify the filename guard
retires existing-counterpart waits, remove drain, then confirm quiet queues and
749 masters. Do not declare archive acceptance complete while this remains pending.

Superseded VPS 83342fc image, old Pi manifests/five unreferenced registry blobs,
image transfers and operation-local config copies were removed. Temporary Pi SSH
options were restored, app restarted and task-key authentication confirmed denied;
private control files removed. VM preparation container, exports, SDK/caches and
`.build/archive-filename-deploy` plus both bounded filesystems/backings are absent;
shared builder state restored and worker stopped. VM has 114 GiB free and 3599 MiB
available RAM. Pending live check alone retains the bounded VPS filesystem
`/opt/services/filebeans/.filename-deploy` and backing `.filename-deploy.ext4`,
containing only the 9,228,482-byte prepared read-only status helper plus lost+found.
Remove that helper, mount/backing and drain after successful owner-unlock acceptance.
All feature branches remain unmerged; no mobile build/release was requested or run.


Owner-unlock acceptance completed November 28, 2026: both servers report unlocked
with the shared group unlocked. Deployment drain was removed; all 174 restart-boundary
pending entries cleared through normal processing. Both servers now report zero
pending originals, changes, work and problems. Pi visible media inventory remains
749 and recovery-root stat returns missing. The media worker has only its normal
init/server processes, with no encoder child. The prepared status helper, bounded
VPS `.filename-deploy` mount and `.filename-deploy.ext4` backing were removed;
all exact staging paths and deployment drain checked absent. Deployment and
redundant-copy deletion are finished and verified; no mobile build is needed.


## Source selector and immediate Lock deployed — December 31, 2026

Owner-requested deployment finished and verified. Frontend source 0fac807
(index.php/app.js) and API/broker source dd4a371 are live on VPS and Pi.
Only the FileBeans container was recreated on VPS; the other 14 containers
retain their identities/start times/images/restart counts. Entire FileBeans
HostConfig, mounts, environment, entrypoint and command match the previous runtime.
The frontend remains healthy; deployed selector file hashes match source.

VPS image filebeans-api:dd4a371-immediate-lock has manifest
sha256:3b102c62e8baf6c2e2ebdf5b63204557e9abbc601e90985bdad09b434f5ccffc.
Container ccb73dc3b5a0 started at 16:01:18 UTC, with zero restarts/OOM events.
Live API SHA-256 is a52346345323d2b67a9a76c6638171d9c6459fdd65d30b91125400884ad20f5b;
broker SHA-256 is bba00b7ce5377b1af22f45a971fd0ac30ee2b90d7ee31495c736107a98771dad.
Pi app 0.1.8 was force-repulled through the existing Supervisor connection from
manifest sha256:e6b0767cef118466666a9f68cf7050506bd1df9587cbd5ed5739f2f1815543a8.
Supervisor completed the reinstall; the app started at 16:02:30 UTC and reports
its existing 512 MiB/no-swap/one-CPU/128-process limits. No on-Pi compilation,
new credential, SSH expansion or native app build was used.

Configured VPS/Pi capabilities, sources and root-listing GETs pass (200).
A Lock request through each server returns 200 with both members locked
(244/246 ms respectively); no Unlock or production file mutation was used.
Browser protection routes remain excluded, portal/API/JavaScript require login
(302), and the existing signin.php returns 200. Held-file and reader-lease
behavior was verified with synthetic FUSE/race tests before deployment;
production checks do not simulate active protected transfers or browser codecs.

Both images were built on VM-laptop using bounded deployment and builder
filesystems. An initial VPS readiness probe depended on a Python module absent
from the minimal runtime; that attempt was rolled back, the probe was corrected
to use the existing socket module, and the replacement passed live checks.
The VPS image was streamed into Docker without a retained transfer archive.
The temporary registry stage enforced a 128 MiB write ceiling and was removed.

Superseded VPS d969ca0 image and obsolete Pi manifests/three unreferenced blobs
were removed after reference checks. The current registry has eight blobs totaling
121,374,027 bytes. Prior /opt/services/filebeans/.web-deploy-89594c2 staging and
/opt/vps/caddy/conf/.lock-registry-dd4a371 are absent. VM .build/web-deploy,
.build/web-builder, both 8 GiB backings, loop mounts/device nodes, contexts,
exports, caches, copied tools and the prior storage helper/control file were
removed. Shared builder state restored and worker stopped; VM 111 GiB and VPS
31 GiB free. No disposable artifact, deployment or app build remains pending.


## Web Lock and Unlock deployed — January 1, 2027

Owner-requested deployment of fileBeans afbaaff finished and verified at roughly
13:02 UTC. Published only index.php, app.js, backend.php and style.css under
/opt/services/filebeans/web. All four hashes match source inside the running
PHP frontend; deployed PHP syntax and command allowlist checks pass.

Live PHP forwarding checks return 200 for VPS/Pi sources and root listings.
Empty Unlock requests reach the existing API and return 400 before unlocking;
no recovery key, real Unlock or Lock state change was used. The two POST command
routes are allowed; protection status/inventory/event routes remain blocked.
Anonymous Lock/Unlock requests and portal/API/JavaScript access require website
login (302), while signin.php returns 200. Dialog clearing, concurrency and
ordinary playback were verified with the extended local fixtures before rollout;
no authenticated-browser or real-key production acceptance was performed.

All 15 container IDs/start times/images/restart counts/OOM states are unchanged;
frontend healthy. No API/Pi image build, container restart, configuration change
or native app build. Four source files were streamed in memory (256 KiB payload
ceiling), installed atomically with in-memory rollback handling, and verified.
Exact /opt/services/filebeans/web/.{index.php,app.js,backend.php,style.css}.afbaaff.tmp
paths are absent; no transfer archive, script, on-disk rollback or VM scratch
retained. VM 111 GiB/VPS 31 GiB free. No deployment or app build remains pending.
