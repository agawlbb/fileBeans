import {test} from "node:test";
import assert from "node:assert/strict";
import {PrivacyDeadline, privacyTimeout, permittedURL, clearPresentation} from "./receiver.mjs";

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
function receiverHarness() {
  const timers = new Map(), messages = [], requests = [], listeners = {}, events = {}, interceptors = {};
  let next=0, stopped=false, state="PAUSED", systemStopped=0;
  const icon={decode:async()=>{}};
  const privacy={style:{display:"flex"},querySelector:()=>icon};
  const photo={style:{},removeAttribute(){this._src=null;},set src(value){this._src=value;queueMicrotask(()=>this.onload?.());},get src(){return this._src;}};
  const player={style:{}};
  const manager={
    stop(){stopped=true;},play(){state="PLAYING";events.PLAYING?.();},pause(){state="PAUSED";events.PAUSE?.();},seek(){},
    getPlayerState:()=>state,getCurrentTimeSec:()=>12,getDurationSec:()=>200,
    setMessageInterceptor(type,fn){interceptors[type]=fn;},addEventListener(type,fn){events[type]=fn;},
    async load(request){assert(interceptors.LOAD(request));state="PLAYING";stopped=false;requests.push(request);}
  };
  const context={getPlayerManager:()=>manager,sendCustomMessage(ns,owner,message){messages.push(message);},
    stop(){systemStopped++;},getSystemVolume:()=>({level:0.5}),canDisplayType:()=>true,
    addEventListener(type,fn){listeners[type]=fn;},addCustomMessageListener(ns,fn){listeners.command=fn;},start(){}};
  const framework={CastReceiverContext:{getInstance:()=>context},
    messages:{MessageType:{LOAD:"LOAD",QUEUE_LOAD:"QUEUE_LOAD",QUEUE_INSERT:"QUEUE_INSERT",PRELOAD:"PRELOAD"},PlayerState:{PLAYING:"PLAYING",PAUSED:"PAUSED"},StreamType:{BUFFERED:"BUFFERED"},LoadRequestData:class {},MediaInformation:class {}},
    events:{EventType:Object.fromEntries(["PLAYER_LOAD_COMPLETE","PLAYING","PAUSE","TIME_UPDATE","MEDIA_FINISHED","ERROR"].map(x=>[x,x]))},
    system:{EventType:Object.fromEntries(["STANDBY_CHANGED","VISIBILITY_CHANGED","SYSTEM_VOLUME_CHANGED"].map(x=>[x,x])),MessageType:{JSON:"JSON"}}};
  const globals={cast:{framework},document:{getElementById:id=>id==="privacy"?privacy:photo,querySelector:()=>player},location:new URL("https://example.test/companion/cast/receiver/index.html"),
    URL,console,AbortSignal,requestAnimationFrame:fn=>queueMicrotask(fn),fetch:async()=>({}),
    setTimeout(fn,ms){timers.set(++next,{fn,ms});return next;},clearTimeout(id){timers.delete(id);}};
  vm.runInNewContext(receiverCode,globals);
  const flush=async()=>{for(let i=0;i<12;i++)await Promise.resolve();};
  const send=async data=>{await listeners.command({senderId:"phone",data});await flush();};
  const load=(kind="image",manual=true)=>({type:"load",kind,manual,requestId:"load",contentType:kind==="image"?"image/jpeg":`${kind}/mp4`,position:42,
    url:`https://example.test/companion/cast/media/${"a".repeat(32)}/${"b".repeat(32)}`,
    revokeUrl:`https://example.test/companion/cast/session/${"a".repeat(32)}/${"b".repeat(32)}`});
  return {timers,messages,requests,listeners,events,interceptors,privacy,photo,player,load,send,flush,isStopped:()=>stopped,exits:()=>systemStopped};
}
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
 }
});
test("reported TV standby and input changes clear images",async()=>{
 for(const [name,event] of [["STANDBY_CHANGED",{isStandby:true}],["VISIBILITY_CHANGED",{isVisible:false}]]){
  const h=receiverHarness();await h.send(h.load());h.listeners[name](event);await h.flush();assert.equal(h.privacy.style.display,"flex");
 }
});
