export const namespace = "urn:x-cast:com.filebeans.media";
export const privacyTimeout = 10 * 60 * 1000;

// A single conditional deadline, never an idle interval or network poll.
export class PrivacyDeadline {
  constructor(clear, schedule = (fn, delay) => setTimeout(fn, delay), cancel = id => clearTimeout(id)) {
    this.clear = clear; this.schedule = schedule; this.cancel = cancel;
    this.timer = null; this.playing = false; this.active = false;
  }
  arm() {
    this.disarm();
    if (this.active && !this.playing) this.timer = this.schedule(() => {
      this.timer = null; this.clear("timeout");
    }, privacyTimeout);
  }
  loaded(playing = false) { this.active = true; this.playing = playing; this.arm(); }
  playback(playing) {
    if (!this.active || this.playing === playing) return;
    this.playing = playing; this.arm();
  }
  manual() { this.arm(); }
  disarm() { if (this.timer !== null) this.cancel(this.timer); this.timer = null; }
  stop() { this.active = false; this.disarm(); }
}

// Only a loaded protected cast owns this timer and request.
export class ProtectedActivity {
  constructor(pulse, denied, schedule = (fn, delay) => setTimeout(fn, delay), cancel = id => clearTimeout(id)) {
    this.pulse = pulse; this.denied = denied; this.schedule = schedule; this.cancel = cancel;
    this.timer = null; this.timeout = null; this.controller = null; this.url = null; this.generation = 0;
  }
  start(url) {
    this.stop();
    if (!url) return;
    this.url = url;
    const run = this.generation;
    this.timer = this.schedule(() => { this.timer = null; void this.tick(run); }, 60000);
  }
  async tick(run) {
    if (run !== this.generation || !this.url) return;
    const controller = this.controller = new AbortController();
    const timeout = this.timeout = this.schedule(() => controller.abort(), 5000);
    try {
      const response = await this.pulse(this.url, controller.signal);
      if (run === this.generation && [401,403,404,409,410].includes(response.status)) {
        this.stop(); this.denied(); return;
      }
    } catch {} finally {
      this.cancel(timeout);
      if (this.timeout === timeout) this.timeout = null;
      if (run === this.generation) {
        this.controller = null;
        this.timer = this.schedule(() => { this.timer = null; void this.tick(run); }, 60000);
      }
    }
  }
  stop() {
    ++this.generation; this.url = null;
    if (this.timer !== null) this.cancel(this.timer);
    this.timer = null;
    if (this.timeout !== null) this.cancel(this.timeout);
    this.timeout = null;
    this.controller?.abort(); this.controller = null;
  }
}

export function permittedURL(value, origin, kind, basePath = "/") {
  try {
    const url = new URL(value);
    return url.origin === origin && !url.search && !url.hash &&
      new RegExp(`^/cast/${kind}/[a-f0-9]{32}/[a-f0-9]{32}$`).test(url.pathname.slice(basePath.length - 1)) && url.pathname.startsWith(basePath);
  } catch { return false; }
}

export async function clearPresentation(view, manager, photo) {
  // Cover first: do not wait for media teardown or network operations.
  view.style.display = "flex";
  photo.style.display = "none";
  photo.onload = photo.onerror = null;
  photo.removeAttribute("src");
  manager.stop();
}

if (typeof cast !== "undefined" && typeof document !== "undefined") {
  const basePath = new URL("../../", location.href).pathname;
  const context = cast.framework.CastReceiverContext.getInstance();
  const manager = context.getPlayerManager();
  const privacy = document.getElementById("privacy");
  const photo = document.getElementById("photo");
  const player = document.querySelector("cast-media-player");
  let owner = null, current = null, generation = 0, exiting = false, loading = false;
  let clearing = false, exitAfterClear = false;
  const clearRequests = [];
  const deadline = new PrivacyDeadline(reason => void clear(reason));
  const activity = new ProtectedActivity(
    (url, signal) => fetch(url, {method:"POST", cache:"no-store", signal}),
    () => void clear("unavailable"));
  globalThis.addEventListener?.("pagehide", () => activity.stop());
  const send = data => {
    if (owner) { try { context.sendCustomMessage(namespace, owner, data); } catch {} }
  };
  const revoke = url => {
    if (url) void fetch(url, {method:"DELETE", cache:"no-store", keepalive:true,
      signal:AbortSignal.timeout(5000)}).catch(() => {});
  };
  async function clear(reason, requestId = null, keepSession = false) {
    if (exiting) return;
    clearRequests.push({reason, requestId});
    if (clearing) { exitAfterClear ||= !keepSession; return; }
    clearing = true; exitAfterClear = !keepSession;
    ++generation; loading = false;
    deadline.stop(); activity.stop();
    const previous = current; current = null;
    await clearPresentation(privacy, manager, photo);
    player.style.display = "none";
    revoke(previous?.revokeUrl);
    // Acknowledge after the bundled icon is decoded and a paint is possible.
    // This is receiver acknowledgment, never proof of the physical panel state.
    try { await privacy.querySelector("img").decode(); } catch {
      exiting = true; clearing = false; clearRequests.length = 0;
      send({type:"clearFailed", requestId}); context.stop(); return;
    }
    await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
    const sessionKept = !exitAfterClear;
    exiting = !sessionKept; clearing = false;
    for (const request of clearRequests.splice(0)) send({type:"cleared", ...request, sessionKept});
    if (!sessionKept) setTimeout(() => context.stop(), 2000);
  }
  function status() {
    if (!current || current.kind === "image" || exiting) return;
    const state = manager.getPlayerState();
    deadline.playback(state === cast.framework.messages.PlayerState.PLAYING);
    send({type:"status", playing:state === cast.framework.messages.PlayerState.PLAYING,
      position:manager.getCurrentTimeSec(), duration:manager.getDurationSec(),
      volume:context.getSystemVolume()?.level ?? 1});
  }
  // Reject system/relaunch LOADs. Only an explicit, validated app command may load.
  manager.setMessageInterceptor(cast.framework.messages.MessageType.LOAD, request => {
    if (!loading || !current || request.media?.contentId !== current.url || exiting) return null;
    return request;
  });
  // CAF normalizes NEXT/PREV to QUEUE_UPDATE (jump +/-1). Registering those
  // aliases directly throws before context.start() can complete startup.
  for (const name of ["PRELOAD","QUEUE_LOAD","QUEUE_INSERT","QUEUE_UPDATE","QUEUE_REORDER"]) {
    const type = cast.framework.messages.MessageType[name];
    if (type) manager.setMessageInterceptor(type, () => null);
  }
  for (const event of [cast.framework.events.EventType.PLAYER_LOAD_COMPLETE,
    cast.framework.events.EventType.PLAYING, cast.framework.events.EventType.PAUSE,
    cast.framework.events.EventType.TIME_UPDATE, cast.framework.events.EventType.BUFFERING].filter(Boolean)) manager.addEventListener(event, status);
  manager.addEventListener(cast.framework.events.EventType.MEDIA_FINISHED, () => {
    if (current && current.kind !== "image" && !loading) void clear("finished", null, true);
  });
  manager.addEventListener(cast.framework.events.EventType.ERROR, () => {
    if (current) { send({type:"error", message:"Unable to play this format"}); void clear("error"); }
  });
  context.addEventListener(cast.framework.system.EventType.SYSTEM_VOLUME_CHANGED, status);
  context.addEventListener(cast.framework.system.EventType.STANDBY_CHANGED, event => {
    if (event.isStandby && current) void clear("standby");
  });
  context.addEventListener(cast.framework.system.EventType.VISIBILITY_CHANGED, event => {
    if (!event.isVisible && current) void clear("hidden");
  });
  context.addCustomMessageListener(namespace, async event => {
    let message = event.data;
    if (typeof message === "string") { try { message = JSON.parse(message); } catch { return; } }
    if (!message || exiting || (owner && owner !== event.senderId)) return;
    if (message.type === "clear") { owner ??= event.senderId; void clear("stopped", message.requestId, message.keepSession === true); return; }
    if (clearing) return;
    if (message.type === "load") {
      if (!permittedURL(message.url, location.origin, "media", basePath) ||
          !permittedURL(message.revokeUrl, location.origin, "session", basePath)) return;
      if (message.activityUrl !== undefined && message.activityUrl !== message.revokeUrl + "/activity") return;
      const url = new URL(message.url), revocation = new URL(message.revokeUrl);
      if (url.pathname.replace("/cast/media/", "/cast/session/") !== revocation.pathname) return;
      if (!["image", "audio", "video"].includes(message.kind)) return;
      owner = event.senderId;
      const run = ++generation;
      const previous = current;
      activity.stop();
      current = {url:message.url, revokeUrl:message.revokeUrl, kind:message.kind, activityUrl:message.activityUrl};
      loading = true;
      await clearPresentation(privacy, manager, photo);
      if (generation !== run || exiting || clearing) return;
      if (previous?.url !== current.url) revoke(previous?.revokeUrl);
      player.style.display = "none";
      if (message.kind !== "image" || previous?.kind !== "image" || message.manual !== false) deadline.loaded(false);
      if (message.kind === "image") {
        photo.onload = () => {
          if (generation !== run || exiting) return;
          loading = false; photo.style.display = "block"; privacy.style.display = "none";
          activity.start(current.activityUrl);
          send({type:"loaded", requestId:message.requestId});
        };
        photo.onerror = () => {
          if (generation !== run || exiting) return;
          send({type:"error",message:"Unable to show image"}); void clear("error");
        };
        photo.src = message.url;
      } else {
        if (!/^audio\/|^video\//.test(message.contentType) || !context.canDisplayType(message.contentType)) {
          send({type:"error",message:"Unable to play this format"}); void clear("error"); return;
        }
        const request = new cast.framework.messages.LoadRequestData();
        request.media = new cast.framework.messages.MediaInformation();
        request.media.contentId = message.url; request.media.contentType = message.contentType;
        request.media.streamType = cast.framework.messages.StreamType.BUFFERED;
        request.media.metadata = {type:0,title:"fileBeans",images:[{url:new URL("icon.png",location.href).href}]};
        request.currentTime = Math.max(0,Number(message.position) || 0); request.autoplay = true;
        try {
          await manager.load(request);
          if (generation !== run || exiting) return;
          loading = false; player.style.display = "block"; privacy.style.display = "none";
          activity.start(current.activityUrl);
          send({type:"loaded",requestId:message.requestId}); status();
        } catch {
          if (generation !== run || exiting) return;
          send({type:"error",message:"Unable to play this format"}); void clear("error");
        }
      }
      return;
    }
    if (!current) return;
    if (message.type === "manual") { deadline.manual(); return; }
    if (current.kind === "image") return;
    if (message.type === "play") manager.play();
    else if (message.type === "pause") manager.pause();
    else if (message.type === "seek" && Number.isFinite(message.position)) manager.seek(Math.max(0,message.position));
    else return;
    deadline.manual();
  });
  context.start({customNamespaces:{[namespace]:cast.framework.system.MessageType.JSON},disableIdleTimeout:true});
}
