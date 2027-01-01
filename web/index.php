<?php
declare(strict_types=1);
require_once __DIR__.'/backend.php';
vpsRequireUser();
header('Cache-Control: private, no-store');
header('Content-Type: text/html; charset=utf-8');
header('Referrer-Policy: no-referrer');
?>
<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow"><meta name="csrf-token" content="<?=htmlspecialchars(vpsCsrf(), ENT_QUOTES)?>">
<title>fileBeans</title><link rel="stylesheet" href="style.css"></head>
<body><header><a href="/" class="brand">fileBeans</a><label for="source">Source</label><select id="source"><option value="pi">Pi</option><option value="vps" selected>VPS</option><option value="drive">Drive</option></select><button id="refresh">Refresh</button><button id="lock">Lock</button><button id="unlock">Unlock</button><button id="transfers">Transfers</button></header>
<main><nav id="breadcrumbs" aria-label="Folders"></nav>
<div class="toolbar"><input id="filter" type="search" placeholder="Search folder" aria-label="Search folder">
<select id="sort" aria-label="Sort"><option value="name">Name</option><option value="newest">Newest</option><option value="oldest">Oldest</option></select>
<button id="view" aria-label="Switch view">Grid</button><button id="new-folder">New folder</button><button id="upload">Upload</button><input id="files" type="file" multiple hidden>
</div>
<div id="selection" class="toolbar" hidden><span id="selected-count"></span><button id="download">Download</button><button id="rename">Rename</button><button id="copy">Copy</button><button id="move">Move</button><button id="delete">Delete</button><button id="restore" hidden>Restore</button><button id="purge" hidden>Delete permanently</button><button id="clear-selection">Clear</button></div>
<p id="status" role="status"></p><p id="error" role="alert" hidden></p><button id="retry-upload" hidden>Resume upload</button>
<div id="listing" class="list" aria-label="Files"></div><button id="more" hidden>More</button>
<nav id="special-folders" class="special-folders" aria-label="Special folders" hidden><button id="trash"><span aria-hidden="true">🗑</span> Trash</button></nav>
<section id="jobs" hidden><h2>Transfers</h2><div id="job-list"></div></section>
</main>
<dialog id="preview"><div class="dialog-head"><strong id="preview-name"></strong><button id="close-preview">Close</button></div><div id="media"></div><p id="media-error" role="status"></p><a id="media-download">Download</a></dialog>
<dialog id="destination"><h2 id="destination-title"></h2><select id="destination-source" aria-label="Destination source"></select><nav id="destination-breadcrumbs" aria-label="Destination folders"></nav><div id="destination-list"></div><p id="destination-error" role="alert"></p><div class="toolbar"><button id="destination-cancel">Cancel</button><button id="destination-confirm">Choose folder</button></div></dialog>
<dialog id="unlock-dialog" aria-labelledby="unlock-title"><form id="unlock-form" autocomplete="off"><h2 id="unlock-title">Unlock</h2><label for="unlock-key">Recovery code</label><input id="unlock-key" type="password" autocomplete="off" autocapitalize="off" spellcheck="false" required autofocus><div class="toolbar"><button id="unlock-cancel" type="button">Cancel</button><button type="submit">Unlock</button></div></form></dialog>
<script type="module" src="app.js"></script></body></html>
