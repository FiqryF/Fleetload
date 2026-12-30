import {
  AmbientLight, BoxGeometry, Color, CylinderGeometry, DirectionalLight, GridHelper,
  Group, Mesh, MeshStandardMaterial, OrthographicCamera, Scene, Vector3, WebGLRenderer,
} from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { gsap } from 'gsap';
import { cameraPresets, readCommand } from './protocol.ts';

const viewport = document.querySelector<HTMLElement>('#viewport')!;
const status = document.querySelector<HTMLElement>('#status')!;

function showUnavailable() {
  status.hidden = false;
  status.textContent = 'Penampil 3D tidak tersedia. Periksa dukungan WebGL pada perangkat.';
}

function createViewer() {
  const renderer = new WebGLRenderer({ antialias: true });
  const isBundledAndroid = location.protocol === 'file:' && /Android/.test(navigator.userAgent);
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, isBundledAndroid ? 1.5 : 2));
  viewport.appendChild(renderer.domElement);

  const scene = new Scene();
  scene.background = new Color(0xf5f5f3);
  scene.add(new AmbientLight(0xffffff, 2.1));
  const key = new DirectionalLight(0xffffff, 2.8);
  key.position.set(-4, 8, 5);
  scene.add(key);
  scene.add(new GridHelper(18, 36, 0xb3b1ab, 0xd5d3ce));

  const camera = new OrthographicCamera(-6, 6, 4, -4, 0.1, 80);
  camera.position.set(9, 7, 10);
  const controls = new OrbitControls(camera, renderer.domElement);
  const target = new Vector3(0, 1.2, 0);
  controls.target.copy(target);
  controls.minZoom = 0.6;
  controls.maxZoom = 2.8;
  controls.maxPolarAngle = Math.PI / 2 - 0.02;
  let renderPending = false;
  function requestRender() {
    if (renderPending) return;
    renderPending = true;
    requestAnimationFrame(() => {
      renderPending = false;
      try {
        renderer.render(scene, camera);
        if (!status.hidden) status.hidden = true;
      } catch {
        showUnavailable();
      }
    });
  }
  controls.addEventListener('change', requestRender);

  const truck = new Group();
  scene.add(truck);
  const material = (color: number) => new MeshStandardMaterial({ color, roughness: 0.82 });
  const frame = material(0x25282b);
  const body = material(0xe9e8e3);
  const windowMaterial = material(0x333f47);
  const steel = material(0x888d8b);
  const industrialRed = material(0xa52d26);
  const warm = material(0xddb47c);
  const sand = material(0xad774a);

  function box(width: number, height: number, depth: number, x: number, y: number, z: number, finish: MeshStandardMaterial) {
    const part = new Mesh(new BoxGeometry(width, height, depth), finish);
    part.position.set(x, y, z);
    truck.add(part);
    return part;
  }

  box(7.6, 0.28, 1.7, 0, 0.62, 0, frame);
  box(2, 1.8, 2.13, -2.7, 1.69, 0, body);
  box(0.04, 0.54, 1.73, -3.71, 2.05, 0, windowMaterial);
  for (const side of [-1, 1]) {
    box(0.96, 0.54, 0.04, -2.87, 2.05, side * 1.07, windowMaterial);
    box(0.12, 0.22, 0.34, -3.75, 1.01, side * 0.73, industrialRed);
    box(5.14, 0.22, 0.10, 0.98, 1.0, side * 1.1, industrialRed);
    for (const axle of [-2.52, 1.75, 2.84]) {
      const wheel = new Mesh(new CylinderGeometry(0.49, 0.49, 0.37, 28), frame);
      wheel.rotation.x = Math.PI / 2;
      wheel.position.set(axle, 0.49, side * 1.0);
      truck.add(wheel);
      const hub = new Mesh(new CylinderGeometry(0.23, 0.23, 0.04, 24), steel);
      hub.rotation.x = Math.PI / 2;
      hub.position.set(axle, 0.49, side * 1.2);
      truck.add(hub);
    }
  }
  box(5.15, 0.2, 2.25, 0.98, 0.83, 0, steel);
  box(0.12, 1.32, 2.2, -1.53, 1.54, 0, body);
  box(1.15, 0.80, 0.92, -0.85, 1.33, 0.54, sand);
  box(1.15, 0.54, 0.89, -0.85, 1.20, -0.54, warm);
  box(1.21, 1.02, 0.9, 0.56, 1.44, -0.56, industrialRed);
  box(0.93, 0.64, 0.83, 2.45, 1.25, -0.55, warm);
  const movable = box(0.79, 0.66, 0.79, 2.66, 1.26, 0.53, sand);

  let fittedWidth = 0;
  let fittedHeight = 0;
  function fit() {
    const { clientWidth: width, clientHeight: height } = viewport;
    if (!width || !height || (width === fittedWidth && height === fittedHeight)) return;
    fittedWidth = width;
    fittedHeight = height;
    const aspect = width / height;
    const halfHeight = Math.max(3.15, 4.3 / aspect);
    camera.left = -halfHeight * aspect;
    camera.right = halfHeight * aspect;
    camera.top = halfHeight;
    camera.bottom = -halfHeight;
    camera.updateProjectionMatrix();
    renderer.setSize(width, height, false);
    requestRender();
  }

  const resize = new ResizeObserver(fit);
  resize.observe(viewport);
  controls.update();
  fit();

  let animation: gsap.core.Timeline | undefined;
  function handle(input: unknown) {
    const command = readCommand(input);
    if (!command) return;
    if (command.type === 'camera') {
      camera.position.copy(target).add(new Vector3(...cameraPresets[command.preset]));
      controls.target.copy(target);
      camera.zoom = 1;
      camera.updateProjectionMatrix();
      controls.update();
      requestRender();
    } else {
      animation?.kill();
      const duration = matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : 0.55;
      movable.position.set(2.66, 1.26, 0.53);
      animation = gsap.timeline({ onUpdate: requestRender, onComplete: requestRender });
      animation.to(movable.position, { y: 2.6, duration })
        .to(movable.position, { x: 1.3, duration })
        .to(movable.position, { y: 1.26, duration });
    }
  }
  Object.assign(window, { fleetLoadApply: handle });
  window.addEventListener('message', (event) => {
    if (window.parent !== window && event.source === window.parent) handle(event.data);
  });
}

try {
  createViewer();
} catch {
  showUnavailable();
}
