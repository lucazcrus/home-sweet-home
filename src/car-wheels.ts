import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';

/** Separate tire, rim, brake and tread geometry; every dimension is in meters. */
export function addDetailedWheels(root:THREE.Group,volvo:boolean,axles:number[]){
  const rubber=new THREE.MeshStandardMaterial({color:'#191c1d',roughness:.92});
  const treadRubber=new THREE.MeshStandardMaterial({color:'#111415',roughness:.97});
  const dark=new THREE.MeshStandardMaterial({color:'#151a1e',roughness:.55,metalness:.25});
  const alloy=new THREE.MeshStandardMaterial({color:'#bbc3c9',roughness:.24,metalness:.95});
  const satin=new THREE.MeshStandardMaterial({color:'#6d757b',roughness:.37,metalness:.9});
  const brake=new THREE.MeshStandardMaterial({color:'#787e80',roughness:.5,metalness:.86,side:THREE.DoubleSide});
  const caliper=new THREE.MeshStandardMaterial({color:'#50575c',roughness:.44,metalness:.7});
  const track=volvo?1.590:1.550,rimRadius=volvo?.241:.216,wheelY=.350;
  const tireCurve=new THREE.CatmullRomCurve3([
    new THREE.Vector3(rimRadius,-.103,0),new THREE.Vector3(.275,-.115,0),new THREE.Vector3(.316,-.108,0),
    new THREE.Vector3(.343,-.083,0),new THREE.Vector3(.350,-.048,0),new THREE.Vector3(.351,0,0),
    new THREE.Vector3(.350,.048,0),new THREE.Vector3(.343,.083,0),new THREE.Vector3(.316,.108,0),
    new THREE.Vector3(.275,.115,0),new THREE.Vector3(rimRadius,.103,0)
  ],false,'centripetal');
  const tireGeometry=new THREE.LatheGeometry(tireCurve.getPoints(28).map(p=>new THREE.Vector2(p.x,p.y)),96);
  // A drilled rotor has real apertures, visible between the spokes.
  const circle=(radius:number,cx=0,cy=0,count=96)=>Array.from({length:count},(_,i)=>new THREE.Vector2(cx+Math.cos(i/count*Math.PI*2)*radius,cy+Math.sin(i/count*Math.PI*2)*radius));
  const rotor=new THREE.Shape(circle(.181));
  const center=new THREE.Path(circle(.052).reverse());rotor.holes.push(center);
  for(const r of [.125,.155])for(let i=0;i<20;i++){
    const angle=i/20*Math.PI*2+(r===.125?.08:0),hole=new THREE.Path(circle(.0034,Math.cos(angle)*r,Math.sin(angle)*r,12).reverse());
    rotor.holes.push(hole);
  }
  const rotorGeometry=new THREE.ShapeGeometry(rotor);
  const treads=new THREE.InstancedMesh(new THREE.BoxGeometry(.032,.0015,.021),treadRubber,4*72*5);
  treads.name='Blocos tridimensionais da banda de rodagem';treads.castShadow=false;treads.receiveShadow=true;
  const dummy=new THREE.Object3D();let treadIndex=0;
  for(const side of [-1,1])for(const axle of axles){
    const wheel=new THREE.Group();wheel.name=`Roda detalhada · ${side<0?'esquerda':'direita'} · ${axle>0?'dianteira':'traseira'}`;root.add(wheel);
    const wx=side*track/2,rimX=wx+side*.112;
    const add=(name:string,g:THREE.BufferGeometry,m:THREE.Material,x:number,y=wheelY,z=axle)=>{
      const object=new THREE.Mesh(g,m);object.name=name;object.position.set(x,y,z);object.castShadow=object.receiveShadow=true;wheel.add(object);return object;
    };
    const cylinder=(name:string,r:number,depth:number,m:THREE.Material,x:number)=>{
      const object=add(name,new THREE.CylinderGeometry(r,r,depth,64),m,x);object.rotation.z=Math.PI/2;return object;
    };
    const ring=(name:string,r:number,tube:number,x:number,m:THREE.Material=alloy)=>{
      const object=add(name,new THREE.TorusGeometry(r,tube,8,96),m,x);object.rotation.y=Math.PI/2;return object;
    };
    const tire=add('Pneu com flanco arredondado',tireGeometry,rubber,wx);tire.rotation.z=Math.PI/2;
    // Rubber beads and low sidewall relief avoid a perfectly smooth toy tire.
    for(const sign of [-1,1]){
      ring('Aro de proteção do flanco',rimRadius+.015,.0025,wx+sign*.112,rubber);
      ring('Nervura circular do flanco',.300,.0009,wx+sign*.113,treadRubber);
    }
    cylinder('Barril interno da roda',rimRadius-.007,.19,dark,wx);
    const disc=add('Disco de freio perfurado',rotorGeometry,brake,wx+side*.072);disc.rotation.y=side*Math.PI/2;
    cylinder('Chapéu do disco de freio',.070,.016,satin,wx+side*.073);
    const clamp=add('Pinça de freio modelada',new RoundedBoxGeometry(.045,.119,.067,3,.015),caliper,wx+side*.081,wheelY+.075,axle-.128);clamp.rotation.x=-.45;
    ring('Aro usinado',rimRadius-.003,.006,rimX);
    ring('Lábio interno do aro',rimRadius-.016,.003,rimX+side*.003,satin);
    const spoke=(angle:number,wide:boolean,offset=0)=>{
      const profile=wide?[[.048,-.13],[rimRadius-.014,-.18],[rimRadius-.009,.22],[.098,.42]]:[[.051,-.095],[rimRadius-.014,-.08],[rimRadius-.013,.085],[.079,.16]];
      const points=profile.map(([r,a])=>new THREE.Vector2(Math.cos(angle+a+offset)*r,Math.sin(angle+a+offset)*r));
      const shape=new THREE.Shape(points);
      const geometry=new THREE.ExtrudeGeometry(shape,{depth:.016,bevelEnabled:true,bevelSegments:3,steps:1,bevelSize:.002,bevelThickness:.002});
      const object=add(volvo?'Pá aerodinâmica diamantada EX30':'Raio duplo diamantado Tiggo',geometry,alloy,rimX);object.rotation.y=side*Math.PI/2;
      if(wide){
        const inset=new THREE.Shape([[.087,-.035],[rimRadius-.028,-.09],[rimRadius-.025,.10],[.11,.20]].map(([r,a])=>new THREE.Vector2(Math.cos(angle+a)*r,Math.sin(angle+a)*r)));
        const recess=add('Inserto grafite da roda aerodinâmica',new THREE.ShapeGeometry(inset),dark,rimX+side*.021);recess.rotation.y=side*Math.PI/2;
      }
    };
    for(let i=0;i<5;i++){const a=i*Math.PI*.4;spoke(a,volvo);if(!volvo)spoke(a,false,.23);}
    cylinder('Cubo da roda',.047,.028,alloy,wx+side*.131);
    cylinder('Emblema no centro da roda',.028,.004,dark,wx+side*.148);
    for(let i=0;i<5;i++){
      const a=i*Math.PI*.4,bolt=add('Parafuso sextavado da roda',new THREE.CylinderGeometry(.0065,.0065,.010,6),satin,wx+side*.15,wheelY+Math.cos(a)*.035,axle+Math.sin(a)*.035);bolt.rotation.z=Math.PI/2;
    }
    const valve=add('Válvula do pneu',new THREE.CylinderGeometry(.0035,.004,.023,10),dark,rimX,wheelY+.173,axle+.108);valve.rotation.x=.55;
    for(const offset of [-.057,-.019,.019,.057])ring('Sulco longitudinal do pneu',.351,.0014,wx+offset,treadRubber);
    // One instanced draw for all four tires; the narrow blocks follow the crown.
    for(let lane=0;lane<5;lane++)for(let i=0;i<72;i++){
      const a=(i+(lane%2)*.5)/72*Math.PI*2,xOffset=(lane-2)*.035,r=.351-Math.pow(xOffset/.11,4)*.004;
      dummy.position.set(wx+xOffset,wheelY+Math.cos(a)*r,axle+Math.sin(a)*r);
      dummy.rotation.set(a,0,(lane%2===0?1:-1)*.28);dummy.scale.set(1,1,1);dummy.updateMatrix();treads.setMatrixAt(treadIndex++,dummy.matrix);
    }
  }
  root.add(treads);
}
