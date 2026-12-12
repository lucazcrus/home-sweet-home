import * as THREE from 'three';
import type { RoomId } from './rooms';
import type { EchoRoom, MediaDevice, MediaState } from './media-simulation';

export const mediaAssetKeys = ['soundbar', 'subwoofer', 'rear-speaker', 'echo-dot', 'echo-show'] as const;

const vertexShader = /* glsl */`
  varying vec2 surface;
  void main() {
    surface = uv;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

const fragmentShader = /* glsl */`
  varying vec2 surface;
  uniform float seconds;
  uniform float strength;
  uniform vec3 tint;
  void main() {
    vec2 p = vec2((surface.x - .5) * 2.0, surface.y);
    float radius = length(p);
    float arc = smoothstep(.38, .82, p.y / max(radius, .001));
    float alpha = 0.0;
    for (int i = 0; i < 3; i++) {
      float phase = fract(seconds * .83 + float(i) * .33);
      float core = 1.0 - smoothstep(.013, .026 + fwidth(radius), abs(radius - (.12 + phase * .78)));
      float life = smoothstep(.0, .17, phase) * (1.0 - smoothstep(.50, 1.0, phase));
      alpha += core * life;
    }
    gl_FragColor = vec4(tint, min(.85, 1.28 * alpha * arc) * strength);
    #include <colorspace_fragment>
  }
`;

function waveMesh(width: number, length: number, color: string, sourceY: number, sourceZ: number) {
  const material = new THREE.ShaderMaterial({
    vertexShader, fragmentShader, side: THREE.DoubleSide, transparent: true, depthWrite: false,
    uniforms: { seconds: { value: 0 }, strength: { value: 1 }, tint: { value: new THREE.Color(color) } },
  });
  const wave = new THREE.Mesh(new THREE.PlaneGeometry(width, length), material);
  wave.name = 'Simulated acoustic wavefronts';
  const tilt = 1.04;
  wave.rotation.x = tilt;
  wave.position.set(0, sourceY + Math.cos(tilt) * length / 2, sourceZ + Math.sin(tilt) * length / 2);
  wave.visible = false;
  wave.renderOrder = 4;
  return wave;
}

/** Original offline display images. The 3D frame and rounded glass remain part of the model. */
function displayTexture(isTV: boolean) {
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 288;
  const ctx = canvas.getContext('2d')!;
  const gradient = ctx.createLinearGradient(0, 288, 512, 0);
  gradient.addColorStop(0, '#071d36');
  gradient.addColorStop(.48, '#117887');
  gradient.addColorStop(1, '#81c6b6');
  ctx.fillStyle = gradient;
  ctx.fillRect(0, 0, 512, 288);
  for (let i = 0; i < 19; i++) {
    ctx.beginPath();
    ctx.moveTo(-16, 310);
    const floor = i * 9;
    ctx.bezierCurveTo(172, 113 + floor, 303, 292 - floor, 528, 20 + floor);
    ctx.strokeStyle = `rgba(218,244,230,${.06 + (i % 4) * .045})`;
    ctx.lineWidth = 2 + (i % 3) * 2;
    ctx.stroke();
  }
  if (!isTV) {
    ctx.fillStyle = '#effcf8';
    ctx.font = '40px sans-serif';
    ctx.fillText('Home', 28, 224);
    ctx.font = '17px sans-serif';
    ctx.fillText('Kitchen', 30, 252);
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  return texture;
}

function attachTV(tv: THREE.Mesh) {
  const screen = new THREE.Mesh(new THREE.PlaneGeometry(1.618, .958), new THREE.MeshPhysicalMaterial({
    map: displayTexture(true), color: '#121a20', roughness: .24, metalness: .16,
    clearcoat: .38, clearcoatRoughness: .19,
  }));
  screen.name = 'TV glass and local playback';
  screen.material.emissiveMap = screen.material.map;
  screen.material.emissive.set('#eafaff');
  screen.material.emissiveIntensity = 0;
  screen.rotation.y = Math.PI / 2;
  screen.position.x = .0185;
  tv.add(screen);
  return screen.material;
}

export function createMediaDevices(tv: THREE.Mesh, rooms: ReadonlyMap<RoomId, THREE.Group>) {
  const screen = attachTV(tv);
  const devices = new Map<THREE.Object3D, MediaDevice>([[tv, 'tv']]);
  const waves: Partial<Record<MediaDevice, ReturnType<typeof waveMesh>>> = {};
  const indicators: Partial<Record<MediaDevice, THREE.MeshStandardMaterial>> = {};
  let kitchenTexture: THREE.Texture | undefined;
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

  function mount(room: EchoRoom, name: string, x: number, y: number, z: number, heading: number) {
    // Office joinery uses a rotated reference group. The appliances are placed in world meters.
    const group = rooms.get(room)!;
    group.updateWorldMatrix(true, false);
    const object = new THREE.Group();
    object.name = name;
    object.userData.batchBoundary = true;
    object.position.copy(group.worldToLocal(new THREE.Vector3(x, y, z)));
    object.quaternion.copy(group.getWorldQuaternion(new THREE.Quaternion()).invert());
    object.rotateY(heading);
    group.add(object);
    return object;
  }

  function load(model: THREE.Group) {
    const templates = new Map(model.children.map(object => [object.userData.assetKey, object]));
    if (!mediaAssetKeys.every(key => templates.has(key))) throw new Error('Incomplete media models');

    function place(key: typeof mediaAssetKeys[number], room: EchoRoom, name: string,
                   x: number, y: number, z: number, heading: number, device?: MediaDevice) {
      const root = mount(room, name, x, y, z, heading);
      const model = templates.get(key)!.clone(true);
      root.add(model);
      if (device) devices.set(root, device);
      model.traverse(part => {
        if (!(part instanceof THREE.Mesh) || !(part.material instanceof THREE.MeshStandardMaterial)) return;
        part.castShadow = part.receiveShadow = true;
        part.geometry = part.geometry.clone();
        const material = part.material = part.material.clone();
        if (device && /light ring|status indicator/.test(material.name)) {
          indicators[device] = material;
        }
        if (device === 'kitchen' && material.name === 'Echo Show display') {
          const positions = part.geometry.getAttribute('position');
          const uv = part.geometry.getAttribute('uv');
          for (let i = 0; i < uv.count; i++) {
            uv.setXY(i, positions.getX(i) / .188 + .5, positions.getY(i) / .094 + .5);
          }
          uv.needsUpdate = true;
          material.emissive.set('#bcf6ff');
          kitchenTexture = material.emissiveMap = material.map = displayTexture(false);
          indicators[device] = material;
        }
      });
      return root;
    }

    const bar = place('soundbar', 'living', 'Samsung HW-Q990H soundbar', 6.82, .551, 17.40, Math.PI / 2, 'tv');
    place('subwoofer', 'living', 'Samsung Q990H subwoofer', 6.85, .086, 18.86, Math.PI / 2);
    place('rear-speaker', 'living', 'Samsung Q990H left rear', 9.56, .750, 16.37, -Math.PI / 2);
    place('rear-speaker', 'living', 'Samsung Q990H right rear', 9.56, .750, 18.02, -Math.PI / 2);
    const mounts = {
      living: place('echo-dot', 'living', 'Living room Echo Dot', 6.83, .551, 16.38, Math.PI / 2, 'living'),
      office: place('echo-dot', 'office', 'Office Echo Dot', 9.28, .846, 3.23, -.6, 'office'),
      kitchen: place('echo-show', 'kitchen', 'Kitchen Echo Show', 2.26, .981, 13.39, Math.PI / 2, 'kitchen'),
    };

    waves.tv = waveMesh(1.28, .92, '#9bcaf7', .026, .073);
    bar.add(waves.tv);
    for (const room of ['living', 'office', 'kitchen'] as const) {
      const wave = waves[room] = waveMesh(.48, .38, '#50dbff', .07, room === 'kitchen' ? .059 : .022);
      mounts[room].add(wave);
    }
  }

  function update(state: MediaState, now: number, frustum: THREE.Frustum, room: RoomId, plan: boolean) {
    const playing = state.tvSince !== null;
    screen.color.set(playing ? '#5d787c' : '#080d13');
    screen.emissiveIntensity = playing ? .96 : 0;
    let redraw = false;
    for (const id of ['tv', 'living', 'office', 'kitchen'] as const) {
      const wave = waves[id];
      if (!wave) continue;
      const echo = id === 'tv' ? undefined : state.echoes[id];
      const source = id === 'tv' ? state.tvSince : echo?.startedAt;
      const active = source != null;
      const elapsed = source == null ? 0 : (now - source) / 1000;
      const indicator = indicators[id];
      if (indicator) indicator.emissiveIntensity = id === 'kitchen' ? (active ? 1.45 : .55) : (active ? 2.6 : .035);
      const visible = active && !plan && (room === 'all' || room === (id === 'tv' ? 'living' : id));
      redraw ||= wave.visible !== visible;
      wave.visible = visible;
      if (!visible || reducedMotion.matches) {
        wave.material.uniforms.seconds.value = .33;
        wave.material.uniforms.strength.value = .84;
        continue;
      }
      wave.material.uniforms.seconds.value = elapsed;
      wave.material.uniforms.strength.value = echo
        ? 1 - THREE.MathUtils.smoothstep(elapsed * 1000 / echo.duration, .65, 1) : .83;
      redraw ||= frustum.intersectsObject(wave);
    }
    return redraw;
  }

  return { devices, load, update, dispose() { screen.map?.dispose(); kitchenTexture?.dispose(); } };
}
