import {
  Box3,
  OrthographicCamera,
  PerspectiveCamera,
  Vector3,
  type Object3D,
} from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { gsap } from 'gsap';
import type { CameraPreset } from './protocol.ts';

export class CameraController {
  readonly perspectiveCamera: PerspectiveCamera;
  readonly orthoCamera: OrthographicCamera;
  readonly controls: OrbitControls;
  activeCamera: PerspectiveCamera | OrthographicCamera;
  currentPreset: CameraPreset = 'perspective';

  private readonly target = new Vector3(0, 1.5, 0);
  private readonly boxSize = new Vector3(6, 3, 2.5);
  private tween: gsap.core.Tween | null = null;
  private width = 640;
  private height = 400;

  constructor(domElement: HTMLElement, private readonly onRender: () => void) {
    this.perspectiveCamera = new PerspectiveCamera(36, 16 / 10, 0.1, 200);
    this.orthoCamera = new OrthographicCamera(-6, 6, 4, -4, 0.1, 200);
    this.activeCamera = this.perspectiveCamera;

    this.controls = new OrbitControls(this.activeCamera, domElement);
    this.controls.enableDamping = true;
    this.controls.dampingFactor = 0.08;
    this.controls.minDistance = 1.5;
    this.controls.maxDistance = 60;
    this.controls.minZoom = 0.45;
    this.controls.maxZoom = 4.5;
    this.controls.maxPolarAngle = Math.PI / 2 - 0.02;
    this.controls.target.copy(this.target);
    this.controls.addEventListener('change', onRender);
  }

  frameObject(obj: Object3D): void {
    obj.updateMatrixWorld(true);
    const box = new Box3().setFromObject(obj);
    if (box.isEmpty()) return;
    box.getCenter(this.target);
    box.getSize(this.boxSize);
    this.target.y = Math.max(0.9, this.target.y);
    this.updateOrthoFrustum();
  }

  resize(width: number, height: number): void {
    if (!width || !height) return;
    this.width = width;
    this.height = height;
    this.perspectiveCamera.aspect = width / height;
    this.perspectiveCamera.updateProjectionMatrix();
    this.updateOrthoFrustum();
  }

  private updateOrthoFrustum(): void {
    const aspect = this.width / this.height;
    const maxDim = Math.max(this.boxSize.x, this.boxSize.y, this.boxSize.z, 2.5);
    const margin = 1.24;
    let halfH = (this.boxSize.y * margin) / 2;
    let halfW = (maxDim * margin) / 2;

    if (this.currentPreset === 'top') {
      halfW = (Math.max(this.boxSize.x, 2.0) * margin) / 2;
      halfH = (Math.max(this.boxSize.z, 3.0) * margin) / 2;
    } else if (this.currentPreset === 'rear') {
      halfW = (Math.max(this.boxSize.x, 2.0) * margin) / 2;
      halfH = (Math.max(this.boxSize.y, 2.0) * margin) / 2;
    } else {
      halfW = (Math.max(this.boxSize.z, 3.0) * margin) / 2;
      halfH = (Math.max(this.boxSize.y, 2.0) * margin) / 2;
    }

    const effectiveHalfH = Math.max(halfH, halfW / aspect, 1.8);
    const effectiveHalfW = effectiveHalfH * aspect;
    this.orthoCamera.left = -effectiveHalfW;
    this.orthoCamera.right = effectiveHalfW;
    this.orthoCamera.top = effectiveHalfH;
    this.orthoCamera.bottom = -effectiveHalfH;
    this.orthoCamera.updateProjectionMatrix();
  }

  setPreset(preset: CameraPreset, instant = false): void {
    const resolved: CameraPreset = preset === 'reset' ? this.currentPreset : preset;
    this.currentPreset = resolved;
    this.tween?.kill();

    const useOrtho = resolved !== 'perspective';
    const nextCam = useOrtho ? this.orthoCamera : this.perspectiveCamera;
    const switchingProjection = this.activeCamera !== nextCam;

    this.activeCamera = nextCam;
    this.controls.object = nextCam;
    this.controls.maxPolarAngle = resolved === 'top' ? Math.PI : Math.PI / 2 - 0.02;
    this.updateOrthoFrustum();

    const radius = this.boxSize.length() * 0.5;
    const dist = Math.max(radius * 2.15, 5.5);

    const destPos = new Vector3();
    switch (resolved) {
      case 'top':
        destPos.set(this.target.x, this.target.y + dist * 1.4, this.target.z - 0.002);
        break;
      case 'left':
        destPos.set(this.target.x + dist * 1.25, this.target.y, this.target.z);
        break;
      case 'right':
        destPos.set(this.target.x - dist * 1.25, this.target.y, this.target.z);
        break;
      case 'rear':
        destPos.set(this.target.x, this.target.y + 0.15, this.target.z - dist * 1.25);
        break;
      case 'perspective':
      default:
        // 3/4 rear-left hero angle showing cab, cutaway interior, and rear doors.
        destPos.set(
          this.target.x + dist * 0.82,
          this.target.y + dist * 0.52,
          this.target.z - dist * 0.88,
        );
        break;
    }

    const duration =
      instant || switchingProjection || matchMedia('(prefers-reduced-motion: reduce)').matches
        ? 0
        : 0.48;

    this.controls.target.copy(this.target);
    nextCam.zoom = 1;
    nextCam.updateProjectionMatrix();

    if (duration === 0) {
      nextCam.position.copy(destPos);
      nextCam.lookAt(this.target);
      this.controls.update();
      this.onRender();
      return;
    }

    this.tween = gsap.to(nextCam.position, {
      x: destPos.x,
      y: destPos.y,
      z: destPos.z,
      duration,
      ease: 'power2.inOut',
      onUpdate: () => {
        nextCam.lookAt(this.target);
        this.controls.update();
        this.onRender();
      },
      onComplete: () => {
        nextCam.lookAt(this.target);
        this.controls.update();
        this.onRender();
      },
    });
  }

  dispose(): void {
    this.tween?.kill();
    this.tween = null;
    this.controls.dispose();
  }
}
