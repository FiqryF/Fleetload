"""
FleetLoad Phase 2.3.1 — Checkpoint C Logistics Environment Builder
Builds 5 architectural-miniature editorial .blend environments and renders
optimized 1200x720 WebP illustrations (ZERO embedded text/labels!):
  1. warehouse.blend             -> assets/images/3d/environments/warehouse.webp
  2. loading_dock.blend          -> assets/images/3d/environments/loading_dock.webp
  3. distribution_center.blend   -> assets/images/3d/environments/distribution_center.webp
  4. logistics_yard.blend        -> assets/images/3d/environments/logistics_yard.webp
  5. truck_and_warehouse.blend   -> assets/images/3d/environments/truck_and_warehouse.webp

Reuses FleetLoad's actual validated GLB trucks (with branding UV plates swapped
to clean matching surface materials so zero text appears in illustrations per Section 32!).
"""

import math
import os
import sys
import bmesh
import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import fleet_common as fc
import build_cargo_assets as bc

ENV_BLEND_DIR = os.path.join(fc.REPO_ROOT, "design", "blender", "environments")
IMG_ENV_DIR = os.path.join(fc.REPO_ROOT, "assets", "images", "3d", "environments")


def _env_mats():
    return {
        "ground": fc.make_mat("Mat_Env_Ground", "#F5F4F1", roughness=0.92),
        "concrete": fc.make_mat("Mat_Env_Concrete", "#BFBCB5", roughness=0.86),
        "wall": fc.make_mat("Mat_Env_Wall", "#DDDAD3", roughness=0.78),
        "roof": fc.make_mat("Mat_Env_Roof", "#CECBC3", roughness=0.82),
        "charcoal": fc.make_mat("Mat_Env_Charcoal", "#242424", roughness=0.62, metallic=0.20),
        "shutter": fc.make_mat("Mat_Env_Shutter", "#CFCBC3", roughness=0.70, metallic=0.12),
        "steel": fc.make_mat("Mat_Env_Steel", "#8E9195", roughness=0.40, metallic=0.65),
        "red": fc.make_mat("Mat_Env_Red", "#A52D26", roughness=0.38, metallic=0.05),
        "line": fc.make_mat("Mat_Env_LaneLine", "#FFFFFF", roughness=0.72),
        "glass": fc.make_mat("Mat_Env_Glass", "#2B3A45", roughness=0.12, metallic=0.18),
        "rack_blue": fc.make_mat("Mat_Env_RackBlue", "#3E5673", roughness=0.52, metallic=0.35),
        "asphalt": fc.make_mat("Mat_Env_Asphalt", "#D0CDC7", roughness=0.90),
    }


def _add_env_box(coll, name, cx, cy, cz, sx, sy, sz, mat, bevel=0.015):
    bm = bmesh.new()
    fc.add_box_tagged(bm, cx, cy, cz, sx, sy, sz, mat_idx=0, bevel=bevel, segs=2)
    return fc.finalize_mesh(name, bm, [mat], coll=coll, auto_smooth_deg=35)


def _import_clean_truck(slug, coll, loc=(0, 0, 0), rot_z_deg=0.0):
    """Import actual validated truck GLB and neutralize branding plate so zero text appears in illustrations."""
    glb_path = os.path.join(fc.MODELS_TRUCKS_DIR, f"{slug}.glb")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    new_objs = [o for o in bpy.data.objects if o not in before]
    root = next(o for o in new_objs if o.name.startswith("Truck_Root"))
    for o in new_objs:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        coll.objects.link(o)
        if o.type == "MESH":
            # Replace branding atlas slot cleanly with matching red (cargo) or white (cab) to ensure zero text!
            for idx_m, m in enumerate(o.data.materials):
                if m and "FleetLoad_Branding" in m.name:
                    if "Cab_" in o.name:
                        w_mat = next((mm for mm in bpy.data.materials if "Mat_Cab_White" in mm.name), m)
                        o.data.materials[idx_m] = w_mat
                    else:
                        r_mat = next((mm for mm in bpy.data.materials if "Mat_Cargo_Red" in mm.name), m)
                        o.data.materials[idx_m] = r_mat
    root.location = loc
    root.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
    return root


def _setup_env_studio(scene, col_s, cam_loc, cam_target, lens=44.0, ortho=False, ortho_scale=24.0, scale=1.0, bg_hex="#F5F4F1"):
    w = bpy.data.worlds.new("Env_Studio_World")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = fc.srgb_to_linear(bg_hex)
    bg.inputs["Strength"].default_value = 0.85

    for nm, loc, en, sz, col in (
        ("Env_Key", (14 * scale, -13 * scale, 16 * scale), 3600 * (scale ** 1.6), 9 * scale, "#FFFDF8"),
        ("Env_Fill", (-13 * scale, -8 * scale, 11 * scale), 1200 * (scale ** 1.6), 12 * scale, "#EEF3FA"),
        ("Env_Rim", (-6 * scale, 14 * scale, 12 * scale), 1500 * (scale ** 1.6), 9 * scale, "#FFFFFF"),
    ):
        ld = bpy.data.lights.new(nm, type="AREA")
        ld.energy = en; ld.size = sz; ld.color = fc.srgb_to_linear(col)[:3]
        lo = bpy.data.objects.new(nm, ld)
        lo.location = loc
        lo.rotation_euler = (Vector(cam_target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        col_s.objects.link(lo)

    cd = bpy.data.cameras.new("Env_Camera")
    cd.type = "ORTHO" if ortho else "PERSP"
    if ortho:
        cd.ortho_scale = ortho_scale
    else:
        cd.lens = lens
    cd.clip_start = 0.2
    cd.clip_end = 250.0
    co = bpy.data.objects.new("Env_Camera", cd)
    co.location = cam_loc
    co.rotation_euler = (Vector(cam_target) - Vector(cam_loc)).to_track_quat("-Z", "Y").to_euler()
    col_s.objects.link(co)
    scene.camera = co

    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1200
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "WEBP"
    scene.render.image_settings.quality = 88
    scene.eevee.taa_render_samples = 32
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = -0.32


def _add_warehouse_block(coll, em, origin_x, origin_y, width_x, depth_y, height_z, num_bays=3, bay_side="-Y"):
    """Architectural minimalist warehouse building with recessed charcoal bays & red header trim."""
    # Main shell
    _add_env_box(coll, "WH_Shell", origin_x, origin_y, height_z * 0.5, width_x, depth_y, height_z, em["wall"], bevel=0.05)
    # Concrete base plinth
    _add_env_box(coll, "WH_Plinth", origin_x, origin_y, 0.45, width_x + 0.16, depth_y + 0.16, 0.90, em["concrete"], bevel=0.03)
    # Roof parapet trim + skylight monitors
    _add_env_box(coll, "WH_Parapet", origin_x, origin_y, height_z + 0.18, width_x + 0.22, depth_y + 0.22, 0.36, em["roof"], bevel=0.04)
    n_sky = max(2, num_bays)
    for i in range(n_sky):
        sx = origin_x - width_x * 0.32 + i * ((width_x * 0.64) / max(1, n_sky - 1))
        _add_env_box(coll, f"WH_Skylight_{i}", sx, origin_y, height_z + 0.52, 2.4, 1.4, 0.38, em["concrete"], bevel=0.03)

    # Corrugated cladding vertical accent lines on front facade
    by = origin_y - depth_y * 0.5 if bay_side == "-Y" else origin_y + depth_y * 0.5
    sign = -1 if bay_side == "-Y" else 1
    bay_span = width_x * 0.78
    for i in range(num_bays):
        bx = origin_x - bay_span * 0.5 + (i + 0.5) * (bay_span / num_bays)
        # Hollow 3-sided dark dock shelter hood (left pillar, right pillar, top canopy) so shutter & windows show cleanly!
        _add_env_box(coll, f"Bay_PillarL_{i}", bx - 1.54, by + sign * 0.28, 2.38, 0.24, 0.65, 3.82, em["charcoal"], bevel=0.025)
        _add_env_box(coll, f"Bay_PillarR_{i}", bx + 1.54, by + sign * 0.28, 2.38, 0.24, 0.65, 3.82, em["charcoal"], bevel=0.025)
        _add_env_box(coll, f"Bay_Canopy_{i}", bx, by + sign * 0.34, 4.18, 3.34, 0.78, 0.34, em["charcoal"], bevel=0.03)
        # Recessed sectional roll-up shutter door + horizontal panel ribs
        _add_env_box(coll, f"Bay_Shutter_{i}", bx, by + sign * 0.08, 2.26, 2.86, 0.14, 3.52, em["shutter"], bevel=0.015)
        for rz in (1.15, 1.85, 2.95, 3.55):
            _add_env_box(coll, f"Bay_Rib_{i}_{rz}", bx, by + sign * 0.16, rz, 2.80, 0.03, 0.05, em["concrete"], bevel=0.005)
        # Crisp Industrial Red top trim bar
        _add_env_box(coll, f"Bay_RedTrim_{i}", bx, by + sign * 0.74, 4.22, 3.36, 0.09, 0.18, em["red"], bevel=0.012)
        # Door vision window strips (clearly visible in front of shutter!)
        for wx in (-0.64, 0.64):
            _add_env_box(coll, f"Bay_Win_{i}_{wx}", bx + wx, by + sign * 0.17, 2.40, 0.88, 0.04, 0.28, em["glass"], bevel=0.008)
        # Rubber bumpers
        for rx in (-1.28, 1.28):
            _add_env_box(coll, f"Bay_Bump_{i}_{rx}", bx + rx, by + sign * 0.26, 0.96, 0.22, 0.24, 0.42, em["charcoal"], bevel=0.02)
        # Concrete loading apron curb
        _add_env_box(coll, f"Bay_Apron_{i}", bx, by + sign * 1.15, 0.08, 3.60, 2.30, 0.16, em["concrete"], bevel=0.02)


def _add_pallet_stack(coll, cm, x, y, z0=0.0, rot_deg=0.0, variant="boxes"):
    def put(o, dx, dy, dz):
        o.location = (x + dx, y + dy, z0 + dz)
        o.rotation_euler = (0, 0, math.radians(rot_deg))
    put(bc.build_wooden_pallet_mesh(cm, coll, f"P_{x:.1f}_{y:.1f}", 1.20, 1.00, 0.15), 0, 0, 0.075)
    if variant == "boxes":
        put(bc.build_cardboard_box_mesh(cm, coll, f"B1_{x:.1f}", 0.56, 0.44, 0.38, "kraft"), -0.22, 0.22, 0.34)
        put(bc.build_cardboard_box_mesh(cm, coll, f"B2_{x:.1f}", 0.56, 0.44, 0.38, "kraft"), 0.22, 0.22, 0.34)
        put(bc.build_cardboard_box_mesh(cm, coll, f"B3_{x:.1f}", 0.56, 0.44, 0.38, "red"), -0.22, -0.22, 0.34)
        put(bc.build_cardboard_box_mesh(cm, coll, f"B4_{x:.1f}", 0.56, 0.44, 0.38, "kraft"), 0.0, 0.0, 0.72)
    elif variant == "crate":
        put(bc.build_wooden_crate_mesh(cm, coll, f"C1_{x:.1f}", 0.80, 0.60, 0.55), 0, 0, 0.425)
    elif variant == "tote":
        put(bc.build_plastic_crate_mesh(cm, coll, f"T1_{x:.1f}", 0.60, 0.40, 0.32, "blue"), -0.24, 0.0, 0.31)
        put(bc.build_plastic_crate_mesh(cm, coll, f"T2_{x:.1f}", 0.60, 0.40, 0.32, "green"), -0.24, 0.0, 0.63)
        put(bc.build_plastic_crate_mesh(cm, coll, f"T3_{x:.1f}", 0.60, 0.40, 0.32, "amber"), 0.24, 0.0, 0.31)


def _save_and_render_env(slug, scene):
    os.makedirs(ENV_BLEND_DIR, exist_ok=True)
    os.makedirs(IMG_ENV_DIR, exist_ok=True)
    blend_p = os.path.join(ENV_BLEND_DIR, f"{slug}.blend")
    webp_p = os.path.join(IMG_ENV_DIR, f"{slug}.webp")
    bpy.ops.wm.save_as_mainfile(filepath=blend_p)
    scene.render.filepath = webp_p
    bpy.ops.render.render(write_still=True)
    print(f"ENV_DONE {slug} blend={os.path.getsize(blend_p)} webp={os.path.getsize(webp_p)}")
    return {"slug": slug, "blend_path": f"design/blender/environments/{slug}.blend", "webp_path": f"assets/images/3d/environments/{slug}.webp", "size_bytes": os.path.getsize(webp_p)}


def build_warehouse():
    sc = fc.create_clean_scene("Env_Warehouse")
    ce, cs = bpy.data.collections.new("Env"), bpy.data.collections.new("Studio")
    sc.collection.children.link(ce); sc.collection.children.link(cs)
    em, cm = _env_mats(), bc.make_cargo_materials()

    # Cutaway architectural floor slab & back 2 L-walls
    _add_env_box(ce, "Floor", 0, 0, -0.05, 16, 13, 0.10, em["ground"], bevel=0.02)
    _add_env_box(ce, "Slab", 0, 0, -0.20, 14.4, 11.4, 0.24, em["concrete"], bevel=0.04)
    _add_env_box(ce, "Wall_Back", 0, 5.5, 2.7, 14.4, 0.36, 5.4, em["wall"], bevel=0.03)
    _add_env_box(ce, "Wall_Right", -7.0, 0, 2.7, 0.36, 11.4, 5.4, em["wall"], bevel=0.03)
    # Red accent stripe along interior walls
    _add_env_box(ce, "Stripe_Back", 0, 5.30, 0.32, 14.0, 0.04, 0.22, em["red"], bevel=0.005)
    _add_env_box(ce, "Stripe_Right", -6.80, 0, 0.32, 0.04, 11.0, 0.22, em["red"], bevel=0.005)
    # Painted aisle guide lines
    for ly in (-2.4, 0.8, 3.8):
        _add_env_box(ce, f"Aisle_{ly}", 0.5, ly, 0.004, 11.2, 0.09, 0.008, em["line"], bevel=0.0)

    # 3 rows of selective steel pallet racking with cargo pallets
    for ri, ry in enumerate((3.8, 0.6, -2.6)):
        rx0 = -4.2
        for bi in range(4):
            bx = rx0 + bi * 2.8
            for post_x in (-1.32, 1.32):
                for post_y in (-0.52, 0.52):
                    _add_env_box(ce, f"RackPost_{ri}_{bi}_{post_x}_{post_y}", bx + post_x, ry + post_y, 2.15, 0.09, 0.09, 4.30, em["rack_blue"], bevel=0.008)
            for lvl_z in (1.35, 2.70, 4.05):
                for beam_y in (-0.52, 0.52):
                    _add_env_box(ce, f"RackBeam_{ri}_{bi}_{lvl_z}_{beam_y}", bx, ry + beam_y, lvl_z, 2.68, 0.07, 0.11, em["red"], bevel=0.006)
            # Load pallets cleanly across levels
            if (ri + bi) % 3 != 2:
                _add_pallet_stack(ce, cm, bx - 0.62, ry, 0.0, 0, "boxes")
            _add_pallet_stack(ce, cm, bx + 0.62, ry, 0.0, 0, "crate" if bi % 2 == 0 else "tote")
            _add_pallet_stack(ce, cm, bx - 0.62, ry, 1.40, 0, "tote" if (ri + bi) % 2 == 0 else "boxes")
            _add_pallet_stack(ce, cm, bx + 0.62, ry, 1.40, 0, "boxes")
            if ri > 0 or bi < 3:
                _add_pallet_stack(ce, cm, bx, ry, 2.75, 0, "crate" if bi % 2 == 1 else "boxes")

    # Staged foreground pallet cluster
    _add_pallet_stack(ce, cm, 4.9, -3.5, 0.0, 12, "boxes")
    _add_pallet_stack(ce, cm, 4.7, -1.6, 0.0, -8, "crate")

    _setup_env_studio(sc, cs, (16.5, -15.5, 11.8), (-0.4, 0.8, 1.8), ortho=True, ortho_scale=17.5, scale=1.2)
    return _save_and_render_env("warehouse", sc)


def build_loading_dock():
    sc = fc.create_clean_scene("Env_LoadingDock")
    ce, cs = bpy.data.collections.new("Env"), bpy.data.collections.new("Studio")
    sc.collection.children.link(ce); sc.collection.children.link(cs)
    em, cm = _env_mats(), bc.make_cargo_materials()

    _add_env_box(ce, "Ground", 0, 0, -0.05, 50, 50, 0.10, em["ground"], bevel=0.0)
    _add_env_box(ce, "Tarmac", 0, -3.5, 0.01, 20, 11.0, 0.02, em["asphalt"], bevel=0.0)
    _add_warehouse_block(ce, em, 0, 5.2, 16.0, 6.2, 5.2, num_bays=3, bay_side="-Y")
    # Crisp painted lane lines
    for lx in (-4.2, -1.9, 1.9, 4.2):
        _add_env_box(ce, f"Lane_{lx}", lx, -4.0, 0.024, 0.12, 7.6, 0.008, em["line"], bevel=0.0)
    # Staged pallets on concrete dock aprons
    _add_pallet_stack(ce, cm, -5.6, -0.2, 0.0, 6, "crate")
    _add_pallet_stack(ce, cm, 5.4, -0.3, 0.0, -10, "boxes")
    _add_pallet_stack(ce, cm, 5.6, -1.7, 0.0, 4, "tote")
    # Back actual Box Truck cleanly up to center bay! (front faces -Y -> rot_z 0)
    _import_clean_truck("box_truck", ce, loc=(0.0, -1.25, 0.0), rot_z_deg=0.0)

    _setup_env_studio(sc, cs, (13.5, -13.5, 9.2), (0.0, 0.6, 2.0), ortho=True, ortho_scale=18.2, scale=1.35)
    return _save_and_render_env("loading_dock", sc)


def build_distribution_center():
    sc = fc.create_clean_scene("Env_DistributionCenter")
    ce, cs = bpy.data.collections.new("Env"), bpy.data.collections.new("Studio")
    sc.collection.children.link(ce); sc.collection.children.link(cs)
    em, cm = _env_mats(), bc.make_cargo_materials()

    _add_env_box(ce, "Ground", 0, 0, -0.05, 80, 80, 0.10, em["ground"], bevel=0.0)
    _add_env_box(ce, "Tarmac", 0, -4.5, 0.01, 28, 14.0, 0.02, em["asphalt"], bevel=0.0)
    _add_warehouse_block(ce, em, 0, 6.4, 24.0, 7.6, 5.6, num_bays=4, bay_side="-Y")
    # Stepped dispatch office wing on left
    _add_env_box(ce, "Office", -13.4, 5.0, 2.1, 4.4, 5.2, 4.2, em["concrete"], bevel=0.05)
    _add_env_box(ce, "Office_Roof", -13.4, 5.0, 4.28, 4.56, 5.36, 0.20, em["charcoal"], bevel=0.02)
    _add_env_box(ce, "Office_Win", -13.4, 2.38, 2.3, 3.2, 0.08, 1.35, em["glass"], bevel=0.01)
    _add_env_box(ce, "Office_Trim", -13.4, 2.38, 3.9, 4.5, 0.14, 0.20, em["red"], bevel=0.01)
    for lx in (-7.2, -2.4, 2.4, 7.2):
        _add_env_box(ce, f"Lane_{lx}", lx, -4.6, 0.024, 0.14, 9.2, 0.008, em["line"], bevel=0.0)
    _add_pallet_stack(ce, cm, -9.8, 0.4, 0.0, 0, "crate")
    _add_pallet_stack(ce, cm, 10.2, 0.1, 0.0, -8, "boxes")
    _import_clean_truck("medium_duty_truck", ce, loc=(-4.6, -2.0, 0.0), rot_z_deg=0.0)
    _import_clean_truck("light_duty_truck", ce, loc=(4.8, -1.6, 0.0), rot_z_deg=0.0)

    _setup_env_studio(sc, cs, (22.0, -21.0, 15.0), (-0.5, 1.0, 2.1), ortho=True, ortho_scale=27.5, scale=1.9)
    return _save_and_render_env("distribution_center", sc)


def build_logistics_yard():
    sc = fc.create_clean_scene("Env_LogisticsYard")
    ce, cs = bpy.data.collections.new("Env"), bpy.data.collections.new("Studio")
    sc.collection.children.link(ce); sc.collection.children.link(cs)
    em, cm = _env_mats(), bc.make_cargo_materials()

    _add_env_box(ce, "Ground", 0, 0, -0.05, 90, 90, 0.10, em["ground"], bevel=0.0)
    _add_env_box(ce, "Yard", 0, -2.0, 0.01, 28, 18.0, 0.02, em["asphalt"], bevel=0.0)
    _add_warehouse_block(ce, em, 1.5, 7.6, 19.0, 6.8, 5.4, num_bays=3, bay_side="-Y")
    # Road lane dashes
    for dy in (-9.0, -6.2, -3.4, -0.6):
        _add_env_box(ce, f"Dash_{dy}", -1.8, dy, 0.024, 0.16, 1.5, 0.008, em["line"], bevel=0.0)
    for dy in (-9.0, -6.2, -3.4, -0.6):
        _add_env_box(ce, f"DashR_{dy}", 4.6, dy, 0.024, 0.16, 1.5, 0.008, em["line"], bevel=0.0)
    # Cargo staging yard corner
    _add_pallet_stack(ce, cm, -8.5, 5.0, 0.0, 0, "crate")
    _add_pallet_stack(ce, cm, -8.5, 3.2, 0.0, 8, "boxes")
    _add_pallet_stack(ce, cm, -6.9, 4.1, 0.0, -5, "crate")
    _add_pallet_stack(ce, cm, 9.2, 2.2, 0.0, 12, "boxes")
    # Hero 40-ft container semi + pickup utility truck (clean separation!)
    _import_clean_truck("container_truck", ce, loc=(1.5, -3.4, 0.0), rot_z_deg=0.0)
    _import_clean_truck("pickup", ce, loc=(-6.2, -3.6, 0.0), rot_z_deg=0.0)

    _setup_env_studio(sc, cs, (22.0, -23.0, 14.5), (0.0, 0.4, 2.0), ortho=True, ortho_scale=28.0, scale=1.95)
    return _save_and_render_env("logistics_yard", sc)


def build_truck_and_warehouse():
    sc = fc.create_clean_scene("Env_TruckAndWarehouse")
    ce, cs = bpy.data.collections.new("Env"), bpy.data.collections.new("Studio")
    sc.collection.children.link(ce); sc.collection.children.link(cs)
    em, cm = _env_mats(), bc.make_cargo_materials()

    _add_env_box(ce, "Ground", 0, 0, -0.05, 60, 60, 0.10, em["ground"], bevel=0.0)
    # Sleek minimalist single-bay hero warehouse shifted right for editorial breathing room on left
    _add_warehouse_block(ce, em, 2.4, 5.4, 11.6, 5.8, 5.0, num_bays=2, bay_side="-Y")
    _add_env_box(ce, "Apron", 2.4, -1.6, 0.01, 12.2, 8.6, 0.02, em["asphalt"], bevel=0.0)
    _add_pallet_stack(ce, cm, 6.2, 0.6, 0.0, -10, "boxes")
    _add_pallet_stack(ce, cm, 6.3, -0.9, 0.0, 6, "crate")
    _add_pallet_stack(ce, cm, -2.0, 1.0, 0.0, 4, "tote")
    _import_clean_truck("box_truck", ce, loc=(0.5, -1.9, 0.0), rot_z_deg=8.0)

    _setup_env_studio(sc, cs, (13.2, -13.0, 7.6), (0.6, 0.4, 1.85), lens=44.0, ortho=False, scale=1.35)
    return _save_and_render_env("truck_and_warehouse", sc)


def build_all_environments():
    return [
        build_warehouse(),
        build_loading_dock(),
        build_distribution_center(),
        build_logistics_yard(),
        build_truck_and_warehouse(),
    ]
