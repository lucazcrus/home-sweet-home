import * as THREE from 'three';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';

export type NavigationTool='orbit'|'pan';
export type SceneMenuPoint={x:number;y:number};
type RoomNavigation={focus:(point:SceneMenuPoint)=>void;restore:()=>boolean};
type Gesture={x:number;y:number;blocked:boolean;pan:boolean;secondary:boolean;moved:boolean;roomClick:boolean};
const movementKeys=new Set(['w','a','s','d','arrowup','arrowdown','arrowleft','arrowright','q','e']);
const ownsKeyboard=(target:EventTarget|null)=>!!(target as HTMLElement|null)?.closest?.('input,textarea,select,[contenteditable]:not([contenteditable="false"]),[role="textbox"],[role="menu"],dialog,[role="dialog"],[role="alertdialog"]');

/** Navigation owns camera gestures only. Furniture changes remain in the inspector. */
export class HouseNavigation {
  private tool:NavigationTool='orbit';private view='3D';
  private space=false;private fast=false;private inside=false;private angle=0;
  private readonly held=new Set<string>();private readonly gestures=new Map<number,Gesture>();
  private readonly right=new THREE.Vector3();private readonly forward=new THREE.Vector3();private readonly offset=new THREE.Vector3();private readonly step=new THREE.Vector3();private readonly up=new THREE.Vector3(0,1,0);
  private readonly canvas:HTMLElement;private readonly doc:Document;private readonly win:Window;
  private readonly hint:HTMLDivElement;
  private readonly camera:THREE.PerspectiveCamera;private readonly controls:OrbitControls;
  private readonly changed:()=>void;private readonly selected:(event:PointerEvent)=>boolean|void;private readonly fit:()=>void;
  private readonly contextMenu?: (point:SceneMenuPoint)=>void;
  private readonly roomNavigation?: RoomNavigation;
  private releasedRoomClick?: { event: PointerEvent; selectable: boolean };
  private firstRoomClickConsumed?: boolean;
  private roomDoubleClick=false;

  constructor(camera:THREE.PerspectiveCamera,controls:OrbitControls,host:HTMLElement,changed:()=>void,selected:(event:PointerEvent)=>boolean|void,fit:()=>void,contextMenu?:(point:SceneMenuPoint)=>void,roomNavigation?:RoomNavigation){
    this.camera=camera;this.controls=controls;this.changed=changed;this.selected=selected;this.fit=fit;this.contextMenu=contextMenu;this.roomNavigation=roomNavigation;
    this.canvas=controls.domElement!;this.doc=this.canvas.ownerDocument;this.win=this.doc.defaultView!;
    this.canvas.tabIndex=0;
    const menuHint=contextMenu?' Right-click or press Shift+F10 for scene options.':'';
    const roomHint=roomNavigation?' Double-click a room to isolate it. Escape shows the entire home.':'';
    this.canvas.setAttribute('aria-label','Interactive house. Click a light fixture to turn it on or off. Hold Space and drag to pan. Drag to orbit. Scroll to zoom. WASD or arrows to move. Q and E to rotate. F to fit.'+menuHint+roomHint);
    this.hint=this.doc.createElement('div');this.hint.className='navigation-hint';this.hint.setAttribute('role','status');this.hint.setAttribute('aria-live','polite');this.hint.hidden=true;host.append(this.hint);
    controls.enableDamping=true;controls.dampingFactor=.12;controls.rotateSpeed=.65;controls.panSpeed=1;controls.zoomSpeed=.8;controls.zoomToCursor=true;
    controls.mouseButtons.MIDDLE=THREE.MOUSE.ROTATE;controls.mouseButtons.RIGHT=THREE.MOUSE.PAN;
    controls.cursor.set(5,0,12);controls.maxTargetRadius=70;
    this.canvas.addEventListener('pointerdown',this.onDown,true);this.canvas.addEventListener('pointermove',this.onMove,true);
    this.canvas.addEventListener('pointerup',this.onUp,true);this.canvas.addEventListener('pointercancel',this.onCancel,true);this.canvas.addEventListener('lostpointercapture',this.onCancel,true);
    this.canvas.addEventListener('click',this.onClick);this.canvas.addEventListener('dblclick',this.onDoubleClick);
    this.canvas.addEventListener('contextmenu',this.onNativeContextMenu);
    this.canvas.addEventListener('pointerenter',this.onEnter);this.canvas.addEventListener('pointerleave',this.onLeave);
    this.win.addEventListener('keydown',this.onKeyDown);this.win.addEventListener('keyup',this.onKeyUp);this.win.addEventListener('blur',this.reset);
    this.doc.addEventListener('visibilitychange',this.onVisibility);this.doc.addEventListener('focusin',this.onFocus);
    this.configure('3D');
  }

  configure(view:string){
    this.reset();this.view=view;
    this.controls.screenSpacePanning=view==='Planta';this.controls.enableRotate=view!=='Planta';
    this.controls.minDistance=view==='Entrar'?.3:1.2;this.controls.maxDistance=65;
    this.controls.maxPolarAngle=view==='Entrar'?Math.PI*.75:Math.PI*.495;
    this.applyTool();
  }
  setTool(tool:NavigationTool){this.tool=tool;this.blockActiveClicks();this.applyTool();}
  rotateBy(angle:number){if(this.view==='Planta')return;this.angle+=angle;this.changed();}
  get movingByKeyboard(){return this.held.size>0||Math.abs(this.angle)>.0001;}

  /** Frame-rate independent movement. Moves camera and target together, never scene objects. */
  update(dt:number){
    dt=Math.min(dt,.05);let moved=false;
    if(this.held.size){
      this.camera.updateMatrixWorld();this.right.setFromMatrixColumn(this.camera.matrixWorld,0);this.right.y=0;this.right.normalize();
      this.forward.crossVectors(this.up,this.right).normalize();this.step.set(0,0,0);
      if(this.held.has('w')||this.held.has('arrowup'))this.step.add(this.forward);
      if(this.held.has('s')||this.held.has('arrowdown'))this.step.sub(this.forward);
      if(this.held.has('a')||this.held.has('arrowleft'))this.step.sub(this.right);
      if(this.held.has('d')||this.held.has('arrowright'))this.step.add(this.right);
      if(this.step.lengthSq()>0){
        const speed=this.view==='Entrar'?2.2:THREE.MathUtils.clamp(this.camera.position.distanceTo(this.controls.target)*.6,3,24);
        this.step.normalize().multiplyScalar(speed*dt*(this.fast?2:1));this.camera.position.add(this.step);this.controls.target.add(this.step);moved=true;
      }
    }
    let rotation=0;
    if(this.view!=='Planta'){
      if(this.held.has('q'))rotation+=dt*1.05;if(this.held.has('e'))rotation-=dt*1.05;
      if(Math.abs(this.angle)>.0001){const amount=this.angle*(1-Math.exp(-13*dt));rotation+=amount;this.angle-=amount;}else this.angle=0;
    }
    if(rotation){this.offset.copy(this.camera.position).sub(this.controls.target).applyAxisAngle(this.up,rotation);this.camera.position.copy(this.controls.target).add(this.offset);moved=true;}
    if(moved)this.changed();return moved;
  }
  enforceGround(){
    if(this.camera.position.y>=.18)return;
    const rise=.18-this.camera.position.y;this.camera.position.y+=rise;this.controls.target.y+=rise;this.camera.updateMatrixWorld();this.changed();
  }
  /** Clear held keys, captured gestures and residual inertia when focus/view changes. */
  reset=()=>{
    this.held.clear();this.space=false;this.fast=false;this.angle=0;
    this.clearRoomClicks();
    const pointers=[...this.gestures.keys()];this.gestures.clear();
    for(const pointerId of pointers){
      const cancel=new Event('pointercancel');Object.defineProperty(cancel,'pointerId',{value:pointerId});this.canvas.dispatchEvent(cancel);
    }
    const damping=this.controls.enableDamping;this.controls.enableDamping=false;this.controls.update();this.controls.enableDamping=damping;
    this.applyTool();
  };
  private blockActiveClicks(){
    for(const gesture of this.gestures.values()){gesture.blocked=true;gesture.roomClick=false;}
    this.clearRoomClicks();
  }
  private clearRoomClicks(){
    this.releasedRoomClick=undefined;this.firstRoomClickConsumed=undefined;this.roomDoubleClick=false;
  }
  private applyTool(){
    this.controls.touches.ONE=this.tool==='pan'||this.view==='Planta'?THREE.TOUCH.PAN:THREE.TOUCH.ROTATE;
    this.controls.mouseButtons.LEFT=this.space||this.tool==='pan'||this.view==='Planta'?THREE.MOUSE.PAN:THREE.MOUSE.ROTATE;
    this.feedback();
  }
  private feedback(){
    const dragging=this.gestures.size>0,pan=this.space||this.tool==='pan'||this.view==='Planta'||[...this.gestures.values()].some(g=>g.pan);
    this.canvas.dataset.navigationMode=pan?'pan':'orbit';this.canvas.dataset.dragging=String(dragging);
    this.canvas.style.cursor=dragging?'grabbing':pan?'grab':'default';
    const show=this.space||dragging;
    this.hint.hidden=!show;
    const text=pan?'Pan view · Drag to move':this.view==='Entrar'?'Look around · Drag to turn':'Orbit view · Drag to rotate';
    if(this.hint.textContent!==text)this.hint.textContent=text;
  }
  private onEnter=()=>{this.inside=true;};
  private onLeave=()=>{this.inside=false;};
  private onDown=(event:PointerEvent)=>{
    this.canvas.focus({preventScroll:true});
    this.releasedRoomClick=undefined;this.roomDoubleClick=false;
    const modifier=event.ctrlKey||event.metaKey||event.shiftKey;
    const forcePan=this.space||this.tool==='pan'||this.view==='Planta';
    const secondary=event.button===2||(event.button===0&&event.ctrlKey&&event.pointerType!=='touch');
    // OrbitControls reverses ROTATE/PAN for modifier keys. Space always means pan.
    if(event.button===0)this.controls.mouseButtons.LEFT=forcePan?(modifier?THREE.MOUSE.ROTATE:THREE.MOUSE.PAN):THREE.MOUSE.ROTATE;
    const pan=forcePan||event.button===2&&!modifier||event.button===0&&modifier;
    const blocked=secondary||pan||event.button!==0||event.pointerType==='touch'&&this.gestures.size>0;
    const roomClick=event.button===0&&!modifier&&!event.altKey&&!this.space&&!this.gestures.size;
    if(event.pointerType==='touch'&&this.gestures.size)this.blockActiveClicks();
    this.gestures.set(event.pointerId,{x:event.clientX,y:event.clientY,blocked,pan,secondary,moved:false,roomClick});this.feedback();
  };
  private onMove=(event:PointerEvent)=>{
    const gesture=this.gestures.get(event.pointerId);if(gesture&&Math.hypot(event.clientX-gesture.x,event.clientY-gesture.y)>4)gesture.moved=true;
  };
  private onUp=(event:PointerEvent)=>{
    const gesture=this.gestures.get(event.pointerId);this.gestures.delete(event.pointerId);this.applyTool();
    if(!gesture||gesture.moved||Math.hypot(event.clientX-gesture.x,event.clientY-gesture.y)>4){this.clearRoomClicks();return;}
    const bounds=this.canvas.getBoundingClientRect();
    if(event.clientX<bounds.left||event.clientX>bounds.right||event.clientY<bounds.top||event.clientY>bounds.bottom){this.clearRoomClicks();return;}
    const selectable=!gesture.blocked&&!this.space;
    if(this.roomNavigation&&gesture.roomClick&&!this.space){this.releasedRoomClick={event,selectable};return;}
    this.clearRoomClicks();
    if(gesture.secondary)this.contextMenu?.({x:event.clientX,y:event.clientY});
    else if(selectable)this.selected(event);
  };
  private onClick=(event:MouseEvent)=>{
    const release=this.releasedRoomClick;this.releasedRoomClick=undefined;
    if(!release||event.button!==0){this.clearRoomClicks();return;}
    // The browser decides the double-click interval. Use its click count so the
    // first click can still activate devices immediately, exactly once.
    if(event.detail===2&&this.firstRoomClickConsumed!==undefined){
      this.roomDoubleClick=!this.firstRoomClickConsumed;
      this.firstRoomClickConsumed=undefined;
      return;
    }
    this.firstRoomClickConsumed=release.selectable&&this.selected(release.event)===true;
  };
  private onDoubleClick=(event:MouseEvent)=>{
    if(!this.roomDoubleClick||event.button!==0)return;
    this.clearRoomClicks();event.preventDefault();
    this.roomNavigation?.focus({x:event.clientX,y:event.clientY});
  };
  // WebKit can dispatch its menu event on mouse-down, before we know whether the user will drag.
  private onNativeContextMenu=(event:MouseEvent)=>{event.preventDefault();};
  private onCancel=(event:PointerEvent)=>{if(this.gestures.delete(event.pointerId))this.clearRoomClicks();this.applyTool();};
  private onKeyDown=(event:KeyboardEvent)=>{
    if(!this.controls.enabled||event.defaultPrevented||ownsKeyboard(event.target)||event.ctrlKey||event.metaKey||event.altKey)return;
    if(event.key==='Escape'&&!event.repeat&&this.roomNavigation?.restore()){
      event.preventDefault();this.reset();return;
    }
    if(this.contextMenu&&this.doc.activeElement===this.canvas&&(event.key==='ContextMenu'||event.shiftKey&&event.key==='F10')){
      event.preventDefault();
      if(!event.repeat){
        const bounds=this.canvas.getBoundingClientRect();
        this.contextMenu({x:bounds.left+bounds.width/2,y:bounds.top+bounds.height/2});
      }
      return;
    }
    if(!this.inside&&this.doc.activeElement!==this.canvas&&(event.target as HTMLElement|null)?.closest?.('button,a'))return;
    this.fast=event.shiftKey;
    if(event.code==='Space'||event.key===' '){
      event.preventDefault();this.space=true;this.blockActiveClicks();this.applyTool();return;
    }
    const key=event.key.toLowerCase();
    if(movementKeys.has(key)){
      if(this.view==='Planta'&&(key==='q'||key==='e'))return;
      event.preventDefault();
      if(!this.held.has(key)){this.held.add(key);this.changed();}
      return;
    }
    if(key==='f'&&!event.repeat){event.preventDefault();this.fit();}
    if(key==='escape'){this.reset();this.canvas.blur();}
  };
  private onKeyUp=(event:KeyboardEvent)=>{
    this.fast=event.shiftKey;this.held.delete(event.key.toLowerCase());
    if(event.code==='Space'||event.key===' '){this.space=false;this.applyTool();}
  };
  private onVisibility=()=>{if(this.doc.hidden)this.reset();};
  private onFocus=(event:FocusEvent)=>{if(ownsKeyboard(event.target))this.reset();};

  dispose(){
    this.reset();
    this.canvas.removeEventListener('pointerdown',this.onDown,true);this.canvas.removeEventListener('pointermove',this.onMove,true);
    this.canvas.removeEventListener('pointerup',this.onUp,true);this.canvas.removeEventListener('pointercancel',this.onCancel,true);this.canvas.removeEventListener('lostpointercapture',this.onCancel,true);
    this.canvas.removeEventListener('click',this.onClick);this.canvas.removeEventListener('dblclick',this.onDoubleClick);
    this.canvas.removeEventListener('contextmenu',this.onNativeContextMenu);
    this.canvas.removeEventListener('pointerenter',this.onEnter);this.canvas.removeEventListener('pointerleave',this.onLeave);
    this.win.removeEventListener('keydown',this.onKeyDown);this.win.removeEventListener('keyup',this.onKeyUp);this.win.removeEventListener('blur',this.reset);
    this.doc.removeEventListener('visibilitychange',this.onVisibility);this.doc.removeEventListener('focusin',this.onFocus);this.hint.remove();
  }
}
