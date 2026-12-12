import * as THREE from 'three';
import { fixtureIntensity } from './light-fixtures.ts';

/** Each fixture keeps its own physical range and day/night light output. */
export function cycleLight<T extends THREE.Light>(light:T,day:number,night:number):T {
  light.userData.cycle={day,night};
  light.intensity=day;
  return light;
}

export type DayNightController=ReturnType<typeof createDayNightController>;
export function createDayNightController(scene:THREE.Scene,renderer:THREE.WebGLRenderer,environment:(night:boolean)=>THREE.Texture,initialNight:boolean,exterior:boolean,fixtures:ReadonlyMap<string,boolean>=new Map()){
  const owned:THREE.Object3D[]=[];
  const sun=cycleLight(new THREE.DirectionalLight('#ffe9cf',2.8),2.8,0);
  sun.name='Sol — luz natural pelo pátio';sun.position.set(-5,17,3);sun.target.position.set(4,0,8);
  sun.castShadow=true;sun.shadow.mapSize.set(4096,4096);Object.assign(sun.shadow.camera,{left:-17,right:17,top:17,bottom:-17,near:.5,far:55});sun.shadow.normalBias=.010;sun.shadow.bias=-.00015;sun.shadow.radius=3;
  const moon=cycleLight(new THREE.DirectionalLight('#96b9ed',0),0,.22);moon.name='Luar';moon.position.set(12,20,-8);moon.target.position.set(4,0,8);
  const sky=cycleLight(new THREE.HemisphereLight('#d6e9ff','#736d59',.65),.65,.13);
  scene.add(sun,sun.target,moon,moon.target,sky);owned.push(sun,sun.target,moon,moon.target,sky);
  const lights=new Set<THREE.Light>();const emitting=new Set<THREE.MeshStandardMaterial>();const glazing=new Set<THREE.MeshPhysicalMaterial>();const ceilingBounce=new Set<THREE.MeshStandardMaterial>();
  scene.traverse(object=>{
    if(object instanceof THREE.Light&&object.userData.cycle)lights.add(object);
    if(object instanceof THREE.Mesh){for(const mat of Array.isArray(object.material)?object.material:[object.material]){
      if(mat.userData.dayNightEmission)emitting.add(mat);
      if(mat.userData.dayNightGlass)glazing.add(mat);
      if(mat.userData.indirectCeiling)ceilingBounce.add(mat);
    }}
  });
  let exteriorView=exterior, dioramaView=false;
  const dayBackground=new THREE.Color(exterior?'#b8d5e6':'#303a36'),nightBackground=new THREE.Color(exterior?'#142437':'#121c26');
  const cloudyDay=new THREE.Color(),cloudyNight=new THREE.Color();
  const clearSun=new THREE.Color('#ffe9cf'),overcastSun=new THREE.Color('#dce8f2'),clearSky=new THREE.Color('#d6e9ff'),overcastSky=new THREE.Color('#e4edf2');
  const background=new THREE.Color();scene.background=background;scene.fog=new THREE.Fog(background,65,140);
  let amount=initialNight?1:0,target=amount,environmentNight:boolean|undefined,cloud=0,cloudTarget=0;
  const setCloudPalette=()=>{
    cloudyDay.set(dioramaView?'#b6c2c9':exteriorView?'#899eaf':'#354248');
    cloudyNight.set(dioramaView?'#25313b':exteriorView?'#1d2b3c':'#19232b');
  };
  const overcastBackground=new THREE.Color();
  const updateEmission=(material:THREE.MeshStandardMaterial)=>{
    material.emissiveIntensity=fixtureIntensity({day:.12,night:2.1},amount,fixtures.get(material.userData.fixtureId));
  };
  const updateLight=(light:THREE.Light)=>{
    light.intensity=fixtureIntensity(light.userData.cycle,amount,fixtures.get(light.userData.fixtureId));
  };
  const apply=()=>{
    for(const light of lights)updateLight(light);
    sun.intensity*=1-.84*cloud;sun.color.copy(clearSun).lerp(overcastSun,cloud);
    moon.intensity*=1-.72*cloud;
    sky.intensity+=.16*cloud*(1-amount);sky.color.copy(clearSky).lerp(overcastSky,cloud);
    for(const mat of emitting)updateEmission(mat);
    for(const mat of ceilingBounce)mat.emissiveIntensity=THREE.MathUtils.lerp(.28,.012,amount);
    for(const mat of glazing){mat.metalness=THREE.MathUtils.lerp(.06,.03,amount);mat.opacity=THREE.MathUtils.lerp(.20,.14,amount);}
    overcastBackground.copy(cloudyDay).lerp(cloudyNight,amount);
    background.copy(dayBackground).lerp(nightBackground,amount).lerp(overcastBackground,cloud);
    (scene.fog as THREE.Fog).color.copy(background);
    scene.environmentIntensity=THREE.MathUtils.lerp(.58,.18,amount)*(1-.26*cloud);
    renderer.toneMappingExposure=THREE.MathUtils.lerp(.90,.98,amount);
    const useNight=amount>.5;if(useNight!==environmentNight){scene.environment=environment(useNight);environmentNight=useNight;}
  };
  setCloudPalette();apply();
  const settle=(value:number,goal:number,rate:number,dt:number)=>Math.abs(goal-value)>.001?THREE.MathUtils.damp(value,goal,rate,dt):goal;
  return {addEmissiveMaterials(materials:Iterable<THREE.MeshStandardMaterial>){
    for(const material of materials){emitting.add(material);updateEmission(material);}
  },addLight(light:THREE.Light){lights.add(light);updateLight(light);
  },removeLight(light:THREE.Light){lights.delete(light);
  },removeEmissiveMaterial(material:THREE.MeshStandardMaterial){emitting.delete(material);
  },refreshFixtures(){apply();
  },dispose(){owned.forEach(object=>object.removeFromParent());sun.shadow.dispose();},setExterior(value:boolean,diorama=false){
    if (value===exteriorView&&diorama===dioramaView) return;
    exteriorView=value;dioramaView=diorama;
    dayBackground.set(diorama?'#eee':exteriorView?'#b8d5e6':'#303a36');
    nightBackground.set(diorama?'#182720':exteriorView?'#142437':'#121c26');
    setCloudPalette();apply();
  },setNight(value:boolean){target=value?1:0;},setCloudCover(value:number){cloudTarget=value;},update(dt:number){
    if(amount===target&&cloud===cloudTarget)return false;
    amount=settle(amount,target,5.5,dt);cloud=settle(cloud,cloudTarget,2.8,dt);apply();return true;
  },get cloudAmount(){return cloud;},get nightAmount(){return amount;},sunDirection:sun.position.clone().sub(sun.target.position).normalize()};
}
