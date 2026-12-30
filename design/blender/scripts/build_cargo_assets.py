"""
FleetLoad Phase 2.3.1 — Checkpoint C Cargo Asset Builder & UI Illustration Renderer
Builds, saves .blend, exports GLB, and validates all 6 reusable cargo assets:
  1. cargo_box_unit   (1.00 x 1.00 x 1.00 m, runtime-recolorable)
  2. cardboard_box    (0.60 x 0.42 x 0.40 m, DEMO-C01 proportions)
  3. small_parcel     (0.36 x 0.26 x 0.18 m, courier parcel)
  4. wooden_crate     (0.80 x 0.60 x 0.55 m, DEMO-C04 proportions)
  5. plastic_crate    (0.60 x 0.40 x 0.32 m, stackable Euro-tote)
  6. wooden_pallet    (1.20 x 1.00 x 0.15 m, 4-way forklift pallet)

Also renders 4 optimized WebP cargo studio illustrations (no text/labels)
and converts the 6 approved exterior vehicle hero PNGs into optimized WebP.
"""

import json
import math
import os
import struct
import sys
import bmesh
import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import fleet_common as fc

CARGO_BLEND_DIR = os.path.join(fc.REPO_ROOT, "design", "blender", "cargo")
CARGO_GLB_DIR = os.path.join(fc.REPO_ROOT, "assets", "models", "cargo")
IMG_VEH_DIR = os.path.join(fc.REPO_ROOT, "assets", "images", "3d", "vehicles")
IMG_CARGO_DIR = os.path.join(fc.REPO_ROOT, "assets", "images", "3d", "cargo")
VAL_OUT = os.path.join(fc.ASSET_SPECS_DIR, "cargo_validation.json")


def make_cargo_materials():
    return {
        "unit": fc.make_mat("Mat_Cargo_Unit_Recolorable", "#FFFFFF", roughness=0.62, metallic=0.0),
        "kraft": fc.make_mat("Mat_Cargo_Kraft", "#C49A6C", roughness=0.84, metallic=0.0),
        "tape": fc.make_mat("Mat_Cargo_Tape", "#AE8152", roughness=0.58, metallic=0.0),
        "wood_light": fc.make_mat("Mat_Wood_Light", "#C9A679", roughness=0.82, metallic=0.0),
        "wood_dark": fc.make_mat("Mat_Wood_Frame", "#A97D4F", roughness=0.85, metallic=0.0),
        "charcoal": fc.make_mat("Mat_Chassis_Charcoal", "#1C1C1C", roughness=0.62, metallic=0.25),
        "label_white": fc.make_mat("Mat_Label_OffWhite", "#F5F4F1", roughness=0.72, metallic=0.0),
        "red": fc.make_mat("Mat_Cargo_Red", "#A52D26", roughness=0.45, metallic=0.05),
        "blue": fc.make_mat("Mat_Cargo_Blue", "#487BBA", roughness=0.38, metallic=0.02),
        "amber": fc.make_mat("Mat_Cargo_Amber", "#D6A348", roughness=0.45, metallic=0.02),
        "green": fc.make_mat("Mat_Cargo_Green", "#548B68", roughness=0.45, metallic=0.02),
        "gray": fc.make_mat("Mat_Cargo_Gray", "#8B8B8B", roughness=0.62, metallic=0.08),
    }


def build_unit_box_mesh(mats, coll, name="Cargo_Box_Unit"):
    bm = bmesh.new()
    fc.add_box_tagged(bm, 0, 0, 0, 1.0, 1.0, 1.0, mat_idx=0, bevel=0.014, segs=2)
    return fc.finalize_mesh(name, bm, [mats["unit"]], coll=coll, auto_smooth_deg=35)


def build_cardboard_box_mesh(mats, coll, name="Cardboard_Box", L=0.60, W=0.42, H=0.40, box_mat_key="kraft"):
    # Blender: X=W (0.42), Y=L (0.60), Z=H (0.40) -> glTF: X=0.42, Y=0.40, Z=0.60
    bm = bmesh.new()
    fc.add_box_tagged(bm, 0, 0, 0, W, L, H, mat_idx=0, bevel=0.008, segs=2)
    # Recessed seam line & kraft tape running along Y length + wrapping ends
    fc.add_box_tagged(bm, 0, 0, H * 0.5 + 0.001, 0.064, L - 0.004, 0.003, mat_idx=1)
    for sy in (-1, 1):
        fc.add_box_tagged(bm, 0, sy * (L * 0.5 + 0.001), H * 0.5 - 0.036, 0.064, 0.003, 0.072, mat_idx=1)
        # Subtle recessed hand-grip slot bar
        fc.add_box_tagged(bm, 0, sy * (L * 0.5 + 0.001), H * 0.18, W * 0.28, 0.004, 0.032, mat_idx=2, bevel=0.002)
    # Off-white blank corner sticker (no text!)
    fc.add_box_tagged(bm, W * 0.5 + 0.001, -L * 0.22, H * 0.12, 0.003, 0.11, 0.075, mat_idx=3)
    return fc.finalize_mesh(
        name, bm, [mats[box_mat_key], mats["tape"], mats["charcoal"], mats["label_white"]],
        coll=coll, auto_smooth_deg=35,
    )


def build_small_parcel_mesh(mats, coll, name="Small_Parcel", L=0.36, W=0.26, H=0.18):
    bm = bmesh.new()
    fc.add_box_tagged(bm, 0, 0, 0, W, L, H, mat_idx=0, bevel=0.007, segs=2)
    # Dark charcoal courier tape band along length
    fc.add_box_tagged(bm, 0, 0, H * 0.5 + 0.001, 0.044, L - 0.002, 0.003, mat_idx=1)
    for sy in (-1, 1):
        fc.add_box_tagged(bm, 0, sy * (L * 0.5 + 0.001), H * 0.5 - 0.025, 0.044, 0.003, 0.050, mat_idx=1)
    # Blank off-white shipping label on top
    fc.add_box_tagged(bm, W * 0.20, -L * 0.12, H * 0.5 + 0.002, 0.095, 0.135, 0.002, mat_idx=2)
    # Industrial red corner tamper seal strip
    fc.add_box_tagged(bm, -W * 0.5 - 0.001, L * 0.28, H * 0.5 - 0.024, 0.003, 0.068, 0.048, mat_idx=3)
    fc.add_box_tagged(bm, -W * 0.5 + 0.026, L * 0.28, H * 0.5 + 0.001, 0.052, 0.068, 0.003, mat_idx=3)
    return fc.finalize_mesh(
        name, bm, [mats["kraft"], mats["charcoal"], mats["label_white"], mats["red"]],
        coll=coll, auto_smooth_deg=35,
    )


def build_wooden_crate_mesh(mats, coll, name="Wooden_Crate", L=0.80, W=0.60, H=0.55):
    bm = bmesh.new()
    bt = 0.026  # frame batten thickness
    bw = 0.065  # batten width
    # Recessed inner timber core box
    fc.add_box_tagged(bm, 0, 0, 0, W - bt * 2.0, L - bt * 2.0, H - bt * 2.0, mat_idx=0, bevel=0.004)
    # Vertical corner frame posts
    for sx in (-1, 1):
        for sy in (-1, 1):
            fc.add_box_tagged(bm, sx * (W * 0.5 - bw * 0.5), sy * (L * 0.5 - bw * 0.5), 0, bw, bw, H, mat_idx=1, bevel=0.004)
    # Horizontal top & bottom perimeter battens along X and Y
    for sz in (-1, 1):
        zz = sz * (H * 0.5 - bw * 0.5)
        for sx in (-1, 1):
            fc.add_box_tagged(bm, sx * (W * 0.5 - bt * 0.5), 0, zz, bt, L - bw * 2.0, bw, mat_idx=1, bevel=0.004)
        for sy in (-1, 1):
            fc.add_box_tagged(bm, 0, sy * (L * 0.5 - bt * 0.5), zz, W - bw * 2.0, bt, bw, mat_idx=1, bevel=0.004)
    # Mid horizontal rails + diagonal cross brace on long sides
    for sx in (-1, 1):
        fc.add_box_tagged(bm, sx * (W * 0.5 - bt * 0.5), 0, 0, bt, L - bw * 2.0, bw * 0.72, mat_idx=1, bevel=0.003)
        # Diagonal brace via rotated cube
        ang = math.atan2(H - bw * 1.4, L - bw * 1.8)
        dlen = math.hypot(H - bw * 1.4, L - bw * 1.8)
        m = Matrix.Translation((sx * (W * 0.5 - bt * 0.55), 0, 0)) @ Matrix.Rotation(ang, 4, "X") @ Matrix.Diagonal((bt * 0.8, dlen * 0.92, bw * 0.65, 1.0))
        prev = set(bm.faces)
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)
        for f in bm.faces:
            if f not in prev:
                f.material_index = 1
    # Top & bottom cross battens
    for sz in (-1, 1):
        for ry in (-L * 0.28, 0.0, L * 0.28):
            fc.add_box_tagged(bm, 0, ry, sz * (H * 0.5 - bt * 0.5), W - bw * 0.4, bw * 0.7, bt, mat_idx=1, bevel=0.003)
    # Dark steel corner brackets
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                fc.add_box_tagged(bm, sx * (W * 0.5 - 0.028), sy * (L * 0.5 - 0.028), sz * (H * 0.5 - 0.028), 0.062, 0.062, 0.062, mat_idx=2, bevel=0.003)
    return fc.finalize_mesh(name, bm, [mats["wood_light"], mats["wood_dark"], mats["charcoal"]], coll=coll, auto_smooth_deg=35)


def build_plastic_crate_mesh(mats, coll, name="Plastic_Crate", L=0.60, W=0.40, H=0.32, color_key="blue"):
    bm = bmesh.new()
    wt = 0.020
    bt = 0.024
    # Inset body by 0.006m so exterior reinforcing ribs & top collar stay strictly inside exact W x L!
    bw, bl = W - 0.012, L - 0.012
    fc.add_box_tagged(bm, 0, 0, -H * 0.5 + bt * 0.5, bw, bl, bt, mat_idx=0, bevel=0.005)
    wall_h = H - bt
    wall_z = -H * 0.5 + bt + wall_h * 0.5
    for sx in (-1, 1):
        fc.add_box_tagged(bm, sx * (bw * 0.5 - wt * 0.5), 0, wall_z, wt, bl, wall_h, mat_idx=0, bevel=0.004)
        for ry in (-0.21, -0.105, 0.0, 0.105, 0.21):
            fc.add_box_tagged(bm, sx * (bw * 0.5 + 0.002), ry, wall_z - 0.01, 0.008, 0.022, wall_h - 0.05, mat_idx=0, bevel=0.002)
    for sy in (-1, 1):
        fc.add_box_tagged(bm, 0, sy * (bl * 0.5 - wt * 0.5), wall_z, bw - wt * 2.0, wt, wall_h, mat_idx=0, bevel=0.004)
        fc.add_box_tagged(bm, 0, sy * (bl * 0.5 + 0.002), H * 0.5 - 0.085, bw * 0.34, 0.008, 0.042, mat_idx=1, bevel=0.002)
    rim_h = 0.028
    rim_z = H * 0.5 - rim_h * 0.5
    for sx in (-1, 1):
        fc.add_box_tagged(bm, sx * (W * 0.5 - 0.015), 0, rim_z, 0.030, L, rim_h, mat_idx=1, bevel=0.004)
    for sy in (-1, 1):
        fc.add_box_tagged(bm, 0, sy * (L * 0.5 - 0.015), rim_z, W, 0.030, rim_h, mat_idx=1, bevel=0.004)
    return fc.finalize_mesh(name, bm, [mats[color_key], mats["charcoal"]], coll=coll, auto_smooth_deg=35)


def build_wooden_pallet_mesh(mats, coll, name="Wooden_Pallet", L=1.20, W=1.00, H=0.15):
    bm = bmesh.new()
    top_t = 0.024
    str_t = 0.024
    bot_t = 0.024
    blk_h = H - top_t - str_t - bot_t  # 0.078 m -> total exactly 0.15 m!

    # 3 bottom runner planks (along Y length)
    for sx in (-W * 0.5 + 0.06, 0.0, W * 0.5 - 0.06):
        fc.add_box_tagged(bm, sx, 0, -H * 0.5 + bot_t * 0.5, 0.12, L, bot_t, mat_idx=1, bevel=0.004)
    # 9 solid spacer blocks (3x3 forklift 4-way entry)
    blk_z = -H * 0.5 + bot_t + blk_h * 0.5
    for sx in (-W * 0.5 + 0.06, 0.0, W * 0.5 - 0.06):
        for sy in (-L * 0.5 + 0.07, 0.0, L * 0.5 - 0.07):
            fc.add_box_tagged(bm, sx, sy, blk_z, 0.12, 0.14, blk_h, mat_idx=1, bevel=0.004)
    # 3 cross stringer boards (along X width)
    str_z = H * 0.5 - top_t - str_t * 0.5
    for sy in (-L * 0.5 + 0.07, 0.0, L * 0.5 - 0.07):
        fc.add_box_tagged(bm, 0, sy, str_z, W, 0.12, str_t, mat_idx=1, bevel=0.004)
    # 7 top deck planks (along Y length)
    top_z = H * 0.5 - top_t * 0.5
    n_planks = 7
    pw = 0.105
    for i in range(n_planks):
        px = -W * 0.5 + pw * 0.5 + i * ((W - pw) / (n_planks - 1))
        fc.add_box_tagged(bm, px, 0, top_z, pw, L, top_t, mat_idx=0, bevel=0.004)
    return fc.finalize_mesh(name, bm, [mats["wood_light"], mats["wood_dark"]], coll=coll, auto_smooth_deg=35)


def _export_and_validate_cargo(slug, node_name, builder_fn, expected_dims_b, is_recolorable=False):
    scene = fc.create_clean_scene(f"FleetLoad_Cargo_{slug}")
    coll = bpy.data.collections.new(slug)
    scene.collection.children.link(coll)
    mats = make_cargo_materials()
    obj = builder_fn(mats, coll)

    blend_path = os.path.join(CARGO_BLEND_DIR, f"{slug}.blend")
    glb_path = os.path.join(CARGO_GLB_DIR, f"{slug}.glb")
    os.makedirs(CARGO_BLEND_DIR, exist_ok=True)
    os.makedirs(CARGO_GLB_DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=glb_path, use_selection=True, export_format="GLB",
        export_yup=True, export_apply=True, export_materials="EXPORT",
    )

    # Validate GLB JSON + re-import
    with open(glb_path, "rb") as f:
        magic, ver, glb_len = struct.unpack("<III", f.read(12))
        clen, ctype = struct.unpack("<II", f.read(8))
        gj = json.loads(f.read(clen).decode("utf-8"))
    nodes = [n.get("name", "") for n in gj.get("nodes", [])]
    raw_mats = [m.get("name", "") for m in gj.get("materials", [])]
    has_comp = any(x in gj.get("extensionsRequired", []) for x in ("KHR_draco_mesh_compression", "EXT_meshopt_compression"))

    vs = bpy.data.scenes.new(f"Val_{slug}")
    bpy.context.window.scene = vs
    try:
        bpy.ops.import_scene.gltf(filepath=glb_path)
        meshes = [o for o in vs.objects if o.type == "MESH"]
        tris = 0
        min_b = Vector((1e9, 1e9, 1e9))
        max_b = Vector((-1e9, -1e9, -1e9))
        for m in meshes:
            m.data.calc_loop_triangles()
            tris += len(m.data.loop_triangles)
            for v in m.data.vertices:
                wp = m.matrix_world @ v.co
                min_b.x = min(min_b.x, wp.x); max_b.x = max(max_b.x, wp.x)
                min_b.y = min(min_b.y, wp.y); max_b.y = max(max_b.y, wp.y)
                min_b.z = min(min_b.z, wp.z); max_b.z = max(max_b.z, wp.z)
        dims_b = max_b - min_b
        ctr_b = (min_b + max_b) * 0.5
        ex, ey, ez = expected_dims_b
        ok = (
            node_name in nodes
            and not has_comp
            and len(raw_mats) <= 4
            and glb_len < 150 * 1024
            and tris < 3000
            and abs(dims_b.x - ex) < 0.015
            and abs(dims_b.y - ey) < 0.015
            and abs(dims_b.z - ez) < 0.015
            and ctr_b.length < 0.015
        )
    finally:
        bpy.context.window.scene = scene
        for o in list(vs.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.scenes.remove(vs)

    return {
        "asset_type": slug,
        "node_name": node_name,
        "model_path": f"assets/models/cargo/{slug}.glb",
        "source_blend_path": f"design/blender/cargo/{slug}.blend",
        "dimensions_m_gltf": {
            "width_x": round(dims_b.x, 4),
            "height_y": round(dims_b.z, 4),
            "length_z": round(dims_b.y, 4),
        },
        "center_offset_m": [round(ctr_b.x, 4), round(ctr_b.z, 4), round(-ctr_b.y, 4)],
        "is_runtime_recolorable": is_recolorable,
        "material_count": len(raw_mats),
        "material_names": raw_mats,
        "triangle_count": tris,
        "file_size_bytes": glb_len,
        "reimport_ok": ok,
    }


def build_all_cargo():
    specs = [
        ("cargo_box_unit", "Cargo_Box_Unit", lambda m, c: build_unit_box_mesh(m, c), (1.0, 1.0, 1.0), True),
        ("cardboard_box", "Cardboard_Box", lambda m, c: build_cardboard_box_mesh(m, c), (0.42, 0.60, 0.40), False),
        ("small_parcel", "Small_Parcel", lambda m, c: build_small_parcel_mesh(m, c), (0.26, 0.36, 0.18), False),
        ("wooden_crate", "Wooden_Crate", lambda m, c: build_wooden_crate_mesh(m, c), (0.60, 0.80, 0.55), False),
        ("plastic_crate", "Plastic_Crate", lambda m, c: build_plastic_crate_mesh(m, c), (0.40, 0.60, 0.32), False),
        ("wooden_pallet", "Wooden_Pallet", lambda m, c: build_wooden_pallet_mesh(m, c), (1.00, 1.20, 0.15), False),
    ]
    results = []
    for slug, node, fn, dims, recol in specs:
        r = _export_and_validate_cargo(slug, node, fn, dims, recol)
        results.append(r)
        print(f"CARGO_DONE {slug} ok={r['reimport_ok']} tris={r['triangle_count']} mats={r['material_count']} size={r['file_size_bytes']}")
    with open(VAL_OUT, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    return results


def export_vehicle_catalog_webps():
    os.makedirs(IMG_VEH_DIR, exist_ok=True)
    mapping = [
        ("pickup_perspective_exterior.png", "pickup.webp"),
        ("box_truck_perspective_exterior.png", "box_truck.webp"),
        ("light_duty_truck_perspective_exterior.png", "light_duty_truck.webp"),
        ("medium_duty_truck_perspective_exterior.png", "medium_duty_truck.webp"),
        ("heavy_duty_truck_perspective_exterior.png", "heavy_duty_truck.webp"),
        ("container_truck_perspective_exterior.png", "container_truck.webp"),
    ]
    out = []
    for src_name, dst_name in mapping:
        src = os.path.join(fc.PREVIEW_DIR, src_name)
        dst = os.path.join(IMG_VEH_DIR, dst_name)
        img = bpy.data.images.load(src, check_existing=False)
        img.scale(960, 540)
        img.filepath_raw = dst
        img.file_format = "WEBP"
        img.save(quality=88)
        bpy.data.images.remove(img)
        out.append({"path": f"assets/images/3d/vehicles/{dst_name}", "size_bytes": os.path.getsize(dst)})
        print(f"VEH_WEBP {dst_name} -> {os.path.getsize(dst)} bytes")
    return out


def _setup_mini_studio(scene, col_s, cam_loc, cam_target, lens=50.0, scale=1.0):
    bm_g = bmesh.new()
    m_g = Matrix.Translation((0, 0, -0.005)) @ Matrix.Diagonal((20 * scale, 20 * scale, 0.01, 1.0))
    bmesh.ops.create_cube(bm_g, size=1.0, matrix=m_g)
    mg = fc.make_mat("Mat_Studio_Ground", "#F5F4F1", roughness=0.92)
    fc.finalize_mesh("Studio_Ground", bm_g, [mg], coll=col_s)

    w = bpy.data.worlds.new("Cargo_Studio_World")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = fc.srgb_to_linear("#F5F4F1")
    bg.inputs["Strength"].default_value = 1.25

    for nm, loc, en, sz, col in (
        ("Key", (2.6 * scale, -2.5 * scale, 3.0 * scale), 320.0 * (scale ** 1.5), 2.4 * scale, "#FFFDF9"),
        ("Fill", (-2.8 * scale, -1.2 * scale, 2.2 * scale), 150.0 * (scale ** 1.5), 3.0 * scale, "#F0F4FA"),
        ("Rim", (-1.0 * scale, 2.8 * scale, 2.5 * scale), 180.0 * (scale ** 1.5), 2.2 * scale, "#FFFFFF"),
    ):
        ld = bpy.data.lights.new(nm, type="AREA")
        ld.energy = en; ld.size = sz; ld.color = fc.srgb_to_linear(col)[:3]
        lo = bpy.data.objects.new(nm, ld)
        lo.location = loc
        lo.rotation_euler = (Vector(cam_target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        col_s.objects.link(lo)

    cd = bpy.data.cameras.new("Cam_Hero")
    cd.lens = lens
    co = bpy.data.objects.new("Cam_Hero", cd)
    co.location = cam_loc
    co.rotation_euler = (Vector(cam_target) - Vector(cam_loc)).to_track_quat("-Z", "Y").to_euler()
    col_s.objects.link(co)
    scene.camera = co

    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 640
    scene.render.image_settings.file_format = "WEBP"
    scene.render.image_settings.quality = 88
    scene.eevee.taa_render_samples = 32
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = -0.10


def render_cargo_illustrations():
    os.makedirs(IMG_CARGO_DIR, exist_ok=True)
    rendered = []

    def place(obj, loc, rot_z_deg=0.0):
        obj.location = loc
        obj.rotation_euler = (0.0, 0.0, math.radians(rot_z_deg))
        return obj

    # 1. Cardboard boxes composition
    sc = fc.create_clean_scene("Illus_Cardboard")
    co, cs = bpy.data.collections.new("Objects"), bpy.data.collections.new("Studio")
    sc.collection.children.link(co); sc.collection.children.link(cs)
    mats = make_cargo_materials()
    place(build_cardboard_box_mesh(mats, co, "CB_1", 0.60, 0.42, 0.40, "kraft"), (-0.28, 0.14, 0.20), 12)
    place(build_cardboard_box_mesh(mats, co, "CB_2", 0.56, 0.40, 0.36, "kraft"), (0.28, -0.04, 0.18), -8)
    place(build_cardboard_box_mesh(mats, co, "CB_3", 0.48, 0.36, 0.34, "kraft"), (-0.24, 0.12, 0.57), 4)
    place(build_cardboard_box_mesh(mats, co, "CB_4", 0.44, 0.32, 0.30, "red"), (0.26, -0.02, 0.51), -14)
    place(build_cardboard_box_mesh(mats, co, "CB_5", 0.40, 0.30, 0.24, "amber"), (-0.06, -0.34, 0.12), 20)
    _setup_mini_studio(sc, cs, (1.65, -1.75, 1.18), (0.0, -0.04, 0.34), lens=48.0, scale=1.0)
    p = os.path.join(IMG_CARGO_DIR, "cardboard_boxes.webp")
    sc.render.filepath = p
    bpy.ops.render.render(write_still=True)
    rendered.append({"path": "assets/images/3d/cargo/cardboard_boxes.webp", "size_bytes": os.path.getsize(p)})

    # 2. Crates composition (wooden crate + stacked blue/green/amber plastic totes)
    sc = fc.create_clean_scene("Illus_Crates")
    co, cs = bpy.data.collections.new("Objects"), bpy.data.collections.new("Studio")
    sc.collection.children.link(co); sc.collection.children.link(cs)
    mats = make_cargo_materials()
    place(build_wooden_crate_mesh(mats, co, "WC_1", 0.80, 0.60, 0.55), (-0.42, 0.22, 0.275), 14)
    place(build_plastic_crate_mesh(mats, co, "PC_1", 0.60, 0.40, 0.32, "blue"), (0.42, 0.08, 0.16), -12)
    place(build_plastic_crate_mesh(mats, co, "PC_2", 0.60, 0.40, 0.32, "green"), (0.42, 0.08, 0.48), -6)
    place(build_plastic_crate_mesh(mats, co, "PC_3", 0.52, 0.36, 0.26, "amber"), (-0.08, -0.62, 0.13), 8)
    _setup_mini_studio(sc, cs, (2.15, -2.35, 1.38), (0.0, -0.08, 0.32), lens=46.0, scale=1.25)
    p = os.path.join(IMG_CARGO_DIR, "crates.webp")
    sc.render.filepath = p
    bpy.ops.render.render(write_still=True)
    rendered.append({"path": "assets/images/3d/cargo/crates.webp", "size_bytes": os.path.getsize(p)})

    # 3. Parcels composition
    sc = fc.create_clean_scene("Illus_Parcels")
    co, cs = bpy.data.collections.new("Objects"), bpy.data.collections.new("Studio")
    sc.collection.children.link(co); sc.collection.children.link(cs)
    mats = make_cargo_materials()
    place(build_small_parcel_mesh(mats, co, "SP_1", 0.38, 0.28, 0.19), (-0.22, 0.06, 0.095), 18)
    place(build_small_parcel_mesh(mats, co, "SP_2", 0.36, 0.26, 0.18), (0.18, 0.10, 0.09), -12)
    place(build_small_parcel_mesh(mats, co, "SP_3", 0.32, 0.24, 0.16), (-0.18, 0.08, 0.27), -4)
    place(build_small_parcel_mesh(mats, co, "SP_4", 0.30, 0.22, 0.15), (0.16, 0.08, 0.255), 8)
    place(build_small_parcel_mesh(mats, co, "SP_5", 0.34, 0.24, 0.16), (0.02, -0.26, 0.08), 26)
    _setup_mini_studio(sc, cs, (1.12, -1.24, 0.78), (0.0, -0.02, 0.18), lens=50.0, scale=0.75)
    p = os.path.join(IMG_CARGO_DIR, "parcels.webp")
    sc.render.filepath = p
    bpy.ops.render.render(write_still=True)
    rendered.append({"path": "assets/images/3d/cargo/parcels.webp", "size_bytes": os.path.getsize(p)})

    # 4. Pallets composition (two loaded wooden pallets)
    sc = fc.create_clean_scene("Illus_Pallets")
    co, cs = bpy.data.collections.new("Objects"), bpy.data.collections.new("Studio")
    sc.collection.children.link(co); sc.collection.children.link(cs)
    mats = make_cargo_materials()
    # Left pallet + stacked boxes
    place(build_wooden_pallet_mesh(mats, co, "PL_1", 1.20, 1.00, 0.15), (-0.66, 0.10, 0.075), 10)
    place(build_cardboard_box_mesh(mats, co, "PL_B1", 0.56, 0.44, 0.38, "kraft"), (-0.86, 0.30, 0.34), 10)
    place(build_cardboard_box_mesh(mats, co, "PL_B2", 0.56, 0.44, 0.38, "kraft"), (-0.42, 0.22, 0.34), 10)
    place(build_cardboard_box_mesh(mats, co, "PL_B3", 0.56, 0.44, 0.38, "red"), (-0.86, -0.22, 0.34), 10)
    place(build_cardboard_box_mesh(mats, co, "PL_B4", 0.56, 0.44, 0.38, "kraft"), (-0.66, 0.10, 0.72), 14)
    # Right pallet + wooden crate
    place(build_wooden_pallet_mesh(mats, co, "PL_2", 1.20, 1.00, 0.15), (0.68, -0.18, 0.075), -14)
    place(build_wooden_crate_mesh(mats, co, "PL_W1", 0.80, 0.60, 0.55), (0.68, -0.18, 0.425), -14)
    _setup_mini_studio(sc, cs, (2.95, -3.20, 1.98), (0.0, -0.05, 0.42), lens=48.0, scale=1.55)
    p = os.path.join(IMG_CARGO_DIR, "pallets.webp")
    sc.render.filepath = p
    bpy.ops.render.render(write_still=True)
    rendered.append({"path": "assets/images/3d/cargo/pallets.webp", "size_bytes": os.path.getsize(p)})

    # Save the last scene? Better save pallets scene cleanly as cargo_illustrations.blend for editable source
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(CARGO_BLEND_DIR, "cargo_illustrations.blend"))
    return rendered
