# fileBeans PHP client

This directory supplies a PHP client for the existing shared frontend at
`https://joe.coffeybean.com/filebeans/`. PHP runs in the frontend container,
not the FileBeans container. The FileBeans API, container definitions and native
app are unchanged.

The interface has one Source selector with Pi, VPS and Drive. Copy/move uses
the same three destination choices. Pi and VPS route to their existing local
filesystem scopes; Drive uses the existing VPS Drive connection internally.
The default remains VPS. This selector was deployed on December 31, 2026 (source 0fac807).

The client uses the existing VPS/Pi APIs for source and folder browsing,
thumbnails, original-file downloads and media playback, folder creation, rename,
uploads, copy/move jobs and Trash. Connected Google Drive uses the existing Drive
APIs and their permissions. Browser-supported audio, video and images open using
original bytes; other files can be downloaded. No transcoding is added.

Unlocked folders look like ordinary folders; locked folders are absent. The
managed source-root Trash directory is excluded from normal listings and copy/
move destinations. A separate Trash entry at the source root opens the existing
managed Trash view; ordinary nested folders named Trash remain normal folders.
File/folder icons and thumbnails open the same item as its filename. There are
no protection inventories, status notifications or event subscriptions.
The header has Lock and Unlock controls using the existing mobile endpoints.
Unlock accepts the complete FBK1 recovery code in a masked dialog; the field
clears on submission, cancellation, dismissal and page exit. The code is sent
only in the POST body and is not saved by the client. Lock sends its request
without confirmation or waiting for other file or Unlock requests. Both commands
refresh the ordinary listing after completion and use existing request errors.
Pi routes through Pi; VPS and Drive route through VPS. Existing server-side
group synchronization remains authoritative, including when Drive is selected.
An unavailable folder returns to its parent
on the next listing request. Navigation, Refresh and returning to the tab request
current listings; an idle tab sends no polling or heartbeat requests. Transfer
progress updates on Refresh or opening Transfers. Navigation and playback make
no dataset-activity calls, so an unrelated locked protected folder cannot cancel
an ordinary media preview through that endpoint.

PHP reuses the website's current Firebase session and CSRF helpers. Existing API
credentials stay in private frontend configuration and never enter browser code,
storage or media URLs. PHP forwards only the existing routes the client needs,
including original-byte streams with Range and HEAD support. It does not expose
protection status, vault inventory or event APIs. Only the existing
`POST /protection/lock` and `POST /protection/unlock` command routes are added
to the allowlist, with existing login, same-origin and CSRF checks. Existing
API authorization and read-lease behavior remain authoritative.

## Hosting

For an explicitly requested deployment, publish this directory to
`/opt/services/filebeans/web` and apply the shared-frontend
`compose.filebeans.yaml` overlay tracked in `vps_admin`. Add the existing VPS/Pi
API URLs and credentials to the frontend's private `filebeans.json`, following
`config.example.json`. Its private-directory mount supplies
`/run/site-private/filebeans.json`; never put real credentials in Git.

Use `caFile` in a server configuration when its existing connection requires a
private CA; the path must be available inside the PHP frontend. Do not disable
TLS verification. No FileBeans API image, Pi image, mobile build, event route or
new service is required. Deployment is a separate authorized operation.

## Verification

Run through VM development:

```sh
php -l web/backend.php
php -l web/api.php
php -l web/index.php
node --check web/app.js
python3 scripts/test-web-proxy.py
node scripts/test-web-interface.mjs
```

The local tests use disposable auth/API fixtures without production credentials
or storage. They cover PHP forwarding and client interactions, including folder
visibility through ordinary listings without protection notifications. Actual
browser codec playback and live VPS/Pi access remain deployment acceptance checks.

## Deployment status

The PHP client from 6e07d02 was deployed to the shared frontend on December 31,
2026 with the owner's authorization. Public sign-in guards and real VPS/Pi
source/listing access through the PHP gateway pass; a VPS original-file HEAD
and four-byte Range also pass. The active Caddy configuration has no portal event
routes. All running containers were left unchanged. In particular, the existing
FileBeans API was already running image filebeans-api:89594c2-web; this frontend
rollout did not roll back or replace it. Browser playback/codecs remain a manual
acceptance check. See vps_admin/RUNBOOK.md for deployment and cleanup evidence.

A subsequent explicit deployment on December 31 restored the VPS FileBeans
container to its exact pre-portal image, filebeans-api:d969ca0-protected-cast.
The PHP client remained deployed and its gateway source/listing checks still pass;
the rejected browser-events endpoint now returns 404. See docs/RELEASING.md.

## Frontend corrections deployed — December 31, 2026

The separate Trash entry, clickable icons/thumbnails and removal of the playback
activity dependency from 88697ca were deployed at the owner’s request on
December 31, 2026 at 14:50 UTC. All four runtime hashes match the source.
The existing client fixture now rejects activity requests while protected folders
are locked, covering the previously missed playback failure. The gateway also
rejects the unused dataset-activity route. No API/container or native app changes
are included. All 15 containers retained their IDs/start times/images/restart
counts. Live gateway VPS/Pi source, root-listing and Trash checks pass (200);
website login guards remain in place. The frontend is healthy, staging is removed,
and no deployment or app build remains pending for these corrections. Existing
manual-lock behavior was not changed. Real browser codec playback remains manual.


The single Pi/VPS/Drive selector from 0fac807 was deployed on December 31,
2026. Its two runtime hashes match source; existing login guards and both
configured server connections pass. The separate dd4a371 immediate-Lock API/broker
change was deployed to VPS and Pi in the same requested rollout. See
[the release record](../docs/RELEASING.md#source-selector-and-immediate-lock-deployed--december-31-2026).
No deployment or app build remains pending for these changes.


## Web Lock and Unlock — deployed January 1, 2027

Source afbaaff deployed and verified at the owner's request around 13:02 UTC.
Published web/index.php, app.js, backend.php and style.css; all four hashes match
in the running PHP frontend. No deployment remains pending for these controls.
The API/server containers and native app are unchanged; no image or app build is
needed. Syntax checks and the extended gateway/client fixtures pass, including
key clearing, command authentication/CSRF, routing, failures, concurrent Lock,
ordinary playback and continued blocking of status/inventory/event routes.

Live PHP gateway VPS/Pi source/listing reads return 200; empty Unlock requests
forward to the existing API and return 400 before any unlock. Anonymous command
POSTs require website login (302); portal/API/JavaScript guards and signin.php
pass. The two command routes are allowed; status/inventory/event routes remain
blocked. No real key or production Lock/Unlock state change was used for checking.
All 15 containers retained their identities/start times/images/restarts/OOM state;
frontend healthy. No image build or service restart. Atomic installation files
were removed, no archive or on-disk rollback copy retained. See the release record.
