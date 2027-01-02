import {
  ACESFilmicToneMapping,
  AmbientLight,
  CircleGeometry,
  Color,
  DirectionalLight,
  GridHelper,
  HemisphereLight,
  type Material,
  Mesh,
  Raycaster,
  Scene,
  ShadowMaterial,
  Vector2,
  WebGLRenderer,
} from 'three';
import { AnimationController } from './animationController.ts';
import { CameraController } from './cameraController.ts';
import { CargoManager } from './cargoManager.ts';
import { UNIT_CARGO_MODEL_PATH, VEHICLE_MANIFEST, type VehicleType } from './manifest.ts';
import {
  emitHostEvent,
  mapV1Preset,
  readCommand,
  type AllocationPayload,
  type CameraPreset,
  type VisibilityMode,
} from './protocol.ts';
import { VehicleLoader, type LoadedVehicle } from './vehicleLoader.ts';

const viewport = document.querySelector<HTMLElement>('#viewport')!;
const statusEl = document.querySelector<HTMLElement>('#status')!;

function setStatus(text: string | null, tone: 'info' | 'error' = 'info') {
  if (!text) {
    statusEl.hidden = true;
    statusEl.textContent = '';
    return;
  }
  statusEl.hidden = false;
  statusEl.dataset.tone = tone;
  statusEl.textContent = text;
}

function decodeBase64(b64: string): ArrayBuffer {
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

function createViewer() {
  const isBundledAndroid = location.protocol === 'file:' && /Android/.test(navigator.userAgent);
  const isEmbedded =
    window.parent !== window ||
    location.protocol === 'file:' ||
    Boolean((window as unknown as { FleetLoadBridge?: unknown }).FleetLoadBridge);
  const allowUrlFetch =
    !isEmbedded && (location.protocol === 'http:' || location.protocol === 'https:');

  const renderer = new WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, isBundledAndroid ? 1.5 : 2));
  renderer.toneMapping = ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.04;
  renderer.shadowMap.enabled = !isBundledAndroid;
  viewport.appendChild(renderer.domElement);

  const scene = new Scene();
  scene.background = new Color(0xf5f4f1);

  scene.add(new HemisphereLight(0xffffff, 0xddd7cf, 1.4));
  scene.add(new AmbientLight(0xffffff, 0.5));
  const key = new DirectionalLight(0xffffff, 1.85);
  key.position.set(12, 18, -10);
  key.castShadow = !isBundledAndroid;
  key.shadow.mapSize.set(1024, 1024);
  key.shadow.bias = -0.0005;
  key.shadow.normalBias = 0.04;
  key.shadow.camera.left = -12;
  key.shadow.camera.right = 12;
  key.shadow.camera.top = 12;
  key.shadow.camera.bottom = -12;
  key.shadow.camera.near = 1;
  key.shadow.camera.far = 60;
  scene.add(key);

  const fill = new DirectionalLight(0xfff4ee, 0.72);
  fill.position.set(-10, 8, 12);
  scene.add(fill);

  // Clean studio grounding shadow plane (primary visual aesthetic).
  const shadowFloorGeo = new CircleGeometry(28, 64);
  const shadowFloorMat = new ShadowMaterial({ opacity: 0.14 });
  const shadowFloor = new Mesh(shadowFloorGeo, shadowFloorMat);
  shadowFloor.rotation.x = -Math.PI / 2;
  shadowFloor.position.y = -0.004;
  shadowFloor.receiveShadow = true;
  scene.add(shadowFloor);

  // Restrained hairline technical grid (subtle in cutaway, hidden in exterior).
  const grid = new GridHelper(22, 22, 0xd8d5ce, 0xe8e5de);
  grid.position.y = -0.002;
  const gridMat = grid.material as Material | Material[];
  if (Array.isArray(gridMat)) {
    for (const m of gridMat) {
      m.transparent = true;
      m.opacity = 0.34;
    }
  } else {
    gridMat.transparent = true;
    gridMat.opacity = 0.34;
  }
  grid.visible = true;
  scene.add(grid);

  const vehicleLoader = new VehicleLoader();
  const cargoManager = new CargoManager();
  scene.add(cargoManager.container);

  let disposed = false;
  let contextLost = false;
  let renderPending = false;
  let lastFrameMs = 0;

  function requestRender(): void {
    if (disposed || contextLost || renderPending) return;
    renderPending = true;
    requestAnimationFrame(() => {
      renderPending = false;
      if (disposed || contextLost) return;
      const t0 = performance.now();
      try {
        renderer.render(scene, cameraCtrl.activeCamera);
        lastFrameMs = Math.round((performance.now() - t0) * 100) / 100;
      } catch (err) {
        reportError('WEBGL_RENDER_FAILED', String(err));
      }
    });
  }

  const cameraCtrl = new CameraController(renderer.domElement, requestRender);
  const animCtrl = new AnimationController(
    cargoManager,
    requestRender,
    (snapshot) => emitHostEvent({ type: 'playbackState', ...snapshot }),
    (open) => {
      if (activeVehicle) {
        vehicleLoader.setDoorsOpen(activeVehicle, open, requestRender);
      }
    },
  );

  let activeVehicle: LoadedVehicle | null = null;
  let activeMode: VisibilityMode = 'cutaway';
  let activePreset: CameraPreset = 'perspective';
  let pendingAllocation: AllocationPayload | null = null;
  let pendingVehicleRequest: {
    vehicleType: VehicleType;
    compartmentDimensionsCm?: { width_cm: number; height_cm: number; length_cm: number };
  } | null = null;
  const chunkStore = new Map<string, string[]>();
  const requestedKeys = new Set<string>();
  const metrics = { vehicleLoadMs: 0, cargoBuildMs: 0 };

  function reportError(code: string, message: string): void {
    setStatus(message, 'error');
    emitHostEvent({ type: 'viewerError', code, message });
  }

  function resize(): void {
    if (disposed) return;
    const { clientWidth: width, clientHeight: height } = viewport;
    if (!width || !height) return;
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, isBundledAndroid ? 1.5 : 2));
    cameraCtrl.resize(width, height);
    renderer.setSize(width, height, false);
    requestRender();
  }

  const resizeObserver = new ResizeObserver(resize);
  resizeObserver.observe(viewport);
  window.addEventListener('resize', resize);

  function requestBinaryIfMissing(modelKey: string): void {
    if (allowUrlFetch) return;
    if (vehicleLoader.hasBufferedModel(modelKey) || requestedKeys.has(modelKey)) return;
    requestedKeys.add(modelKey);
    emitHostEvent({ type: 'requestModelBinary', modelKey });
  }

  function attachVehicle(vehicle: LoadedVehicle): void {
    if (activeVehicle && activeVehicle.root !== vehicle.root) {
      scene.remove(activeVehicle.root);
    }
    if (!scene.children.includes(vehicle.root)) {
      scene.add(vehicle.root);
    }
    activeVehicle = vehicle;
  }

  async function applyVehicleAndAllocation(
    vehicleType: VehicleType,
    dims?: { width_cm: number; height_cm: number; length_cm: number },
    allocation?: AllocationPayload,
  ): Promise<void> {
    const entry = VEHICLE_MANIFEST[vehicleType];
    if (!allowUrlFetch && !vehicleLoader.hasBufferedModel(entry.modelPath)) {
      pendingAllocation = allocation ?? null;
      pendingVehicleRequest = allocation ? null : { vehicleType, compartmentDimensionsCm: dims };
      setStatus(`Memuat model ${entry.displayName}…`);
      requestBinaryIfMissing(entry.modelPath);
      requestBinaryIfMissing(UNIT_CARGO_MODEL_PATH);
      return;
    }

    setStatus(`Memuat ${entry.displayName}…`);
    const t0 = performance.now();
    try {
      const unitGeo = await vehicleLoader.parseUnitCargoIfBuffered();
      if (unitGeo) cargoManager.setUnitGeometry(unitGeo);

      const vehicle = await vehicleLoader.loadVehicle(vehicleType, allowUrlFetch);
      metrics.vehicleLoadMs = Math.round((performance.now() - t0) * 100) / 100;
      attachVehicle(vehicle);

      const { bounds, warning } = dims
        ? vehicleLoader.adaptCompartment(vehicle, dims)
        : vehicleLoader.adaptCompartment(vehicle, {
            width_cm: Math.round(entry.nominalCargoDimsM.width * 100),
            height_cm: Math.round(entry.nominalCargoDimsM.height * 100),
            length_cm: Math.round(entry.nominalCargoDimsM.length * 100),
          });

      if (allocation) {
        metrics.cargoBuildMs = cargoManager.build(allocation.placements, bounds);
      } else {
        cargoManager.clear();
        metrics.cargoBuildMs = 0;
      }

      animCtrl.setBounds(bounds);
      vehicleLoader.applyVisibility(
        vehicle,
        activeMode,
        activePreset,
        null,
        requestRender,
        true,
      );
      cameraCtrl.frameObject(vehicle.root);
      cameraCtrl.setPreset(activePreset, true);

      if (vehicle.missingNodes.length > 0) {
        reportError(
          'MISSING_NODES',
          `Node tidak lengkap pada ${entry.displayName}: ${vehicle.missingNodes.join(', ')}`,
        );
      } else if (warning) {
        setStatus(warning.message, 'error');
        emitHostEvent({ type: 'viewerWarning', ...warning });
      } else {
        setStatus(null);
      }

      emitHostEvent({
        type: 'modelLoaded',
        vehicleType,
        displayName: entry.displayName,
        cargoCount: cargoManager.items.length,
        missingNodes: vehicle.missingNodes,
        bounds,
        vehicleLoadMs: metrics.vehicleLoadMs,
        cargoBuildMs: metrics.cargoBuildMs,
      });
      requestRender();
    } catch (err) {
      reportError('MODEL_LOAD_FAILED', `Gagal memuat model ${entry.displayName}: ${String(err)}`);
    }
  }

  // Pointer picking (distinguish click from orbit drag).
  const raycaster = new Raycaster();
  const pointerNdc = new Vector2();
  let downX = 0;
  let downY = 0;

  function onPointerDown(e: PointerEvent): void {
    downX = e.clientX;
    downY = e.clientY;
  }

  function onPointerUp(e: PointerEvent): void {
    const dx = e.clientX - downX;
    const dy = e.clientY - downY;
    if (dx * dx + dy * dy > 36) return; // Drag gesture, not tap.

    const rect = renderer.domElement.getBoundingClientRect();
    pointerNdc.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
    pointerNdc.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;

    raycaster.setFromCamera(pointerNdc, cameraCtrl.activeCamera);
    const hits = raycaster.intersectObjects(cargoManager.pickableMeshes, false);
    if (hits.length > 0) {
      const placementId = (hits[0].object.userData as { placementId?: string }).placementId ?? null;
      const placement = cargoManager.select(placementId);
      emitHostEvent({ type: 'cargoSelected', placementId, placement });
    } else if (cargoManager.selectedPlacementId !== null) {
      cargoManager.select(null);
      emitHostEvent({ type: 'cargoSelected', placementId: null, placement: null });
    }
    requestRender();
  }

  renderer.domElement.addEventListener('pointerdown', onPointerDown);
  renderer.domElement.addEventListener('pointerup', onPointerUp);

  function onContextLost(e: Event): void {
    e.preventDefault();
    contextLost = true;
    reportError('WEBGL_CONTEXT_LOST', 'Konteks grafis 3D terputus. Memulihkan…');
  }

  function onContextRestored(): void {
    contextLost = false;
    setStatus(null);
    requestRender();
  }

  renderer.domElement.addEventListener('webglcontextlost', onContextLost);
  renderer.domElement.addEventListener('webglcontextrestored', onContextRestored);

  function onModelBuffered(modelKey: string): void {
    if (pendingAllocation) {
      const entry = VEHICLE_MANIFEST[pendingAllocation.fleet.vehicle_type];
      if (modelKey === entry.modelPath) {
        const alloc = pendingAllocation;
        pendingAllocation = null;
        void applyVehicleAndAllocation(
          alloc.fleet.vehicle_type,
          alloc.compartment_dimensions_cm,
          alloc,
        );
      }
    } else if (pendingVehicleRequest) {
      const entry = VEHICLE_MANIFEST[pendingVehicleRequest.vehicleType];
      if (modelKey === entry.modelPath) {
        const req = pendingVehicleRequest;
        pendingVehicleRequest = null;
        void applyVehicleAndAllocation(req.vehicleType, req.compartmentDimensionsCm);
      }
    }
  }

  function handle(input: unknown): void {
    const command = readCommand(input);
    if (!command) {
      emitHostEvent({ type: 'viewerError', code: 'INVALID_COMMAND', message: 'Perintah tidak dikenali.' });
      return;
    }

    if (command.version === 1) {
      if (command.type === 'camera') {
        activePreset = mapV1Preset(command.preset);
        if (activeVehicle) {
          vehicleLoader.applyVisibility(activeVehicle, activeMode, activePreset, null, requestRender);
        }
        cameraCtrl.setPreset(activePreset);
      } else if (command.type === 'animate') {
        animCtrl.playLoading();
      }
      return;
    }

    switch (command.type) {
      case 'ping':
        emitHostEvent({ type: 'viewerReady', supportsWebGL: true, protocolVersion: 2 });
        break;

      case 'loadModelBinary': {
        const buf = command.buffer ?? decodeBase64(command.base64!);
        vehicleLoader.storeBuffer(command.modelKey, buf);
        onModelBuffered(command.modelKey);
        break;
      }

      case 'loadModelChunk': {
        let arr = chunkStore.get(command.modelKey);
        if (!arr || arr.length !== command.total) {
          arr = new Array<string>(command.total);
          chunkStore.set(command.modelKey, arr);
        }
        arr[command.index] = command.chunk;
        break;
      }

      case 'commitModelChunks': {
        const parts = chunkStore.get(command.modelKey);
        if (!parts || parts.length !== command.total || parts.some((p) => typeof p !== 'string')) {
          reportError('CHUNK_INCOMPLETE', `Data model ${command.modelKey} tidak lengkap.`);
          return;
        }
        const joined = parts.join('');
        chunkStore.delete(command.modelKey);
        vehicleLoader.storeBuffer(command.modelKey, decodeBase64(joined));
        onModelBuffered(command.modelKey);
        break;
      }

      case 'selectVehicle':
        void applyVehicleAndAllocation(command.vehicleType, command.compartmentDimensionsCm);
        break;

      case 'loadAllocation':
        void applyVehicleAndAllocation(
          command.payload.fleet.vehicle_type,
          command.payload.compartment_dimensions_cm,
          command.payload,
        );
        break;

      case 'setCamera':
        activePreset = command.preset === 'reset' ? activePreset : command.preset;
        if (activeVehicle) {
          vehicleLoader.applyVisibility(
            activeVehicle,
            activeMode,
            activePreset,
            null,
            requestRender,
          );
        }
        cameraCtrl.setPreset(command.preset);
        break;

      case 'setVisibilityMode':
        activeMode = command.mode;
        grid.visible = command.mode === 'cutaway';
        if (activeVehicle) {
          vehicleLoader.applyVisibility(
            activeVehicle,
            activeMode,
            activePreset,
            command.mode === 'exterior' ? false : null,
            requestRender,
          );
        }
        break;

      case 'playback':
        switch (command.action) {
          case 'playLoading':
            if (activeVehicle && activeMode === 'exterior') {
              vehicleLoader.setDoorsOpen(activeVehicle, true, requestRender);
            }
            animCtrl.playLoading();
            break;
          case 'playUnloading':
            if (activeVehicle && activeMode === 'exterior') {
              vehicleLoader.setDoorsOpen(activeVehicle, true, requestRender);
            }
            animCtrl.playUnloading();
            break;
          case 'pause':
            animCtrl.pause();
            break;
          case 'resume':
            animCtrl.resume();
            break;
          case 'restart':
            animCtrl.restart();
            break;
          case 'prevStep':
            animCtrl.prevStep();
            break;
          case 'nextStep':
            animCtrl.nextStep();
            break;
          case 'seekStep':
            animCtrl.seekStep(command.step ?? 0);
            break;
          case 'setSpeed':
            animCtrl.setSpeed(command.speed ?? 1);
            break;
        }
        break;

      case 'selectCargo': {
        const placement = cargoManager.select(command.placementId);
        emitHostEvent({ type: 'cargoSelected', placementId: command.placementId, placement });
        requestRender();
        break;
      }

      case 'dispose':
        dispose();
        break;
    }
  }

  function onMessage(event: MessageEvent): void {
    if (event.source !== window.parent || event.origin !== window.location.origin) return;
    handle(event.data);
  }

  function dispose(): void {
    if (disposed) return;
    disposed = true;
    resizeObserver.disconnect();
    window.removeEventListener('resize', resize);
    window.removeEventListener('message', onMessage);
    renderer.domElement.removeEventListener('pointerdown', onPointerDown);
    renderer.domElement.removeEventListener('pointerup', onPointerUp);
    renderer.domElement.removeEventListener('webglcontextlost', onContextLost);
    renderer.domElement.removeEventListener('webglcontextrestored', onContextRestored);
    animCtrl.dispose();
    cameraCtrl.dispose();
    cargoManager.dispose();
    vehicleLoader.dispose();
    shadowFloorGeo.dispose();
    shadowFloorMat.dispose();
    grid.geometry.dispose();
    if (Array.isArray(gridMat)) gridMat.forEach((m) => m.dispose());
    else gridMat.dispose();
    renderer.dispose();
    if (renderer.domElement.parentElement) {
      renderer.domElement.parentElement.removeChild(renderer.domElement);
    }
  }

  window.addEventListener('message', onMessage);
  Object.assign(window, {
    fleetLoadApply: handle,
    __fleetLoadDebug: {
      getState: () => ({
        vehicleType: activeVehicle?.vehicleType ?? null,
        mode: activeMode,
        preset: activePreset,
        activeBounds: activeVehicle?.activeBounds ?? null,
        cargoCount: cargoManager.items.length,
        cargoPositions: cargoManager.items.map((i) => ({
          placementId: i.placementId,
          visible: i.group.visible,
          position: {
            x: Math.round(i.group.position.x * 10000) / 10000,
            y: Math.round(i.group.position.y * 10000) / 10000,
            z: Math.round(i.group.position.z * 10000) / 10000,
          },
          target: i.targetCenter,
          size: i.size,
        })),
        selectedPlacementId: cargoManager.selectedPlacementId,
        playback: animCtrl.snapshot,
        metrics: {
          ...metrics,
          lastFrameMs,
          drawCalls: renderer.info.render.calls,
          triangles: renderer.info.render.triangles,
          geometries: renderer.info.memory.geometries,
          textures: renderer.info.memory.textures,
        },
      }),
      pickCargoScreenPoint: (placementId: string) => {
        const found = cargoManager.items.find((i) => i.placementId === placementId);
        if (!found) return null;
        const projected = found.group.position.clone().project(cameraCtrl.activeCamera);
        const rect = renderer.domElement.getBoundingClientRect();
        return {
          x: rect.left + ((projected.x + 1) / 2) * rect.width,
          y: rect.top + ((-projected.y + 1) / 2) * rect.height,
        };
      },
    },
  });

  resize();
  setStatus(null);
  emitHostEvent({ type: 'viewerReady', supportsWebGL: true, protocolVersion: 2 });
}

try {
  createViewer();
} catch (err) {
  setStatus('Penampil 3D tidak tersedia. Periksa dukungan WebGL pada perangkat.', 'error');
  emitHostEvent({
    type: 'viewerError',
    code: 'WEBGL_UNAVAILABLE',
    message: String(err),
  });
}
