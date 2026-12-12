import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from 'three';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';
import { HouseNavigation } from '../src/navigation.ts';

// Minimal DOM event surface, including capture order and pointer capture. The actual
// Three.js OrbitControls receives the events; no WebGL renderer is needed.
class Target {
  listeners=new Map();
  addEventListener(type,fn,options){const list=this.listeners.get(type)||[];list.push({fn,capture:options===true||!!options?.capture});this.listeners.set(type,list);}
  removeEventListener(type,fn,options){const capture=options===true||!!options?.capture;this.listeners.set(type,(this.listeners.get(type)||[]).filter(item=>item.fn!==fn||item.capture!==capture));}
  dispatchEvent(event,target=this){Object.defineProperty(event,'target',{value:target,configurable:true});for(const {fn} of [...(this.listeners.get(event.type)||[])].sort((a,b)=>Number(b.capture)-Number(a.capture)))fn(event);return !event.defaultPrevented;}
}
function fixture({roomNavigation=false,consumesClick=false}={}){
  const win=new Target(),doc=new Target();doc.defaultView=win;doc.hidden=false;
  const element=()=>Object.assign(new Target(),{ownerDocument:doc,style:{},dataset:{},setAttribute(){},append(child){this.child=child;},remove(){},closest(){return null;}});
  doc.createElement=element;const canvas=element(),host=element();
  Object.assign(canvas,{clientWidth:800,clientHeight:600,focus(){doc.activeElement=this;},blur(){doc.activeElement=null;},getRootNode(){return doc;},getBoundingClientRect(){return {left:0,top:0,right:800,bottom:600,width:800,height:600};},captures:new Set(),setPointerCapture(id){this.captures.add(id);},releasePointerCapture(id){this.captures.delete(id);}});
  const camera=new THREE.PerspectiveCamera(42,800/600,.1,150);camera.position.set(12,15,20);
  const controls=new OrbitControls(camera,canvas);controls.target.set(5,0,12);controls.update();
  const clicks=[],contextMenus=[],roomFocus=[];let fits=0,restores=0;
  const rooms=roomNavigation?{focus(point){roomFocus.push(point);},restore(){restores++;return true;}}:undefined;
  const nav=new HouseNavigation(camera,controls,host,()=>{},event=>{clicks.push(event);return consumesClick;},()=>{fits++;nav.reset();},point=>contextMenus.push(point),rooms);
  const event=(type,props={})=>Object.assign(new Event(type,{cancelable:true}),{ctrlKey:false,shiftKey:false,altKey:false,metaKey:false,...props});
  const key=(type,key,props={},target)=>{const e=event(type,{key,code:key===' '?'Space':'',...props});win.dispatchEvent(e,target);return e;};
  const pointer=(type,x,y,props={})=>canvas.dispatchEvent(event(type,{pointerId:1,pointerType:'mouse',button:0,clientX:x,clientY:y,pageX:x,pageY:y,...props}));
  const mouseClick=(type,x,y,detail,props={})=>canvas.dispatchEvent(event(type,{button:0,clientX:x,clientY:y,detail,...props}));
  const click=(x,y,detail)=>{
    pointer('pointerdown',x,y);pointer('pointerup',x,y);pointer('lostpointercapture',x,y);
    mouseClick('click',x,y,detail);
  };
  const settle=()=>{for(let i=0;i<160;i++)controls.update();};
  const dispose=()=>{nav.dispose();controls.dispose();};
  return {win,doc,canvas,host,camera,controls,nav,clicks,contextMenus,roomFocus,key,pointer,click,mouseClick,event,settle,dispose,get fits(){return fits;},get restores(){return restores;}};
}

test('Space + drag pans the camera and target without orbiting or selecting furniture',()=>{
  const f=fixture(),before=f.camera.position.clone(),offset=f.camera.position.clone().sub(f.controls.target),rotation=f.camera.quaternion.clone();
  assert.equal(f.key('keydown',' ').defaultPrevented,true);
  f.pointer('pointerdown',400,300);f.pointer('pointermove',520,350);
  // Releasing Space before the mouse button must not turn the gesture into a click.
  f.key('keyup',' ');f.pointer('pointerup',520,350);f.settle();
  assert.ok(f.camera.position.distanceTo(before)>1);
  assert.ok(f.camera.position.clone().sub(f.controls.target).distanceTo(offset)<1e-6);
  assert.ok(f.camera.quaternion.angleTo(rotation)<1e-6);assert.equal(f.clicks.length,0);
  assert.equal(f.canvas.dataset.navigationMode,'orbit');assert.equal(f.canvas.captures.size,0);f.dispose();
});

test('moving away and returning to the press point is never treated as a furniture click',()=>{
  const f=fixture();f.pointer('pointerdown',400,300);f.pointer('pointermove',450,300);f.pointer('pointermove',400,300);f.pointer('pointerup',400,300);
  assert.equal(f.clicks.length,0);
  f.pointer('pointerdown',400,300);f.pointer('pointerup',400,300);assert.equal(f.clicks.length,1);
  f.nav.setTool('pan');f.pointer('pointerdown',400,300);f.pointer('pointerup',400,300);assert.equal(f.clicks.length,1);f.dispose();
});

test('right-click and Control-click open scene options only after a stationary release',()=>{
  const f=fixture();
  f.pointer('pointerdown',400,300,{button:2});
  const nativeMenu=f.event('contextmenu');f.canvas.dispatchEvent(nativeMenu);
  assert.equal(nativeMenu.defaultPrevented,true);assert.deepEqual(f.contextMenus,[]);
  f.pointer('pointermove',402,301);f.pointer('pointerup',402,301,{button:2});
  f.pointer('pointerdown',420,310,{ctrlKey:true});f.pointer('pointerup',420,310);
  assert.deepEqual(f.contextMenus,[{x:402,y:301},{x:420,y:310}]);
  assert.equal(f.clicks.length,0);
  const outsideMenu=f.event('contextmenu');f.host.dispatchEvent(outsideMenu);
  assert.equal(outsideMenu.defaultPrevented,false);f.dispose();
});

test('right drag keeps camera pan and cannot open scene options even if the pointer returns',()=>{
  const f=fixture(),start=f.controls.target.clone(),rotation=f.camera.quaternion.clone();
  f.pointer('pointerdown',400,300,{button:2});f.pointer('pointermove',485,351);f.pointer('pointerup',485,351,{button:2});f.settle();
  assert.ok(f.controls.target.distanceTo(start)>1);assert.ok(f.camera.quaternion.angleTo(rotation)<1e-6);
  f.pointer('pointerdown',400,300,{button:2});f.pointer('pointermove',480,340);f.pointer('pointermove',400,300);f.pointer('pointerup',400,300,{button:2});
  assert.equal(f.contextMenus.length,0);assert.equal(f.clicks.length,0);f.dispose();
});

test('focused scene accepts the keyboard menu shortcut once per press',()=>{
  const f=fixture();
  assert.equal(f.key('keydown','F10',{shiftKey:true}).defaultPrevented,false);
  f.canvas.focus();
  assert.equal(f.key('keydown','F10',{shiftKey:true}).defaultPrevented,true);
  assert.equal(f.key('keydown','F10',{shiftKey:true,repeat:true}).defaultPrevented,true);
  assert.deepEqual(f.contextMenus,[{x:400,y:300}]);
  f.key('keydown','ContextMenu');assert.equal(f.contextMenus.length,2);f.dispose();
});

test('double click focuses the room after two stationary primary releases',()=>{
  const f=fixture({roomNavigation:true});
  f.click(410,301,1);assert.equal(f.clicks.length,1);assert.deepEqual(f.roomFocus,[]);
  f.click(411,302,2);f.mouseClick('dblclick',411,302,2);
  assert.deepEqual(f.roomFocus,[{x:411,y:302}]);assert.equal(f.clicks.length,1);
  f.nav.configure('Planta');
  f.click(401,300,1);f.click(401,300,2);f.mouseClick('dblclick',401,300,2);
  assert.deepEqual(f.roomFocus.at(-1),{x:401,y:300});assert.equal(f.clicks.length,1);
  f.dispose();
});

test('a room double-click cannot follow a drag, right click or consumed media click',()=>{
  const f=fixture({roomNavigation:true});
  f.pointer('pointerdown',400,300);f.pointer('pointermove',460,300);f.pointer('pointerup',400,300);
  f.mouseClick('click',400,300,1);f.click(400,300,2);f.mouseClick('dblclick',400,300,2);
  assert.equal(f.clicks.length,1);assert.deepEqual(f.roomFocus,[]);
  f.click(400,300,1);f.pointer('pointerdown',400,300,{button:2});f.pointer('pointerup',400,300,{button:2});
  f.click(400,300,2);f.mouseClick('dblclick',400,300,2);
  assert.deepEqual(f.contextMenus,[{x:400,y:300}]);assert.deepEqual(f.roomFocus,[]);f.dispose();

  const media=fixture({roomNavigation:true,consumesClick:true});
  media.click(400,300,1);media.click(400,300,2);media.mouseClick('dblclick',400,300,2);
  assert.equal(media.clicks.length,1);assert.deepEqual(media.roomFocus,[]);media.dispose();
});

test('Escape restores the overview while dialogs and menus keep their own keyboard handling',()=>{
  const f=fixture({roomNavigation:true});f.canvas.focus();
  const dialog={closest(selector){return selector.includes('dialog')?this:null;}};
  const menu={closest(selector){return selector.includes('[role="menu"]')?this:null;}};
  assert.equal(f.key('keydown','Escape',{},dialog).defaultPrevented,false);
  assert.equal(f.key('keydown','Escape',{},menu).defaultPrevented,false);
  assert.equal(f.restores,0);
  const handled=f.event('keydown',{key:'Escape'});handled.preventDefault();f.win.dispatchEvent(handled,f.canvas);
  assert.equal(f.restores,0);
  f.key('keydown','w');assert.equal(f.nav.update(1/60),true);
  assert.equal(f.key('keydown','Escape',{},f.canvas).defaultPrevented,true);
  assert.equal(f.nav.update(1/60),false);assert.equal(f.restores,1);assert.equal(f.doc.activeElement,f.canvas);
  f.key('keydown','Escape',{repeat:true},f.canvas);assert.equal(f.restores,1);f.dispose();
});

test('Space + Shift always pans, even though native OrbitControls reverses modifier gestures',()=>{
  const f=fixture(),rotation=f.camera.quaternion.clone();f.key('keydown',' ',{shiftKey:true});
  f.pointer('pointerdown',400,300,{shiftKey:true});f.pointer('pointermove',480,350,{shiftKey:true});f.pointer('pointerup',480,350,{shiftKey:true});f.settle();
  assert.ok(f.camera.quaternion.angleTo(rotation)<1e-6);assert.equal(f.clicks.length,0);f.key('keyup',' ');f.dispose();
});

test('floor plan drags stay on the ground plane and cannot rotate',()=>{
  const f=fixture();f.nav.configure('Planta');f.camera.up.set(0,0,-1);f.camera.position.set(5,25,12);f.controls.target.set(5,0,12);f.controls.update();f.camera.updateMatrixWorld();
  const y=f.camera.position.y,rotation=f.camera.quaternion.clone();
  f.pointer('pointerdown',400,300);f.pointer('pointermove',480,340);f.pointer('pointerup',480,340);f.settle();
  assert.ok(Math.abs(f.camera.position.y-y)<1e-4,JSON.stringify({before:y,after:f.camera.position.toArray(),target:f.controls.target.toArray(),up:f.camera.up.toArray()}));assert.ok(f.camera.quaternion.angleTo(rotation)<1e-6);
  assert.equal(f.controls.enableRotate,false);assert.equal(f.controls.touches.ONE,THREE.TOUCH.PAN);
  assert.equal(f.clicks.length,0);f.key('keydown','q');assert.equal(f.nav.update(1/60),false);f.dispose();
});

test('keyboard panning is relative to the camera, normalized diagonally and independent of frame rate',()=>{
  const run=(fps,diagonal=false)=>{const f=fixture(),start=f.camera.position.clone();f.key('keydown','w');if(diagonal)f.key('keydown','d');for(let i=0;i<fps;i++){f.nav.update(1/fps);f.controls.update();}const delta=f.camera.position.clone().sub(start);f.dispose();return delta;};
  const a=run(60),b=run(30),diagonal=run(60,true);assert.ok(a.distanceTo(b)<1e-6);assert.ok(Math.abs(a.length()-diagonal.length())<1e-6);assert.equal(a.y,0);
});

test('zoom follows the cursor while preserving the world point under it',()=>{
  const f=fixture(),mouse=new THREE.Vector2(.5,0),ray=new THREE.Raycaster();
  f.camera.updateMatrixWorld();ray.setFromCamera(mouse,f.camera);const anchor=ray.ray.intersectPlane(new THREE.Plane(new THREE.Vector3(0,1,0),0),new THREE.Vector3());
  const distance=f.camera.position.distanceTo(f.controls.target);
  f.canvas.dispatchEvent(f.event('wheel',{deltaY:-240,deltaMode:0,clientX:600,clientY:300}));f.settle();
  assert.ok(f.camera.position.distanceTo(f.controls.target)<distance);
  const screen=anchor.project(f.camera);assert.ok(Math.abs(screen.x-mouse.x)<1e-5&&Math.abs(screen.y)<1e-5);f.dispose();
});

test('input focus, blur, view changes and disposal release navigation state',()=>{
  const f=fixture(),input={closest(){return this;}};
  assert.equal(f.key('keydown',' ',{},input).defaultPrevented,false);f.key('keydown','w',{},input);assert.equal(f.nav.update(1/60),false);
  f.key('keydown','w');assert.equal(f.nav.update(1/60),true);
  f.doc.dispatchEvent(f.event('focusin'),input);assert.equal(f.nav.update(1/60),false);
  f.key('keydown',' ');f.pointer('pointerdown',400,300);f.pointer('pointermove',440,330);f.win.dispatchEvent(new Event('blur'));
  assert.equal(f.canvas.captures.size,0);assert.equal(f.canvas.dataset.dragging,'false');assert.equal(f.host.child.hidden,true);
  f.key('keydown','q');f.nav.configure('3D');assert.equal(f.nav.update(1/60),false);
  f.key('keydown','f');assert.equal(f.fits,1);f.dispose();assert.equal(f.key('keydown',' ').defaultPrevented,false);
});

test('45 degree turns preserve the pivot and distance, and do not overshoot',()=>{
  const f=fixture(),before=f.camera.position.clone().sub(f.controls.target),target=f.controls.target.clone();f.nav.rotateBy(Math.PI/4);
  for(let i=0;i<180;i++){f.nav.update(1/60);f.controls.update();}
  const expected=before.clone().applyAxisAngle(new THREE.Vector3(0,1,0),Math.PI/4);
  assert.ok(f.camera.position.clone().sub(target).distanceTo(expected)<.003);
  assert.ok(f.controls.target.distanceTo(target)<1e-6);f.dispose();
});
