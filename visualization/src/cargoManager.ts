import {
  BoxGeometry,
  EdgesGeometry,
  Group,
  LineBasicMaterial,
  LineSegments,
  Mesh,
  MeshStandardMaterial,
  type BufferGeometry,
} from 'three';
import {
  computeGlbPlacement,
  type ActiveBounds,
  type PlacementInput,
  type Vec3,
} from './manifest.ts';

export const CATEGORY_COLORS: Record<string, number> = {
  loaded: 0x347954,
  unloaded: 0x5488ab,
  general: 0xc49a6c, // Cardboard Brown
  electronics: 0x487bba, // Muted Blue
  food_beverage: 0x548b68, // Muted Green
  industrial: 0x7a828a, // Neutral Gray
  fragile: 0xa52d26, // Industrial Red
  other: 0xd6a348, // Amber
};

export interface CargoNodeEntry {
  placementId: string;
  placement: PlacementInput;
  group: Group;
  mesh: Mesh;
  edge: LineSegments;
  targetCenter: Vec3;
  size: Vec3;
  baseMaterial: MeshStandardMaterial;
}

export class CargoManager {
  readonly container = new Group();
  readonly items: CargoNodeEntry[] = [];
  private unitGeometry: BufferGeometry = new BoxGeometry(1, 1, 1);
  private ownsUnitGeometry = true;
  private edgeGeometry: EdgesGeometry = new EdgesGeometry(this.unitGeometry);
  private readonly edgeMaterial = new LineBasicMaterial({
    color: 0x1c1c1c,
    transparent: true,
    opacity: 0.38,
  });
  private readonly selectedEdgeMaterial = new LineBasicMaterial({
    color: 0xffffff,
    transparent: true,
    opacity: 0.96,
  });
  private readonly materials = new Map<string, MeshStandardMaterial>();
  private readonly selectedMaterials = new Map<string, MeshStandardMaterial>();
  private selectedId: string | null = null;

  constructor() {
    this.container.name = 'FleetLoad_Cargo_Container';
  }

  /** Optionally swaps in the Blender-exported 1×1×1 m unit cargo geometry. */
  setUnitGeometry(geometry: BufferGeometry): void {
    if (this.items.length > 0) return;
    if (this.ownsUnitGeometry) this.unitGeometry.dispose();
    this.edgeGeometry.dispose();
    this.unitGeometry = geometry;
    this.ownsUnitGeometry = false;
    this.edgeGeometry = new EdgesGeometry(this.unitGeometry);
  }

  private getMaterial(placement: PlacementInput, selected: boolean): MeshStandardMaterial {
    const category = placement.loading_status === "loaded" || placement.loading_status === "unloaded"
      ? placement.loading_status : placement.category;
    const key = Object.hasOwn(CATEGORY_COLORS, category) ? category : 'general';
    const map = selected ? this.selectedMaterials : this.materials;
    let mat = map.get(key);
    if (!mat) {
      const color = CATEGORY_COLORS[key];
      mat = new MeshStandardMaterial({
        color,
        roughness: selected ? 0.42 : 0.68,
        metalness: selected ? 0.1 : 0.04,
        emissive: selected ? 0xa52d26 : 0x000000,
        emissiveIntensity: selected ? 0.38 : 0,
      });
      map.set(key, mat);
    }
    return mat;
  }

  build(placements: PlacementInput[], bounds: ActiveBounds): number {
    const start = performance.now();
    this.clear();

    const ordered = [...placements].sort((a, b) => a.loading_order - b.loading_order);
    for (const placement of ordered) {
      const transform = computeGlbPlacement(placement, bounds);
      const baseMaterial = this.getMaterial(placement, false);

      const group = new Group();
      group.name = `Cargo_${placement.loading_order}`;
      group.position.set(transform.center.x, transform.center.y, transform.center.z);
      group.scale.set(transform.size.x, transform.size.y, transform.size.z);
      group.userData = { placementId: placement.placement_id, placement };

      const mesh = new Mesh(this.unitGeometry, baseMaterial);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      mesh.userData = { placementId: placement.placement_id, placement };

      const edge = new LineSegments(this.edgeGeometry, this.edgeMaterial);
      edge.userData = { placementId: placement.placement_id };
      edge.scale.setScalar(1.004);

      group.add(mesh);
      group.add(edge);
      this.container.add(group);

      this.items.push({
        placementId: placement.placement_id,
        placement,
        group,
        mesh,
        edge,
        targetCenter: transform.center,
        size: transform.size,
        baseMaterial,
      });
    }
    return Math.round((performance.now() - start) * 100) / 100;
  }

  get pickableMeshes(): Mesh[] {
    return this.items.filter((i) => i.group.visible).map((i) => i.mesh);
  }

  get selectedPlacementId(): string | null {
    return this.selectedId;
  }

  select(placementId: string | null): PlacementInput | null {
    this.selectedId = placementId;
    let found: PlacementInput | null = null;
    for (const entry of this.items) {
      const isSelected = placementId !== null && entry.placementId === placementId;
      entry.mesh.material = isSelected
        ? this.getMaterial(entry.placement, true)
        : entry.baseMaterial;
      entry.edge.material = isSelected ? this.selectedEdgeMaterial : this.edgeMaterial;
      if (isSelected) found = entry.placement;
    }
    return found;
  }

  snapAllToTarget(visible: boolean): void {
    for (const entry of this.items) {
      entry.group.position.set(entry.targetCenter.x, entry.targetCenter.y, entry.targetCenter.z);
      entry.group.visible = visible;
    }
  }

  clear(): void {
    this.selectedId = null;
    while (this.container.children.length > 0) {
      this.container.remove(this.container.children[0]);
    }
    this.items.length = 0;
  }

  dispose(): void {
    this.clear();
    if (this.ownsUnitGeometry) this.unitGeometry.dispose();
    this.edgeGeometry.dispose();
    this.edgeMaterial.dispose();
    this.selectedEdgeMaterial.dispose();
    for (const mat of this.materials.values()) mat.dispose();
    for (const mat of this.selectedMaterials.values()) mat.dispose();
    this.materials.clear();
    this.selectedMaterials.clear();
  }
}
