const $ = id => document.getElementById(id);
const csrf = document.querySelector('meta[name="csrf-token"]').content;
const state = {choice: $('source').value, server: '', source: '', path: '/', crumbs: [], entries: [], selected: new Set(), trash: false, page: '', generation: 0, serverGeneration: 0, capabilities: {}, scopes: [], media: null, upload: null};
const folderType = 'application/vnd.google-apps.folder';
const uid = () => crypto.randomUUID();
const isFolder = item => item.type === 'directory';
const join = (parent, name) => `${parent.replace(/\/$/, '')}/${name}`;
const bytes = size => {
  if (!Number.isFinite(Number(size))) return '';
  const units = ['B', 'KB', 'MB', 'GB', 'TB']; let n = Number(size), i = 0;
  while (n >= 1024 && i < units.length - 1) { n /= 1024; i++; }
  return `${i ? n.toFixed(1) : n} ${units[i]}`;
};
function error(message = '') { $('error').textContent = message; $('error').hidden = !message; }
function url(route, query = {}, server = state.server) {
  const result = new URL('api.php', location.href);
  result.search = new URLSearchParams({server, route, ...query});
  return result.href;
}
async function api(route, {server = state.server, method = 'GET', query = {}, data, headers = {}, signal} = {}) {
  const options = {method, headers: {...headers}, signal};
  if (!['GET', 'HEAD'].includes(method)) {
    options.headers['X-CSRF-Token'] = csrf;
    options.headers['Idempotency-Key'] ||= uid();
  }
  if (data !== undefined) {
    options.body = data instanceof Blob ? data : JSON.stringify(data);
    options.headers['Content-Type'] ||= data instanceof Blob ? 'application/octet-stream' : 'application/json';
  }
  const response = await fetch(url(route, query, server), options);
  if (response.redirected) { clearPreview(); location.assign('/signin.php?next=%2Ffilebeans%2F'); throw new Error('Sign in required'); }
  const body = await response.json().catch(() => null);
  if (!response.ok) {
    // File access errors carry no protection details into the interface.
    const message = ({400: 'Invalid request', 401: 'Sign in required', 403: 'Access unavailable', 404: 'File unavailable', 409: 'Operation unavailable', 412: 'File changed', 415: 'Preview unavailable', 502: 'Server unavailable', 503: 'Server unavailable'})[response.status] || `Request failed (${response.status})`;
    throw Object.assign(new Error(message), {status: response.status});
  }
  return body;
}
function run(task) { return Promise.resolve().then(task).catch(e => { if (e.name !== 'AbortError') error(e.message); }); }
function option(select, value, label) { const item = new Option(label, value); select.add(item); }
function button(label, action, parent) { const element = document.createElement('button'); element.textContent = label; element.onclick = () => run(action); parent.append(element); return element; }
function driveItem(item) {
  return {name: item.name, path: item.id, type: item.mimeType === folderType ? 'directory' : item.mimeType, size: Number(item.size || 0), modified: item.modifiedTime, revision: item.version, hasPreview: item.hasThumbnail, capabilities: item.capabilities || {}, webURL: item.webViewLink, original: item};
}
async function sources(server) {
  const [listing, capabilities] = await Promise.all([api('/fs/sources', {server}), api('/capabilities', {server})]);
  const scopes = listing.scopes.map(scope => ({...scope, id: scope.name, label: scope.name}));
  if (capabilities.driveConnected) scopes.push({id: 'drive', label: 'Google Drive', permissions: {view: true, download: true, modify: capabilities.driveWriteAccess, create: capabilities.driveWriteAccess, delete: capabilities.driveWriteAccess}});
  return {scopes, capabilities};
}
function sourceServer(choice) {
  const server = {pi: 'pi', vps: 'vps', drive: 'vps'}[choice];
  if (!server) throw new Error('Source unavailable');
  return server;
}
async function sourceConnection(choice) {
  const server = sourceServer(choice);
  const result = await sources(server);
  const scope = result.scopes.find(scope => choice === 'drive' ? scope.id === 'drive' : scope.id !== 'drive');
  if (!scope) throw new Error('Source unavailable');
  return {...result, server, scope};
}
function sourcePermissions() { return state.scopes.find(scope => scope.id === state.source)?.permissions || {}; }
function withoutManagedTrash(entries, source, scopes) {
  if (source === 'drive') return entries;
  const path = join(scopes.find(scope => scope.id === source)?.scope || '/', 'Trash');
  return entries.filter(item => item.path !== path && !item.path.startsWith(`${path}/`));
}
function selectedItems() { return state.entries.filter(item => state.selected.has(item.path)); }
function updateSelection() {
  const selected = selectedItems(), permissions = sourcePermissions(), drive = state.source === 'drive';
  $('selection').hidden = !selected.length;
  $('selected-count').textContent = `${selected.length} selected`;
  $('rename').disabled = selected.length !== 1 || !permissions.modify || (drive && selected[0]?.capabilities.canRename === false);
  $('copy').disabled = selected.some(item => drive && !isFolder(item) && item.capabilities.canCopy === false);
  $('move').disabled = !permissions.modify;
  $('delete').disabled = !permissions.delete || selected.some(item => drive && item.capabilities.canTrash === false);
  $('download').disabled = selected.some(item => isFolder(item) || (drive && item.capabilities.canDownload === false));
  for (const id of ['rename', 'copy', 'move', 'delete', 'download']) $(id).hidden = state.trash;
  for (const id of ['restore', 'purge']) $(id).hidden = !state.trash;
  $('new-folder').disabled = state.trash || !permissions.create || ['@drive', 'shared'].includes(state.path);
  $('upload').disabled = $('new-folder').disabled;
}
function render() {
  const parent = $('listing'); parent.replaceChildren();
  const needle = $('filter').value.toLocaleLowerCase();
  const entries = state.entries.filter(item => item.name.toLocaleLowerCase().includes(needle)).sort((a, b) => {
    if (isFolder(a) !== isFolder(b)) return isFolder(a) ? -1 : 1;
    if ($('sort').value !== 'name') return ((Date.parse(b.modified) || 0) - (Date.parse(a.modified) || 0)) * ($('sort').value === 'newest' ? 1 : -1);
    return a.name.localeCompare(b.name, undefined, {numeric: true});
  });
  for (const item of entries) {
    const row = document.createElement('div'); row.className = `file${state.selected.has(item.path) ? ' selected' : ''}`;
    const checkbox = document.createElement('input'); checkbox.type = 'checkbox'; checkbox.checked = state.selected.has(item.path); checkbox.setAttribute('aria-label', `Select ${item.name}`);
    checkbox.onchange = () => { checkbox.checked ? state.selected.add(item.path) : state.selected.delete(item.path); row.classList.toggle('selected', checkbox.checked); updateSelection(); };
    row.append(checkbox);
    const openIcon = button('', () => openItem(item), row); openIcon.className = 'open-icon'; openIcon.setAttribute('aria-label', `Open ${item.name}`);
    const icon = document.createElement('span'); icon.className = 'icon'; icon.textContent = isFolder(item) ? '📁' : '📄'; icon.setAttribute('aria-hidden', 'true'); openIcon.append(icon);
    if (item.hasPreview && !state.trash) {
      const image = document.createElement('img'); image.alt = ''; image.loading = 'lazy'; image.src = thumbnailURL(item);
      image.onerror = () => image.replaceWith(icon); icon.replaceWith(image);
    }
    const open = button(item.name, () => openItem(item), row); open.className = 'open';
    const size = document.createElement('small'); size.textContent = isFolder(item) ? '' : bytes(item.size); row.append(size);
    const modified = document.createElement('small'); modified.className = 'modified'; modified.textContent = item.modified ? new Date(item.modified).toLocaleString() : ''; row.append(modified);
    parent.append(row);
  }
  $('status').textContent = `${entries.length} items${state.trash ? ' · Trash' : ''}`;
  $('more').hidden = !state.page;
  const root = state.source === 'drive' ? '@drive' : state.scopes.find(scope => scope.id === state.source)?.scope || '/';
  $('special-folders').hidden = !state.source || state.trash || state.path !== root;
  updateSelection();
}
function breadcrumbs() {
  const parent = $('breadcrumbs'); parent.replaceChildren();
  for (const [index, crumb] of state.crumbs.entries()) button(crumb.name, () => navigate(crumb.path, state.crumbs.slice(0, index + 1)), parent);
  if (state.trash) { const label = document.createElement('span'); label.textContent = ' / Trash'; parent.append(label); }
}
async function loadEntries({more = false} = {}) {
  const generation = ++state.generation;
  error();
  const server = state.server, source = state.source, path = state.path, trash = state.trash;
  let entries, page = '';
  if (trash) {
    if (source === 'drive') {
      const result = await api('/drive/trash', {server, query: {scope: 'all', page: more ? state.page : ''}});
      entries = result.files.map(driveItem); page = result.nextPageToken || '';
    } else {
      const result = await api('/trash', {server, query: {source}});
      entries = result.map(item => ({...item, path: item.id, name: item.name || item.original.split('/').pop(), type: 'trash', original: item}));
    }
  } else if (source === 'drive') {
    if (path === '@drive') {
      entries = [{name: 'My Drive', path: 'root', type: 'directory'}, {name: 'Shared with me', path: 'shared', type: 'directory'}];
      let next = '';
      do { const result = await api('/drive/drives', {server, query: {page: next}}); entries.push(...result.drives.map(item => ({name: item.name, path: item.id, type: 'directory'}))); next = result.nextPageToken || ''; } while (next);
    } else {
      const result = await api('/drive/files', {server, query: {folder: path, page: more ? state.page : ''}});
      entries = result.files.map(driveItem); page = result.nextPageToken || '';
    }
  } else {
    try {
      const result = await api('/fs/resources', {server, query: {source, path}}); entries = withoutManagedTrash(result.children || [], source, state.scopes);
    } catch (e) {
      if (generation !== state.generation) return;
      clearPreview(); state.entries = []; state.selected.clear(); state.page = ''; render();
      // An unavailable location returns to its parent using ordinary listings.
      if ([403, 404, 409].includes(e.status) && state.crumbs.length > 1) {
        const crumbs = state.crumbs.slice(0, -1);
        return navigate(crumbs.at(-1).path, crumbs);
      }
      throw e;
    }
  }
  if (generation !== state.generation) return;
  state.entries = more ? [...state.entries, ...entries] : entries; state.page = page;
  if (!trash && source !== 'drive' && state.media && !entries.some(item => item.path === state.media.path)) clearPreview();
  state.selected = new Set([...state.selected].filter(key => state.entries.some(item => item.path === key)));
  breadcrumbs(); render();
}
async function navigate(path, crumbs) {
  clearPreview(); state.path = path; state.crumbs = crumbs; state.trash = false; state.entries = []; state.selected.clear(); state.page = ''; breadcrumbs(); render();
  await loadEntries();
}
async function changeSource() {
  const generation = ++state.serverGeneration;
  clearPreview(); state.generation++; state.entries = []; state.selected.clear(); state.crumbs = []; state.page = ''; state.source = ''; state.scopes = []; render(); breadcrumbs(); $('job-list').replaceChildren();
  state.choice = $('source').value;
  const result = await sourceConnection(state.choice); if (generation !== state.serverGeneration) return;
  state.server = result.server; state.source = result.scope.id;
  state.scopes = result.scopes; state.capabilities = result.capabilities;
  const root = state.source === 'drive' ? '@drive' : result.scope.scope || '/';
  await navigate(root, [{name: $('source').selectedOptions[0]?.textContent || state.choice, path: root}]);
  if (!$('jobs').hidden) await loadJobs();
}
function closeUnlock() {
  $('unlock-key').value = '';
  $('unlock-dialog').close();
}
async function changeProtection(action, data) {
  error();
  const request = api(`/protection/${action}`, {server: sourceServer($('source').value), method: 'POST', data});
  if (data) data.key = '';
  await request;
  if (state.source) await loadEntries();
}
function thumbnailURL(item) {
  return state.source === 'drive' ? url(`/drive/files/${encodeURIComponent(item.path)}/thumbnail`) : url('/fs/thumbnail', {source: state.source, path: item.path});
}
function contentURL(item, download = false) {
  const query = download ? {download: '1', name: item.name} : {};
  return state.source === 'drive' ? url(`/drive/files/${encodeURIComponent(item.path)}/content`, query) : url('/fs/content', {source: state.source, path: item.path, ...query});
}
function clearPreview() {
  for (const media of $('media').querySelectorAll('video,audio')) { media.pause(); media.removeAttribute('src'); media.load(); }
  $('media').replaceChildren(); $('media-download').removeAttribute('href'); $('preview-name').textContent = ''; $('media-error').textContent = ''; state.media = null;
  if ($('preview').open) $('preview').close();
}
async function openItem(item) {
  if (state.trash) return;
  if (isFolder(item)) return navigate(item.path, [...state.crumbs, {name: item.name, path: item.path}]);
  if (state.source === 'drive' && item.type?.startsWith('application/vnd.google-apps.')) { if (item.webURL) window.open(item.webURL, '_blank', 'noopener'); return; }
  clearPreview();
  const context = {server: state.server, source: state.source, path: item.path};
  state.media = context;
  $('preview-name').textContent = item.name; $('media-download').href = contentURL(item, true);
  let media;
  if (item.type?.startsWith('video/')) media = document.createElement('video');
  else if (item.type?.startsWith('audio/')) media = document.createElement('audio');
  else if (item.type?.startsWith('image/')) media = document.createElement('img');
  if (media) {
    media.src = contentURL(item);
    media.onerror = () => { $('media-error').textContent = 'This browser could not open the file. Download'; };
    if (media instanceof HTMLMediaElement) {
      media.controls = true; media.preload = 'metadata';
      if (media instanceof HTMLVideoElement) media.playsInline = true;
      const speed = document.createElement('select'); speed.setAttribute('aria-label', 'Playback speed');
      for (const rate of [.5, .75, 1, 1.25, 1.5, 2]) option(speed, String(rate), `${rate}×`);
      speed.value = '1'; speed.onchange = () => { media.playbackRate = Number(speed.value); }; $('media').append(speed);
    } else media.alt = item.name;
    $('media').prepend(media);
  } else $('media-error').textContent = 'Download';
  $('preview').showModal();
}
async function driveMutation(action, item = {}, extra = {}, server = state.server) {
  const id = uid();
  return api('/drive/mutations', {server, method: 'POST', headers: {'Idempotency-Key': id, ...(['purge', 'empty'].includes(action) ? {'X-Confirm-Permanent': 'yes'} : {})}, data: {id, action, fileId: item.path, version: item.revision, ...extra}});
}
async function newFolder() {
  const name = prompt('New folder'); if (!name) return;
  if (state.source === 'drive') await driveMutation('folder', {}, {name, parent: state.path});
  else await api('/fs/folders', {method: 'POST', query: {source: state.source, path: join(state.path, name)}});
  await loadEntries();
}
async function rename() {
  const [item] = selectedItems(); if (!item) return;
  const name = prompt('Rename', item.name); if (!name || name === item.name) return;
  if (state.source === 'drive') await driveMutation('rename', item, {name});
  else await api('/fs/move', {method: 'POST', data: {source: state.source, from: item.path, to: join(state.path, name)}});
  state.selected.clear(); await loadEntries();
}
async function removeSelected(action) {
  const items = selectedItems(); if (!items.length) return;
  const {server, source, path} = state;
  if ((action === 'delete' || action === 'purge') && !confirm(action === 'purge' ? 'Delete permanently?' : 'Move to Trash?')) return;
  for (const item of items) {
    if (source === 'drive') await driveMutation(action === 'delete' ? 'trash' : action, item, {}, server);
    else if (action === 'delete') await api('/trash', {server, method: 'POST', data: {source, path: item.path}});
    else await api(`/trash/${encodeURIComponent(item.path)}/${action}`, {server, method: 'POST', headers: action === 'purge' ? {'X-Confirm-Permanent': 'yes'} : {}});
  }
  if (server === state.server && source === state.source && path === state.path) { state.selected.clear(); await loadEntries(); }
}
let destination = null;
async function transfer(operation) {
  destination = {operation, items: selectedItems(), originServer: state.server, originSource: state.source, server: state.server, source: state.source, path: state.source === 'drive' ? 'root' : '/', crumbs: [], generation: 0};
  if (!destination.items.length) return;
  $('destination-title').textContent = operation === 'move' ? 'Move to' : 'Copy to';
  $('destination-source').replaceChildren(...[...$('source').options].map(item => item.cloneNode(true)));
  $('destination-source').value = state.choice;
  $('destination').showModal(); await destinationSource();
}
async function destinationSource() {
  const d = destination; if (!d) return;
  const generation = ++d.generation;
  d.source = '';
  $('destination-confirm').disabled = true; $('destination-error').textContent = ''; $('destination-list').replaceChildren(); $('destination-breadcrumbs').replaceChildren();
  try {
    const result = await sourceConnection($('destination-source').value);
    if (d !== destination || generation !== d.generation) return;
    if (!result.scope.permissions.create) throw new Error('No writable sources');
    d.server = result.server; d.source = result.scope.id; d.scopes = result.scopes; d.capabilities = result.capabilities;
    d.path = d.source === 'drive' ? 'root' : result.scope.scope || '/'; d.crumbs = [{name: $('destination-source').selectedOptions[0]?.textContent || '/', path: d.path}];
    await destinationFolders();
  } catch (e) { if (d === destination && generation === d.generation) $('destination-error').textContent = e.message; }
}
async function destinationFolders() {
  const d = destination; if (!d) return;
  const generation = ++d.generation;
  $('destination-error').textContent = ''; $('destination-list').replaceChildren(); $('destination-confirm').disabled = true;
  try {
    let entries;
    if (!d.source) throw new Error('No writable sources');
    if (d.source === 'drive') {
      entries = []; let page = '';
      do { const result = await api('/drive/files', {server: d.server, query: {folder: d.path, page}}); entries.push(...result.files.map(driveItem)); page = result.nextPageToken || ''; } while (page);
    } else entries = withoutManagedTrash((await api('/fs/resources', {server: d.server, query: {source: d.source, path: d.path}})).children || [], d.source, d.scopes);
    if (destination !== d || generation !== d.generation) return;
    const nav = $('destination-breadcrumbs'); nav.replaceChildren();
    for (const [index, crumb] of d.crumbs.entries()) button(crumb.name, async () => { d.path = crumb.path; d.crumbs = d.crumbs.slice(0, index + 1); await destinationFolders(); }, nav);
    for (const item of entries.filter(isFolder)) button(item.name, async () => { d.path = item.path; d.crumbs.push({name: item.name, path: item.path}); await destinationFolders(); }, $('destination-list'));
    $('destination-confirm').disabled = false;
  } catch (e) {
    if (destination !== d || generation !== d.generation) return;
    $('destination-confirm').disabled = true; $('destination-list').replaceChildren();
    if ([403, 404, 409].includes(e.status) && d.source !== 'drive' && d.crumbs.length > 1) {
      d.crumbs.pop(); d.path = d.crumbs.at(-1).path;
      return destinationFolders();
    }
    $('destination-error').textContent = e.message;
  }
}
async function confirmDestination() {
  const d = destination; if (!d) return;
  $('destination-confirm').disabled = true;
  try {
    if (d.operation === 'move' && d.originSource === 'drive' && d.source === 'drive' && d.originServer === d.server) {
      for (const item of d.items) await driveMutation('move', item, {parent: d.path}, d.server);
    } else {
      const target = {source: d.source, path: d.path};
      if (d.server !== d.originServer) target.server = d.capabilities.serverId;
      await api('/jobs', {server: d.originServer, method: 'POST', data: {operation: d.operation, items: d.items.map(item => ({source: d.originSource, path: item.path})), destination: target}});
    }
    $('destination').close(); destination = null; state.selected.clear(); $('jobs').hidden = false; await Promise.all([loadEntries(), loadJobs()]);
  } catch (e) { $('destination-error').textContent = e.message; $('destination-confirm').disabled = false; }
}
async function loadJobs() {
  const server = state.server;
  const jobs = await api('/jobs', {server}); if (server !== state.server) return;
  const parent = $('job-list'); parent.replaceChildren();
  for (const job of jobs.toReversed()) {
    const row = document.createElement('div'); row.className = 'job';
    const text = document.createElement('div'); text.textContent = `${job.request?.operation === 'move' ? 'Move' : 'Copy'} · ${job.state}`; row.append(text);
    const progress = document.createElement('progress'); progress.max = job.total || 1; progress.value = job.done || 0; row.append(progress);
    const detail = document.createElement('p'); detail.textContent = job.error ? 'Transfer failed' : `${bytes(job.done)} / ${bytes(job.total)}${job.speed ? ` · ${bytes(job.speed)}/s` : ''}`; row.append(detail);
    if (['queued', 'running', 'retrying', 'copying'].includes(job.state) && job.canCancel !== false) button('Cancel', async () => { await api(`/jobs/${job.id}/cancel`, {method: 'POST'}); await loadJobs(); }, row);
    if (['failed', 'cancelled', 'error'].includes(job.state)) button('Retry', async () => { await api(`/jobs/${job.id}/retry`, {method: 'POST'}); await loadJobs(); }, row);
    parent.append(row);
  }
  if (!jobs.length) parent.textContent = 'No transfers';
}
async function uploadFiles(files) {
  if (state.upload || !files.length) return;
  state.upload = {files: [...files], index: 0, session: null, server: state.server, source: state.source, path: state.path};
  await resumeUpload();
}
async function resumeUpload() {
  const upload = state.upload; if (!upload || upload.busy) return;
  upload.busy = true; $('retry-upload').hidden = true; error();
  try {
    while (upload.index < upload.files.length) {
      const file = upload.files[upload.index], drive = upload.source === 'drive';
      const query = drive ? {} : {source: upload.source, path: join(upload.path, file.name)};
      if (!upload.session) {
        upload.key ||= uid(); upload.localID ||= uid();
        const session = await api(drive ? '/drive/uploads' : `/fs/uploads/${upload.localID}`, {server: upload.server, method: 'POST', query, headers: {'Idempotency-Key': upload.key}, data: drive ? {name: file.name, parent: upload.path, size: file.size} : {size: file.size}});
        upload.session = {id: drive ? session.id : upload.localID, received: session.received};
      } else {
        const session = await api(`${drive ? '/drive' : '/fs'}/uploads/${upload.session.id}`, {server: upload.server, query}); upload.session.received = session.received;
      }
      while (upload.session.received < file.size) {
        const offset = upload.session.received, end = Math.min(offset + 4 * 1024 * 1024, file.size);
        const session = await api(`${drive ? '/drive' : '/fs'}/uploads/${upload.session.id}`, {server: upload.server, method: 'PUT', query, headers: {'Content-Range': `bytes ${offset}-${end - 1}/${file.size}`}, data: file.slice(offset, end)});
        upload.session.received = session.received;
        $('status').textContent = `${file.name} · ${Math.round(100 * session.received / file.size)}%`;
      }
      if (!drive) await api(`/fs/uploads/${upload.session.id}/complete`, {server: upload.server, method: 'POST', query});
      upload.index++; upload.session = null; upload.key = null; upload.localID = null;
    }
    state.upload = null; $('files').value = ''; await loadEntries();
    if (!$('jobs').hidden) await loadJobs();
  } catch (e) { $('retry-upload').hidden = false; throw e; }
  finally { upload.busy = false; }
}
$('source').onchange = () => run(changeSource);
$('refresh').onclick = () => run(async () => { await loadEntries(); if (!$('jobs').hidden) await loadJobs(); });
$('lock').onclick = () => run(() => changeProtection('lock'));
$('unlock').onclick = () => { $('unlock-key').value = ''; $('unlock-dialog').showModal(); };
$('unlock-form').onsubmit = event => {
  event.preventDefault();
  const data = {key: $('unlock-key').value};
  closeUnlock();
  return run(() => changeProtection('unlock', data));
};
$('unlock-cancel').onclick = closeUnlock;
for (const event of ['cancel', 'close']) $('unlock-dialog').addEventListener(event, () => { $('unlock-key').value = ''; });
$('filter').oninput = render; $('sort').onchange = () => { localStorage.setItem('filebeans-sort', $('sort').value); render(); };
$('view').onclick = () => { const grid = $('listing').classList.toggle('grid'); $('listing').classList.toggle('list', !grid); $('view').textContent = grid ? 'List' : 'Grid'; localStorage.setItem('filebeans-view', grid ? 'grid' : 'list'); };
$('sort').value = localStorage.getItem('filebeans-sort') || 'name';
if (localStorage.getItem('filebeans-view') === 'grid') $('view').click();
$('new-folder').onclick = () => run(newFolder); $('rename').onclick = () => run(rename);
$('copy').onclick = () => run(() => transfer('copy')); $('move').onclick = () => run(() => transfer('move'));
$('delete').onclick = () => run(() => removeSelected('delete')); $('restore').onclick = () => run(() => removeSelected('restore')); $('purge').onclick = () => run(() => removeSelected('purge'));
$('clear-selection').onclick = () => { state.selected.clear(); render(); };
$('download').onclick = () => { for (const item of selectedItems()) { const link = document.createElement('a'); link.href = contentURL(item, true); link.download = item.name; document.body.append(link); link.click(); link.remove(); } };
$('trash').onclick = () => run(async () => { clearPreview(); state.trash = true; state.selected.clear(); await loadEntries(); });
$('more').onclick = () => run(() => loadEntries({more: true}));
$('upload').onclick = () => $('files').click(); $('files').onchange = () => run(() => uploadFiles($('files').files)); $('retry-upload').onclick = () => run(resumeUpload);
$('transfers').onclick = () => run(async () => { $('jobs').hidden = !$('jobs').hidden; if (!$('jobs').hidden) await loadJobs(); });
$('close-preview').onclick = clearPreview; $('preview').addEventListener('cancel', clearPreview);
$('destination-source').onchange = () => run(destinationSource);
$('destination-cancel').onclick = () => { destination = null; $('destination').close(); };
$('destination').addEventListener('cancel', () => { destination = null; }); $('destination-confirm').onclick = () => run(confirmDestination);
document.addEventListener('visibilitychange', () => {
  if (!document.hidden) run(async () => { await loadEntries(); if (!$('jobs').hidden) await loadJobs(); });
});
window.addEventListener('pagehide', () => { clearPreview(); closeUnlock(); });
run(changeSource);
