import { gsap } from 'gsap';
import type { CargoManager } from './cargoManager.ts';
import type { ActiveBounds } from './manifest.ts';
import type { PlaybackSpeed } from './protocol.ts';

export type PlaybackMode = 'idle' | 'loading' | 'unloading';
export type PlaybackStatus = 'idle' | 'playing' | 'paused' | 'completed';

export interface PlaybackSnapshot {
  mode: PlaybackMode;
  status: PlaybackStatus;
  currentStep: number;
  totalSteps: number;
  speed: PlaybackSpeed;
}

/**
 * Drives sequential GSAP loading (`1..N`) and unloading (`N..1`) previews.
 * Visual demonstration only — never mutates allocation data.
 */
export class AnimationController {
  private timeline: gsap.core.Timeline | null = null;
  private mode: PlaybackMode = 'idle';
  private status: PlaybackStatus = 'idle';
  private currentStep = 0;
  private speed: PlaybackSpeed = 1;
  private bounds: ActiveBounds | null = null;

  constructor(
    private readonly cargo: CargoManager,
    private readonly onRender: () => void,
    private readonly onState: (snapshot: PlaybackSnapshot) => void,
    private readonly onDoorsNeedOpen: (open: boolean) => void,
  ) {}

  setBounds(bounds: ActiveBounds): void {
    this.bounds = bounds;
    this.stopAndReset(true);
  }

  get snapshot(): PlaybackSnapshot {
    return {
      mode: this.mode,
      status: this.status,
      currentStep: this.currentStep,
      totalSteps: this.cargo.items.length,
      speed: this.speed,
    };
  }

  private emit(): void {
    this.onState(this.snapshot);
  }

  private killTimeline(): void {
    if (this.timeline) {
      this.timeline.kill();
      this.timeline = null;
    }
  }

  stopAndReset(showAll: boolean): void {
    this.killTimeline();
    this.mode = 'idle';
    this.status = 'idle';
    this.currentStep = showAll ? this.cargo.items.length : 0;
    this.cargo.snapAllToTarget(showAll);
    this.onRender();
    this.emit();
  }

  setSpeed(speed: PlaybackSpeed): void {
    this.speed = speed;
    if (this.timeline) this.timeline.timeScale(speed);
    this.emit();
  }

  playLoading(): void {
    if (!this.bounds || this.cargo.items.length === 0) return;
    this.killTimeline();
    this.onDoorsNeedOpen(true);

    this.mode = 'loading';
    this.status = 'playing';
    this.currentStep = 0;

    const entry = this.bounds.entry;
    const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const stepDur = reduced ? 0.01 : 0.28;

    // Hide all units before starting sequential entry.
    for (const item of this.cargo.items) {
      item.group.visible = false;
      item.group.position.set(
        entry.x,
        item.targetCenter.y + 0.08,
        entry.z - 0.85 - item.size.z / 2,
      );
    }

    const tl = gsap.timeline({
      onUpdate: this.onRender,
      onComplete: () => {
        this.status = 'completed';
        this.currentStep = this.cargo.items.length;
        this.cargo.snapAllToTarget(true);
        this.onRender();
        this.emit();
      },
    });
    tl.timeScale(this.speed);

    this.cargo.items.forEach((item, idx) => {
      const startZ = entry.z - 0.85 - item.size.z / 2;
      const entryZ = entry.z + item.size.z / 2;
      tl.call(() => {
        item.group.visible = true;
        item.group.position.set(entry.x, item.targetCenter.y + 0.08, startZ);
        this.currentStep = idx + 1;
        this.emit();
      })
        .to(item.group.position, {
          x: entry.x,
          y: item.targetCenter.y + 0.04,
          z: entryZ,
          duration: stepDur,
          ease: 'power1.out',
        })
        .to(item.group.position, {
          x: item.targetCenter.x,
          y: item.targetCenter.y,
          z: item.targetCenter.z,
          duration: stepDur * 1.15,
          ease: 'power2.out',
          onComplete: () => {
            // Snap exact target position to avoid floating residual.
            item.group.position.set(
              item.targetCenter.x,
              item.targetCenter.y,
              item.targetCenter.z,
            );
          },
        });
    });

    this.timeline = tl;
    this.emit();
  }

  playUnloading(): void {
    if (!this.bounds || this.cargo.items.length === 0) return;
    this.killTimeline();
    this.onDoorsNeedOpen(true);

    this.mode = 'unloading';
    this.status = 'playing';
    this.currentStep = this.cargo.items.length;

    const entry = this.bounds.entry;
    const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const stepDur = reduced ? 0.01 : 0.25;

    this.cargo.snapAllToTarget(true);

    const tl = gsap.timeline({
      onUpdate: this.onRender,
      onComplete: () => {
        this.status = 'completed';
        this.currentStep = 0;
        for (const item of this.cargo.items) item.group.visible = false;
        this.onRender();
        this.emit();
      },
    });
    tl.timeScale(this.speed);

    // Reverse loading order (N..1) so dependent upper cargo unloads first.
    const reversed = [...this.cargo.items].reverse();
    reversed.forEach((item, idx) => {
      const exitZ = entry.z - 0.9 - item.size.z / 2;
      const entryZ = entry.z + item.size.z / 2;
      tl.call(() => {
        this.currentStep = reversed.length - idx;
        this.emit();
      })
        .to(item.group.position, {
          x: entry.x,
          y: item.targetCenter.y + 0.04,
          z: entryZ,
          duration: stepDur,
          ease: 'power1.in',
        })
        .to(item.group.position, {
          x: entry.x,
          y: item.targetCenter.y + 0.08,
          z: exitZ,
          duration: stepDur,
          ease: 'power1.out',
          onComplete: () => {
            item.group.visible = false;
          },
        });
    });

    this.timeline = tl;
    this.emit();
  }

  pause(): void {
    if (!this.timeline || this.status !== 'playing') return;
    this.timeline.pause();
    this.status = 'paused';
    this.emit();
  }

  resume(): void {
    if (!this.timeline || this.status !== 'paused') return;
    this.timeline.resume();
    this.status = 'playing';
    this.emit();
  }

  restart(): void {
    if (this.mode === 'unloading') this.playUnloading();
    else this.playLoading();
  }

  seekStep(step: number): void {
    this.killTimeline();
    const clamped = Math.max(0, Math.min(this.cargo.items.length, Math.round(step)));
    this.currentStep = clamped;
    this.status = clamped === this.cargo.items.length ? 'completed' : 'paused';
    if (this.mode === 'idle') this.mode = 'loading';
    this.cargo.items.forEach((item, idx) => {
      item.group.position.set(item.targetCenter.x, item.targetCenter.y, item.targetCenter.z);
      item.group.visible = idx < clamped;
    });
    this.onRender();
    this.emit();
  }

  prevStep(): void {
    this.seekStep(this.currentStep - 1);
  }

  nextStep(): void {
    this.seekStep(this.currentStep + 1);
  }

  dispose(): void {
    this.killTimeline();
  }
}
