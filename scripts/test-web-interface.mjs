// Exercise the PHP client browser handlers against existing API contracts.
// No protection inventory, notification endpoint or production service is used.
import assert from 'node:assert/strict';
import {createServer} from 'node:http';

class Element extends EventTarget {
  constructor(tag = 'div') { super(); this.tagName = tag; this.children = []; this.value = ''; this.hidden = false; this.disabled = false; this.textContent = ''; this.open = false; this._classes = new Set(); }
  get classList() { return {toggle: (name, force) => { const on = force ?? !this._classes.has(name); on ? this._classes.add(name) : this._classes.delete(name); return on; }}; }
  append(...children) { for (const child of children) { child.parent = this; this.children.push(child); } }
  prepend(...children) { for (const child of children) child.parent = this; this.children.unshift(...children); }
  replaceChildren(...children) { this.children = []; this.append(...children); }
  replaceWith(element) { if (this.parent) { element.parent = this.parent; this.parent.children.splice(this.parent.children.indexOf(this), 1, element); this.parent = null; } }
  remove() { if (this.parent) this.parent.children.splice(this.parent.children.indexOf(this), 1); }
  setAttribute(name, value) { this[name] = value; }
  removeAttribute(name) { delete this[name]; }
  get options() { return this.children; }
  get selectedOptions() { return this.children.filter(child => child.value === this.value); }
  add(option) { this.append(option); if (this.children.length === 1) this.value = option.value; }
  cloneNode() { return new globalThis.Option(this.textContent, this.value); }
  click() { if (!this.disabled) return this.onclick ? this.onclick() : this.parent?.click(); }
  showModal() { this.open = true; }
  close() { this.open = false; this.dispatchEvent(new Event('close')); }
  querySelectorAll(selector) { return this.children.flatMap(child => [...(selector.split(',').includes(child.tagName) ? [child] : []), ...child.querySelectorAll(selector)]); }
}
class Media extends Element {
  constructor(tag) { super(tag); this.paused = true; this.ended = false; this.currentTime = 0; }
  pause() { this.paused = true; }
  load() {}
}
class Video extends Media { constructor() { super('video'); } }
const elements = new Map();
const element = id => { if (!elements.has(id)) elements.set(id, new Element()); return elements.get(id); };
const document = new EventTarget();
document.getElementById = id => { assert.ok(!['server', 'destination-server'].includes(id), 'removed server selector was used'); return element(id); };
document.createElement = tag => tag === 'video' ? new Video() : tag === 'audio' ? new Media(tag) : new Element(tag);
document.querySelector = () => ({content: 'fixture-csrf'});
document.body = new Element('body'); document.hidden = false;
globalThis.document = document;
globalThis.window = new EventTarget(); window.open = () => {};
globalThis.HTMLMediaElement = Media; globalThis.HTMLVideoElement = Video;
globalThis.Option = class extends Element { constructor(label, value) { super('option'); this.textContent = label; this.value = value; } };
const saved = [];
globalThis.localStorage = {getItem: () => null, setItem: (...entry) => saved.push(entry)};
let promptValue = ''; globalThis.prompt = () => promptValue; globalThis.confirm = () => true;
element('source').add(new Option('Pi', 'pi')); element('source').add(new Option('VPS', 'vps')); element('source').add(new Option('Drive', 'drive')); element('source').value = 'vps';
element('sort').value = 'name'; element('jobs').hidden = true;

const requests = [];
let locked = true, folderName = 'Docs', uploaded = false, writeAccess = true;
const uploads = new Map();
let interruptUpload = false;
let deletionGate = null;
let unlockGate = null, protectionFailure = 0;
const recoveryCode = 'FBK1:synthetic-web-fixture-code';
const server = createServer(async (req, res) => {
  const url = new URL(req.url, 'http://fixture');
  assert.equal(url.pathname, '/filebeans/api.php', 'client requested a new endpoint');
  const chunks = []; for await (const chunk of req) chunks.push(chunk);
  const body = Buffer.concat(chunks); const route = url.searchParams.get('route');
  requests.push({route, method: req.method, server: url.searchParams.get('server'), query: url.searchParams, headers: req.headers, body});
  const json = value => { res.writeHead(200, {'Content-Type': 'application/json'}); res.end(JSON.stringify(value)); };
  if (['/protection/lock', '/protection/unlock'].includes(route)) {
    assert.equal(req.method, 'POST');
    assert.equal(req.headers['x-csrf-token'], 'fixture-csrf');
    assert.ok(req.headers['idempotency-key']);
    assert.equal(url.searchParams.has('key'), false);
    const fail = status => { res.writeHead(status, {'Content-Type': 'application/json'}); res.end(JSON.stringify({error: `Fixture failure ${recoveryCode}`})); };
    if (protectionFailure) { const status = protectionFailure; protectionFailure = 0; fail(status); return; }
    if (route === '/protection/unlock') {
      assert.deepEqual(JSON.parse(body), {key: recoveryCode});
      if (unlockGate) {
        const gate = unlockGate; gate.called = true; await gate.wait; unlockGate = null;
        if (gate.locked) { fail(409); return; }
      }
      locked = false;
    } else {
      assert.equal(body.length, 0);
      if (unlockGate?.called) unlockGate.locked = true;
      locked = true;
    }
    return json({state: locked ? 'locked' : 'unlocked', groupState: locked ? 'locked' : 'unlocked', members: []});
  }
  if (route === '/fs/sources') return json({scopes: [{name: 'samba', scope: '/', permissions: {view: true, modify: true, create: true, delete: true, download: true}}]});
  if (route === '/capabilities') return json({driveConnected: true, driveWriteAccess: writeAccess, serverId: url.searchParams.get('server')});
  if (route === '/fs/resources') {
    const path = url.searchParams.get('path');
    if (path === '/Private') {
      if (locked) { res.writeHead(409, {'Content-Type': 'application/json'}); res.end(JSON.stringify({error: 'Protected folder is locked'})); return; }
      return json({vault: 'fixture-private-id', children: [{name: 'Secret.wav', path: '/Private/Secret.wav', type: 'audio/wav'}]});
    }
    if (path === '/Docs') return json({children: [{name: 'Trash', path: '/Docs/Trash', type: 'directory'}]});
    return json({children: [{name: folderName, path: '/Docs', type: 'directory'}, {name: 'Trash', path: '/Trash', type: 'directory'}, {name: 'Audio.wav', path: '/Audio.wav', type: 'audio/wav', size: 1000}, {name: 'Unknown.bin', path: '/Unknown.bin', type: 'application/octet-stream'}, {name: 'Video.mp4', path: '/Video.mp4', type: 'video/mp4', hasPreview: true}, {name: 'Photo.jpg', path: '/Photo.jpg', type: 'image/jpeg', hasPreview: true}, ...(!locked ? [{name: 'Private', path: '/Private', type: 'directory'}] : []), ...(uploaded ? [{name: 'Upload.txt', path: '/Upload.txt', type: 'text/plain'}] : [])]});
  }
  if (route === '/fs/folders') { folderName = 'New folder'; return json({}); }
  if (route === '/fs/move') { folderName = JSON.parse(body).to.split('/').pop(); return json({}); }
  if (route === '/jobs') return json(req.method === 'GET' ? [{id: 'abcdef0123456789', state: 'running', request: {operation: 'copy'}, total: 10, done: 5}] : {id: 'abcdef0123456789'});
  if (route === '/trash') {
    if (req.method === 'POST' && deletionGate) {
      const gate = deletionGate; deletionGate = null; gate.called = true; await gate.wait;
    }
    return json(req.method === 'GET' ? [{id: 'trashfixture', name: 'Deleted.txt', state: 'retained'}] : {});
  }
  if (route === '/drive/drives') return json({drives: []});
  if (route === '/drive/files') return json({files: [{id: 'drivefile', name: 'Drive.txt', mimeType: 'text/plain', capabilities: {canRename: true, canCopy: true, canDownload: true, canTrash: true}}]});
  if (route === '/drive/trash') return json({files: [{id: 'deleteddrivefile', name: 'Deleted Drive.txt', mimeType: 'text/plain'}]});
  if (route?.startsWith('/fs/uploads/')) {
    const id = route.split('/')[3];
    if (route.endsWith('/complete')) {
      assert.equal(uploads.get(id).received, uploads.get(id).size);
      uploaded = true; uploads.get(id).completed = true; return json({completed: true});
    }
    if (req.method === 'POST') uploads.set(id, {...JSON.parse(body), received: 0});
    const upload = uploads.get(id);
    if (req.method === 'PUT') {
      if (interruptUpload && upload.received > 0) { interruptUpload = false; res.writeHead(502); res.end(); return; }
      assert.equal(req.headers['content-range'], `bytes ${upload.received}-${upload.received + body.length - 1}/${upload.size}`);
      upload.received += body.length;
    }
    return json(upload);
  }
  // The real endpoint rejects ordinary paths on sources with hidden locked folders.
  if (route === '/datasets/activity') {
    if (locked) { res.writeHead(409, {'Content-Type': 'application/json'}); res.end(JSON.stringify({error: 'Protected folder is locked'})); return; }
    return json({active: true});
  }
  if (route?.startsWith('/trash/') || route === '/drive/mutations' || /^\/jobs\/[^/]+\/(cancel|retry)$/.test(route)) return json({ok: true});
  res.writeHead(404); res.end();
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
globalThis.location = {href: `http://127.0.0.1:${server.address().port}/filebeans/`, assign() { throw new Error('Unexpected sign-in redirect'); }};
const realFetch = globalThis.fetch;
globalThis.fetch = (url, options) => realFetch(new URL(url, location.href), options);
async function settled(predicate, label) {
  for (let i = 0; i < 200; i++) { if (predicate()) return; await new Promise(resolve => setTimeout(resolve, 5)); }
  throw new Error(`Interface did not settle: ${label} (${element('error').textContent})`);
}
function select(name) {
  const row = element('listing').children.find(row => row.children.some(child => child.textContent === name)); assert.ok(row, name);
  const checkbox = row.children[0]; checkbox.checked = true; checkbox.onchange(); return row;
}
function open(name) {
  const row = element('listing').children.find(row => row.children.some(child => child.textContent === name)); assert.ok(row, name);
  return row.children.find(child => child.textContent === name).click();
}
function openIcon(name) {
  const row = element('listing').children.find(row => row.children.some(child => child.textContent === name)); assert.ok(row, name);
  return row.children.find(child => child.className === 'open-icon');
}
function home() { return element('breadcrumbs').children[0].click(); }
function submitUnlock() {
  element('unlock').click(); element('unlock-key').value = recoveryCode;
  let prevented = false;
  const result = element('unlock-form').onsubmit({preventDefault() { prevented = true; }});
  assert.equal(prevented, true);
  assert.equal(element('unlock-key').value, '');
  assert.equal(element('unlock-dialog').open, false);
  return result;
}
try {
  await import('../web/app.js');
  await settled(() => element('listing').children.length === 5, 'initial browsing');
  assert.equal(element('source').value, 'vps');
  assert.deepEqual(element('source').options.map(option => option.textContent), ['Pi', 'VPS', 'Drive']);
  assert.equal(element('special-folders').hidden, false);
  assert.ok(!element('listing').children.some(row => row.children.some(child => child.textContent === 'Trash')));
  const count = requests.length; await new Promise(resolve => setTimeout(resolve, 100)); assert.equal(requests.length, count, 'idle interface issued requests');
  element('unlock').click(); assert.equal(element('unlock-dialog').open, true);
  element('unlock-key').value = recoveryCode; element('unlock-cancel').click();
  assert.equal(element('unlock-key').value, ''); assert.equal(element('unlock-dialog').open, false);
  element('unlock').click(); element('unlock-key').value = recoveryCode;
  element('unlock-dialog').dispatchEvent(new Event('cancel')); element('unlock-dialog').close();
  assert.equal(element('unlock-key').value, '');
  element('unlock').click(); element('unlock-key').value = recoveryCode; element('unlock-dialog').close();
  assert.equal(element('unlock-key').value, '');
  assert.equal(requests.length, count, 'opening or cancelling Unlock made a request');
  for (const status of [400, 503]) {
    protectionFailure = status; await submitUnlock();
    assert.equal(element('unlock-key').value, '');
    assert.equal(element('error').textContent, status === 400 ? 'Invalid request' : 'Server unavailable');
    assert.ok(!element('error').textContent.includes(recoveryCode));
  }
  await element('lock').click(); assert.equal(element('error').textContent, '');
  await openIcon('Docs').children[0].click();
  assert.equal(requests.findLast(request => request.route === '/fs/resources').query.get('path'), '/Docs');
  assert.equal(element('special-folders').hidden, true);
  assert.ok(element('listing').children.some(row => row.children.some(child => child.textContent === 'Trash')), 'ordinary nested Trash folder was hidden');
  select('Trash'); await element('copy').click();
  assert.ok(!element('destination-list').children.some(child => child.textContent === 'Trash'), 'managed Trash was offered as a destination');
  await element('destination-list').children.find(child => child.textContent === 'Docs').click();
  assert.ok(element('destination-list').children.some(child => child.textContent === 'Trash'), 'ordinary nested destination was hidden');
  element('destination-cancel').click(); await home();
  promptValue = 'New folder'; await element('new-folder').click(); assert.ok(requests.some(request => request.route === '/fs/folders'));
  select('New folder'); promptValue = 'Renamed'; await element('rename').click(); assert.equal(folderName, 'Renamed');
  await open('Audio.wav'); assert.equal(element('preview').open, true); const audio = element('media').children.find(child => child.tagName === 'audio'); assert.ok(audio.controls); assert.ok(audio.src.includes('route=%2Ffs%2Fcontent'));
  audio.paused = false; await audio.onplay?.(); audio.currentTime = 61; await audio.ontimeupdate?.(); await audio.onseeked?.();
  await submitUnlock(); assert.equal(locked, false);
  assert.equal(element('preview').open, true);
  await element('lock').click(); assert.equal(locked, true);
  assert.equal(element('preview').open, true, 'locking unrelated folders closed ordinary playback');
  assert.equal(audio.paused, false);
  assert.ok(!requests.some(request => request.route === '/datasets/activity'));
  element('close-preview').click(); assert.equal(element('preview').open, false); assert.equal(audio.src, undefined);
  await openIcon('Audio.wav').children[0].click(); assert.equal(element('preview').open, true); element('close-preview').click();
  element('view').click();
  const videoIcon = openIcon('Video.mp4'); assert.equal(videoIcon.children[0].tagName, 'img');
  await videoIcon.children[0].click(); assert.ok(element('media').children.some(child => child.tagName === 'video' && child.controls));
  element('close-preview').click();
  const photoIcon = openIcon('Photo.jpg'); photoIcon.children[0].onerror();
  assert.equal(photoIcon.children[0].tagName, 'span');
  await photoIcon.children[0].click(); assert.ok(element('media').children.some(child => child.tagName === 'img'));
  assert.equal(element('selection').hidden, true, 'opening an icon changed selection');
  element('close-preview').click(); element('view').click();
  await open('Unknown.bin'); assert.ok(element('media-download').href.includes('download=1')); element('close-preview').click();
  element('files').files = [new File(['data'], 'Upload.txt')]; await element('files').onchange(); assert.equal(uploaded, true);
  interruptUpload = true;
  element('files').files = [new File([new Uint8Array(4 * 1024 * 1024 + 17)], 'Large.bin')];
  await element('files').onchange();
  assert.equal(element('retry-upload').hidden, false);
  await element('retry-upload').click();
  const largeUpload = [...uploads.values()].find(upload => upload.size > 4 * 1024 * 1024);
  assert.equal(largeUpload.received, largeUpload.size);
  assert.equal(largeUpload.completed, true);
  assert.equal(element('error').textContent, '');
  select('Upload.txt'); await element('copy').click(); await settled(() => element('destination-confirm').disabled === false, 'copy destination'); await element('destination-confirm').click();
  assert.ok(requests.some(request => request.route === '/jobs' && request.method === 'POST')); assert.equal(element('job-list').children.length, 1);
  await element('trash').click();
  assert.equal(requests.findLast(request => request.route === '/trash').query.get('source'), 'samba');
  assert.equal(element('special-folders').hidden, true);
  assert.equal(element('breadcrumbs').children.at(-1).textContent, ' / Trash');
  select('Deleted.txt'); assert.equal(element('rename').hidden, true); assert.equal(element('restore').hidden, false);
  await element('restore').click(); assert.ok(requests.some(request => request.route === '/trash/trashfixture/restore'));
  await home();
  element('source').value = 'drive'; await element('source').onchange();
  assert.equal(element('special-folders').hidden, false);
  await element('trash').click(); assert.ok(requests.some(request => request.route === '/drive/trash')); await home();
  await open('My Drive'); select('Drive.txt'); promptValue = 'Drive renamed'; await element('rename').click(); assert.ok(requests.some(request => request.route === '/drive/mutations' && JSON.parse(request.body).action === 'rename'));
  element('source').value = 'pi'; await element('source').onchange(); assert.ok(requests.some(request => request.server === 'pi' && request.route === '/fs/resources'));
  // A fresh listing alone adds/removes a protected folder as an ordinary row.
  assert.ok(!element('listing').children.some(row => row.children.some(child => child.textContent === 'Private')));
  locked = false;
  await element('refresh').click();
  const privateRow = element('listing').children.find(row => row.children.some(child => child.textContent === 'Private'));
  assert.ok(privateRow);
  assert.ok(!JSON.stringify(privateRow.children.map(child => child.textContent)).match(/unlock|protect|vault/i));
  select('Private');
  await element('copy').click();
  assert.ok(element('destination-list').children.some(child => child.textContent === 'Private'));
  locked = true;
  await element('destination-list').children.find(child => child.textContent === 'Private').click();
  assert.equal(element('destination-breadcrumbs').children.length, 1);
  assert.ok(!element('destination-list').children.some(child => child.textContent === 'Private'));
  assert.equal(element('destination-error').textContent, '');
  locked = false;
  element('destination-cancel').click();
  await open('Private');
  await open('Secret.wav');
  assert.equal(element('preview').open, true);
  locked = true;
  await element('refresh').click();
  assert.equal(element('preview').open, false);
  assert.equal(element('breadcrumbs').children.length, 1);
  assert.ok(!element('listing').children.some(row => row.children.some(child => child.textContent === 'Private')));
  assert.equal(element('error').textContent, '');
  select('Upload.txt');
  await element('copy').click();
  assert.ok(!element('destination-list').children.some(child => child.textContent === 'Private'));
  element('destination-source').value = 'vps'; await element('destination-source').onchange();
  await element('destination-confirm').click();
  const crossServer = requests.findLast(request => request.route === '/jobs' && request.method === 'POST');
  assert.equal(crossServer.server, 'pi');
  assert.equal(JSON.parse(crossServer.body).destination.server, 'vps');
  select('Upload.txt'); await element('move').click(); await element('destination-confirm').click();
  assert.equal(JSON.parse(requests.findLast(request => request.route === '/jobs' && request.method === 'POST').body).operation, 'move');
  select('Upload.txt'); await element('delete').click();
  assert.equal(JSON.parse(requests.findLast(request => request.route === '/trash' && request.method === 'POST').body).path, '/Upload.txt');
  await element('trash').click(); select('Deleted.txt'); await element('purge').click();
  assert.equal(requests.findLast(request => request.route === '/trash/trashfixture/purge').headers['x-confirm-permanent'], 'yes');
  await home();
  select('Upload.txt'); select('Audio.wav');
  const gate = {called: false}; gate.wait = new Promise(resolve => { gate.release = resolve; }); deletionGate = gate;
  const startDelete = requests.length, deleting = element('delete').click();
  await settled(() => gate.called, 'first deletion');
  await element('lock').click();
  assert.equal(requests.findLast(request => request.route === '/protection/lock').server, 'pi', 'Lock did not run while a file operation was pending');
  element('source').value = 'vps'; await element('source').onchange();
  gate.release(); await deleting;
  const deletes = requests.slice(startDelete).filter(request => request.route === '/trash' && request.method === 'POST');
  assert.equal(deletes.length, 2);
  assert.ok(deletes.every(request => request.server === 'pi'), 'changing server redirected a pending deletion');
  writeAccess = false; element('source').value = 'drive'; await element('source').onchange();
  await open('My Drive'); select('Drive.txt');
  assert.equal(requests.findLast(request => request.route === '/drive/files').server, 'vps');
  assert.deepEqual(element('source').options.map(option => option.textContent), ['Pi', 'VPS', 'Drive']);
  assert.equal(element('rename').disabled, true);
  assert.equal(element('upload').disabled, true);
  assert.equal(element('delete').disabled, true);
  for (const choice of ['pi', 'vps', 'drive']) {
    element('source').value = choice; await element('source').onchange();
    await submitUnlock();
    assert.equal(requests.findLast(request => request.route === '/protection/unlock').server, choice === 'pi' ? 'pi' : 'vps');
    await element('lock').click();
    assert.equal(requests.findLast(request => request.route === '/protection/lock').server, choice === 'pi' ? 'pi' : 'vps');
    if (choice !== 'drive') assert.ok(!element('listing').children.some(row => row.children.some(child => child.textContent === 'Private')));
  }
  element('source').value = 'pi'; await element('source').onchange();
  const pending = {called: false}; pending.wait = new Promise(resolve => { pending.release = resolve; }); unlockGate = pending;
  const unlocking = submitUnlock();
  await settled(() => pending.called, 'pending Unlock');
  assert.equal(element('lock').disabled, false);
  await element('lock').click(); assert.equal(pending.locked, true);
  element('source').value = 'drive'; await element('source').onchange();
  pending.release(); await unlocking;
  assert.equal(element('source').value, 'drive', 'late Unlock changed the selected source');
  assert.equal(element('error').textContent, 'Operation unavailable');
  protectionFailure = 503; await element('lock').click();
  assert.equal(element('error').textContent, 'Server unavailable');
  await element('lock').click();
  assert.ok(requests.every(request => !/protection|vault|events/.test(request.route) || (request.method === 'POST' && ['/protection/lock', '/protection/unlock'].includes(request.route))));
  assert.ok(!requests.some(request => request.route === '/datasets/activity'));
  assert.ok(requests.every(request => !request.query.toString().includes(recoveryCode)));
  assert.ok(saved.every(entry => !JSON.stringify(entry).includes(recoveryCode)), 'recovery code was saved');
  const idle = requests.length; await new Promise(resolve => setTimeout(resolve, 100)); assert.equal(requests.length, idle);
  assert.ok(!element('error').textContent.match(/protect|unlock|vault|locked/i));
  element('unlock').click(); element('unlock-key').value = recoveryCode;
  window.dispatchEvent(new Event('pagehide'));
  assert.equal(element('unlock-key').value, ''); assert.equal(element('unlock-dialog').open, false);
  console.log('PHP client: Lock/Unlock dialog, clearing, routing, errors, concurrent operations, ordinary playback and existing file-operation checks passed.');
} finally {
  window.dispatchEvent(new Event('pagehide'));
  server.closeAllConnections(); await new Promise(resolve => server.close(resolve));
}
