import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { EffectComposer } from 'three/examples/jsm/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/examples/jsm/postprocessing/RenderPass.js';
import { SMAAPass } from 'three/examples/jsm/postprocessing/SMAAPass.js';
import { ShaderPass } from 'three/examples/jsm/postprocessing/ShaderPass.js';
import { FXAAShader } from 'three/examples/jsm/shaders/FXAAShader.js';
import { OutputPass } from 'three/examples/jsm/postprocessing/OutputPass.js';
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js';
import { addFacadeDetails, createOutdoorEnvironment } from './facade';
import { addPatioDetails } from './patio';
import { createFurniture, furnish, makeMaterials, type SceneObject } from './scene-assets';
import { createDayNightController, cycleLight, type DayNightController } from './day-night';
import { batchStaticMeshes, disposeSceneResources } from './optimize-scene';
import { CachedSSAOPass } from './cached-ao';
import { fitCameraToBounds,modelViewBounds } from './camera-fit';
import { HouseNavigation,type NavigationTool,type SceneMenuPoint } from './navigation';
import { createPerformanceMonitor } from './performance';
import { lightingForRoom, type LightingState } from './lighting-simulation';
import architecture from './architecture.json';
import { removeOriginalArchitectureOverlaps } from './architecture-overlaps';
import { createLocalLightVolume } from './light-volume';
import { addReferenceScenes } from './reference-scenes';
import { originalCarFront, type CarKind } from './cars';
import { createHouseLot, lotBounds } from './lot';
import { hasOriginalLivingRack, isLivingRackPart, livingAssetDimensions, livingAssetKey, livingFixedKeys } from './living-assets';
import { officeFixedKeys, officeFurnitureKey, officeReviewKeys } from './office-assets';
import { isKitchenBuiltIn, kitchenDetailMeshName, kitchenLayoutKey, kitchenOriginalDiffusersName, kitchenOriginalStoolsName } from './kitchen-assets';
import { createMediaDevices } from './media-devices';
import { MediaAudio } from './media-audio';
import { activateMedia, expireEchoes, initialMedia, type EchoRoom, type MediaDevice, type MediaState } from './media-simulation';
import { TextilePress, textileMaterial } from './soft-textile';
import { getRoom, containsPoint, interiorAt, roomAtPlan, updateRoomPlanes, type RoomId } from './rooms';
import type { LocalWeather } from './local-weather';
import { weatherLook } from './weather-look';
import { createWeatherEffects, WEATHER_LAYER } from './weather-effects';
import { createTreeWind } from './wind';
import { fixtureAt, fixtureLight, fixtureSurface, splitFixtureDiffusers } from './light-fixtures';
import { bedroomFurnitureKey, bedroomReviewKeys } from './primary-bedroom-assets';
import { guestBedroomFurnitureKey, guestBedroomReviewKeys } from './guest-bedroom-assets';
import { AssetLoadQueue } from './asset-load-queue';
import type { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';

export type LightAnchor = { x: number; y: number; below: boolean };
export type HouseModel={modelVersion?:number;designVersion?:number;units:string;dimensions:{width:number;depth:number};objects:SceneObject[]};
export type DisplayOptions={walls:boolean;roof:boolean;site:boolean;floor?:boolean};
type ViewerOptions={view:string;display:DisplayOptions;cutWalls:boolean;lighting:LightingState;room:RoomId;officeDoorOpen?:boolean;onSelect:(id:string|null)=>void;onDiningAnchor:(anchor:LightAnchor|null)=>void;onDiningToggle:(on:boolean)=>void;onMediaChange:(state:MediaState)=>void;onAudioError:(failed:boolean)=>void;onEcho?:(room:EchoRoom)=>boolean;onContextMenu?:(point:SceneMenuPoint)=>void;onRoomFocus?:(room:RoomId)=>void;onRoomRestore?:()=>boolean;onReady?:()=>void;onStartupError?:(error:unknown)=>void};
const pilotId = 'living-coffee';
const pilotSource = furnish([]).find(object => object.id === pilotId)!;
const pilotFields = ['name', 'material', 'sx', 'sy', 'sz'] as const;
const livingReviewKeys = [...Object.keys(livingAssetDimensions()), ...livingFixedKeys];
const winterReviewKeys = ['winter-tree', 'winter-planting', 'winter-stonework'];
const poolCenter = new THREE.Vector3((architecture.pool.x1+architecture.pool.x2)/2,architecture.pool.water,
  (architecture.pool.z1+architecture.pool.z2)/2);
const cameras:Record<string,{position:[number,number,number];target:[number,number,number]}>={
  Frente:{position:[1,1.9,32.7],target:[5,2.3,19.6]},Piscina:{position:[5.18,2.55,8.90],target:[2.55,1.10,6]},
  Planta:{position:[5,37,12],target:[5,0,12]},Entrar:{position:[8.1,1.65,19],target:[8.1,1.3,15]},'3D':{position:[34,24,28],target:[5,.3,12]}
};

/** The renderer, environment, static geometry and GPU programs live for the whole session. */
export class HouseViewer {
  readonly scene=new THREE.Scene();
  readonly renderer:THREE.WebGLRenderer;
  readonly camera=new THREE.PerspectiveCamera(42,1,.1,150);
  readonly controls:OrbitControls;
  private readonly navigation:HouseNavigation;
  readonly meshes=new Map<string,THREE.Object3D>();
  private readonly materials=makeMaterials();
  private readonly clothRoughness = this.materials.fabric.roughnessMap!.clone();
  private readonly composer:EffectComposer;
  private readonly ao:CachedSSAOPass;
  private readonly antialias:SMAAPass;private readonly motionAntialias:ShaderPass;
  private readonly environments=new Map<boolean,ReturnType<typeof createOutdoorEnvironment>>();
  private readonly assetQueue=new AssetLoadQueue();
  private assetLoader?:Promise<GLTFLoader>;
  private startup:'details'|'composite'|'ready'='details';
  private startupFrame?:number;
  private readonly groups={facadeEnvelope:new THREE.Group(),kitchenBuiltIns:new THREE.Group(),livingRack:new THREE.Group(),solid:new THREE.Group(),walls:new THREE.Group(),lowWalls:new THREE.Group(),roof:new THREE.Group(),ceiling:new THREE.Group(),floor:new THREE.Group(),site:new THREE.Group()};
  private room:RoomId='all';private inside=false;
  private readonly roomPlanes=Array.from({length:4},()=>new THREE.Plane());
  private references?:ReturnType<typeof addReferenceScenes>;
  private facade?:THREE.Group;
  private patio?:ReturnType<typeof addPatioDetails>;
  private dayNight?:DayNightController;
  private readonly furnitureData=new Map<string,SceneObject>();
  private readonly localLights=new Set<THREE.PointLight|THREE.SpotLight>();
  private readonly fixtureOverrides=new Map<string,boolean>();
  private localVolume?:ReturnType<typeof createLocalLightVolume>;
  private readonly lightPosition=new THREE.Vector3();
  private architectureSignature='';private model:HouseModel;
  private view:string;private display:DisplayOptions;private cutWalls:boolean;
  private lighting:LightingState;
  private lightingLook:ReturnType<typeof lightingForRoom>;
  private diningLevel = 0;
  private dinnerMix = 0;
  private loungeSpot?: THREE.SpotLight;
  private diningAnchor:LightAnchor|null = null;
  private readonly diningProjection = new THREE.Vector3();
  private selected:string|null=null;private frameId?:number;private disposed=false;private dirty=true;private ready=false;
  private width=1;private height=1;private resolution=1;private adaptiveScale=1;
  private lastMotion=-Infinity;private lastFrame=0;private lastRender=0;private lastQualityChange=0;private renderSamples:number[]=[];
  private readonly raycaster=new THREE.Raycaster();private readonly pointer=new THREE.Vector2();
  private readonly roomFloor=new THREE.Plane(new THREE.Vector3(0,1,0),0);
  private readonly roomFloorHit=new THREE.Vector3();
  private readonly frustum=new THREE.Frustum();private readonly projection=new THREE.Matrix4();
  private readonly observer:ResizeObserver;
  private readonly monitor:ReturnType<typeof createPerformanceMonitor>;
  private readonly stage:THREE.Mesh;
  private readonly lot?: THREE.Group;
  private readonly rainEffects = createWeatherEffects(this.scene);
  private readonly treeWind = createTreeWind(this.scene);
  private weather: LocalWeather | null = null;
  private weatherScene = weatherLook(null);
  private treeWindActive = false;
  private rainActive = false;
  private lastRainUpdate = 0;
  private readonly livingVariant = new URLSearchParams(location.search).get('living') ?? 'collection';
  private livingSource?: THREE.Group;
  private readonly livingTemplates = new Map<string, THREE.Object3D>();
  private livingLoadStarted = false;
  private livingRackCompatible = false;
  private readonly garageVariant = new URLSearchParams(location.search).get('cars') || 'complete';
  private readonly kitchenEnabled = new URLSearchParams(location.search).get('kitchen') !== 'original';
  private kitchenAsset?: THREE.Group;
  private readonly kitchenDiffusers = new Set<THREE.MeshStandardMaterial>();
  private kitchenLoadStarted = false;
  private kitchenKey = '';
  private readonly officeEnabled = new URLSearchParams(location.search).get('office') !== 'original';
  private officeSource?: THREE.Group;
  private readonly officeTemplates = new Map<string, THREE.Object3D>();
  private officeLoadStarted = false;
  private readonly bedroomEnabled = new URLSearchParams(location.search).get('bedroom') !== 'original';
  private bedroomSource?: THREE.Group;
  private readonly bedroomTemplates = new Map<string, THREE.Object3D>();
  private bedroomLoadStarted = false;
  private readonly guestBedroomEnabled = new URLSearchParams(location.search).get('guest') !== 'original';
  private guestBedroomSource?: THREE.Group;
  private guestBedroomLoadStarted = false;
  private readonly winterEnabled = new URLSearchParams(location.search).get('winter') !== 'original';
  private winterAsset?: THREE.Group;
  private winterLoadStarted = false;
  private garageLoading = false;
  private garageLoaded = false;
  private media?: ReturnType<typeof createMediaDevices>;
  private mediaAsset?: THREE.Group;
  private mediaState = initialMedia;
  private readonly mediaAudio: MediaAudio;
  private cloth?: TextilePress;
  private readonly reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

  constructor(private readonly host:HTMLElement,model:HouseModel,private readonly options:ViewerOptions){
    this.mediaAudio = new MediaAudio(options.onAudioError);
    this.model=model;this.view=options.view;this.display={...options.display};this.cutWalls=options.cutWalls;this.room=options.room;
    // Blender textile UVs already span 156 mm per tile. Match the web fabric map's scale.
    this.clothRoughness.repeat.setScalar(.156 / .24);
    this.clothRoughness.needsUpdate = true;
    this.lighting = options.lighting;
    this.lightingLook = lightingForRoom(this.lighting, this.room === 'living');
    this.diningLevel = this.lightingLook.level;
    this.dinnerMix = Number(this.lightingLook.dinner);
    this.renderer=new THREE.WebGLRenderer({antialias:false,alpha:false,powerPreference:'high-performance'});
    this.renderer.localClippingEnabled=true;this.renderer.setPixelRatio(1);this.renderer.outputColorSpace=THREE.SRGBColorSpace;this.renderer.toneMapping=THREE.ACESFilmicToneMapping;
    this.renderer.shadowMap.enabled=true;this.renderer.shadowMap.type=THREE.PCFSoftShadowMap;this.renderer.shadowMap.autoUpdate=false;
    this.camera.layers.enable(WEATHER_LAYER);
    this.renderer.info.autoReset=false;this.host.appendChild(this.renderer.domElement);
    this.controls=new OrbitControls(this.camera,this.renderer.domElement);this.controls.enableDamping=true;this.controls.dampingFactor=.09;
    this.controls.maxPolarAngle=Math.PI*.54;this.controls.minDistance=.3;this.controls.maxDistance=65;
    this.controls.enabled=false;
    const stageShape=new THREE.Shape().moveTo(-100,-100).lineTo(100,-100).lineTo(100,100).lineTo(-100,100).closePath();
    const p=architecture.pool;stageShape.holes.push(new THREE.Path().moveTo(p.x1,-p.z1).lineTo(p.x2,-p.z1).lineTo(p.x2,-p.z2).lineTo(p.x1,-p.z2).closePath());
    this.stage=new THREE.Mesh(new THREE.ShapeGeometry(stageShape),new THREE.MeshLambertMaterial({color:'#9a9e96'}));
    this.stage.rotation.x=-Math.PI/2;this.stage.position.y=-.26;this.stage.receiveShadow=true;this.scene.add(this.stage,...Object.values(this.groups));
    if (new URLSearchParams(location.search).get('lot') !== 'original') {
      this.lot = createHouseLot(this.materials);
      this.scene.add(this.lot);
      batchStaticMeshes(this.lot);
    }
    this.buildArchitecture(model);
    this.syncFurniture(model);
    this.ao=new CachedSSAOPass(this.scene,this.camera,WEATHER_LAYER);
    this.composer=new EffectComposer(this.renderer);this.composer.setPixelRatio(1);
    this.composer.addPass(new RenderPass(this.scene,this.camera));this.composer.addPass(this.ao);
    this.antialias=new SMAAPass(1,1);this.composer.addPass(this.antialias);this.motionAntialias=new ShaderPass(FXAAShader);this.motionAntialias.enabled=false;this.composer.addPass(this.motionAntialias);this.composer.addPass(new OutputPass());
    this.monitor=createPerformanceMonitor(this.host,this.camera,this.controls.target,this.invalidate);
    this.navigation=new HouseNavigation(this.camera,this.controls,this.host,this.onCameraChange,this.selectAt,()=>this.frame(),options.onContextMenu,{
      focus:point=>this.focusRoomAt(point),restore:()=>options.onRoomRestore?.()??false,
    });
    this.resize();this.setView(this.view);this.applyRoomScope();this.applyDisplay();
    this.controls.addEventListener('change',this.onCameraChange);
    document.addEventListener('visibilitychange',this.onVisibility);
    this.reducedMotion.addEventListener('change',this.invalidate);
    this.observer=new ResizeObserver(this.resize);this.observer.observe(this.host);
    this.ready=true;
    // Let the loading screen paint before decoding the detail packs. The first
    // canvas frame already uses the settled scene, including any local fallbacks.
    this.startupFrame=requestAnimationFrame(this.loadInitialAssets);
  }

  private environment(night:boolean){
    let environment=this.environments.get(night);
    if(!environment){
      environment=createOutdoorEnvironment(this.renderer,night);
      this.environments.set(night,environment);
    }
    return environment.target.texture;
  }

  private loadInitialAssets=()=>{
    this.startupFrame=undefined;
    if(this.disposed)return;
    const packs=[
      this.loadLivingFurniture(),this.loadMedia(),this.loadKitchenAsset(),this.loadOfficeAsset(),
      this.loadBedroomAsset(),this.loadGuestBedroomAsset(),this.loadWinterAsset(),this.loadGarageModels(),
    ];
    this.assetQueue.start();
    void Promise.allSettled(packs).then(()=>{
      if(this.disposed)return;
      this.startup='composite';
      this.invalidate();
    });
  };

  private loadSceneAsset(path:string,rooms:readonly RoomId[]){
    return this.assetQueue.add(async()=>{
      this.assetLoader??=Promise.all([
        import('three/examples/jsm/loaders/GLTFLoader.js'),
        import('three/examples/jsm/libs/meshopt_decoder.module.js'),
      ]).then(([{GLTFLoader},{MeshoptDecoder}])=>new GLTFLoader().setMeshoptDecoder(MeshoptDecoder));
      const loader=await this.assetLoader;
      if(this.disposed)throw new DOMException('Asset load cancelled.','AbortError');
      const {scene}=await loader.loadAsync(path);
      if(this.disposed){
        disposeSceneResources(scene);
        throw new DOMException('Asset load cancelled.','AbortError');
      }
      return scene;
    },()=>Number(rooms.includes(this.room)||(this.view==='Frente'&&rooms.includes('facade'))));
  }

  private makeArchitectureMesh(o:SceneObject,height=o.sz){
    const material=o.group.toLowerCase().includes('forros')?this.materials.ceilingPlaster:this.materials[o.material]||this.materials.warmWhite;
    const soften=['counter','cabinet','cabinetLight'].includes(o.material)&&!o.name.includes('recorte real')&&Math.min(o.sx,height,o.sy)>.024;
    const geometry=soften?new RoundedBoxGeometry(o.sx,height,o.sy,1,Math.min(.004,o.sx/8,height/8,o.sy/8)):new THREE.BoxGeometry(o.sx,height,o.sy);
    const vertices=geometry.getAttribute('position'),normals=geometry.getAttribute('normal'),uv=geometry.getAttribute('uv');
    for(let i=0;i<vertices.count;i++){
      const x=vertices.getX(i),y=vertices.getY(i),z=vertices.getZ(i);
      const axis=soften?Math.floor(i/(vertices.count/6)/2):-1;
      if(axis===1||axis<0&&Math.abs(normals.getY(i))>.5)uv.setXY(i,x+o.x,z+o.y);
      else if(axis===0||axis<0&&Math.abs(normals.getX(i))>.5)uv.setXY(i,z+o.y,y+o.z);
      else uv.setXY(i,x+o.x,y+o.z);
    }
    // Architecture already uses continuous world-meter UVs across adjacent slabs.
    geometry.userData.surfaceUVs=true;
    const box=new THREE.Mesh(geometry,material);box.position.set(o.x,o.z-o.sz/2+height/2,o.y);box.rotation.y=-(o.rotation||0)*Math.PI/180;
    box.name=o.name;box.castShadow=o.material!=='glass';box.receiveShadow=true;
    if(o.material!=='glass')return box;
    const group=new THREE.Group();group.add(box);const t=.035,alongZ=o.sx<o.sy;
    for(const sign of [-1,1]){
      const vertical=new THREE.Mesh(new THREE.BoxGeometry(alongZ?Math.max(.055,o.sx):t,o.sz+.06,alongZ?t:Math.max(.055,o.sy)),this.materials.black);
      vertical.position.set(o.x+(alongZ?0:sign*o.sx/2),o.z,o.y+(alongZ?sign*o.sy/2:0));vertical.castShadow=true;group.add(vertical);
      const horizontal=new THREE.Mesh(new THREE.BoxGeometry(alongZ?Math.max(.055,o.sx):o.sx+.06,t,alongZ?o.sy+.06:Math.max(.055,o.sy)),this.materials.black);
      horizontal.position.set(o.x,o.z+sign*o.sz/2,o.y);horizontal.castShadow=true;group.add(horizontal);
    }
    return group;
  }

  private buildArchitecture(model:HouseModel){
    const objects=model.objects.filter(object=>!object.furniture);
    this.architectureSignature=JSON.stringify(objects);
    this.kitchenKey = kitchenLayoutKey(objects);
    this.livingRackCompatible = hasOriginalLivingRack(objects);
    this.groups.livingRack.visible = true;
    for(const o of removeOriginalArchitectureOverlaps(objects)){
      const group=o.group.toLowerCase();
      if(o.name==='Moldura clara do pano de vidro'||o.name.includes('Palmeira -'))continue;
      const target=isKitchenBuiltIn(o)?this.groups.kitchenBuiltIns:isLivingRackPart(o)?this.groups.livingRack:group==='fachada'?this.groups.facadeEnvelope:group.includes('parede')?this.groups.walls:group.includes('forro')?this.groups.ceiling:group.includes('cobertura')?this.groups.roof:group==='pisos'?this.groups.floor:group.includes('terreno')||group.includes('paisagismo')?this.groups.site:this.groups.solid;
      const mesh=this.makeArchitectureMesh(o);
      target.add(mesh);
      if(target===this.groups.walls&&o.z-o.sz/2<1.15)this.groups.lowWalls.add(this.makeArchitectureMesh(o,o.keepFullHeight?o.sz:Math.min(o.sz,1.15-(o.z-o.sz/2))));
      if(o.material==='light'){
        const id=o.name==='Luz indireta do painel'?'living-tv-backlight':`built-in-${o.name}-${o.x}-${o.y}`;
        mesh.traverse(part=>{if(part instanceof THREE.Mesh)fixtureSurface(part,id);});
        const light=fixtureLight(cycleLight(new THREE.PointLight('#ffcb85',0,4,2),.2,3),id);
        light.position.set(o.x,o.z-.12,o.y);this.groups.solid.add(light);
      }
    }
    this.facade=addFacadeDetails(this.scene,this.materials,{evening:false,roof:true,site:true});
    this.patio=addPatioDetails(this.scene,this.materials,{roof:true,site:true});
    this.references=addReferenceScenes(this.scene,this.materials);this.references.officeDoor.setOpen(!!this.options.officeDoorOpen);
    this.media = createMediaDevices(this.references.tv, this.references.groups);
    if (this.mediaAsset) this.media.load(this.mediaAsset);
    const fittings = this.references.groups.get('kitchen')!.getObjectByName(kitchenDetailMeshName)!;
    batchStaticMeshes(fittings);
    batchStaticMeshes(this.references.groups.get('kitchen')!.getObjectByName(kitchenOriginalStoolsName)!);
    for (const group of Object.values(this.references.officeFittings)) batchStaticMeshes(group);
    this.garageLoaded = false;
    delete this.host.dataset.garageModels;
    for (const car of this.references.garageCars.values()) {
      car.userData.batchBoundary = true;
      batchStaticMeshes(car.getObjectByName(originalCarFront)!);
      batchStaticMeshes(car);
    }
    for(const [x,z,height] of [[8.5,2.8,2.68],[8.1,17,4.4],[8.1,14,4.4],[5.1,1.6,2.68],[8.3,9.3,2.68],[4.45,11.85,2.68]]){
      const id=`ceiling-${x}-${z}`;
      const glow=fixtureLight(cycleLight(new THREE.SpotLight('#ffddb1',0,6,Math.PI*.38,.75,2),.12,16),id);glow.position.set(x,height,z);glow.target.position.set(x,0,z);
      glow.castShadow=z===11.85||z===17||z===1.6;glow.shadow.mapSize.set(1024,1024);glow.shadow.bias=-.0003;glow.shadow.normalBias=.025;
      const room=interiorAt(new THREE.Vector3(x,height,z));if(room)glow.userData.bakeBounds={...room.bounds,y1:0,y2:room.height};
      this.groups.solid.add(glow,glow.target);
      if (z === 17) this.loungeSpot = glow;
      const disk=fixtureSurface(new THREE.Mesh(new THREE.CylinderGeometry(.075,.075,.025,16),this.materials.light),id);disk.position.set(x,height+.08,z);this.groups.ceiling.add(disk);
    }
    this.treeWind.prepare();
    for(const group of Object.values(this.groups))batchStaticMeshes(group);
    for(const group of Object.values(this.references.reviewFittings))batchStaticMeshes(group);
    // Visibility groups are separate batches, so toggles never rebuild geometry.
    if(this.facade){for(const group of this.facade.children.filter(child=>child instanceof THREE.Group))batchStaticMeshes(group);batchStaticMeshes(this.facade);}
    if(this.patio){for(const group of this.patio.root.children.filter(child=>child instanceof THREE.Group))batchStaticMeshes(group);batchStaticMeshes(this.patio.root);}
    if(this.references){for(const group of this.references.groups.values())batchStaticMeshes(group);batchStaticMeshes(this.references.ceiling);}
    this.dayNight=createDayNightController(this.scene,this.renderer,night=>this.environment(night),this.lightingLook.night,['Frente','Piscina','Entrar'].includes(this.view),this.fixtureOverrides);
    this.dayNight.setCloudCover(this.weatherScene.cloud);
    this.localLights.clear();this.scene.traverse(object=>{if((object instanceof THREE.PointLight||object instanceof THREE.SpotLight)&&object.userData.cycle)this.localLights.add(object);});
    this.scene.updateMatrixWorld(true);this.localVolume=createLocalLightVolume(this.localLights);this.localVolume.install(this.scene);
    for(const id of this.fixtureOverrides.keys())this.localVolume.excludeFixture(id,true);
    this.treeWind.install();
    this.rainEffects.setShelters(model.objects);
    this.updateDiningLights(0);
    this.applyLivingFittings();
    this.applyKitchenAsset();
    this.applyOfficeFittings();
    this.applyBedroomFittings();
    this.applyWinterAsset();
    this.renderer.shadowMap.needsUpdate=true;
  }

  private syncFurniture(model:HouseModel){
    const next=new Map(model.objects.filter(object=>object.furniture).map(object=>[object.id!,object]));
    for(const [id,object] of this.meshes)if(!next.has(id)){this.releaseFurniture(object);this.meshes.delete(id);this.furnitureData.delete(id);}
    for(const [id,o] of next){
      const previous=this.furnitureData.get(id);
      const changed=!previous||['sx','sy','sz','material','name'].some(key=>previous[key as keyof SceneObject]!==o[key as keyof SceneObject]);
      if(changed){
        const old=this.meshes.get(id);if(old)this.releaseFurniture(old);
        const object = this.createBlenderFurniture(o) ?? createFurniture(o,this.materials);
        if (!object.userData.blenderFurniture) batchStaticMeshes(object);
        object.traverse(child=>{child.userData={...child.userData,id,furniture:true};if(child instanceof THREE.Mesh&&Object.values(this.materials).includes(child.material))child.material=child.material.clone();});this.scene.add(object);
        if(o.name.toLowerCase().includes('abajur'))this.registerMovableLamp(object,o);
        this.localVolume?.install(object);this.clipMaterials(object);this.meshes.set(id,object);
      }
      const object=this.meshes.get(id)!;
      object.position.set(o.x,o.z-o.sz/2+.055,o.y);object.rotation.y=-(o.rotation||0)*Math.PI/180;
      const room=getRoom(this.room);object.visible=!room||containsPoint(room,o.x,o.y,.15);
      this.furnitureData.set(id,{...o});
    }
    if(this.localLights?.size)this.updateLightRegion();
  }

  private registerMovableLamp(root:THREE.Object3D,item:SceneObject) {
    const id=item.id!;
    const diffusers=new Set<THREE.MeshStandardMaterial>();
    root.traverse(object=>{
      if(!(object instanceof THREE.Mesh))return;
      fixtureSurface(object,id);
      for(const material of Array.isArray(object.material)?object.material:[object.material]){
        if(material instanceof THREE.MeshStandardMaterial&&material.userData.fixtureId===id)diffusers.add(material);
      }
    });
    const light=fixtureLight(cycleLight(new THREE.PointLight('#ffdfac',0,2.8,2),.04,2.2),id);
    light.userData.movableFixture=true;
    light.position.y=item.sz*.58;
    root.add(light);
    this.localLights.add(light);
    this.dayNight?.addLight(light);
    this.dayNight?.addEmissiveMaterials(diffusers);
  }

  private createBlenderFurniture(object: SceneObject) {
    const guestBedroom = guestBedroomFurnitureKey(object);
    const guestTemplate = guestBedroom && this.guestBedroomSource?.children.find(child => child.userData.assetKey === guestBedroom);
    if (guestTemplate) return this.cloneBlenderFurniture(guestTemplate, true);
    const bedroom = bedroomFurnitureKey(object);
    const bedroomTemplate = bedroom && this.bedroomTemplates.get(bedroom);
    if (bedroomTemplate) return this.cloneBlenderFurniture(bedroomTemplate,true);
    const office = officeFurnitureKey(object);
    const officeTemplate = office && this.officeTemplates?.get(office);
    if (officeTemplate) return this.cloneBlenderFurniture(officeTemplate, true);

    let template: THREE.Object3D | undefined;
    if (this.livingVariant === 'pilot') {
      if (this.room === 'living' && object.id === pilotId &&
          pilotFields.every(field => object[field] === pilotSource[field])) template = this.livingSource;
    } else {
      const key = livingAssetKey(object);
      if (key) template = this.livingTemplates?.get(key);
    }
    if (template) return this.cloneBlenderFurniture(template, this.livingVariant !== 'pilot');
  }

  private cloneBlenderFurniture(template: THREE.Object3D, keepTextileFinish = false) {
    const root = template.clone(true);
    root.userData.blenderFurniture = true;
    root.traverse(child => {
      if (!(child instanceof THREE.Mesh)) return;
      child.geometry = child.geometry.clone();
      child.material = Array.isArray(child.material)
        ? child.material.map(material => material.clone()) : child.material.clone();
      const materials = Array.isArray(child.material) ? child.material : [child.material];
      for (const material of materials) if (!keepTextileFinish && material instanceof THREE.MeshStandardMaterial && textileMaterial(material)) {
        material.roughnessMap = this.clothRoughness;
        material.roughness = 1;
        material.normalScale.multiplyScalar(.82);
        if (material instanceof THREE.MeshPhysicalMaterial) {
          material.sheen = Math.max(.35, material.sheen);
          material.sheenRoughness = .78;
        }
      }
      child.castShadow = child.receiveShadow = true;
    });
    return root;
  }

  private refreshBlenderFurniture() {
    for (const [id, data] of this.furnitureData) {
      if (this.livingVariant === 'pilot' ? id === pilotId : livingAssetKey(data)) this.furnitureData.delete(id);
    }
    this.syncModel(this.model);
  }

  private applyLivingFittings() {
    if (!this.references || !this.livingTemplates.size) return;
    for (const key of livingFixedKeys) {
      if (key === 'tv-rack' && !this.livingRackCompatible) continue;
      const template = this.livingTemplates.get(key);
      if (!template) continue;
      const replacement = this.cloneBlenderFurniture(template, true);
      if (key === 'tv-rack') {
        replacement.position.set(6.75, .13, 17.39);
        replacement.rotation.y = -Math.PI / 2;
        this.references.groups.get('living')!.add(replacement);
        this.groups.livingRack.visible = false;
      } else {
        this.references.setLivingFurniture(key, replacement);
      }
      this.clipMaterials(replacement);
      this.localVolume?.install(replacement);
    }
  }

  private async loadLivingFurniture() {
    const pilot = this.livingVariant === 'pilot';
    if (!this.livingVariant || this.livingVariant === 'original' || this.livingLoadStarted ||
        (pilot ? this.room !== 'living' : this.room !== 'living' && this.room !== 'all')) return;
    this.livingLoadStarted = true;
    this.host.dataset.livingFurniture = 'loading';
    try {
      const path=pilot?'/pilot/living-coffee.glb':'/living/furniture.glb';
      const scene=pilot?await this.loadSceneAsset(path,['living']):await this.loadReviewAsset(path,livingReviewKeys,['living']);
      if (this.disposed) {
        disposeSceneResources(scene);
        return;
      }
      this.livingSource = scene;
      for (const child of scene.children) {
        if (typeof child.userData.assetKey === 'string') this.livingTemplates.set(child.userData.assetKey, child);
      }
      this.applyLivingFittings();
      this.refreshBlenderFurniture();
      this.host.dataset.livingFurniture = pilot ? 'pilot' : String(this.livingTemplates.size);
    } catch (error) {
      if (!this.disposed) {
        this.host.dataset.livingFurniture = 'fallback';
        console.warn('Living room asset could not be loaded.', error);
      }
    }
  }

  private applyOfficeFittings() {
    if (!this.references || !this.officeTemplates.size) return;
    const { officeFittings, officeDoor } = this.references;
    const destinations = [officeFittings.sageFittings, officeFittings.oakFittings, officeDoor.frame, officeDoor.leaf];
    const lights = new Set<THREE.MeshStandardMaterial>();
    for (const [index, key] of officeFixedKeys.entries()) {
      const original = destinations[index];
      const replacement = this.cloneBlenderFurniture(this.officeTemplates.get(key)!, true);
      // Nest inside the original frame/leaf. The existing hinge still owns the motion.
      original.children.forEach(child => { child.visible = false; });
      original.add(replacement);
      this.clipMaterials(replacement);
      replacement.traverse(object => {
        if (!(object instanceof THREE.Mesh)) return;
        if(object.material instanceof THREE.MeshStandardMaterial&&object.material.userData.officeLight===true){
          for(const lens of splitFixtureDiffusers(object,point=>{
            const shelf=THREE.MathUtils.clamp(Math.round((point.y-1.123)/.47),0,3);
            return `office-shelf-${shelf+1}`;
          }))lights.add(lens);
        }
      });
      this.localVolume?.install(replacement);
    }
    officeFittings.sageDecor.visible = false;
    officeFittings.oakDecor.visible = false;
    this.dayNight?.addEmissiveMaterials(lights);
  }

  private applyBedroomFittings() {
    if(!this.references||!this.bedroomTemplates.size)return;
    const headboard=this.cloneBlenderFurniture(this.bedroomTemplates.get('suite-headboard')!,true);
    this.references.reviewFittings.masterHeadboard.visible=false;
    this.references.groups.get('master')!.add(headboard);
    const diffusers=new Set<THREE.MeshStandardMaterial>();
    headboard.traverse(object=>{
      if(!(object instanceof THREE.Mesh))return;
      for(const material of Array.isArray(object.material)?object.material:[object.material]){
        if(material instanceof THREE.MeshStandardMaterial&&material.userData.fixtureId==='master-headboard')diffusers.add(material);
      }
    });
    this.dayNight?.addEmissiveMaterials(diffusers);
    this.clipMaterials(headboard);
    this.localVolume?.install(headboard);
  }

  private async loadBedroomAsset() {
    if(!this.bedroomEnabled||this.bedroomLoadStarted||!['all','master'].includes(this.room))return;
    this.bedroomLoadStarted=true;
    this.host.dataset.bedroomAsset='loading';
    try {
      const source=await this.loadReviewAsset('/primary-bedroom/furnishings.glb',bedroomReviewKeys,['master']);
      if(!source)return;
      this.bedroomSource=source;
      for(const child of source.children)this.bedroomTemplates.set(child.userData.assetKey,child);
      this.applyBedroomFittings();
      for(const [id,data] of this.furnitureData)if(bedroomFurnitureKey(data))this.furnitureData.delete(id);
      this.syncModel(this.model);
      this.host.dataset.bedroomAsset='active';
    } catch(error) {
      if(!this.disposed){
        this.host.dataset.bedroomAsset='fallback';
        console.warn('Bedroom asset could not be loaded.',error);
      }
    }
  }

  private async loadGuestBedroomAsset() {
    if (!this.guestBedroomEnabled || this.guestBedroomLoadStarted || !['all', 'guest'].includes(this.room)) return;
    this.guestBedroomLoadStarted = true;
    this.host.dataset.guestBedroomAsset = 'loading';
    try {
      const source = await this.loadReviewAsset('/guest-bedroom/furnishings.glb', guestBedroomReviewKeys,['guest']);
      if (!source) return;
      this.guestBedroomSource = source;
      for (const [id, data] of this.furnitureData) {
        if (guestBedroomFurnitureKey(data)) this.furnitureData.delete(id);
      }
      this.syncModel(this.model);
      this.host.dataset.guestBedroomAsset = 'active';
    } catch (error) {
      if (!this.disposed) {
        this.host.dataset.guestBedroomAsset = 'fallback';
        console.warn('Guest bedroom asset could not be loaded.', error);
      }
    }
  }

  private applyWinterAsset() {
    if(!this.references||!this.winterAsset)return;
    this.references.reviewFittings.winterLandscaping.visible=false;
    this.references.groups.get('winter')!.add(this.winterAsset);
    this.clipMaterials(this.winterAsset);
    this.localVolume?.install(this.winterAsset);
    this.treeWind.install();
  }

  private async loadWinterAsset() {
    if(!this.winterEnabled||this.winterLoadStarted||!['all','winter','corridor','office','guest'].includes(this.room))return;
    this.winterLoadStarted=true;
    this.host.dataset.winterAsset='loading';
    try {
      const asset=await this.loadReviewAsset('/winter-garden/garden.glb',winterReviewKeys,['winter','guest','office','corridor']);
      if(!asset)return;
      this.winterAsset=asset;
      asset.traverse(object=>{
        if(object instanceof THREE.Mesh){
          object.castShadow=!object.parent?.userData.smallGravel&&!object.userData.smallGravel;
          object.receiveShadow=true;
        }
      });
      this.applyWinterAsset();
      this.ao.invalidate();
      this.renderer.shadowMap.needsUpdate=true;
      this.invalidate();
      this.host.dataset.winterAsset='active';
    } catch(error) {
      if(!this.disposed){
        this.host.dataset.winterAsset='fallback';
        console.warn('Winter garden asset could not be loaded.',error);
      }
    }
  }

  private async loadReviewAsset(path:string,keys:readonly string[],rooms:readonly RoomId[]) {
    const scene=await this.loadSceneAsset(path,rooms);
    if(this.disposed){
      disposeSceneResources(scene);
      throw new DOMException('Asset load cancelled.','AbortError');
    }
    const present=new Set(scene.children.map(child=>child.userData.assetKey));
    if(!keys.every(key=>present.has(key))){
      disposeSceneResources(scene);
      throw new Error(`Missing review assets in ${path}`);
    }
    return scene;
  }

  private async loadOfficeAsset() {
    if (!this.officeEnabled || this.officeLoadStarted ||
        !['all','office','officeBath'].includes(this.room)) return;
    this.officeLoadStarted = true;
    this.host.dataset.officeAsset = 'loading';
    try {
      const scene=await this.loadReviewAsset('/office/office.glb',officeReviewKeys,['office','officeBath']);
      if(!scene)return;
      this.officeSource = scene;
      for (const root of scene.children) {
        if (typeof root.userData.assetKey === 'string') this.officeTemplates.set(root.userData.assetKey, root);
      }
      this.applyOfficeFittings();
      for (const [id,data] of this.furnitureData) {
        if (officeFurnitureKey(data)) this.furnitureData.delete(id);
      }
      this.syncModel(this.model);
      this.host.dataset.officeAsset = 'active';
    } catch (error) {
      if (!this.disposed) {
        this.host.dataset.officeAsset = 'fallback';
        console.warn('Office asset could not be loaded.', error);
      }
    }
  }

  private applyKitchenAsset() {
    const room = this.references?.groups.get('kitchen');
    const asset = this.kitchenAsset;
    if (!room || !asset) return;
    const layout = asset.children.find(child => typeof child.userData.layoutKey === 'string');
    const compatible = layout?.userData.layoutKey === this.kitchenKey;
    this.groups.kitchenBuiltIns.visible = !compatible;
    room.getObjectByName(kitchenDetailMeshName)!.visible = !compatible;
    room.getObjectByName(kitchenOriginalStoolsName)!.visible = !compatible || layout?.userData.includesStools !== true;
    room.getObjectByName(kitchenOriginalDiffusersName)!.visible = !compatible || !this.kitchenDiffusers.size;
    if (compatible) {
      room.add(asset);
      this.clipMaterials(asset);
      this.localVolume?.install(asset);
      this.dayNight?.addEmissiveMaterials(this.kitchenDiffusers);
    }
    this.host.dataset.kitchenAsset = compatible ? 'active' : 'custom-layout';
  }

  private async loadKitchenAsset() {
    if (!this.kitchenEnabled || this.kitchenLoadStarted || (this.room !== 'all' && this.room !== 'kitchen')) return;
    this.kitchenLoadStarted = true;
    this.host.dataset.kitchenAsset = 'loading';
    try {
      const scene=await this.loadSceneAsset('/kitchen/fittings.glb',['kitchen']);
      if (this.disposed) {
        disposeSceneResources(scene);
        return;
      }
      this.kitchenAsset = scene;
      scene.traverse(object => {
        if (!(object instanceof THREE.Mesh)) return;
        const materials = Array.isArray(object.material) ? object.material : [object.material];
        if(object.material instanceof THREE.MeshStandardMaterial&&object.material.userData.kitchenLight===true){
          const hood=object.material.name.toLowerCase().includes('coifa');
          for(const lens of splitFixtureDiffusers(object,point=>hood
            ? `kitchen-hood-${point.z<11.85?1:2}`
            : point.x<3.5?'kitchen-niche':'kitchen-return'))this.kitchenDiffusers.add(lens);
        }
        object.castShadow = materials.some(material => !material.transparent);
        object.receiveShadow = true;
      });
      this.applyKitchenAsset();
      this.ao.invalidate();
      this.renderer.shadowMap.needsUpdate = true;
      this.invalidate();
    } catch (error) {
      if (!this.disposed) {
        this.host.dataset.kitchenAsset = 'fallback';
        console.warn('Kitchen fittings could not be loaded.', error);
      }
    }
  }

  private async loadGarageModels() {
    if (!this.garageVariant || this.garageVariant === 'original' ||
        this.garageLoading || this.garageLoaded ||
        (this.room !== 'garage' && this.room !== 'facade' && this.view !== 'Frente')) return;
    this.garageLoading = true;
    this.host.dataset.garageModels = 'loading';
    let complete = 0;
    let fronts = 0;
    try {
      const kinds: CarKind[] = ['tiggo', 'volvo'];
      const results = await Promise.allSettled(kinds.map(async kind => {
        if (this.garageVariant !== 'fronts') {
          try {
            return { scene: await this.loadSceneAsset(`/garage/${kind}.glb`,['garage','facade']), full: true };
          } catch (error) {
            if (this.disposed) throw error;
            console.warn(`Using the previous ${kind} front because the full car could not load.`, error);
          }
        }
        return { scene: await this.loadSceneAsset(`/garage/${kind}-front.glb`,['garage','facade']), full: false };
      }));
      for (const [index, result] of results.entries()) {
        if (result.status === 'rejected') {
          if (!this.disposed) console.warn('Garage asset could not be loaded.', result.reason);
          continue;
        }
        const { scene: asset, full } = result.value;
        const kind = kinds[index];
        const car = this.references?.garageCars.get(kind);
        const original = car?.getObjectByName(originalCarFront);
        if (this.disposed || !car || !original) {
          disposeSceneResources(asset);
          continue;
        }
        asset.traverse(object => {
          if (!(object instanceof THREE.Mesh)) return;
          object.receiveShadow = true;
          const materials = Array.isArray(object.material) ? object.material : [object.material];
          object.castShadow = materials.some(material => !material.transparent);
        });
        if (full) {
          asset.name = car.name;
          asset.position.copy(car.position);
          asset.quaternion.copy(car.quaternion);
          asset.scale.copy(car.scale);
          car.parent!.add(asset);
          car.removeFromParent();
          disposeSceneResources(car);
          this.references!.garageCars.set(kind, asset);
          complete++;
        } else {
          car.add(asset);
          original.visible = false;
          fronts++;
        }
        this.clipMaterials(asset);
        this.localVolume?.install(asset);
      }
    } catch (error) {
      if (!this.disposed) console.warn('Garage model loader could not be started.', error);
    } finally {
      this.garageLoading = false;
      if (!this.disposed) {
        this.garageLoaded = true;
        this.host.dataset.garageModels = complete === 2 ? 'complete' : fronts === 2
          ? 'fronts' : complete || fronts ? 'partial' : 'fallback';
        if (complete || fronts) {
          this.ao.invalidate();
          this.renderer.shadowMap.needsUpdate = true;
          this.invalidate();
        }
      }
    }
  }

  private releaseFurniture(root:THREE.Object3D){
    if(this.cloth)for(let object:THREE.Object3D|null=this.cloth.mesh;object;object=object.parent){
      if(object===root){this.cloth=undefined;break;}
    }
    root.traverse(object=>{
      if((object instanceof THREE.PointLight||object instanceof THREE.SpotLight)&&object.userData.movableFixture){
        this.localLights.delete(object);
        this.dayNight?.removeLight(object);
      }
      if(object instanceof THREE.Mesh){
        object.geometry.dispose();
        for(const material of Array.isArray(object.material)?object.material:[object.material]){
          if(material instanceof THREE.MeshStandardMaterial&&material.userData.fixtureId)this.dayNight?.removeEmissiveMaterial(material);
          if(!Object.values(this.materials).includes(material))material.dispose();
        }
      }
    });
    root.removeFromParent();
  }

  syncModel(model:HouseModel){
    if(this.disposed)return;
    // Imports may replace architecture; ordinary furniture edits touch only their own GPU objects.
    const signature=JSON.stringify(model.objects.filter(o=>!o.furniture));
    if(signature!==this.architectureSignature){
      for(const group of Object.values(this.groups)){this.releaseFurniture(group);group.clear();this.scene.add(group);}
      if(this.facade){this.releaseFurniture(this.facade);this.facade=undefined;}
      if(this.patio){this.patio.dispose();this.releaseFurniture(this.patio.root);this.patio=undefined;}
      this.kitchenAsset?.removeFromParent();
      this.winterAsset?.removeFromParent();
      if(this.references){this.media?.dispose();this.releaseFurniture(this.references.root);this.references=undefined;}
      this.dayNight?.dispose();this.localVolume?.dispose();this.buildArchitecture(model);this.applyRoomScope();this.applyDisplay();void this.loadGarageModels();
    }
    this.model=model;this.syncFurniture(model);this.setSelected(this.selected);this.renderer.shadowMap.needsUpdate=true;this.ao.invalidate();this.patio?.invalidateReflection();this.invalidate();
  }

  private async loadMedia() {
    this.host.dataset.mediaAssets = 'loading';
    try {
      const scene=await this.loadSceneAsset('/media/devices.glb',['living','office','kitchen']);
      if (this.disposed) { disposeSceneResources(scene); return; }
      try { this.media!.load(scene); } catch (error) { disposeSceneResources(scene); throw error; }
      this.mediaAsset = scene;
      this.clipMaterials(this.references!.root);
      this.localVolume?.install(this.references!.root);
      this.ao.invalidate();
      this.renderer.shadowMap.needsUpdate = true;
      this.host.dataset.mediaAssets = 'active';
      this.invalidate();
    } catch (error) {
      if (this.disposed) return;
      this.host.dataset.mediaAssets = 'unavailable';
      console.warn('Could not load the local media models.', error);
    }
  }

  activateDevice(device: MediaDevice) {
    if (device === 'tv') {
      this.setMediaState(activateMedia(this.mediaState, device, performance.now()));
      if (this.mediaState.tvSince === null) this.mediaAudio.stop(device);
      else void this.mediaAudio.play(device);
      return;
    }
    if (this.options.onEcho?.(device)) return;
    void this.mediaAudio.play(device).then(duration => {
      if (duration === undefined || this.disposed) return;
      this.setMediaState(activateMedia(this.mediaState, device, performance.now(), duration || undefined));
    });
  }

  private setMediaState(state: MediaState) {
    this.mediaState = state;
    this.options.onMediaChange(this.mediaState);
    this.invalidate();
  }

  setSelected(id:string|null){
    this.selected=id;
    for(const [key,object] of this.meshes)object.traverse(child=>{if(child instanceof THREE.Mesh&&child.material instanceof THREE.MeshStandardMaterial&&!child.material.userData.fixtureId){
      const material=child.material;if(!material.userData.baseEmission)material.userData.baseEmission=material.emissive.clone();
      material.emissive.copy(material.userData.baseEmission);if(key===id){material.emissive.set('#806a45');material.emissiveIntensity=.22;}
    }});
    this.invalidate();
  }

  setLighting(state: LightingState) {
    const look = lightingForRoom(state, this.room === 'living');
    if (look.night !== this.lightingLook.night) {
      this.dayNight?.setNight(look.night);
      this.renderer.shadowMap.needsUpdate = true;
    }
    this.lighting = state;
    this.lightingLook = look;
    this.updateLightRegion();
    this.patio?.invalidateReflection();
    this.invalidate();
  }

  setWeather(weather: LocalWeather | null) {
    if (this.weather === weather) return;
    this.weather = weather;
    this.weatherScene = weatherLook(weather);
    this.dayNight?.setCloudCover(this.weatherScene.cloud);
    this.patio?.invalidateReflection();
    this.invalidate();
  }

  private updateDiningLights(dt: number) {
    const step = (current: number, target: number) => Math.abs(current - target) < .001
      ? target : THREE.MathUtils.damp(current, target, 12, dt);
    const level = step(this.diningLevel, this.lightingLook.level);
    const mix = this.room === 'living' ? step(this.dinnerMix, Number(this.lightingLook.dinner)) : 0;
    const changing = level !== this.diningLevel || mix !== this.dinnerMix;
    this.diningLevel = level;
    this.dinnerMix = mix;
    const pendant = this.references!.diningPendant.light;
    pendant.intensity = 23 * level / 100;
    pendant.visible = level > .01;
    const nightAmount = this.dayNight!.nightAmount;
    this.localVolume?.setNightAmount(nightAmount * (1 - .80 * mix));
    if (this.loungeSpot&&!this.fixtureOverrides.has(this.loungeSpot.userData.fixtureId)) {
      this.loungeSpot.intensity = THREE.MathUtils.lerp(.12, 16, nightAmount) * (1 - .85 * mix);
    }
    return changing;
  }

  private updateDiningAnchor() {
    let anchor: LightAnchor | null = null;
    if (this.room === 'living' && this.view !== 'Planta' && this.references) {
      this.camera.updateMatrixWorld();
      const position = this.references.diningPendant.shade.getWorldPosition(this.diningProjection);
      position.y += .22;
      position.project(this.camera);
      if (Math.abs(position.x) < .97 && Math.abs(position.y) < .94 && Math.abs(position.z) < 1) {
        const x = Math.round((position.x + 1) * this.width / 2);
        const y = Math.round((1 - position.y) * this.height / 2);
        anchor = { x, y, below: y < 142 };
      }
    }
    if (anchor?.x === this.diningAnchor?.x && anchor?.y === this.diningAnchor?.y) return;
    this.diningAnchor = anchor;
    this.options.onDiningAnchor(anchor);
  }
  setOfficeDoorOpen(open:boolean){this.options.officeDoorOpen=open;this.references?.officeDoor.setOpen(open);this.applyRoomScope();this.updateLightRegion();this.renderer.shadowMap.needsUpdate=true;this.ao?.invalidate();this.patio?.invalidateReflection();this.invalidate();}
  setDisplay(display:DisplayOptions,cutWalls:boolean){this.display={...display};this.cutWalls=cutWalls;this.applyDisplay();}
  setRoom(room:RoomId){
    if(this.room===room)return;
    const changePilotRoom = this.room === 'living' || room === 'living';
    this.room=room;this.options.onSelect(null);this.applyRoomScope();this.frame();
    this.setLighting(this.lighting);
    if(this.startup!=='ready')return;
    if (this.livingVariant === 'pilot' && this.livingSource && changePilotRoom) this.refreshBlenderFurniture();
    else void this.loadLivingFurniture();
    void this.loadGarageModels();
    void this.loadKitchenAsset();
    void this.loadOfficeAsset();
    void this.loadBedroomAsset();
    void this.loadGuestBedroomAsset();
    void this.loadWinterAsset();
  }
  private clipMaterials(root:THREE.Object3D){
    const planes=getRoom(this.room)?this.roomPlanes:null;
    root.traverse(object=>{
      if(!(object instanceof THREE.Mesh))return;
      for(const material of Array.isArray(object.material)?object.material:[object.material]){
        // The animated water/caustics are wholly inside the pool region.
        if(material instanceof THREE.ShaderMaterial)continue;
        const changed=(material.clippingPlanes?.length||0)!==(planes?.length||0);
        material.clippingPlanes=planes;material.clipShadows=true;if(changed)material.needsUpdate=true;
      }
    });
  }
  private get guestGardenVisible(){return this.room==='guest'&&this.view==='Entrar';}
  private applyRoomScope(){
    const requested=getRoom(this.room),connected=!!this.options.officeDoorOpen&&['office','officeBath'].includes(this.room);
    const garden=this.guestGardenVisible?getRoom('winter'):undefined;
    const room=connected&&requested?{...requested,bounds:{...getRoom('office')!.bounds,z1:.15}}
      :garden&&requested?{...requested,bounds:{...requested.bounds,z1:garden.bounds.z1}}:requested;
    if(room)updateRoomPlanes(this.roomPlanes,room);
    this.clipMaterials(this.scene);this.ao?.setClippingPlanes(room?this.roomPlanes:null);
    this.stage.visible=!room&&(!this.lot||!this.display?.site);
    if(this.patio)this.patio.root.visible=!room||this.room==='pool';
    if(this.facade)this.facade.visible=!room||['facade','garage','living'].includes(this.room);
    if(this.references)for(const [id,group] of this.references.groups)group.visible=!room||id===this.room||id===garden?.id||(connected&&['office','officeBath'].includes(id))||(this.room==='facade'&&id==='garage')||(this.room==='garage'&&id==='facade');
    if(this.references)this.references.officeDoor.root.visible=!room||this.room==='office'||this.room==='officeBath';
    for(const [id,object] of this.meshes){const data=this.furnitureData.get(id);object.visible=!requested||!!data&&containsPoint(requested,data.x,data.y,.15);}
    this.ao?.invalidate();this.invalidate();
  }
  private applyDisplay(){
    this.inside=!!interiorAt(this.camera.position);
    const interior=this.inside||this.view==='Entrar';
    const cut=this.cutWalls&&!interior&&!['Frente','Piscina'].includes(this.view)&&!['facade','garage','pool'].includes(this.room);
    const roof=interior||this.display.roof;
    if (this.lot) {
      this.lot.visible = this.room === 'all' && this.display.site;
      this.stage.visible = this.room === 'all' && !this.lot.visible;
    }
    const exterior = ['Frente','Piscina','Entrar'].includes(this.view);
    const diorama = !!this.lot?.visible && ['3D','Planta'].includes(this.view) && !interior;
    this.dayNight?.setExterior(exterior,diorama);
    this.groups.floor.visible=this.display.floor!==false;
    this.groups.walls.visible=interior||this.display.walls&&!cut;this.groups.lowWalls.visible=!interior&&this.display.walls&&cut;
    this.groups.roof.visible=roof;this.groups.ceiling.visible=roof;this.groups.facadeEnvelope.visible=this.display.walls&&(!getRoom(this.room)||['facade','living','garage'].includes(this.room));this.groups.site.visible=this.display.site&&(!getRoom(this.room)||['facade','garage','pool','winter'].includes(this.room));
    if(this.references)this.references.ceiling.visible=roof;
    if(this.facade){this.facade.getObjectByName('Detalhes dependentes da cobertura')!.visible=roof;this.facade.getObjectByName('Jardim frontal detalhado')!.visible=this.display.site;}
    if(this.patio){this.patio.roof.visible=roof;this.patio.site.visible=this.display.site;}
    this.renderer.shadowMap.needsUpdate=true;this.ao?.invalidate();this.patio?.invalidateReflection();this.updateLightRegion();this.invalidate();
  }
  setView(view:string){
    if(this.view===view&&this.ready)return;
    const gardenWasVisible=this.guestGardenVisible;
    this.navigation?.configure(view);this.view=view;
    if(gardenWasVisible!==this.guestGardenVisible)this.applyRoomScope();
    this.frame();
    (this.stage.material as THREE.MeshLambertMaterial).color.set(['Frente','Piscina'].includes(view)?'#9a9e96':'#151a18');
    if(this.startup==='ready')void this.loadGarageModels();
  }
  frame(){
    this.navigation?.reset();
    const room=getRoom(this.room);this.camera.fov=this.view==='Entrar'?(this.room==='office'?76:65):this.view==='Piscina'?52:42;let preset=cameras[this.view]||cameras['3D'];
    if(room){
      const b=room.bounds,cx=(b.x1+b.x2)/2,cz=(b.z1+b.z2)/2,span=Math.max(b.x2-b.x1,b.z2-b.z1);
      if(this.view==='Entrar')preset={position:room.inside,target:room.look};
      else if(this.view==='Planta')preset={position:[cx,span*1.9+3,cz],target:[cx,0,cz]};
      else if(this.room==='facade')preset={position:room.inside,target:room.look};
      else {const extent=Math.max(span,3.6);preset={position:[cx+extent*(this.room==='kitchen'?.94:-.94),extent*1.05+2,cz+extent*(this.room==='kitchen'?-1.18:1.18)],target:[cx,1.0,cz]};}
    }
    if(this.view==='Planta')this.camera.up.set(0,0,-1);else this.camera.up.set(0,1,0);
    this.camera.position.set(...preset.position);this.controls.target.set(...preset.target);this.camera.updateProjectionMatrix();
    if((this.view==='3D'||this.view==='Planta')&&this.room!=='facade'){
      const bounds=room?new THREE.Box3(new THREE.Vector3(room.bounds.x1,room.id==='pool'?-1.32:0,room.bounds.z1),new THREE.Vector3(room.bounds.x2,room.height,room.bounds.z2)):modelViewBounds(this.model.objects);
      if (!room && this.lot && this.display.site) bounds.union(lotBounds);
      const overview=this.view==='3D'&&!room;
      const fit=fitCameraToBounds(this.camera,bounds,this.camera.position.clone().sub(this.controls.target),overview?1.07:1.12,overview);
      this.controls.target.copy(fit.target);this.controls.maxDistance=Math.max(65,fit.distance*1.2);
    }
    this.camera.lookAt(this.controls.target);this.controls.update();this.camera.updateMatrixWorld();
    this.applyDisplay();this.ao?.invalidate();this.patio?.invalidateReflection();this.invalidate();
  }
  setNavigationTool(tool:NavigationTool){this.navigation.setTool(tool);}
  rotateView(angle:number){this.navigation.rotateBy(angle);}
  zoom(factor:number){const distance=this.camera.position.distanceTo(this.controls.target),next=THREE.MathUtils.clamp(distance*factor,this.controls.minDistance,this.controls.maxDistance);this.camera.position.sub(this.controls.target).multiplyScalar(next/Math.max(distance,.0001)).add(this.controls.target);this.controls.update();this.navigation.enforceGround();this.onCameraChange();}
  private updateLightRegion(active=this.lightingLook.night||(this.dayNight?.nightAmount||0)>.001){
    // Keep all fixtures in overview/interiors. Exterior closeups do not evaluate hidden rooms' lights.
    if(!this.localLights.size)return;
    const room=getRoom(this.room);
    const adjacent=this.guestGardenVisible?getRoom('winter')
      :this.options.officeDoorOpen&&(this.room==='office'||this.room==='officeBath')
        ?getRoom(this.room==='office'?'officeBath':'office'):undefined;
    for(const light of this.localLights){
      const {x,z}=light.getWorldPosition(this.lightPosition);
      const state=this.fixtureOverrides.get(light.userData.fixtureId);
      const lit=state??(active&&!this.localVolume?.baked.has(light));
      const inScope=!room||containsPoint(room,x,z,.20)||!!adjacent&&containsPoint(adjacent,x,z,.20);
      light.visible=lit&&inScope&&(this.view==='Frente'?z>=12:this.view==='Piscina'?z<=13:true);
    }
  }
  private requestFrame(){
    if(this.frameId===undefined&&this.ready&&!this.disposed&&!document.hidden&&this.startup!=='details'){
      this.frameId=requestAnimationFrame(this.animate);
    }
  }
  private invalidate=()=>{this.dirty=true;this.requestFrame();};
  private onCameraChange=()=>{this.lastMotion=performance.now();this.ao.invalidate();this.invalidate();};
  private resize=()=>{if(!this.host.isConnected||this.disposed)return;this.width=Math.max(1,this.host.clientWidth);this.height=Math.max(1,this.host.clientHeight);this.camera.aspect=this.width/this.height;this.camera.updateProjectionMatrix();this.applyResolution();};
  private applyResolution(){
    const ratio=Math.min(Math.max(devicePixelRatio,1.5),2,Math.sqrt(8_300_000/(this.width*this.height)))*this.adaptiveScale;
    const width=Math.max(1,Math.floor(this.width*ratio)),height=Math.max(1,Math.floor(this.height*ratio));
    this.resolution=ratio;this.renderer.setDrawingBufferSize(this.width,this.height,ratio);
    this.renderer.domElement.style.width='100%';this.renderer.domElement.style.height='100%';
    this.composer.setSize(width,height);this.motionAntialias.material.uniforms.resolution.value.set(1/width,1/height);
    this.ao.invalidate();this.invalidate();
  }
  private updateQuality(cost:number,moving:boolean,now:number){
    if(!moving){this.renderSamples.length=0;return;}
    this.renderSamples.push(cost);if(this.renderSamples.length<14||now-this.lastQualityChange<500)return;
    const mean=this.renderSamples.reduce((sum,value)=>sum+value,0)/this.renderSamples.length;this.renderSamples=[];
    const next=mean>17?Math.max(.60,this.adaptiveScale*.8):this.adaptiveScale;
    if(Math.abs(next-this.adaptiveScale)>.02){this.adaptiveScale=next;this.lastQualityChange=now;this.applyResolution();}
  }

  private animate=(now:number)=>{
    let active=false;
    try{active=!this.disposed&&!document.hidden&&this.renderFrame(now);}
    catch(error){
      if(this.startup==='ready')throw error;
      this.dispose();
      this.options.onStartupError?.(error);
    }finally{this.frameId=undefined;}
    if(this.startup!=='details'&&(active||this.dirty))this.requestFrame();
    else this.lastFrame=0;
  };

  private renderFrame(now:number){
    const rawDt=this.lastFrame?(now-this.lastFrame)/1000:1/60;this.lastFrame=now;const dt=Math.min(rawDt,.05);
    const benchmark=this.monitor.beforeFrame(now);if(benchmark)this.onCameraChange();
    this.navigation.update(dt);
    this.controls.update();this.navigation.enforceGround();if(!!interiorAt(this.camera.position)!==this.inside)this.applyDisplay();const moving=now-this.lastMotion<160;
    const changingLight = this.dayNight!.update(dt);
    const changingDinner = this.updateDiningLights(dt);
    if (changingLight && !this.lightingLook.night && this.dayNight!.nightAmount <= .001) this.updateLightRegion(false);
    const poolOccluded=this.display.roof&&this.camera.position.y<3.4&&this.camera.position.z>12.5;
    let waterVisible = false;
    const activeMedia = this.mediaState.tvSince !== null || Object.keys(this.mediaState.echoes).length > 0;
    const outdoorView = ['all', 'facade', 'garage', 'pool', 'winter'].includes(this.room);
    const windSpeed = this.weather?.windSpeed ?? 0;
    const windGusts = this.weather?.windGusts ?? 0;
    const allowWind = outdoorView && this.display.site && !this.reducedMotion.matches
      && (this.treeWindActive || Math.max(windSpeed, windGusts) > .35);
    const allowRain = outdoorView && this.view !== 'Planta' && (this.rainActive || this.weatherScene.rain > 0);
    if (activeMedia || (this.patio!.root.visible && !poolOccluded) || allowWind || allowRain) {
      this.camera.updateMatrixWorld();
      this.projection.multiplyMatrices(this.camera.projectionMatrix,this.camera.matrixWorldInverse);
      this.frustum.setFromProjectionMatrix(this.projection);
      waterVisible = this.patio!.root.visible && !poolOccluded && this.patio!.isVisible(this.frustum);
    }
    const media = activeMedia ? expireEchoes(this.mediaState, now) : this.mediaState;
    if (media !== this.mediaState) {
      this.setMediaState(media);
    }
    const changingMedia = (activeMedia || this.dirty) && this.media!.update(media, now, this.frustum, this.room, this.view === 'Planta');
    const changingCloth = !!this.cloth;
    if (this.cloth && !this.cloth.update(now)) {
      this.cloth = undefined;
      this.ao.invalidate();
    }
    this.patio!.setReflectionActive(waterVisible);
    const animationFrameDue = now - this.lastRender >= (moving ? 0 : 32);
    const animateWater = waterVisible && animationFrameDue;
    let changingRain = false;
    if ((allowRain || this.rainActive) && (animationFrameDue || this.dirty)) {
      const rainVisible = allowRain && this.frustum.intersectsBox(this.rainEffects.bounds);
      changingRain = this.rainEffects.update(now / 1000, Math.min((now - this.lastRainUpdate) / 1000, .05),
        this.weatherScene.rain, this.weatherScene.windX, this.weatherScene.windZ, rainVisible, this.reducedMotion.matches);
      this.rainActive = changingRain || (rainVisible && this.weatherScene.rain > 0);
      this.lastRainUpdate = now;
    }
    const windVisible = allowWind && this.treeWind.isVisible(this.frustum);
    if (!windVisible && this.treeWindActive) {
      this.treeWind.reset();
      this.treeWindActive = false;
      this.invalidate();
    }
    if(!moving&&this.adaptiveScale<1&&now-this.lastMotion>450){this.adaptiveScale=1;this.applyResolution();}
    const mustContinue=moving||this.navigation.movingByKeyboard||this.adaptiveScale<1||benchmark||changingLight||changingDinner||
      changingMedia||Object.keys(media.echoes).length>0||changingCloth||waterVisible||this.rainActive||windVisible;
    if(!this.dirty&&!changingLight&&!changingDinner&&!changingMedia&&!changingCloth&&!animateWater&&!benchmark&&!changingRain&&!(windVisible&&animationFrameDue))return mustContinue;
    this.dirty=false;
    if (windVisible) {
      this.treeWindActive = this.treeWind.update(now / 1000, windSpeed, this.weather?.windDirection ?? 0, windGusts);
    }
    this.updateDiningAnchor();
    this.ao.enabled=!moving;this.antialias.enabled=!moving;this.motionAntialias.enabled=moving;
    const distantPool=this.room==='all'&&this.view==='3D'&&this.camera.position.distanceToSquared(poolCenter)>20*20;
    this.patio!.update(now/1000,this.dayNight!.nightAmount,this.dayNight!.sunDirection,moving,this.dayNight!.cloudAmount,distantPool);
    this.renderer.info.reset();const start=performance.now();this.composer.render(dt);const cost=performance.now()-start;
    this.monitor.afterFrame((now-this.lastRender)/1000,cost,this.renderer.info.render.calls,this.renderer.info.render.triangles);
    this.updateQuality(Math.max(cost,Math.min(rawDt*1000,80)-2),moving,now);this.lastRender=now;
    if(this.startup==='composite'){
      this.startup='ready';
      this.controls.enabled=true;
      this.host.dataset.sceneReady='true';
      this.options.onReady?.();
    }
    // One final frame restores cached contact shadows after interaction/damping settles.
    if(moving)this.dirty=true;
    return mustContinue;
  }
  private stopFrames(){
    if(this.frameId!==undefined)cancelAnimationFrame(this.frameId);
    this.frameId=undefined;
    this.lastFrame=0;
  }
  private onVisibility=()=>{this.stopFrames();if(!document.hidden)this.invalidate();};
  private canPick(hit: THREE.Intersection) {
    for (let object: THREE.Object3D|null = hit.object; object; object = object.parent) if (!object.visible) return false;
    return this.pointInScope(hit.point);
  }

  private pointInScope(point:THREE.Vector3) {
    return this.room === 'all' || this.roomPlanes.every(plane => plane.distanceToPoint(point) >= 0);
  }

  private aimRay(x:number,y:number){
    const rect=this.renderer.domElement.getBoundingClientRect();
    if(!rect.width||!rect.height)return false;
    this.pointer.set((x-rect.left)/rect.width*2-1,1-(y-rect.top)/rect.height*2);
    this.camera.updateMatrixWorld();
    this.raycaster.setFromCamera(this.pointer,this.camera);
    return true;
  }

  private focusRoomAt({x,y}:SceneMenuPoint) {
    if(!this.options.onRoomFocus||!this.aimRay(x,y))return;
    const {site,...architectureGroups}=this.groups;
    const roots=[...Object.values(architectureGroups),...this.meshes.values(),this.references?.root,this.patio?.root,this.facade]
      .filter((root):root is THREE.Object3D=>!!root?.visible);
    const hit=this.raycaster.intersectObjects(roots,true).find(candidate=>{
      if(!(candidate.object instanceof THREE.Mesh)||!this.canPick(candidate))return false;
      const materials=candidate.object.material;
      const material=Array.isArray(materials)?materials[candidate.face?.materialIndex??0]:materials;
      return material?.visible&&(!material.transparent||material.opacity>.3);
    });

    let room:RoomId|undefined;
    if(hit){
      // Tagged room fittings and furniture origins remain stable across walls and model batches.
      for(let object:THREE.Object3D|null=hit.object;object&&!room;object=object.parent){
        room=getRoom(object.userData.room)?.id;
      }
      const furniture=this.furnitureData.get(hit.object.userData.id);
      room??=furniture&&roomAtPlan(furniture.x,furniture.y,0)?.id;
      room??=roomAtPlan(hit.point.x,hit.point.z)?.id;
    }else if(!this.groups.floor.visible){
      const floor=this.raycaster.ray.intersectPlane(this.roomFloor,this.roomFloorHit);
      const openRoom=floor&&this.pointInScope(floor)&&roomAtPlan(floor.x,floor.z,0);
      if(openRoom&&openRoom.id!=='facade')room=openRoom.id;
    }
    if(!room)return;
    if(room===this.room)this.frame();
    else this.options.onRoomFocus(room);
  }

  private pickMedia(furnitureHit?: THREE.Intersection) {
    if (!this.media || this.view === 'Planta') return;
    const hit = this.raycaster.intersectObjects([...this.media.devices.keys()], true)
      .find(candidate => this.canPick(candidate) && !(candidate.object instanceof THREE.Mesh && candidate.object.material instanceof THREE.ShaderMaterial));
    if (!hit || (furnitureHit && furnitureHit.distance < hit.distance - .006)) return;
    const blockers = [...Object.values(this.groups), this.references!.root];
    const blocked = this.raycaster.intersectObjects(blockers, true).some(candidate => {
      if(candidate.distance >= hit.distance - .006 || !this.canPick(candidate)) return false;
      return candidate.object instanceof THREE.Mesh && !(candidate.object.material instanceof THREE.ShaderMaterial)
        && !(candidate.object.material instanceof THREE.Material && candidate.object.material.transparent);
    });
    if (blocked) return;
    for (let object: THREE.Object3D|null = hit.object; object; object = object.parent) {
      const device = this.media.devices.get(object);
      if (device) return device;
    }
  }

  private selectAt=(event:PointerEvent)=>{
    if(!this.aimRay(event.clientX,event.clientY))return;
    const hit=this.raycaster.intersectObjects([...this.meshes.values()].filter(object=>object.visible),true).find(hit=>this.canPick(hit));
    const device = this.pickMedia(hit);
    if (device) { this.activateDevice(device); return true; }
    const {site,...architecture}=this.groups;
    const roots=[...Object.values(architecture),...this.meshes.values(),this.references?.root,this.facade,this.patio?.root]
      .filter((root):root is THREE.Object3D=>!!root?.visible);
    const fixture=this.view!=='Planta'&&fixtureAt(this.raycaster.intersectObjects(roots,true),candidate=>this.canPick(candidate));
    if(fixture){
      this.toggleFixture(fixture);
      return true;
    }
    if (hit?.face && hit.object instanceof THREE.Mesh && hit.object.material instanceof THREE.Material
        && textileMaterial(hit.object.material) && this.view !== 'Planta' && !this.reducedMotion.matches) {
      this.cloth?.reset();
      this.cloth = new TextilePress(hit.object, hit, performance.now());
      this.ao.invalidate();
      this.invalidate();
    }
    this.options.onSelect(hit?.object.userData.id||null);
  };

  private toggleFixture(id:string){
    const on=id==='living-pendant' ? this.lightingLook.level<=.01
      : !(this.fixtureOverrides.get(id)??this.lightingLook.night);
    if(id==='living-pendant')this.options.onDiningToggle(on);
    else {
      this.fixtureOverrides.set(id,on);
      this.localVolume?.excludeFixture(id,true);
      this.dayNight?.refreshFixtures();
      this.updateLightRegion();
    }
    this.host.dataset.lastFixture=id;
    this.host.dataset.fixtureState=on?'on':'off';
    this.renderer.shadowMap.needsUpdate=true;
    this.patio?.invalidateReflection();
    this.invalidate();
  }

  dispose(){
    if(this.disposed)return;this.disposed=true;this.stopFrames();this.observer.disconnect();this.monitor.dispose();
    if(this.startupFrame!==undefined)cancelAnimationFrame(this.startupFrame);
    this.assetQueue.dispose();
    this.navigation.dispose();this.controls.removeEventListener('change',this.onCameraChange);this.controls.dispose();
    this.mediaAudio.dispose();
    this.rainEffects.dispose();this.treeWind.dispose();
    document.removeEventListener('visibilitychange',this.onVisibility);
    this.reducedMotion.removeEventListener('change',this.invalidate);
    if (this.livingSource) this.scene.add(this.livingSource);
    if (this.officeSource) this.scene.add(this.officeSource);
    if (this.bedroomSource) this.scene.add(this.bedroomSource);
    if (this.guestBedroomSource) this.scene.add(this.guestBedroomSource);
    if (this.winterAsset&&!this.winterAsset.parent) this.scene.add(this.winterAsset);
    if (this.kitchenAsset && !this.kitchenAsset.parent) this.scene.add(this.kitchenAsset);
    if (this.mediaAsset) this.scene.add(this.mediaAsset);
    this.patio?.dispose();this.ao.dispose();this.antialias.dispose();this.motionAntialias.dispose();this.composer.dispose();this.dayNight?.dispose();this.localVolume?.dispose();disposeSceneResources(this.scene);
    const sharedTextures=new Set<THREE.Texture>();
    for(const material of Object.values(this.materials)){
      for(const value of Object.values(material))if(value instanceof THREE.Texture)sharedTextures.add(value);
      material.dispose();
    }
    sharedTextures.forEach(texture=>texture.dispose());
    this.clothRoughness.dispose();
    this.scene.traverse(object=>{if(object instanceof THREE.SpotLight||object instanceof THREE.DirectionalLight)object.shadow.dispose();});
    for(const environment of this.environments.values()){environment.source.dispose();environment.target.dispose();}
    this.renderer.dispose();this.renderer.forceContextLoss();this.renderer.domElement.remove();
  }
}
