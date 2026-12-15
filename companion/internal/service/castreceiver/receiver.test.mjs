import {test} from "node:test";
import assert from "node:assert/strict";
import {PrivacyDeadline, ProtectedActivity, privacyTimeout, permittedURL, clearPresentation} from "./receiver.mjs";

test("default timers preserve the browser's global receiver", () => {
  const originalSchedule=globalThis.setTimeout, originalCancel=globalThis.clearTimeout;
  const jobs=new Map();let next=0;
  globalThis.setTimeout=function(fn,ms){
    assert(this==null || this===globalThis,"Browser timers reject a class instance as this");
    jobs.set(++next,{fn,ms});return next;
  };
  globalThis.clearTimeout=function(id){
    assert(this==null || this===globalThis,"Browser timer cancellation rejects a class instance as this");
    jobs.delete(id);
  };
  try {
    const deadline=new PrivacyDeadline(()=>{});
    deadline.loaded();assert.equal(jobs.size,1);assert.equal(jobs.get(deadline.timer).ms,privacyTimeout);
    deadline.stop();assert.equal(jobs.size,0);
    const activity=new ProtectedActivity(()=>{},()=>{});
    activity.start("https://example.test/activity");assert.equal(jobs.size,1);assert.equal(jobs.get(activity.timer).ms,60000);
    activity.stop();assert.equal(jobs.size,0);
  } finally {globalThis.setTimeout=originalSchedule;globalThis.clearTimeout=originalCancel;}
});

test("no timer exists before casting, and none survives stop", () => {
  const jobs = new Map(); let next = 0;
  const clock = new PrivacyDeadline(() => {}, (fn,ms) => {assert.equal(ms,600000); jobs.set(++next,fn); return next;}, id => jobs.delete(id));
  assert.equal(jobs.size,0); clock.loaded(); assert.equal(jobs.size,1);
  clock.manual(); assert.equal(jobs.size,1); clock.stop(); assert.equal(jobs.size,0);
});
test("playing files have no privacy timer; pause starts the ten minute deadline", () => {
  const jobs = new Map(); let next = 0, reason;
  const clock = new PrivacyDeadline(value => reason=value,(fn,ms) => {assert.equal(ms,privacyTimeout);jobs.set(++next,fn);return next;},id => jobs.delete(id));
  clock.loaded(); clock.playback(true); assert.equal(jobs.size,0);
  clock.playback(false); assert.equal(jobs.size,1);
  const timer = clock.timer; clock.playback(false); assert.equal(clock.timer,timer,"status events cannot renew inactivity");
  jobs.get(timer)(); assert.equal(reason,"timeout"); assert.equal(clock.timer,null);
});
test("only same-origin scoped grant URLs are accepted, including reverse proxy bases", () => {
  const suffix = `${"a".repeat(32)}/${"b".repeat(32)}`;
  assert(permittedURL(`https://example.test/cast/media/${suffix}`,"https://example.test","media"));
  assert(permittedURL(`https://example.test/companion/cast/media/${suffix}`,"https://example.test","media","/companion/"));
  for (const bad of [`https://other.test/cast/media/${suffix}`,`https://example.test/v1/fs/content`, `https://example.test/cast/media/${suffix}?secret=1`,`https://example.test/cast/media/${suffix}#x`,`http://example.test/cast/media/${suffix}`]) {
    assert.equal(permittedURL(bad,"https://example.test","media"),false);
  }
});
test("clearing covers content before stopping media and removes the image source", async () => {
  const order = [];
  const style = new Proxy({}, {set(target,key,value){order.push(`${key}:${value}`);target[key]=value;return true;}});
  const photo = {style:{},onload:()=>{},onerror:()=>{},removeAttribute(key){order.push(`remove:${key}`);}};
  await clearPresentation({style},{stop(){order.push("stop");}},photo);
  assert.equal(order[0],"display:flex"); assert.equal(order.at(-1),"stop");
  assert.equal(photo.style.display,"none"); assert.equal(photo.onload,null); assert(order.includes("remove:src"));
});

import vm from "node:vm";
import {readFile} from "node:fs/promises";
const receiverCode = (await readFile(new URL("receiver.mjs",import.meta.url),"utf8")).replace(/^export /gm,"");
function receiverHarness(activityStatus = 204, loadResult = async () => {}) {
  const network = [];
  const timers = new Map(), messages = [], requests = [], listeners = {}, events = {}, interceptors = {};
  let next=0, stopped=false, state="PAUSED", systemStopped=0, starts=0, startOptions;
  const icon={decode:async()=>{}};
  const privacy={style:{display:"flex"},querySelector:()=>icon};
  const photo={style:{},removeAttribute(){this._src=null;},set src(value){this._src=value;queueMicrotask(()=>this.onload?.());},get src(){return this._src;}};
  const player={style:{}};
  const manager={
    stop(){stopped=true;},play(){state="PLAYING";events.PLAYING?.();},pause(){state="PAUSED";events.PAUSE?.();},seek(){},
    getPlayerState:()=>state,getCurrentTimeSec:()=>12,getDurationSec:()=>200,
    setMessageInterceptor(type,fn){
      // CAF exposes these aliases but rejects them as interceptor types.
      if (["QUEUE_NEXT","QUEUE_PREV"].includes(type)) throw new Error("Unknown message type - "+type);
      interceptors[type]=fn;
    },addEventListener(type,fn){events[type]=fn;},
    async load(request){assert(interceptors.LOAD(request));state="PLAYING";stopped=false;requests.push(request);await loadResult(request);}
  };
  const context={getPlayerManager:()=>manager,sendCustomMessage(ns,owner,message){messages.push(message);},
    stop(){systemStopped++;},getSystemVolume:()=>({level:0.5}),canDisplayType:()=>true,
    addEventListener(type,fn){listeners[type]=fn;},addCustomMessageListener(ns,fn){listeners.command=fn;},start(options){starts++;startOptions=options;}};
  const framework={CastReceiverContext:{getInstance:()=>context},
    messages:{MessageType:Object.fromEntries(["LOAD","QUEUE_LOAD","QUEUE_INSERT","QUEUE_UPDATE","QUEUE_REORDER","QUEUE_NEXT","QUEUE_PREV","PRELOAD"].map(x=>[x,x])),PlayerState:{PLAYING:"PLAYING",PAUSED:"PAUSED"},StreamType:{BUFFERED:"BUFFERED"},LoadRequestData:class {},MediaInformation:class {}},
    events:{EventType:Object.fromEntries(["PLAYER_LOAD_COMPLETE","PLAYING","PAUSE","TIME_UPDATE","MEDIA_FINISHED","ERROR"].map(x=>[x,x]))},
    system:{EventType:Object.fromEntries(["STANDBY_CHANGED","VISIBILITY_CHANGED","SYSTEM_VOLUME_CHANGED"].map(x=>[x,x])),MessageType:{JSON:"JSON"}}};
  const globals={cast:{framework},document:{getElementById:id=>id==="privacy"?privacy:photo,querySelector:()=>player},location:new URL("https://example.test/companion/cast/receiver/index.html"),
    URL,console,AbortSignal,AbortController,requestAnimationFrame:fn=>queueMicrotask(fn),fetch:async(url,options)=>{network.push({url,...options});return {status:activityStatus};},
    setTimeout(fn,ms){timers.set(++next,{fn,ms});return next;},clearTimeout(id){timers.delete(id);}};
  vm.runInNewContext(receiverCode,globals);
  const flush=async()=>{for(let i=0;i<12;i++)await Promise.resolve();};
  const send=async data=>{await listeners.command({senderId:"phone",data});await flush();};
  const load=(kind="image",manual=true)=>({type:"load",kind,manual,requestId:"load",contentType:kind==="image"?"image/jpeg":`${kind}/mp4`,position:42,
    url:`https://example.test/companion/cast/media/${"a".repeat(32)}/${"b".repeat(32)}`,
    revokeUrl:`https://example.test/companion/cast/session/${"a".repeat(32)}/${"b".repeat(32)}`});
  return {network,timers,messages,requests,listeners,events,interceptors,privacy,photo,player,icon,load,send,flush,isStopped:()=>stopped,exits:()=>systemStopped,starts:()=>starts,startOptions:()=>startOptions};
}
test("receiver reaches CAF start and blocks normalized next/previous queue requests",()=>{
 const h=receiverHarness();
 assert.equal(h.starts(),1);
 assert.equal(h.startOptions().customNamespaces["urn:x-cast:com.filebeans.media"],"JSON");
 assert.equal(h.startOptions().disableIdleTimeout,true);
 assert.equal(h.interceptors.QUEUE_NEXT,undefined);
 assert.equal(h.interceptors.QUEUE_PREV,undefined);
 for(const jump of [-1,1]) assert.equal(h.interceptors.QUEUE_UPDATE({jump}),null);
 assert.equal(h.timers.size,0);
 assert.equal(h.network.length,0);
});
test("receiver starts benign, rejects automatic LOAD, clears to icon then exits",async()=>{
 const h=receiverHarness();assert.equal(h.privacy.style.display,"flex");assert.equal(h.timers.size,0);
 assert.equal(h.interceptors.LOAD({media:{contentId:"old-sensitive-content"}}),null);
 for (const type of ["QUEUE_LOAD","QUEUE_INSERT","PRELOAD"]) assert.equal(h.interceptors[type]({}),null);
 await h.send(h.load());assert.equal(h.privacy.style.display,"none");assert(h.messages.some(x=>x.type==="loaded"));
 await h.send({type:"clear",requestId:"stop"});assert.equal(h.privacy.style.display,"flex");assert.equal(h.photo.src,null);assert(h.isStopped());
 assert(h.messages.some(x=>x.type==="cleared"&&x.requestId==="stop"));
 assert.equal(h.timers.size,1);const exit=[...h.timers.values()][0];assert.equal(exit.ms,2000);exit.fn();assert.equal(h.exits(),1);
 await h.send(h.load());assert.equal(h.photo.src,null,"late LOAD cannot restore content");
});
test("automatic slide changes do not renew the ten minute deadline",async()=>{
 const h=receiverHarness();await h.send(h.load());const first=[...h.timers.keys()][0];
 await h.send(h.load("image",false));assert(h.timers.has(first));assert.equal(h.timers.size,1);
 h.timers.get(first).fn();await h.flush();assert.equal(h.privacy.style.display,"flex");assert(h.messages.some(x=>x.reason==="timeout"));
});
test("audio and video hand off position, clear on completion and never auto resume",async()=>{
 for(const kind of ["audio","video"]){
  const h=receiverHarness();await h.send(h.load(kind));assert.equal(h.requests[0].currentTime,42);assert.equal(h.timers.size,0);
  assert.equal(h.requests[0].media.metadata.title,"fileBeans");
  h.events.MEDIA_FINISHED();await h.flush();assert.equal(h.privacy.style.display,"flex");assert(h.messages.some(x=>x.reason==="finished"));
  assert.equal(h.interceptors.LOAD(h.requests[0]),null);
  assert.equal(h.timers.size,0);assert.equal(h.exits(),0);
  assert(h.messages.some(x=>x.type==="cleared"&&x.sessionKept===true));
  assert(h.network.some(x=>x.method==="DELETE"));
  await h.send(h.load());assert.equal(h.privacy.style.display,"none");
 }
});
test("clearing a photo or video keeps only the icon and accepts a fresh explicit file",async()=>{
 for(const kind of ["image","video"]){
  const h=receiverHarness();const original=h.load(kind);original.activityUrl=original.revokeUrl+"/activity";
  await h.send(original);
  await h.send({type:"clear",requestId:"closed",keepSession:true});
  assert.equal(h.privacy.style.display,"flex");assert.equal(h.photo.src,null);
  assert.equal(h.player.style.display,"none");assert(h.isStopped());
  assert.equal(h.exits(),0);assert.equal(h.timers.size,0);
  assert(h.network.some(x=>x.method==="DELETE"&&x.url===original.revokeUrl));
  assert(h.messages.some(x=>x.type==="cleared"&&x.requestId==="closed"&&x.sessionKept===true));
  assert.equal(h.interceptors.LOAD({media:{contentId:original.url}}),null);
  const previousMessages=h.messages.length;
  await h.send({type:"play"});assert.equal(h.messages.length,previousMessages);
  await h.send(h.load("video"));assert.equal(h.privacy.style.display,"none");
  await h.send({type:"clear",requestId:"disconnect"});
  assert(h.messages.some(x=>x.type==="cleared"&&x.requestId==="disconnect"&&x.sessionKept===false));
  const exit=[...h.timers.values()].find(x=>x.ms===2000);assert(exit);exit.fn();assert.equal(h.exits(),1);
 }
});
test("Stop while returning to the icon ends the session and acknowledges both clears",async()=>{
 const h=receiverHarness();await h.send(h.load());
 const first=h.listeners.command({senderId:"phone",data:{type:"clear",requestId:"closed",keepSession:true}});
 const second=h.listeners.command({senderId:"phone",data:{type:"clear",requestId:"stop"}});
 await Promise.all([first,second]);await h.flush();
 for(const id of ["closed","stop"]) assert(h.messages.some(x=>x.type==="cleared"&&x.requestId===id&&x.sessionKept===false));
 assert.equal(h.privacy.style.display,"flex");assert.equal(h.timers.size,1);
});
test("a late cancelled video failure cannot clear the next file or end the retained session",async()=>{
 let failFirst, calls=0;
 const h=receiverHarness(204,()=>++calls===1?new Promise((resolve,reject)=>{failFirst=reject;}):Promise.resolve());
 const pending=h.listeners.command({senderId:"phone",data:h.load("video")});await h.flush();
 assert.equal(typeof failFirst,"function");
 await h.send({type:"clear",requestId:"closed",keepSession:true});
 assert.equal(h.privacy.style.display,"flex");assert.equal(h.timers.size,0);
 await h.send(h.load("video"));assert.equal(h.privacy.style.display,"none");
 failFirst(new Error("cancelled"));await pending;await h.flush();
 assert.equal(h.privacy.style.display,"none");assert.equal(h.exits(),0);
 assert.equal(h.messages.filter(x=>x.type==="error").length,0);
});
test("a stale photo callback cannot restore cleared content",async()=>{
 const h=receiverHarness();await h.send(h.load());const stale=h.photo.onload;
 await h.send({type:"clear",requestId:"closed",keepSession:true});
 const count=h.messages.length;stale();await h.flush();
 assert.equal(h.privacy.style.display,"flex");assert.equal(h.photo.src,null);
 assert.equal(h.messages.length,count);assert.equal(h.timers.size,0);
});
test("failure to decode the benign icon does not acknowledge a retained session",async()=>{
 const h=receiverHarness();await h.send(h.load());
 h.icon.decode=async()=>{throw new Error("decode");};
 await h.send({type:"clear",requestId:"closed",keepSession:true});
 assert(h.messages.some(x=>x.type==="clearFailed"&&x.requestId==="closed"));
 assert(!h.messages.some(x=>x.type==="cleared"));assert.equal(h.exits(),1);
 assert.equal(h.photo.src,null);assert.equal(h.timers.size,0);
});
test("reported TV standby and input changes clear images",async()=>{
 for(const [name,event] of [["STANDBY_CHANGED",{isStandby:true}],["VISIBILITY_CHANGED",{isVisible:false}]]){
  const h=receiverHarness();await h.send(h.load());h.listeners[name](event);await h.flush();assert.equal(h.privacy.style.display,"flex");
 }
});

test("protected activity runs only during a loaded cast and does not renew photo privacy", async () => {
 const h=receiverHarness(); const load=h.load(); load.activityUrl=load.revokeUrl+"/activity";
 assert.equal(h.network.length,0);
 await h.send(load);
 assert.equal(h.network.filter(x=>x.method==="POST").length,0);
 const privacyTimer=[...h.timers.entries()].find(([,v])=>v.ms===privacyTimeout)[0];
 const tick=[...h.timers.entries()].find(([,v])=>v.ms===60000);
 h.timers.delete(tick[0]);tick[1].fn();await h.flush();
 assert.equal(h.network.filter(x=>x.method==="POST").length,1);
 assert(h.timers.has(privacyTimer),"activity cannot renew the receiver privacy timeout");
 await h.send({type:"clear",requestId:"stop"});
 assert(![...h.timers.values()].some(x=>x.ms===60000||x.ms===5000));
});
test("locked protected activity clears cached images through the existing icon flow", async () => {
 const h=receiverHarness(404);const load=h.load();load.activityUrl=load.revokeUrl+"/activity";
 await h.send(load);
 const tick=[...h.timers.entries()].find(([,v])=>v.ms===60000);h.timers.delete(tick[0]);tick[1].fn();await h.flush();
 assert.equal(h.privacy.style.display,"flex");assert.equal(h.photo.src,null);
 assert(h.messages.some(x=>x.type==="cleared"&&x.reason==="unavailable"));
 assert(![...h.timers.values()].some(x=>x.ms===60000));
});
test("activity URL must belong to exactly the same grant", async () => {
 for(const suffix of ["/other", "?x=1"]){
  const h=receiverHarness();const load=h.load();load.activityUrl=load.revokeUrl+suffix;
  await h.send(load);assert.equal(h.network.length,0);assert.equal(h.timers.size,0);
 }
});
test("completion and ordinary replacement stop protected activity", async () => {
 const h=receiverHarness();const load=h.load("video");load.activityUrl=load.revokeUrl+"/activity";
 await h.send(load);assert([...h.timers.values()].some(x=>x.ms===60000));
 h.events.MEDIA_FINISHED();await h.flush();
 assert(![...h.timers.values()].some(x=>x.ms===60000));
 const other=receiverHarness();const image=other.load();image.activityUrl=image.revokeUrl+"/activity";
 await other.send(image);await other.send(other.load("video"));
 assert(![...other.timers.values()].some(x=>x.ms===60000));
});

test("stopping aborts an in-flight activity request and ignores its late response", async () => {
 const jobs=new Map();let next=0,resolve,signal,denied=0;
 const activity=new ProtectedActivity((url,s)=>{signal=s;return new Promise(r=>resolve=r);},()=>denied++,
   (fn,ms)=>{jobs.set(++next,{fn,ms});return next;},id=>jobs.delete(id));
 activity.start("https://example.test/activity");
 const [id,job]=[...jobs.entries()][0];assert.equal(job.ms,60000);jobs.delete(id);job.fn();
 assert.equal(jobs.size,1);activity.stop();assert(signal.aborted);assert.equal(jobs.size,0);
 activity.start("https://example.test/new");
 resolve({status:404});for(let i=0;i<8;i++)await Promise.resolve();
 assert.equal(denied,0);assert.equal(jobs.size,1);
 activity.stop();assert.equal(jobs.size,0);
});
