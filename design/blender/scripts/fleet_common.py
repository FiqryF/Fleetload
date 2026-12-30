"""
FleetLoad Phase 2.3.1 — Shared Modular Vehicle Library & GLB Validator
Reuses the approved Checkpoint A Box Truck material, geometry, UV branding,
studio lighting, camera framing, export, and validation standards across all
FleetLoad vehicle classes.

Coordinate convention (Blender Z-up metric, 1 unit = 1 meter):
  X: width  (LEFT = +X, RIGHT = -X when standing behind vehicle facing front)
  Y: length (FRONT = -Y, REAR = +Y)
  Z: height (GROUND = 0.0)

Exported glTF / Three.js Y-up (x_g = x_b, y_g = z_b, z_g = -y_b):
  X: width  (LEFT = +X, RIGHT = -X)
  Y: height (GROUND = 0.0)
  Z: length (FRONT = +Z, REAR = -Z)
"""

import json
import math
import os
import re
import struct
import bmesh
import bpy
from mathutils import Matrix, Vector

REPO_ROOT = r"c:\Users\User\Documents\Fleetload"
VEHICLES_BLEND_DIR = os.path.join(REPO_ROOT, "design", "blender", "vehicles")
MODELS_TRUCKS_DIR = os.path.join(REPO_ROOT, "assets", "models", "trucks")
ATLAS_PATH = os.path.join(REPO_ROOT, "design", "blender", "textures", "fleetload_branding_atlas.png")
PREVIEW_DIR = os.path.join(REPO_ROOT, "design", "asset-specs", "preview")
ASSET_SPECS_DIR = os.path.join(REPO_ROOT, "design", "asset-specs")

GENERIC_RE = re.compile(r"^(Cube|Mesh|Object|Empty|Plane|Sphere|Cylinder)(\.\d+)?$")


def srgb_to_linear(hex_color: str):
    h = hex_color.lstrip("#")
    vals = []
    for i in (0, 2, 4):
        c = int(h[i : i + 2], 16) / 255.0
        vals.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (vals[0], vals[1], vals[2], 1.0)


def make_mat(name, hex_color, roughness=0.5, metallic=0.0, emission_hex=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = srgb_to_linear(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission_hex and emission_strength > 0:
        bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_hex)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_branding_mat(name, img_path):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.34
    bsdf.inputs["Metallic"].default_value = 0.02
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(img_path, check_existing=True)
    img.colorspace_settings.name = "sRGB"
    img.pack()
    tex.image = img
    tex.extension = "CLIP"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def create_clean_scene(scene_name: str):
    """Create a fresh metric scene and remove prior scenes safely (NO read_factory_settings!)."""
    scene = bpy.data.scenes.new(scene_name)
    bpy.context.window.scene = scene
    for old_s in list(bpy.data.scenes):
        if old_s != scene:
            for o in list(old_s.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.scenes.remove(old_s)
    for db in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.lights, bpy.data.cameras, bpy.data.worlds, bpy.data.collections):
        for item in list(db):
            if item.users == 0:
                db.remove(item)
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    return scene


def create_fleet_materials():
    """Return dict of the exact 12 shared FleetLoad glTF-ready Principled BSDF materials."""
    return {
        "white": make_mat("Mat_Cab_White", "#F5F4F1", roughness=0.28, metallic=0.05),
        "red": make_mat("Mat_Cargo_Red", "#A52D26", roughness=0.36, metallic=0.08),
        "chassis": make_mat("Mat_Chassis_Charcoal", "#1C1C1C", roughness=0.62, metallic=0.25),
        "rubber": make_mat("Mat_Tire_Rubber", "#232323", roughness=0.88, metallic=0.0),
        "rim": make_mat("Mat_Metal_Rim", "#A8ABB0", roughness=0.28, metallic=0.86),
        "glass": make_mat("Mat_Glass_Dark", "#24323D", roughness=0.08, metallic=0.18),
        "interior": make_mat("Mat_Cargo_Interior", "#DCD8D1", roughness=0.78, metallic=0.0),
        "floor": make_mat("Mat_Cargo_Floor", "#5A5D60", roughness=0.82, metallic=0.12),
        "headlight": make_mat("Mat_Light_Front", "#F8FAFC", roughness=0.14, metallic=0.1, emission_hex="#FFF8E8", emission_strength=1.4),
        "taillight": make_mat("Mat_Light_Red", "#B81D1A", roughness=0.22, metallic=0.05, emission_hex="#D62820", emission_strength=1.3),
        "amber": make_mat("Mat_Light_Amber", "#D98A1F", roughness=0.24, metallic=0.05, emission_hex="#F09A1E", emission_strength=1.1),
        "brand": make_branding_mat("Mat_FleetLoad_Branding", ATLAS_PATH),
    }


def make_empty(name, loc=(0, 0, 0), parent=None, coll=None, size=0.18, disp="ARROWS"):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = disp
    e.empty_display_size = size
    e.location = loc
    if coll:
        coll.objects.link(e)
    if parent:
        e.parent = parent
    return e


def finalize_mesh(name, bm, mats, parent=None, coll=None, origin=(0, 0, 0), auto_smooth_deg=None, skip_recalc_mats=()):
    faces_to_recalc = [f for f in bm.faces if f.material_index not in skip_recalc_mats]
    if faces_to_recalc:
        bmesh.ops.recalc_face_normals(bm, faces=faces_to_recalc)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    if auto_smooth_deg is not None:
        thresh = math.radians(auto_smooth_deg)
        for p in mesh.polygons:
            p.use_smooth = True
        bm2 = bmesh.new()
        bm2.from_mesh(mesh)
        bm2.edges.ensure_lookup_table()
        for e in bm2.edges:
            if len(e.link_faces) == 2:
                ang = e.link_faces[0].normal.angle(e.link_faces[1].normal, 0.0)
                e.smooth = ang <= thresh
        bm2.to_mesh(mesh)
        bm2.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = origin
    if coll:
        coll.objects.link(obj)
    if parent:
        obj.parent = parent
    return obj


def add_box_tagged(bm, cx, cy, cz, sx, sy, sz, mat_idx=0, bevel=0.0, segs=1, offset=(0, 0, 0)):
    ox, oy, oz = offset
    prev_faces = set(bm.faces)
    m = Matrix.Translation((cx - ox, cy - oy, cz - oz)) @ Matrix.Diagonal((sx, sy, sz, 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    verts = ret["verts"]
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(
            bm,
            geom=edges,
            offset=bevel,
            offset_type="OFFSET",
            segments=segs,
            profile=0.5,
            affect="EDGES",
            clamp_overlap=True,
        )
    for f in bm.faces:
        if f not in prev_faces:
            f.material_index = mat_idx


def add_cyl(bm, cx, cy, cz, radius, depth, segs=18, axis="X", mat_idx=0, offset=(0, 0, 0), cap=True):
    ox, oy, oz = offset
    if axis == "X":
        rot = Matrix.Rotation(math.pi / 2.0, 4, "Y")
    elif axis == "Y":
        rot = Matrix.Rotation(math.pi / 2.0, 4, "X")
    else:
        rot = Matrix.Identity(4)
    mat = Matrix.Translation((cx - ox, cy - oy, cz - oz)) @ rot
    prev_faces = set(bm.faces)
    bmesh.ops.create_cone(
        bm,
        cap_ends=cap,
        cap_tris=False,
        segments=segs,
        radius1=radius,
        radius2=radius,
        depth=depth,
        matrix=mat,
    )
    for f in bm.faces:
        if f not in prev_faces:
            f.material_index = mat_idx


def add_uv_quad(bm, uv_layer, p0, p1, p2, p3, u0, v0, u1, v1, mat_idx=0):
    vs = [bm.verts.new(p) for p in (p0, p1, p2, p3)]
    f = bm.faces.new(vs)
    f.material_index = mat_idx
    for loop, uv in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
        loop[uv_layer].uv = uv
    return f


def add_revolved_tire(
    bm, cx, cy, cz, r_outer, r_rim, width,
    segs_rad=24, mat_tire=0, mat_rim=1, side_sign=1, offset=(0, 0, 0), detail=True,
):
    ox, oy, oz = offset
    hw = width * 0.5
    sh = hw * 0.78
    rm = r_outer * 0.92
    prof = [
        (-hw * 0.85, r_rim),
        (-hw, r_rim + 0.04),
        (-hw, rm),
        (-sh, r_outer - 0.008),
        (-hw * 0.45, r_outer),
        (hw * 0.45, r_outer),
        (sh, r_outer - 0.008),
        (hw, rm),
        (hw, r_rim + 0.04),
        (hw * 0.85, r_rim),
    ]
    n_p = len(prof)
    rings = []
    for i in range(segs_rad):
        ang = 2.0 * math.pi * i / segs_rad
        ca, sa = math.cos(ang), math.sin(ang)
        rings.append([bm.verts.new((cx + xl - ox, cy + rr * ca - oy, cz + rr * sa - oz)) for xl, rr in prof])
    for i in range(segs_rad):
        r0 = rings[i]
        r1 = rings[(i + 1) % segs_rad]
        for j in range(n_p):
            jn = (j + 1) % n_p
            bm.faces.new((r0[j], r1[j], r1[jn], r0[jn])).material_index = mat_tire

    rim_segs = min(segs_rad, 20)
    add_cyl(bm, cx - side_sign * (hw * 0.14), cy, cz, r_rim + 0.008, width * 0.62, segs=rim_segs, axis="X", mat_idx=mat_rim, offset=offset)
    add_cyl(bm, cx + side_sign * (hw * 0.34), cy, cz, r_rim * 0.84, 0.04, segs=rim_segs, axis="X", mat_idx=mat_tire, offset=offset)
    dish_x = cx + side_sign * (hw * 0.42)
    add_cyl(bm, dish_x, cy, cz, r_rim * 0.78, 0.036, segs=rim_segs, axis="X", mat_idx=mat_rim, offset=offset)

    if detail:
        vent_r = r_rim * 0.64
        for k in range(6):
            va = 2.0 * math.pi * k / 6.0 + math.pi / 6.0
            add_cyl(
                bm, dish_x + side_sign * 0.020,
                cy + vent_r * math.cos(va), cz + vent_r * math.sin(va),
                r_rim * 0.125, 0.018, segs=8, axis="X", mat_idx=mat_tire, offset=offset,
            )
        lug_x = dish_x + side_sign * 0.030
        lug_r = r_rim * 0.42
        for k in range(6):
            la = 2.0 * math.pi * k / 6.0
            add_cyl(
                bm, lug_x,
                cy + lug_r * math.cos(la), cz + lug_r * math.sin(la),
                r_rim * 0.075, 0.040, segs=6, axis="X", mat_idx=mat_tire, offset=offset,
            )

    hub_x = dish_x + side_sign * 0.040
    add_cyl(bm, hub_x, cy, cz, r_rim * 0.28, 0.078, segs=12, axis="X", mat_idx=mat_tire, offset=offset)
    add_cyl(bm, hub_x + side_sign * 0.030, cy, cz, r_rim * 0.14, 0.028, segs=10, axis="X", mat_idx=mat_rim, offset=offset)

    # Outer rim lip ring
    lip_segs = rim_segs
    r_lip_in = r_rim * 0.80
    r_lip_out = r_rim + 0.016
    lip_prof = [
        (cx + side_sign * (hw * 0.42), r_lip_in),
        (cx + side_sign * (hw * 0.72), r_lip_in),
        (cx + side_sign * (hw * 0.72), r_lip_out),
        (cx + side_sign * (hw * 0.42), r_lip_out),
    ]
    lrings = []
    for i in range(lip_segs):
        ang = 2.0 * math.pi * i / lip_segs
        ca, sa = math.cos(ang), math.sin(ang)
        lrings.append([bm.verts.new((px - ox, cy + pr * ca - oy, cz + pr * sa - oz)) for px, pr in lip_prof])
    for i in range(lip_segs):
        a = lrings[i]
        b = lrings[(i + 1) % lip_segs]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new((a[j], b[j], b[jn], a[jn])).material_index = mat_rim


def build_single_wheel(name, x, y, wheel_r, width, side_sign, mats, parent, coll, segs_rad=24, detail=True):
    bm_w = bmesh.new()
    r_rim = wheel_r * 0.58
    add_revolved_tire(
        bm_w, x, y, wheel_r, r_outer=wheel_r, r_rim=r_rim, width=width,
        segs_rad=segs_rad, mat_tire=0, mat_rim=1, side_sign=side_sign,
        offset=(x, y, wheel_r), detail=detail,
    )
    return finalize_mesh(
        name, bm_w, [mats["rubber"], mats["rim"]],
        parent=parent, coll=coll, origin=(x, y, wheel_r), auto_smooth_deg=42,
    )


def build_dual_wheel(name, x_center, y, wheel_r, tire_w, gap, side_sign, mats, parent, coll, segs_rad=20, detail=True):
    bm_w = bmesh.new()
    r_rim = wheel_r * 0.58
    half_span = tire_w * 0.5 + gap * 0.5
    add_revolved_tire(
        bm_w, x_center + side_sign * half_span, y, wheel_r, r_outer=wheel_r, r_rim=r_rim, width=tire_w,
        segs_rad=segs_rad, mat_tire=0, mat_rim=1, side_sign=side_sign,
        offset=(x_center, y, wheel_r), detail=detail,
    )
    add_revolved_tire(
        bm_w, x_center - side_sign * half_span, y, wheel_r, r_outer=wheel_r, r_rim=r_rim, width=tire_w,
        segs_rad=segs_rad, mat_tire=0, mat_rim=1, side_sign=-side_sign,
        offset=(x_center, y, wheel_r), detail=False,
    )
    return finalize_mesh(
        name, bm_w, [mats["rubber"], mats["rim"]],
        parent=parent, coll=coll, origin=(x_center, y, wheel_r), auto_smooth_deg=42,
    )


def build_coe_cab(
    mats, parent, coll,
    cab_w, y_rear, y_front_nose, z_skirt, z_roof,
    axle_y, wheel_r,
    fairing_top_z=None,
    grille_slats=3,
    sun_visor=False,
    exhaust_stack=False,
    triple_steps=False,
    emblem_size=0.36,
    prefix="Cab",
):
    """Modular sculpted COE commercial cab with exact 1:1 FleetLoad door emblem."""
    cab_hw = cab_w * 0.5
    arch_r = wheel_r + 0.08
    arch_top = wheel_r * 2.0 + 0.12
    ws_bot_z = z_skirt + (z_roof - z_skirt) * 0.50
    ws_top_z = z_roof - 0.12
    ws_rake = min(0.24, (y_rear - y_front_nose) * 0.14)

    bm = bmesh.new()
    profile_yz = [
        (y_rear, z_skirt + 0.04),
        (y_rear, z_roof - 0.02),
        (y_front_nose + ws_rake + 0.15, z_roof),
        (y_front_nose + ws_rake, ws_top_z),
        (y_front_nose + 0.04, ws_bot_z),
        (y_front_nose, ws_bot_z - 0.14),
        (y_front_nose - 0.01, z_skirt),
        (axle_y - arch_r, z_skirt),
        (axle_y - arch_r + 0.09, arch_top),
        (axle_y + arch_r - 0.09, arch_top),
        (axle_y + arch_r, z_skirt + 0.04),
    ]
    left_v = [bm.verts.new((cab_hw, py, pz)) for py, pz in profile_yz]
    right_v = [bm.verts.new((-cab_hw, py, pz)) for py, pz in profile_yz]
    bm.faces.new(left_v).material_index = 0
    bm.faces.new(list(reversed(right_v))).material_index = 0
    n_p = len(profile_yz)
    for i in range(n_p):
        inext = (i + 1) % n_p
        bm.faces.new((left_v[i], left_v[inext], right_v[inext], right_v[i])).material_index = 0
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(0.06, cab_w * 0.028), segments=3, affect="EDGES", clamp_overlap=True)
    for f in bm.faces:
        f.material_index = 0

    # Curved aerodynamic roof fairing if requested
    if fairing_top_z and fairing_top_z > z_roof + 0.15:
        fh = fairing_top_z - z_roof
        fl = min(1.25, (y_rear - y_front_nose) * 0.72)
        fp = [(y_rear, z_roof - 0.02), (y_rear, fairing_top_z), (y_rear - fl * 0.13, fairing_top_z)]
        for t in (0.28, 0.48, 0.68, 0.86, 1.0):
            py = y_rear - fl * (0.13 + 0.87 * t)
            pz = z_roof + fh * ((1.0 - t) ** 1.35)
            fp.append((py, pz))
        fw = cab_hw * 0.90
        flv = [bm.verts.new((fw, py, pz)) for py, pz in fp]
        frv = [bm.verts.new((-fw, py, pz)) for py, pz in fp]
        prev_f = set(bm.faces)
        bm.faces.new(flv)
        bm.faces.new(list(reversed(frv)))
        for i in range(len(fp)):
            inext = (i + 1) % len(fp)
            bm.faces.new((flv[i], flv[inext], frv[inext], frv[i]))
        for f in bm.faces:
            if f not in prev_f:
                f.material_index = 0
        for side in (-1, 1):
            add_box_tagged(bm, side * (fw + 0.015), y_rear - 0.11, z_roof + fh * 0.49, 0.05, 0.22, fh * 0.94, mat_idx=0, bevel=0.015, segs=2)

    # Rear cab panel + charcoal air intake snorkel
    cab_h = z_roof - z_skirt
    add_box_tagged(bm, 0.0, y_rear + 0.02, z_skirt + cab_h * 0.52, cab_w * 0.88, 0.04, cab_h * 0.86, mat_idx=0, bevel=0.01)
    add_box_tagged(bm, -(cab_hw * 0.68), y_rear + 0.06, z_roof - 0.30, 0.22, 0.08, 0.54, mat_idx=1, bevel=0.015, segs=2)
    if exhaust_stack:
        add_cyl(bm, -(cab_hw * 0.84), y_rear + 0.11, z_skirt + cab_h * 0.66, 0.052, cab_h * 0.96, segs=12, axis="Z", mat_idx=2)
        add_cyl(bm, -(cab_hw * 0.84), y_rear + 0.11, z_skirt + cab_h * 0.52, 0.068, cab_h * 0.56, segs=12, axis="Z", mat_idx=1)

    # Door seams, wheel arch flares, boarding steps, side repeaters, roof marker lights
    door_y_rear = y_rear - 0.34
    door_y_front = y_front_nose + 0.34
    step_y = axle_y - arch_r - 0.04
    for side in (-1, 1):
        add_box_tagged(bm, side * (cab_hw + 0.002), door_y_rear, z_skirt + cab_h * 0.50, 0.008, 0.012, cab_h * 0.78, mat_idx=1)
        add_box_tagged(bm, side * (cab_hw + 0.002), door_y_front, z_skirt + cab_h * 0.32, 0.008, 0.012, cab_h * 0.44, mat_idx=1)
        add_box_tagged(bm, side * (cab_hw - 0.004), axle_y, arch_top + 0.035, 0.078, arch_r * 1.50, 0.072, mat_idx=1, bevel=0.018, segs=2)
        add_box_tagged(bm, side * (cab_hw - 0.004), axle_y + arch_r - 0.06, arch_top - 0.12, 0.078, 0.12, 0.24, mat_idx=1, bevel=0.015, segs=2)
        add_box_tagged(bm, side * (cab_hw - 0.004), axle_y - arch_r + 0.06, arch_top - 0.10, 0.078, 0.10, 0.20, mat_idx=1, bevel=0.015, segs=2)
        step_zs = [z_skirt - 0.08, z_skirt - 0.24, z_skirt - 0.40] if triple_steps else [z_skirt - 0.10, z_skirt - 0.26]
        for sz in step_zs:
            if sz > 0.22:
                add_box_tagged(bm, side * (cab_hw - 0.03), step_y, sz, 0.10, 0.34, 0.04, mat_idx=2, bevel=0.006)
        add_box_tagged(bm, side * (cab_hw + 0.008), step_y + 0.06, z_skirt + 0.30, 0.018, 0.09, 0.045, mat_idx=3, bevel=0.006)
        add_box_tagged(bm, side * (cab_hw * 0.74), y_front_nose + ws_rake + 0.08, z_roof + 0.008, 0.11, 0.05, 0.036, mat_idx=3, bevel=0.008)

    # Exact 1:1 FleetLoad emblem decal on both white cab doors
    uv_cab = bm.loops.layers.uv.new("UVMap")
    e_cy = axle_y
    e_cz = ws_bot_z - 0.08 - emblem_size * 0.56
    eh = emblem_size * 0.5
    for side in (-1, 1):
        ex = side * (cab_hw + 0.008)
        if side == 1:
            add_uv_quad(
                bm, uv_cab,
                (ex, e_cy - eh, e_cz - eh), (ex, e_cy + eh, e_cz - eh),
                (ex, e_cy + eh, e_cz + eh), (ex, e_cy - eh, e_cz + eh),
                0.0, 0.0, 0.25, 0.5, mat_idx=4,
            )
        else:
            add_uv_quad(
                bm, uv_cab,
                (ex, e_cy + eh, e_cz - eh), (ex, e_cy - eh, e_cz - eh),
                (ex, e_cy - eh, e_cz + eh), (ex, e_cy + eh, e_cz + eh),
                0.0, 0.0, 0.25, 0.5, mat_idx=4,
            )

    finalize_mesh(
        f"{prefix}_Body_Shell", bm,
        [mats["white"], mats["chassis"], mats["rim"], mats["amber"], mats["brand"]],
        parent=parent, coll=coll, auto_smooth_deg=38, skip_recalc_mats=(4,),
    )

    # Windshield & stepped side windows
    bm = bmesh.new()
    ws_hw = cab_hw - 0.11
    def add_quad_slab(pts, thick_vec, mat_i):
        vs0 = [bm.verts.new(p) for p in pts]
        vs1 = [bm.verts.new((p[0] + thick_vec[0], p[1] + thick_vec[1], p[2] + thick_vec[2])) for p in pts]
        bm.faces.new(vs0).material_index = mat_i
        bm.faces.new(list(reversed(vs1))).material_index = mat_i
        for i in range(4):
            inext = (i + 1) % 4
            bm.faces.new((vs0[i], vs0[inext], vs1[inext], vs1[i])).material_index = mat_i

    add_quad_slab([
        (ws_hw + 0.04, y_front_nose + 0.048, ws_bot_z - 0.04),
        (-(ws_hw + 0.04), y_front_nose + 0.048, ws_bot_z - 0.04),
        (-(ws_hw - 0.01), y_front_nose + ws_rake - 0.004, ws_top_z + 0.04),
        (ws_hw - 0.01, y_front_nose + ws_rake - 0.004, ws_top_z + 0.04),
    ], (0, 0.025, 0), 1)
    add_quad_slab([
        (ws_hw, y_front_nose + 0.042, ws_bot_z + 0.01),
        (-ws_hw, y_front_nose + 0.042, ws_bot_z + 0.01),
        (-(ws_hw - 0.04), y_front_nose + ws_rake - 0.010, ws_top_z),
        (ws_hw - 0.04, y_front_nose + ws_rake - 0.010, ws_top_z),
    ], (0, 0.025, 0), 0)

    if sun_visor:
        add_box_tagged(bm, 0.0, y_front_nose + ws_rake - 0.09, ws_top_z + 0.06, cab_w * 0.94, 0.16, 0.075, mat_idx=1, bevel=0.015, segs=2)

    for wx in (-(cab_hw * 0.36), cab_hw * 0.36):
        add_box_tagged(bm, wx, y_front_nose + 0.025, ws_bot_z + 0.02, cab_w * 0.29, 0.025, 0.022, mat_idx=1, bevel=0.004)
        add_box_tagged(bm, wx + cab_w * 0.12, y_front_nose + 0.030, ws_bot_z - 0.02, 0.03, 0.03, 0.06, mat_idx=1)

    for side in (-1, 1):
        gx = side * (cab_hw + 0.004)
        sf = [
            (gx, door_y_rear, ws_bot_z - 0.02),
            (gx, y_front_nose + 0.27, ws_bot_z - 0.02),
            (gx, y_front_nose + 0.16, ws_bot_z + 0.06),
            (gx, y_front_nose + ws_rake + 0.06, ws_top_z),
            (gx, door_y_rear, ws_top_z),
        ]
        sg = [
            (gx + side * 0.006, door_y_rear + 0.04, ws_bot_z + 0.02),
            (gx + side * 0.006, y_front_nose + 0.30, ws_bot_z + 0.02),
            (gx + side * 0.006, y_front_nose + 0.20, ws_bot_z + 0.09),
            (gx + side * 0.006, y_front_nose + ws_rake + 0.09, ws_top_z - 0.04),
            (gx + side * 0.006, door_y_rear + 0.04, ws_top_z - 0.04),
        ]
        if side == 1:
            bm.faces.new([bm.verts.new(p) for p in sf]).material_index = 1
            bm.faces.new([bm.verts.new(p) for p in sg]).material_index = 0
        else:
            bm.faces.new([bm.verts.new(p) for p in reversed(sf)]).material_index = 1
            bm.faces.new([bm.verts.new(p) for p in reversed(sg)]).material_index = 0
        add_box_tagged(bm, gx + side * 0.008, y_front_nose + 0.46, (ws_bot_z + ws_top_z) * 0.5, 0.012, 0.032, (ws_top_z - ws_bot_z) * 0.90, mat_idx=1)
        if y_rear - door_y_rear > 0.24:
            add_box_tagged(bm, side * (cab_hw + 0.006), (y_rear + door_y_rear) * 0.5, (ws_bot_z + ws_top_z) * 0.52, 0.014, 0.16, (ws_top_z - ws_bot_z) * 0.64, mat_idx=1, bevel=0.008)

    finalize_mesh(f"{prefix}_Windshield_And_Glass", bm, [mats["glass"], mats["chassis"]], parent=parent, coll=coll, auto_smooth_deg=35)

    # Front grille & tucked bumper
    bm = bmesh.new()
    g_h = min(0.68, (ws_bot_z - z_skirt - 0.22))
    g_z = z_skirt + 0.16 + g_h * 0.5
    g_w = cab_w * 0.64
    add_box_tagged(bm, 0.0, y_front_nose - 0.002, g_z, g_w, 0.055, g_h, mat_idx=0, bevel=0.02, segs=2)
    for k in range(grille_slats):
        gz = g_z - g_h * 0.34 + k * ((g_h * 0.68) / max(1, grille_slats - 1)) if grille_slats > 1 else g_z
        add_box_tagged(bm, 0.0, y_front_nose - 0.022, gz, g_w * 0.90, 0.035, 0.044, mat_idx=0, bevel=0.008)
    add_box_tagged(bm, 0.0, y_front_nose - 0.028, g_z + g_h * 0.38, g_w * 0.92, 0.032, 0.048, mat_idx=1, bevel=0.01, segs=2)
    add_box_tagged(bm, 0.0, y_front_nose - 0.005, ws_bot_z - 0.11, cab_w * 0.76, 0.025, 0.036, mat_idx=2, bevel=0.006)

    bmp_h = max(0.30, min(0.42, z_skirt - 0.32))
    bmp_z = z_skirt - bmp_h * 0.45
    bmp_d = 0.42
    bmp_y = y_front_nose + bmp_d * 0.38
    add_box_tagged(bm, 0.0, bmp_y, bmp_z, cab_w + 0.06, bmp_d, bmp_h, mat_idx=0, bevel=0.045, segs=3)
    front_face = bmp_y - bmp_d * 0.5
    add_box_tagged(bm, 0.0, front_face + 0.006, bmp_z - bmp_h * 0.22, cab_w * 0.46, 0.035, bmp_h * 0.36, mat_idx=0, bevel=0.01)
    add_box_tagged(bm, 0.0, front_face - 0.008, bmp_z + 0.01, 0.42, 0.015, 0.11, mat_idx=1, bevel=0.004)
    for side in (-1, 1):
        add_box_tagged(bm, side * (cab_hw * 0.75), front_face + 0.004, bmp_z - bmp_h * 0.22, 0.18, 0.03, 0.10, mat_idx=0, bevel=0.008)
    finalize_mesh(f"{prefix}_Front_Grille_And_Bumper", bm, [mats["chassis"], mats["rim"], mats["red"]], parent=parent, coll=coll, auto_smooth_deg=40)

    # Headlights, DRL, amber turn indicators, fog lamps
    bm = bmesh.new()
    hl_x = cab_hw * 0.80
    hl_z = z_skirt + 0.21
    for side in (-1, 1):
        add_box_tagged(bm, side * hl_x, y_front_nose, hl_z, 0.32, 0.06, 0.21, mat_idx=2, bevel=0.015, segs=2)
        add_box_tagged(bm, side * (hl_x - 0.04), y_front_nose - 0.022, hl_z - 0.02, 0.20, 0.03, 0.12, mat_idx=0, bevel=0.01, segs=2)
        add_box_tagged(bm, side * hl_x, y_front_nose - 0.024, hl_z + 0.072, 0.26, 0.025, 0.028, mat_idx=0, bevel=0.005)
        add_box_tagged(bm, side * (hl_x + 0.11), y_front_nose - 0.018, hl_z - 0.02, 0.075, 0.035, 0.12, mat_idx=1, bevel=0.008)
        add_cyl(bm, side * (cab_hw * 0.75), front_face - 0.002, bmp_z - bmp_h * 0.22, 0.042, 0.025, segs=12, axis="Y", mat_idx=0)
    finalize_mesh(f"{prefix}_Lights_Front", bm, [mats["headlight"], mats["amber"], mats["chassis"]], parent=parent, coll=coll, auto_smooth_deg=38)

    # Mirrors, brackets, door handles, red side trim stripe
    bm = bmesh.new()
    arm_y = y_front_nose + ws_rake + 0.08
    m_z_hi = ws_bot_z + (ws_top_z - ws_bot_z) * 0.78
    m_z_lo = ws_bot_z + (ws_top_z - ws_bot_z) * 0.22
    for side in (-1, 1):
        add_cyl(bm, side * (cab_hw + 0.085), arm_y, m_z_hi, 0.014, 0.20, segs=8, axis="X", mat_idx=0)
        add_cyl(bm, side * (cab_hw + 0.085), arm_y, m_z_lo, 0.014, 0.20, segs=8, axis="X", mat_idx=0)
        add_cyl(bm, side * (cab_hw + 0.175), arm_y, (m_z_hi + m_z_lo) * 0.5, 0.014, (m_z_hi - m_z_lo) + 0.04, segs=8, axis="Z", mat_idx=0)
        add_box_tagged(bm, side * (cab_hw + 0.185), arm_y + 0.02, (m_z_hi + m_z_lo) * 0.5 + 0.04, 0.075, 0.14, 0.28, mat_idx=0, bevel=0.015, segs=2)
        add_box_tagged(bm, side * (cab_hw + 0.185), arm_y + 0.092, (m_z_hi + m_z_lo) * 0.5 + 0.04, 0.056, 0.012, 0.23, mat_idx=1)
        add_box_tagged(bm, side * (cab_hw + 0.185), arm_y + 0.02, m_z_lo + 0.01, 0.068, 0.13, 0.11, mat_idx=0, bevel=0.012, segs=2)
        add_box_tagged(bm, side * (cab_hw + 0.012), door_y_rear - 0.16, ws_bot_z - 0.22, 0.025, 0.045, 0.16, mat_idx=0, bevel=0.008)
        add_box_tagged(bm, side * (cab_hw + 0.008), (door_y_rear + y_front_nose + 0.28) * 0.5, ws_bot_z - 0.025, 0.012, max(0.55, door_y_rear - y_front_nose - 0.34), 0.022, mat_idx=2)
    finalize_mesh(f"{prefix}_Mirrors_And_Trim", bm, [mats["chassis"], mats["glass"], mats["red"]], parent=parent, coll=coll, auto_smooth_deg=38)


def build_enclosed_cargo_box(
    mats, cargo_group, attach_group, coll,
    cargo_l, cargo_w, cargo_h, z_floor, y_front,
    wall_t=0.06, floor_t=0.08, roof_t=0.07, door_t=0.04,
    num_ribs=15, wordmark_w=2.20, double_lock_bars=False, num_hinges=3,
    iso_container=False,
):
    """Build modular zero-intrusion enclosed cargo compartment & twin rear doors."""
    x_min = -cargo_w * 0.5
    x_max = cargo_w * 0.5
    y_rear = y_front + cargo_l
    z_roof = z_floor + cargo_h

    box_x_out = x_max + wall_t
    box_y_front_out = y_front - wall_t
    box_y_sill = y_rear + door_t
    box_z_roof_top = z_roof + roof_t

    # 1. Cargo_Floor (top face strictly at z_floor)
    bm = bmesh.new()
    fl_len = box_y_sill - box_y_front_out
    fl_cy = (box_y_sill + box_y_front_out) * 0.5
    add_box_tagged(bm, 0.0, fl_cy, z_floor - floor_t * 0.5, box_x_out * 2.0, fl_len, floor_t, mat_idx=0, bevel=0.008)
    for side in (-1, 1):
        add_box_tagged(bm, side * (box_x_out + 0.003), fl_cy, z_floor - 0.045, 0.025, fl_len, 0.09, mat_idx=1, bevel=0.006)
        n_mk = max(3, int(round(cargo_l / 2.2)))
        for mi in range(n_mk):
            my = y_front + 0.45 + mi * ((cargo_l - 0.90) / max(1, n_mk - 1))
            add_box_tagged(bm, side * (box_x_out + 0.017), my, z_floor - 0.045, 0.015, 0.09, 0.036, mat_idx=2, bevel=0.005)
    add_box_tagged(bm, 0.0, box_y_sill - 0.02, z_floor - 0.02, cargo_w + 0.12, 0.05, 0.04, mat_idx=3, bevel=0.004)
    finalize_mesh("Cargo_Floor", bm, [mats["floor"], mats["red"], mats["amber"], mats["rim"]], parent=cargo_group, coll=coll, auto_smooth_deg=35)

    # 2. Cargo_Wall_Left (+X) & Cargo_Wall_Right (-X)
    def make_side_wall(name, side_sign):
        bm_s = bmesh.new()
        uv_s = bm_s.loops.layers.uv.new("UVMap")
        wall_len = y_rear - box_y_front_out
        wall_cy = (y_rear + box_y_front_out) * 0.5
        wall_cz = (z_floor + z_roof) * 0.5

        add_box_tagged(bm_s, side_sign * (x_max + wall_t * 0.68), wall_cy, wall_cz, wall_t * 0.64, wall_len, cargo_h, mat_idx=0, bevel=0.008)
        add_box_tagged(bm_s, side_sign * (x_max + 0.014), wall_cy, wall_cz, 0.016, wall_len - 0.04, cargo_h - 0.02, mat_idx=1)

        # Interior scuff kick-plate & E-track rails strictly |X| >= x_max
        add_box_tagged(bm_s, side_sign * (x_max + 0.004), wall_cy, z_floor + 0.08, 0.008, cargo_l - 0.02, 0.16, mat_idx=2)
        for frac in (0.26, 0.52, 0.77):
            add_box_tagged(bm_s, side_sign * (x_max + 0.004), wall_cy, z_floor + cargo_h * frac, 0.008, cargo_l - 0.02, 0.048, mat_idx=2)
        n_v = max(6, int(round(cargo_l / 0.56)))
        for vi in range(1, n_v):
            vy = box_y_front_out + vi * (wall_len / n_v)
            add_box_tagged(bm_s, side_sign * (x_max + 0.0055), vy, wall_cz, 0.003, 0.024, cargo_h - 0.18, mat_idx=2)

        # Exterior vertical ribs / ISO corrugations
        rib_w = 0.075 if iso_container else 0.055
        rib_d = 0.022 if iso_container else 0.016
        for i in range(num_ribs):
            ry = box_y_front_out + 0.18 + i * ((wall_len - 0.36) / max(1, num_ribs - 1))
            add_box_tagged(bm_s, side_sign * (box_x_out + rib_d * 0.5), ry, wall_cz, rib_d, rib_w, cargo_h - 0.10, mat_idx=0, bevel=0.004)

        add_box_tagged(bm_s, side_sign * (box_x_out + 0.006), wall_cy, z_roof - 0.025, 0.024, wall_len, 0.05, mat_idx=2, bevel=0.005)
        add_box_tagged(bm_s, side_sign * (box_x_out + 0.006), wall_cy, z_floor + 0.025, 0.024, wall_len, 0.05, mat_idx=2, bevel=0.005)
        add_box_tagged(bm_s, side_sign * (x_max + wall_t * 0.5), y_rear + door_t * 0.5, wall_cz, wall_t, door_t, cargo_h, mat_idx=2, bevel=0.005)
        add_box_tagged(bm_s, side_sign * (box_x_out - 0.01), box_y_front_out + 0.02, wall_cz, 0.045, 0.06, cargo_h, mat_idx=2, bevel=0.008)

        if iso_container:
            # ISO corner castings on wall corners
            for cy_c in (box_y_front_out + 0.06, y_rear + door_t - 0.06):
                for cz_c in (z_floor + 0.06, z_roof - 0.06):
                    add_box_tagged(bm_s, side_sign * (box_x_out - 0.01), cy_c, cz_c, 0.09, 0.16, 0.16, mat_idx=2, bevel=0.008)

        # Crisp 4:1 FleetLoad Wordmark Branding Panel
        wordmark_h = wordmark_w * 0.25
        px = side_sign * (box_x_out + rib_d + 0.009)
        pz_c = wall_cz + 0.05
        pw_half = wordmark_w * 0.5
        ph_half = wordmark_h * 0.5
        add_box_tagged(bm_s, side_sign * (box_x_out + rib_d + 0.002), wall_cy, pz_c, 0.012, wordmark_w + 0.07, wordmark_h + 0.07, mat_idx=2, bevel=0.006)
        if side_sign == 1:
            add_uv_quad(
                bm_s, uv_s,
                (px, wall_cy - pw_half, pz_c - ph_half), (px, wall_cy + pw_half, pz_c - ph_half),
                (px, wall_cy + pw_half, pz_c + ph_half), (px, wall_cy - pw_half, pz_c + ph_half),
                0.0, 0.5, 1.0, 1.0, mat_idx=3,
            )
        else:
            add_uv_quad(
                bm_s, uv_s,
                (px, wall_cy + pw_half, pz_c - ph_half), (px, wall_cy - pw_half, pz_c - ph_half),
                (px, wall_cy - pw_half, pz_c + ph_half), (px, wall_cy + pw_half, pz_c + ph_half),
                0.0, 0.5, 1.0, 1.0, mat_idx=3,
            )

        finalize_mesh(name, bm_s, [mats["red"], mats["interior"], mats["chassis"], mats["brand"]], parent=cargo_group, coll=coll, auto_smooth_deg=35, skip_recalc_mats=(3,))

    make_side_wall("Cargo_Wall_Left", +1)
    make_side_wall("Cargo_Wall_Right", -1)

    # 3. Cargo_Wall_Front (inner liner recessed 6mm behind y_front -> zero z-fighting!)
    bm = bmesh.new()
    wall_cz = (z_floor + z_roof) * 0.5
    add_box_tagged(bm, 0.0, y_front - wall_t * 0.65, wall_cz, box_x_out * 2.0, wall_t * 0.70, cargo_h, mat_idx=0, bevel=0.008)
    add_box_tagged(bm, 0.0, y_front - 0.015, wall_cz, cargo_w, 0.018, cargo_h, mat_idx=1)
    add_box_tagged(bm, 0.0, y_front - 0.004, z_floor + 0.08, cargo_w - 0.02, 0.008, 0.16, mat_idx=3)
    for frac in (0.26, 0.52, 0.77):
        add_box_tagged(bm, 0.0, y_front - 0.004, z_floor + cargo_h * frac, cargo_w - 0.02, 0.008, 0.048, mat_idx=3)
    for rx in (-0.36 * cargo_w, -0.18 * cargo_w, 0.0, 0.18 * cargo_w, 0.36 * cargo_w):
        add_box_tagged(bm, rx, box_y_front_out - 0.006, wall_cz, 0.06, 0.016, cargo_h - 0.14, mat_idx=0, bevel=0.004)
    for lx in (-0.42 * cargo_w, 0.42 * cargo_w):
        add_box_tagged(bm, lx, box_y_front_out - 0.012, z_roof - 0.06, 0.12, 0.02, 0.045, mat_idx=2, bevel=0.006)
    finalize_mesh("Cargo_Wall_Front", bm, [mats["red"], mats["interior"], mats["amber"], mats["chassis"]], parent=cargo_group, coll=coll, auto_smooth_deg=35)

    # 4. Cargo_Roof (underside strictly at z_roof)
    bm = bmesh.new()
    roof_len = y_rear - box_y_front_out
    roof_cy = (y_rear + box_y_front_out) * 0.5
    add_box_tagged(bm, 0.0, roof_cy, z_roof + roof_t * 0.60, box_x_out * 2.0, roof_len, roof_t * 0.80, mat_idx=0, bevel=0.012)
    add_box_tagged(bm, 0.0, roof_cy, z_roof + 0.008, cargo_w + 0.04, roof_len - 0.02, 0.016, mat_idx=1)
    if iso_container:
        n_rr = max(14, int(round(cargo_l / 0.45)))
        for i in range(n_rr):
            ry = box_y_front_out + 0.20 + i * ((roof_len - 0.40) / max(1, n_rr - 1))
            add_box_tagged(bm, 0.0, ry, box_z_roof_top + 0.005, cargo_w - 0.12, 0.08, 0.015, mat_idx=0, bevel=0.004)
    else:
        for rx in (-0.36 * cargo_w, -0.18 * cargo_w, 0.0, 0.18 * cargo_w, 0.36 * cargo_w):
            add_box_tagged(bm, rx, roof_cy, box_z_roof_top + 0.004, 0.08, roof_len - 0.16, 0.014, mat_idx=0, bevel=0.004)
    for side in (-1, 1):
        add_box_tagged(bm, side * (box_x_out + 0.004), roof_cy, z_roof + roof_t * 0.5, 0.026, roof_len, roof_t + 0.01, mat_idx=2, bevel=0.006)
    add_box_tagged(bm, 0.0, y_rear + door_t * 0.5, z_roof + roof_t * 0.5, box_x_out * 2.0 + 0.02, door_t + 0.004, roof_t + 0.01, mat_idx=2, bevel=0.006)
    for lx in (-0.40 * cargo_w, 0.0, 0.40 * cargo_w):
        add_box_tagged(bm, lx, box_y_sill + 0.010, z_roof + roof_t * 0.55, 0.10, 0.018, 0.036, mat_idx=3, bevel=0.005)
    finalize_mesh("Cargo_Roof", bm, [mats["red"], mats["interior"], mats["chassis"], mats["taillight"]], parent=cargo_group, coll=coll, auto_smooth_deg=35)

    # 5. Door_Rear_Left & Door_Rear_Right (origin strictly at hinge pivot!)
    def make_rear_door(name, side_sign):
        pivot = (side_sign * box_x_out, box_y_sill, (z_floor + z_roof) * 0.5)
        bm_d = bmesh.new()
        x_hinge = side_sign * (box_x_out - wall_t - 0.002)
        x_inner = side_sign * 0.005
        d_cx = (x_hinge + x_inner) * 0.5
        d_w = abs(x_hinge - x_inner)
        d_h = cargo_h - 0.008
        d_cz = (z_floor + z_roof) * 0.5
        add_box_tagged(bm_d, d_cx, y_rear + door_t * 0.65, d_cz, d_w, door_t * 0.70, d_h, mat_idx=0, bevel=0.006, offset=pivot)
        add_box_tagged(bm_d, d_cx, y_rear + 0.006, d_cz, d_w - 0.02, 0.012, d_h - 0.02, mat_idx=1, offset=pivot)
        # Non-overlapping rubber seal strictly Y >= y_rear and |X| >= 0.001
        add_box_tagged(bm_d, side_sign * 0.008, y_rear + door_t * 0.5, d_cz, 0.014, door_t, d_h, mat_idx=3, offset=pivot)
        rod_xs = (side_sign * (d_w * 0.24), side_sign * (d_w * 0.56)) if double_lock_bars else (side_sign * 0.22,)
        for rod_x in rod_xs:
            add_cyl(bm_d, rod_x, box_y_sill + 0.026, d_cz, 0.014, d_h - 0.08, segs=8, axis="Z", mat_idx=2, offset=pivot)
            for bz in (z_floor + 0.14, d_cz, z_roof - 0.14):
                add_box_tagged(bm_d, rod_x, box_y_sill + 0.016, bz, 0.06, 0.036, 0.055, mat_idx=2, bevel=0.005, offset=pivot)
            add_box_tagged(bm_d, rod_x + side_sign * 0.10, box_y_sill + 0.040, z_floor + 0.44, 0.18, 0.022, 0.042, mat_idx=3, bevel=0.005, offset=pivot)
        for hi in range(num_hinges):
            hz = z_floor + 0.24 + hi * ((cargo_h - 0.48) / max(1, num_hinges - 1))
            add_cyl(bm_d, pivot[0], pivot[1], hz, 0.022, 0.11, segs=8, axis="Z", mat_idx=2, offset=pivot)
            add_box_tagged(bm_d, side_sign * (box_x_out - 0.09), box_y_sill + 0.010, hz, 0.14, 0.018, 0.055, mat_idx=2, bevel=0.004, offset=pivot)
        return finalize_mesh(name, bm_d, [mats["red"], mats["interior"], mats["rim"], mats["chassis"]], parent=cargo_group, coll=coll, origin=pivot, auto_smooth_deg=35)

    door_l = make_rear_door("Door_Rear_Left", +1)
    door_r = make_rear_door("Door_Rear_Right", -1)

    # 6. Attachment Points
    make_empty("Cargo_Origin", (x_min, y_rear, z_floor), parent=attach_group, coll=coll, size=0.18)
    make_empty("Cargo_Max", (x_max, y_front, z_roof), parent=attach_group, coll=coll, size=0.18)
    make_empty("Cargo_Center", (0.0, (y_front + y_rear) * 0.5, (z_floor + z_roof) * 0.5), parent=attach_group, coll=coll, size=0.18, disp="PLAIN_AXES")
    make_empty("Cargo_Entry", (0.0, y_rear, z_floor), parent=attach_group, coll=coll, size=0.22)
    make_empty("Rear_Door_Pivot_Left", (box_x_out, box_y_sill, (z_floor + z_roof) * 0.5), parent=attach_group, coll=coll, size=0.16)
    make_empty("Rear_Door_Pivot_Right", (-box_x_out, box_y_sill, (z_floor + z_roof) * 0.5), parent=attach_group, coll=coll, size=0.16)
    return door_l, door_r


def setup_studio_and_cameras(scene, col_studio, y_min, y_max, z_max, width_max):
    """Auto-framed studio lighting + 6+1 cameras tailored cleanly to any vehicle length/height."""
    total_len = y_max - y_min
    cy = (y_min + y_max) * 0.5
    cz = z_max * 0.48
    ground_sz = max(40.0, total_len * 4.5)

    bm_g = bmesh.new()
    m_g = Matrix.Translation((0.0, cy, -0.002)) @ Matrix.Diagonal((ground_sz, ground_sz, 0.004, 1.0))
    bmesh.ops.create_cube(bm_g, size=1.0, matrix=m_g)
    mat_ground = make_mat("Mat_Studio_Ground", "#F5F4F1", roughness=0.92, metallic=0.0)
    finalize_mesh("Studio_Ground", bm_g, [mat_ground], coll=col_studio)

    world = bpy.data.worlds.new("FleetLoad_Studio_World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = srgb_to_linear("#F5F4F1")
    bg.inputs["Strength"].default_value = 1.25

    scale_f = max(0.85, total_len / 6.3)

    def add_area(name, loc, target, energy, size, color="#FFFFFF"):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy * (scale_f ** 1.45)
        ld.size = size * scale_f
        ld.color = srgb_to_linear(color)[:3]
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        col_studio.objects.link(lo)

    add_area("Studio_Key", (6.5 * scale_f, cy - 5.8 * scale_f, 6.2 * scale_f), (0.0, cy, cz), 1150.0, 4.8, "#FFFDF9")
    add_area("Studio_Fill", (-6.2 * scale_f, cy - 2.4 * scale_f, 4.5 * scale_f), (0.0, cy, cz), 480.0, 5.5, "#F2F5FA")
    add_area("Studio_Rim", (-3.5 * scale_f, cy + 7.2 * scale_f, 5.4 * scale_f), (0.0, cy, cz + 0.2), 620.0, 4.2, "#FFFFFF")

    def add_cam(name, loc, target, ortho=False, ortho_scale=8.0, lens=44.0):
        cd = bpy.data.cameras.new(name)
        cd.type = "ORTHO" if ortho else "PERSP"
        if ortho:
            cd.ortho_scale = ortho_scale
        else:
            cd.lens = lens
        cd.clip_start = 0.1
        cd.clip_end = 160.0
        co = bpy.data.objects.new(name, cd)
        co.location = loc
        co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        col_studio.objects.link(co)
        return co

    side_ortho = total_len * 1.28
    top_ortho = max(total_len * 1.26, width_max * 2.5)
    rear_ortho = max(z_max * 2.05, width_max * 2.3)
    dist_p = max(total_len * 1.38, z_max * 3.1)

    cams = {
        "exterior": add_cam("Camera_Perspective", (dist_p * 0.96, cy - dist_p * 0.92, z_max * 1.28), (0.0, cy, cz * 0.98), ortho=False, lens=44.0),
        "cutaway": add_cam("Camera_Perspective_Cutaway", (dist_p * 0.92, cy + dist_p * 0.84, z_max * 1.48), (0.0, cy + 0.15, cz * 1.02), ortho=False, lens=40.0),
        "top": add_cam("Camera_Top", (0.0, cy, max(12.0, total_len * 1.8)), (0.0, cy, 1.0), ortho=True, ortho_scale=top_ortho),
        "left": add_cam("Camera_Left", (max(11.0, total_len * 1.6), cy, cz), (0.0, cy, cz), ortho=True, ortho_scale=side_ortho),
        "right": add_cam("Camera_Right", (-max(11.0, total_len * 1.6), cy, cz), (0.0, cy, cz), ortho=True, ortho_scale=side_ortho),
        "rear": add_cam("Camera_Rear", (0.0, y_max + max(8.0, total_len * 1.1), cz), (0.0, cy, cz), ortho=True, ortho_scale=rear_ortho),
        "front": add_cam("Camera_Front", (0.0, y_min - max(8.0, total_len * 1.1), cz), (0.0, cy, cz), ortho=True, ortho_scale=rear_ortho * 0.92),
    }
    cams["top"].rotation_euler = (0.0, 0.0, math.pi / 2.0)
    scene.camera = cams["exterior"]

    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.eevee.taa_render_samples = 32
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = -0.15
    return cams


def export_vehicle_glb(truck_root, glb_path):
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")

    def select_tree(obj):
        obj.select_set(True)
        for ch in obj.children:
            select_tree(ch)

    select_tree(truck_root)
    bpy.context.view_layer.objects.active = truck_root
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_extras=False,
    )


def render_vehicle_previews(slug: str, scene, cams, has_roof=True, is_tailgate=False):
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    wall_l = bpy.data.objects["Cargo_Wall_Left"]
    roof = bpy.data.objects.get("Cargo_Roof") if has_roof else None
    door_l = bpy.data.objects.get("Door_Rear_Left")
    door_r = bpy.data.objects.get("Door_Rear_Right")
    tailgate = bpy.data.objects.get("Door_Rear_Tailgate") if is_tailgate else None

    shots = [
        ("exterior", False, False, 0.0),
        ("cutaway", True, True, 118.0 if not is_tailgate else 95.0),
        ("top", False, True, 0.0),
        ("left", True, False, 0.0),
        ("right", False, False, 0.0),
        ("rear", False, False, 125.0 if not is_tailgate else 95.0),
    ]
    paths = {}
    for key, hide_wl, hide_rf, open_deg in shots:
        wall_l.hide_render = hide_wl
        if roof:
            roof.hide_render = hide_rf
        if door_l and door_r:
            door_l.rotation_euler = (0.0, 0.0, -math.radians(open_deg))
            door_r.rotation_euler = (0.0, 0.0, math.radians(open_deg))
        if tailgate:
            # Negative X tilts top (+Z) outward toward +Y / downward!
            tailgate.rotation_euler = (-math.radians(open_deg), 0.0, 0.0)
        scene.camera = cams[key]
        fname = f"{slug}_perspective_{key}.png" if key in ("exterior", "cutaway") else f"{slug}_{key}.png"
        out_p = os.path.join(PREVIEW_DIR, fname)
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        paths[key] = out_p

    # Restore clean exterior defaults
    wall_l.hide_render = False
    if roof:
        roof.hide_render = False
    if door_l and door_r:
        door_l.rotation_euler = (0.0, 0.0, 0.0)
        door_r.rotation_euler = (0.0, 0.0, 0.0)
    if tailgate:
        tailgate.rotation_euler = (0.0, 0.0, 0.0)
    scene.camera = cams["exterior"]
    return paths


def _read_glb_json(path):
    with open(path, "rb") as f:
        magic, version, length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67, f"Invalid GLB magic: {hex(magic)}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A, "First chunk is not JSON"
        return json.loads(f.read(chunk_len).decode("utf-8")), version, length


def validate_vehicle_glb(slug: str, glb_path: str, required_nodes: list, cargo_box_blender: dict, expected_dims_m: tuple):
    """Validate exported GLB via raw JSON chunk inspection + fresh Blender re-import."""
    gltf_json, gltf_ver, glb_len = _read_glb_json(glb_path)
    nodes_raw = gltf_json.get("nodes", [])
    raw_names = [n.get("name", "") for n in nodes_raw]
    raw_mats = [m.get("name", "") for m in gltf_json.get("materials", [])]
    raw_anims = [a.get("name", "") for a in gltf_json.get("animations", [])]

    missing = [n for n in required_nodes if n not in raw_names]
    generic = [n for n in raw_names if GENERIC_RE.match(n)]
    has_comp = any(x in gltf_json.get("extensionsRequired", []) for x in ("KHR_draco_mesh_compression", "EXT_meshopt_compression"))

    children_map = {}
    for idx, n in enumerate(nodes_raw):
        for ch in n.get("children", []):
            children_map[ch] = idx

    def node_pos(idx):
        n = nodes_raw[idx]
        if "translation" in n:
            return Vector(n["translation"])
        if "matrix" in n:
            return Vector((n["matrix"][12], n["matrix"][13], n["matrix"][14]))
        return Vector((0.0, 0.0, 0.0))

    def world_pos_gltf(name):
        idx = next(i for i, n in enumerate(nodes_raw) if n.get("name") == name)
        acc = node_pos(idx)
        cur = idx
        while cur in children_map:
            cur = children_map[cur]
            acc += node_pos(cur)
        return [round(acc.x, 4), round(acc.y, 4), round(acc.z, 4)]

    attach_keys = [
        k for k in (
            "Cargo_Origin", "Cargo_Max", "Cargo_Center", "Cargo_Entry",
            "Rear_Door_Pivot_Left", "Rear_Door_Pivot_Right", "Rear_Door_Pivot_Bottom",
        ) if k in raw_names
    ]
    attach_gltf = {k: world_pos_gltf(k) for k in attach_keys}

    orig_scene = bpy.context.window.scene
    val_scene = bpy.data.scenes.new(f"Val_{slug}_Tmp")
    bpy.context.window.scene = val_scene
    try:
        bpy.ops.import_scene.gltf(filepath=glb_path)
        meshes = [o for o in val_scene.objects if o.type == "MESH"]
        tris, verts, used_mats = 0, 0, set()
        min_b = Vector((1e9, 1e9, 1e9))
        max_b = Vector((-1e9, -1e9, -1e9))
        intruding = []
        eps = 0.002
        ux0, ux1 = cargo_box_blender["x_min"] + eps, cargo_box_blender["x_max"] - eps
        uy0, uy1 = cargo_box_blender["y_front"] + eps, cargo_box_blender["y_rear"] - eps
        uz0, uz1 = cargo_box_blender["z_floor"] + eps, cargo_box_blender["z_top"] - eps

        for o in meshes:
            me = o.data
            me.calc_loop_triangles()
            tris += len(me.loop_triangles)
            verts += len(me.vertices)
            for m in me.materials:
                if m:
                    used_mats.add(m.name)
            mw = o.matrix_world
            for v in me.vertices:
                wp = mw @ v.co
                min_b.x = min(min_b.x, wp.x)
                min_b.y = min(min_b.y, wp.y)
                min_b.z = min(min_b.z, wp.z)
                max_b.x = max(max_b.x, wp.x)
                max_b.y = max(max_b.y, wp.y)
                max_b.z = max(max_b.z, wp.z)
                if (ux0 < wp.x < ux1) and (uy0 < wp.y < uy1) and (uz0 < wp.z < uz1):
                    intruding.append((o.name, [round(wp.x, 4), round(wp.y, 4), round(wp.z, 4)]))

        dims_b = max_b - min_b
        c_orig = Vector(attach_gltf["Cargo_Origin"])
        c_max = Vector(attach_gltf["Cargo_Max"])
        ce = c_max - c_orig
        exp_l, exp_w, exp_h = expected_dims_m

        report = {
            "slug": slug,
            "glb_path": glb_path,
            "glb_version": gltf_ver,
            "file_size_bytes": glb_len,
            "total_nodes": len(raw_names),
            "missing_required_nodes": missing,
            "generic_node_names": generic,
            "has_draco_or_meshopt": has_comp,
            "gltf_materials": raw_mats,
            "gltf_material_count": len(raw_mats),
            "reimported_mesh_count": len(meshes),
            "reimported_vertex_count": verts,
            "reimported_triangle_count": tris,
            "animation_clips": raw_anims,
            "bbox_blender_min": [round(min_b.x, 4), round(min_b.y, 4), round(min_b.z, 4)],
            "bbox_blender_max": [round(max_b.x, 4), round(max_b.y, 4), round(max_b.z, 4)],
            "vehicle_dimensions_m": {
                "length": round(dims_b.y, 3),
                "width_with_mirrors": round(dims_b.x, 3),
                "height": round(dims_b.z, 3),
            },
            "cargo_bounds_gltf": {
                "min": attach_gltf["Cargo_Origin"],
                "max": attach_gltf["Cargo_Max"],
                "measured_width_x": round(abs(ce.x), 4),
                "measured_height_y": round(abs(ce.y), 4),
                "measured_length_z": round(abs(ce.z), 4),
            },
            "attachment_nodes_gltf": attach_gltf,
            "interior_intruding_vertex_count": len(intruding),
            "interior_intrusion_samples": intruding[:5],
            "reimport_ok": (
                len(missing) == 0
                and len(generic) == 0
                and len(intruding) == 0
                and not has_comp
                and len(raw_mats) <= 12
                and glb_len < 2 * 1024 * 1024
                and abs(abs(ce.x) - exp_w) < 0.005
                and abs(abs(ce.y) - exp_h) < 0.005
                and abs(abs(ce.z) - exp_l) < 0.005
                and abs(min_b.z) < 0.015
            ),
        }
    finally:
        bpy.context.window.scene = orig_scene
        for o in list(val_scene.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.scenes.remove(val_scene)

    out_json = os.path.join(ASSET_SPECS_DIR, f"{slug}_validation.json")
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    return report
