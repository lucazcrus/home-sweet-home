import * as THREE from 'three';
import { SSAOPass } from 'three/examples/jsm/postprocessing/SSAOPass.js';

/** Occlusion depends on geometry/camera, not the animated water or light intensity. */
export class CachedSSAOPass extends SSAOPass {
  private dirty=true;
  private readonly effectLayer?:number;
  constructor(scene:THREE.Scene,camera:THREE.Camera,effectLayer?:number){
    super(scene,camera,1,1,16);
    this.effectLayer=effectLayer;
    this.kernelRadius=.6;this.minDistance=.002;this.maxDistance=.15;
  }
  invalidate(){this.dirty=true;}
  setClippingPlanes(planes:THREE.Plane[]|null){
    const changed=(this.normalMaterial.clippingPlanes?.length||0)!==(planes?.length||0);
    this.normalMaterial.clippingPlanes=planes;
    if(changed)this.normalMaterial.needsUpdate=true;
    this.invalidate();
  }
  override setSize(width:number,height:number){super.setSize(Math.max(1,Math.round(width*.75)),Math.max(1,Math.round(height*.75)));this.dirty=true;}
  override renderOverride(renderer:THREE.WebGLRenderer,overrideMaterial:THREE.Material,renderTarget:THREE.WebGLRenderTarget,clearColor?:THREE.ColorRepresentation,clearAlpha?:number){
    const hidden:THREE.Mesh[]=[];
    this.scene.traverseVisible(object=>{
      if(!(object instanceof THREE.Mesh)||!this.camera.layers.test(object.layers))return;
      const materials=Array.isArray(object.material)?object.material:[object.material];
      if(materials.every(material=>material.transparent||!material.depthWrite)){
        object.visible=false;
        hidden.push(object);
      }
    });
    const previousOverride=this.scene.overrideMaterial;
    try{super.renderOverride(renderer,overrideMaterial,renderTarget,clearColor,clearAlpha);}
    finally{
      this.scene.overrideMaterial=previousOverride;
      for(const mesh of hidden)mesh.visible=true;
    }
  }
  override render(renderer:THREE.WebGLRenderer,writeBuffer:THREE.WebGLRenderTarget,readBuffer:THREE.WebGLRenderTarget){
    if(this.dirty){
      const layers=this.camera.layers.mask;
      if(this.effectLayer!==undefined)this.camera.layers.disable(this.effectLayer);
      try{super.render(renderer,writeBuffer,readBuffer,0,false);this.dirty=false;}
      finally{this.camera.layers.mask=layers;}
      return;
    }
    this.copyMaterial.uniforms.tDiffuse.value=this.blurRenderTarget.texture;this.copyMaterial.blending=THREE.CustomBlending;
    this.renderPass(renderer,this.copyMaterial,this.renderToScreen?null as unknown as THREE.WebGLRenderTarget:readBuffer);
  }
  override dispose(){super.dispose();this.ssaoMaterial.dispose();this.noiseTexture.dispose();this.normalRenderTarget.depthTexture?.dispose();}
}
