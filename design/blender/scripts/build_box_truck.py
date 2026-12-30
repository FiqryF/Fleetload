"""
FleetLoad Phase 2.3.1 — Production Box Truck Prototype Builder
Matches Supabase nominal dimensions for vehicle_type='box_truck' (DEMO-F02):
  Internal usable cargo: 430 cm (L) x 190 cm (W) x 195 cm (H) = 4.30 m x 1.90 m x 1.95 m

Coordinate convention (Blender Z-up metric, 1 unit = 1 meter):
  X: width  (LEFT = +X, RIGHT = -X when standing behind vehicle facing front)
  Y: length (FRONT = -Y, REAR = +Y)
  Z: height (GROUND = 0.0)

Exported glTF / Three.js Y-up (x_g = x_b, y_g = z_b, z_g = -y_b):
  X: width  (LEFT = +X, RIGHT = -X)
  Y: height (GROUND = 0.0)
  Z: length (FRONT = +Z, REAR = -Z)

Usable interior cargo box:
  Blender: X in [-0.95, +0.95], Y in [-1.24, +3.06], Z in [0.92, 2.87]
  glTF:    X in [-0.95, +0.95], Y in [0.92, 2.87], Z in [-3.06, +1.24]
"""

import math
import os
import bmesh
import bpy
from mathutils import Matrix, Vector

REPO_ROOT = r"c:\Users\User\Documents\Fleetload"
BLEND_OUT = os.path.join(REPO_ROOT, "design", "blender", "vehicles", "box_truck.blend")
GLB_OUT = os.path.join(REPO_ROOT, "assets", "models", "trucks", "box_truck.glb")
ATLAS_PATH = os.path.join(REPO_ROOT, "design", "blender", "textures", "fleetload_branding_atlas.png")
PREVIEW_DIR = os.path.join(REPO_ROOT, "design", "asset-specs", "preview")

# Nominal cargo dimensions (meters)
CARGO_W = 1.90   # X in [-0.95, +0.95]
CARGO_L = 4.30   # Y in [-1.24, +3.06]
CARGO_H = 1.95   # Z in [ 0.92, +2.87]

CARGO_X_MIN = -CARGO_W / 2.0      # -0.95 (Right inner wall)
CARGO_X_MAX = CARGO_W / 2.0       # +0.95 (Left inner wall)
CARGO_Y_FRONT = -1.24             # Front inner bulkhead
CARGO_Y_REAR = CARGO_Y_FRONT + CARGO_L  # +3.06 (Rear opening)
CARGO_Z_FLOOR = 0.92              # Top face of cargo deck
CARGO_Z_ROOF = CARGO_Z_FLOOR + CARGO_H  # +2.87 (Underside of roof)

WALL_T = 0.06                     # Exterior panel thickness
FLOOR_T = 0.08                    # Floor deck thickness
ROOF_T = 0.07                     # Roof panel thickness
DOOR_T = 0.04                     # Rear door leaf thickness
WHEEL_R = 0.39                    # Tire outer radius (ground Z = 0.0)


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


def link_to_collection(obj, coll):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)


def make_empty(name, loc=(0, 0, 0), parent=None, coll=None, size=0.15, disp="ARROWS"):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = disp
    e.empty_display_size = size
    e.location = loc
    if coll:
        coll.objects.link(e)
    if parent:
        e.parent = parent
    return e


def finalize_mesh(name, bm, mats, parent=None, coll=None, origin=(0, 0, 0), auto_smooth_deg=None, recalc_normals=True, skip_recalc_mats=()):
    if recalc_normals:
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
        # Blender 5.x: use smooth_by_angle via sharp edges for clean industrial shading
        bm2 = bmesh.new()
        bm2.from_mesh(mesh)
        bm2.edges.ensure_lookup_table()
        for e in bm2.edges:
            if len(e.link_faces) == 2:
                ang = e.link_faces[0].normal.angle(e.link_faces[1].normal, 0.0)
                if ang > thresh:
                    e.smooth = False
                else:
                    e.smooth = True
        bm2.to_mesh(mesh)
        bm2.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = origin
    if coll:
        coll.objects.link(obj)
    if parent:
        obj.parent = parent
    return obj


def add_box(bm, cx, cy, cz, sx, sy, sz, mat_idx=0, bevel=0.0, segs=1, offset=(0, 0, 0)):
    ox, oy, oz = offset
    m = Matrix.Translation((cx - ox, cy - oy, cz - oz)) @ Matrix.Diagonal((sx, sy, sz, 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    verts = ret["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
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
        # Re-tag bevelled faces
        for v in bm.verts:
            pass
    return faces


def add_box_tagged(bm, cx, cy, cz, sx, sy, sz, mat_idx=0, bevel=0.0, segs=1, offset=(0, 0, 0)):
    prev_faces = set(bm.faces)
    add_box(bm, cx, cy, cz, sx, sy, sz, mat_idx=mat_idx, bevel=bevel, segs=segs, offset=offset)
    for f in bm.faces:
        if f not in prev_faces:
            f.material_index = mat_idx


def add_cyl(bm, cx, cy, cz, radius, depth, segs=24, axis="X", mat_idx=0, offset=(0, 0, 0), cap=True):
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
    """Add oriented quad p0->p1->p2->p3 (CCW facing outward) with UV rect."""
    vs = [bm.verts.new(p) for p in (p0, p1, p2, p3)]
    f = bm.faces.new(vs)
    f.material_index = mat_idx
    uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    for loop, uv in zip(f.loops, uvs):
        loop[uv_layer].uv = uv
    return f


def add_revolved_tire(bm, cx, cy, cz, r_outer, r_rim, width, segs_rad=28, mat_tire=0, mat_rim=1, side_sign=1, offset=(0, 0, 0)):
    """Build detailed commercial tire profile + deep-dish steel rim + hub + lug nuts."""
    ox, oy, oz = offset
    hw = width * 0.5
    sh = hw * 0.78
    rm = r_outer * 0.92
    # Tire cross-section loop in (x_local, r)
    prof = [
        (-hw * 0.85, r_rim),
        (-hw, r_rim + 0.045),
        (-hw, rm),
        (-sh, r_outer - 0.008),
        (-hw * 0.45, r_outer),
        (hw * 0.45, r_outer),
        (sh, r_outer - 0.008),
        (hw, rm),
        (hw, r_rim + 0.045),
        (hw * 0.85, r_rim),
    ]
    n_p = len(prof)
    rings = []
    for i in range(segs_rad):
        ang = 2.0 * math.pi * i / segs_rad
        ca, sa = math.cos(ang), math.sin(ang)
        ring = []
        for xl, rr in prof:
            ring.append(bm.verts.new((cx + xl - ox, cy + rr * ca - oy, cz + rr * sa - oz)))
        rings.append(ring)
    for i in range(segs_rad):
        r0 = rings[i]
        r1 = rings[(i + 1) % segs_rad]
        for j in range(n_p):
            jn = (j + 1) % n_p
            f = bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
            f.material_index = mat_tire

    # Steel wheel barrel & deep-dish face (recessed inward so hub, lug nuts & vents pop!)
    add_cyl(bm, cx - side_sign * (hw * 0.14), cy, cz, r_rim + 0.008, width * 0.62, segs=24, axis="X", mat_idx=mat_rim, offset=offset)
    # Recessed dark inner disc behind face plate
    add_cyl(bm, cx + side_sign * (hw * 0.34), cy, cz, r_rim * 0.84, 0.04, segs=24, axis="X", mat_idx=mat_tire, offset=offset)
    # Outer dished steel rim face with rim ring
    dish_x = cx + side_sign * (hw * 0.42)
    add_cyl(bm, dish_x, cy, cz, r_rim * 0.78, 0.036, segs=24, axis="X", mat_idx=mat_rim, offset=offset)
    # 6 dark cooling vent ovals around rim dish (gives authentic commercial truck wheel look!)
    vent_r = r_rim * 0.64
    for k in range(6):
        va = 2.0 * math.pi * k / 6.0 + math.pi / 6.0
        add_cyl(
            bm,
            dish_x + side_sign * 0.020,
            cy + vent_r * math.cos(va),
            cz + vent_r * math.sin(va),
            0.029,
            0.018,
            segs=10,
            axis="X",
            mat_idx=mat_tire,
            offset=offset,
        )
    # Center raised hub cap
    hub_x = dish_x + side_sign * 0.042
    add_cyl(bm, hub_x, cy, cz, r_rim * 0.28, 0.08, segs=18, axis="X", mat_idx=mat_tire, offset=offset)
    add_cyl(bm, hub_x + side_sign * 0.032, cy, cz, r_rim * 0.14, 0.03, segs=12, axis="X", mat_idx=mat_rim, offset=offset)
    # 6 proud lug nuts around hub (clearly visible outside dish face!)
    lug_x = dish_x + side_sign * 0.032
    lug_r = r_rim * 0.42
    for k in range(6):
        la = 2.0 * math.pi * k / 6.0
        add_cyl(
            bm,
            lug_x,
            cy + lug_r * math.cos(la),
            cz + lug_r * math.sin(la),
            0.018,
            0.045,
            segs=6,
            axis="X",
            mat_idx=mat_tire,
            offset=offset,
        )
    # Raised outer rim lip
    lip_segs = 24
    r_lip_in = r_rim * 0.80
    r_lip_out = r_rim + 0.016
    lip_x0 = cx + side_sign * (hw * 0.42)
    lip_x1 = cx + side_sign * (hw * 0.72)
    lip_prof = [(lip_x0, r_lip_in), (lip_x1, r_lip_in), (lip_x1, r_lip_out), (lip_x0, r_lip_out)]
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
            f = bm.faces.new((a[j], b[j], b[jn], a[jn]))
            f.material_index = mat_rim


def build_box_truck():
    # Clean dedicated scene
    scene = bpy.data.scenes.new("FleetLoad_BoxTruck_Scene")
    bpy.context.window.scene = scene

    # Remove default startup scenes safely (no factory_settings call!)
    for old_s in list(bpy.data.scenes):
        if old_s != scene:
            for o in list(old_s.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.scenes.remove(old_s)
    for datablock in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.lights, bpy.data.cameras):
        for item in list(datablock):
            if item.users == 0:
                datablock.remove(item)

    # Metric scene setup
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    # Collections
    col_vehicle = bpy.data.collections.new("Box_Truck_Vehicle")
    col_studio = bpy.data.collections.new("Studio_Preview")
    scene.collection.children.link(col_vehicle)
    scene.collection.children.link(col_studio)

    # Exactly 12 shared glTF-ready Principled BSDF materials
    mat_white = make_mat("Mat_Cab_White", "#F5F4F1", roughness=0.28, metallic=0.05)
    mat_red = make_mat("Mat_Cargo_Red", "#A52D26", roughness=0.36, metallic=0.08)
    mat_chassis = make_mat("Mat_Chassis_Charcoal", "#1C1C1C", roughness=0.62, metallic=0.25)
    mat_rubber = make_mat("Mat_Tire_Rubber", "#232323", roughness=0.88, metallic=0.0)
    mat_rim = make_mat("Mat_Metal_Rim", "#A8ABB0", roughness=0.28, metallic=0.86)
    mat_glass = make_mat("Mat_Glass_Dark", "#24323D", roughness=0.08, metallic=0.18)
    mat_interior = make_mat("Mat_Cargo_Interior", "#DCD8D1", roughness=0.78, metallic=0.0)
    mat_floor = make_mat("Mat_Cargo_Floor", "#5A5D60", roughness=0.82, metallic=0.12)
    mat_headlight = make_mat("Mat_Light_Front", "#F8FAFC", roughness=0.14, metallic=0.1, emission_hex="#FFF8E8", emission_strength=1.4)
    mat_taillight = make_mat("Mat_Light_Red", "#B81D1A", roughness=0.22, metallic=0.05, emission_hex="#D62820", emission_strength=1.3)
    mat_amber = make_mat("Mat_Light_Amber", "#D98A1F", roughness=0.24, metallic=0.05, emission_hex="#F09A1E", emission_strength=1.1)
    mat_brand = make_branding_mat("Mat_FleetLoad_Branding", ATLAS_PATH)

    mats_list = [
        mat_white, mat_red, mat_chassis, mat_rubber, mat_rim, mat_glass,
        mat_interior, mat_floor, mat_headlight, mat_taillight, mat_amber, mat_brand,
    ]
    idx = {m.name: i for i, m in enumerate(mats_list)}

    # Hierarchy roots
    truck_root = make_empty("Truck_Root", (0, 0, 0), coll=col_vehicle, size=0.4)
    cab_group = make_empty("Cab_Group", (0, 0, 0), parent=truck_root, coll=col_vehicle, size=0.2)
    chassis_group = make_empty("Chassis_Group", (0, 0, 0), parent=truck_root, coll=col_vehicle, size=0.2)
    wheels_group = make_empty("Wheels_Group", (0, 0, 0), parent=truck_root, coll=col_vehicle, size=0.2)
    cargo_group = make_empty("Cargo_Compartment_Group", (0, 0, 0), parent=truck_root, coll=col_vehicle, size=0.2)
    attach_group = make_empty("Attachment_Points", (0, 0, 0), parent=truck_root, coll=col_vehicle, size=0.2)

    # =========================================================================
    # 1. CAB GROUP (Sculpted modern COE cab, porcelain white + charcoal accents)
    # =========================================================================
    bm = bmesh.new()
    # Main cab shell built from side profile extrusion for authentic sloped COE windshield silhouette
    cab_hw = 0.96
    profile_yz = [
        (-1.42, 0.72),   # rear bottom behind door
        (-1.42, 2.26),   # rear top
        (-2.68, 2.28),   # roof front eyebrow
        (-2.83, 2.16),   # top of windshield frame
        (-3.04, 1.48),   # bottom of windshield / cowl
        (-3.08, 1.34),   # nose brow
        (-3.09, 0.68),   # lower front skirt above bumper
        (-2.64, 0.68),   # front edge of wheel arch
        (-2.55, 0.90),   # wheel arch top-front
        (-1.81, 0.90),   # wheel arch top-rear
        (-1.72, 0.72),   # rear edge of wheel arch
    ]
    left_v = [bm.verts.new((cab_hw, py, pz)) for py, pz in profile_yz]
    right_v = [bm.verts.new((-cab_hw, py, pz)) for py, pz in profile_yz]
    bm.faces.new(left_v).material_index = 0
    bm.faces.new(list(reversed(right_v))).material_index = 0
    n_p = len(profile_yz)
    for i in range(n_p):
        inext = (i + 1) % n_p
        f = bm.faces.new((left_v[i], left_v[inext], right_v[inext], right_v[i]))
        f.material_index = 0
    # Soft bevel on cab outer edges
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.055, segments=3, affect="EDGES", clamp_overlap=True)
    for f in bm.faces:
        f.material_index = 0

    # Sculpted curved aerodynamic roof air fairing bridging smoothly from cab roof to cargo box height (Z=2.92)
    fp = [
        (-1.42, 2.24),
        (-1.42, 2.91),
        (-1.58, 2.91),
        (-1.82, 2.86),
        (-2.06, 2.75),
        (-2.28, 2.59),
        (-2.48, 2.41),
        (-2.64, 2.25),
    ]
    fw = 0.86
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
    # Side wings of fairing
    for side in (-1, 1):
        add_box_tagged(bm, side * 0.87, -1.52, 2.58, 0.05, 0.22, 0.62, mat_idx=0, bevel=0.015, segs=2)
    # Dark rear cab back wall trim / air intake snorkel behind driver side
    add_box_tagged(bm, 0.0, -1.40, 1.54, 1.68, 0.04, 1.38, mat_idx=0, bevel=0.01, segs=1)
    add_box_tagged(bm, -0.66, -1.36, 1.98, 0.24, 0.08, 0.56, mat_idx=1, bevel=0.015, segs=2)  # charcoal air intake

    # Dark door panel seam accent & step flare
    for side in (-1, 1):
        add_box_tagged(bm, side * 0.962, -1.78, 1.50, 0.008, 0.012, 1.24, mat_idx=1)  # rear door seam
        add_box_tagged(bm, side * 0.962, -2.76, 1.20, 0.008, 0.012, 0.72, mat_idx=1)  # front door seam
        # Wheel arch dark protective flare
        add_box_tagged(bm, side * 0.955, -2.18, 0.935, 0.075, 0.78, 0.075, mat_idx=1, bevel=0.018, segs=2)
        add_box_tagged(bm, side * 0.955, -1.76, 0.79, 0.075, 0.14, 0.26, mat_idx=1, bevel=0.015, segs=2)
        add_box_tagged(bm, side * 0.955, -2.60, 0.78, 0.075, 0.12, 0.28, mat_idx=1, bevel=0.015, segs=2)
        # Entry footstep cutout plate
        add_box_tagged(bm, side * 0.93, -2.72, 0.58, 0.10, 0.34, 0.04, mat_idx=2, bevel=0.006, segs=1)
        add_box_tagged(bm, side * 0.93, -2.72, 0.42, 0.10, 0.34, 0.04, mat_idx=2, bevel=0.006, segs=1)
        # Side amber turn repeater
        add_box_tagged(bm, side * 0.968, -2.66, 0.98, 0.018, 0.09, 0.045, mat_idx=3, bevel=0.006, segs=1)
        # Roof marker lights (front corners)
        add_box_tagged(bm, side * 0.72, -2.74, 2.28, 0.11, 0.05, 0.036, mat_idx=3, bevel=0.008, segs=1)

    # Subtle FleetLoad Emblem plate on both white cab doors (square 1:1 from bottom-left atlas!)
    uv_cab = bm.loops.layers.uv.new("UVMap")
    for side in (-1, 1):
        ex = side * 0.968
        ey0, ey1 = -2.38, -2.02  # 0.36m wide
        ez0, ez1 = 1.04, 1.40    # 0.36m tall (1:1 aspect ratio!)
        if side == 1:
            # Left side (+X): looking from +X toward -X, left-to-right is front(-Y) to rear(+Y)
            add_uv_quad(
                bm, uv_cab,
                (ex, ey0, ez0), (ex, ey1, ez0), (ex, ey1, ez1), (ex, ey0, ez1),
                0.0, 0.0, 0.25, 0.5, mat_idx=4,
            )
        else:
            # Right side (-X): looking from -X toward +X, left-to-right is rear(+Y) to front(-Y)
            add_uv_quad(
                bm, uv_cab,
                (ex, ey1, ez0), (ex, ey0, ez0), (ex, ey0, ez1), (ex, ey1, ez1),
                0.0, 0.0, 0.25, 0.5, mat_idx=4,
            )

    finalize_mesh(
        "Cab_Body_Shell", bm,
        [mat_white, mat_chassis, mat_rim, mat_amber, mat_brand],
        parent=cab_group, coll=col_vehicle, auto_smooth_deg=38, skip_recalc_mats=(4,),
    )

    # Cab Windshield & Side Windows
    bm = bmesh.new()
    # Raked front windshield glass panel + dark rubber gasket frame
    ws_pts = [
        (0.84, -3.038, 1.49),
        (-0.84, -3.038, 1.49),
        (-0.79, -2.842, 2.13),
        (0.79, -2.842, 2.13),
    ]
    gasket_pts = [
        (0.89, -3.032, 1.44),
        (-0.89, -3.032, 1.44),
        (-0.84, -2.836, 2.17),
        (0.84, -2.836, 2.17),
    ]
    # Extrude thin panels outward slightly (-Y)
    def add_quad_slab(pts, thick_vec, mat_i):
        vs0 = [bm.verts.new(p) for p in pts]
        vs1 = [bm.verts.new((p[0] + thick_vec[0], p[1] + thick_vec[1], p[2] + thick_vec[2])) for p in pts]
        bm.faces.new(vs0).material_index = mat_i
        bm.faces.new(list(reversed(vs1))).material_index = mat_i
        for i in range(4):
            inext = (i + 1) % 4
            bm.faces.new((vs0[i], vs0[inext], vs1[inext], vs1[i])).material_index = mat_i

    add_quad_slab(gasket_pts, (0, 0.025, 0), 1)
    add_quad_slab(ws_pts, (0, 0.025, 0), 0)
    # Twin windshield wipers resting along bottom cowl
    for wx in (-0.34, 0.34):
        add_box_tagged(bm, wx, -3.055, 1.50, 0.56, 0.025, 0.022, mat_idx=1, bevel=0.004)
        add_box_tagged(bm, wx + 0.24, -3.05, 1.46, 0.03, 0.03, 0.06, mat_idx=1)

    # Stepped COE side door windows (classic modern dip at front corner for visibility!)
    for side in (-1, 1):
        gx = side * 0.964
        # Rubber frame
        side_frame = [
            (gx, -1.78, 1.46),
            (gx, -2.82, 1.46),
            (gx, -2.93, 1.54),
            (gx, -2.76, 2.13),
            (gx, -1.78, 2.13),
        ]
        side_glass = [
            (gx + side * 0.006, -1.82, 1.50),
            (gx + side * 0.006, -2.79, 1.50),
            (gx + side * 0.006, -2.89, 1.57),
            (gx + side * 0.006, -2.73, 2.09),
            (gx + side * 0.006, -1.82, 2.09),
        ]
        if side == 1:
            bm.faces.new([bm.verts.new(p) for p in side_frame]).material_index = 1
            bm.faces.new([bm.verts.new(p) for p in side_glass]).material_index = 0
        else:
            bm.faces.new([bm.verts.new(p) for p in reversed(side_frame)]).material_index = 1
            bm.faces.new([bm.verts.new(p) for p in reversed(side_glass)]).material_index = 0
        # Window center mullion / quarter glass divider
        add_box_tagged(bm, gx + side * 0.008, -2.62, 1.79, 0.012, 0.035, 0.58, mat_idx=1)
        # Rear cab slim window
        add_box_tagged(bm, side * 0.966, -1.61, 1.82, 0.014, 0.16, 0.42, mat_idx=1, bevel=0.008)

    finalize_mesh(
        "Cab_Windshield_And_Glass", bm,
        [mat_glass, mat_chassis],
        parent=cab_group, coll=col_vehicle, auto_smooth_deg=35,
    )

    # Cab Front Grille & Sculpted Bumper
    bm = bmesh.new()
    # Recessed charcoal grille housing
    add_box_tagged(bm, 0.0, -3.092, 1.07, 1.24, 0.055, 0.48, mat_idx=0, bevel=0.02, segs=2)
    # Horizontal grille slats + satin metallic upper bar
    for k in range(3):
        gz = 0.90 + k * 0.115
        add_box_tagged(bm, 0.0, -3.112, gz, 1.12, 0.035, 0.048, mat_idx=0, bevel=0.008, segs=1)
    add_box_tagged(bm, 0.0, -3.118, 1.245, 1.16, 0.032, 0.05, mat_idx=1, bevel=0.01, segs=2)
    # Subtle red accent bar below windshield (FleetLoad signature trim!)
    add_box_tagged(bm, 0.0, -3.095, 1.375, 1.46, 0.025, 0.038, mat_idx=2, bevel=0.006, segs=1)

    # Sculpted wrap-around front bumper (tucked cleanly flush under cab skirt, wrapping to wheel arch!)
    add_box_tagged(bm, 0.0, -2.93, 0.54, 1.98, 0.42, 0.36, mat_idx=0, bevel=0.045, segs=3)
    # Lower air dam intake recess
    add_box_tagged(bm, 0.0, -3.135, 0.45, 0.92, 0.035, 0.14, mat_idx=0, bevel=0.01, segs=1)
    # Blank neutral front license plate
    add_box_tagged(bm, 0.0, -3.148, 0.54, 0.42, 0.015, 0.11, mat_idx=1, bevel=0.004)
    # Bumper corner tow hook recesses
    for side in (-1, 1):
        add_box_tagged(bm, side * 0.72, -3.138, 0.45, 0.18, 0.03, 0.10, mat_idx=0, bevel=0.008)

    finalize_mesh(
        "Cab_Front_Grille_And_Bumper", bm,
        [mat_chassis, mat_rim, mat_red],
        parent=cab_group, coll=col_vehicle, auto_smooth_deg=40,
    )

    # Cab Front Lights (Headlights + DRL + Amber turn signals + Bumper fog lamps)
    bm = bmesh.new()
    for side in (-1, 1):
        # Dark recessed headlight housing
        add_box_tagged(bm, side * 0.77, -3.09, 0.89, 0.34, 0.06, 0.22, mat_idx=2, bevel=0.015, segs=2)
        # Main bright headlight lens
        add_box_tagged(bm, side * 0.73, -3.112, 0.87, 0.21, 0.03, 0.13, mat_idx=0, bevel=0.01, segs=2)
        # Upper LED DRL bar
        add_box_tagged(bm, side * 0.77, -3.114, 0.965, 0.28, 0.025, 0.03, mat_idx=0, bevel=0.005)
        # Outer amber turn indicator
        add_box_tagged(bm, side * 0.89, -3.108, 0.87, 0.08, 0.035, 0.13, mat_idx=1, bevel=0.008)
        # Lower fog lamp (aligned cleanly with tucked bumper face)
        add_cyl(bm, side * 0.72, -3.142, 0.45, 0.042, 0.025, segs=14, axis="Y", mat_idx=0)
    finalize_mesh(
        "Cab_Lights_Front", bm,
        [mat_headlight, mat_amber, mat_chassis],
        parent=cab_group, coll=col_vehicle, auto_smooth_deg=38,
    )

    # Cab Mirrors, Brackets & Door Handles
    bm = bmesh.new()
    for side in (-1, 1):
        # Upper & lower horizontal tubular bracket arms
        add_cyl(bm, side * 1.045, -2.76, 1.98, 0.014, 0.22, segs=10, axis="X", mat_idx=0)
        add_cyl(bm, side * 1.045, -2.76, 1.62, 0.014, 0.22, segs=10, axis="X", mat_idx=0)
        # Vertical support rod
        add_cyl(bm, side * 1.135, -2.76, 1.80, 0.014, 0.39, segs=10, axis="Z", mat_idx=0)
        # Main mirror housing & glass face
        add_box_tagged(bm, side * 1.145, -2.74, 1.84, 0.075, 0.14, 0.28, mat_idx=0, bevel=0.015, segs=2)
        add_box_tagged(bm, side * 1.145, -2.668, 1.84, 0.056, 0.012, 0.23, mat_idx=1)  # mirror glass rear-facing
        # Lower convex spot mirror
        add_box_tagged(bm, side * 1.145, -2.74, 1.63, 0.068, 0.13, 0.11, mat_idx=0, bevel=0.012, segs=2)
        # Vertical door handle
        add_box_tagged(bm, side * 0.972, -1.94, 1.24, 0.025, 0.045, 0.16, mat_idx=0, bevel=0.008)
        # Cab side red accent stripe under window
        add_box_tagged(bm, side * 0.968, -2.30, 1.445, 0.012, 0.92, 0.022, mat_idx=2)
    finalize_mesh(
        "Cab_Mirrors_And_Trim", bm,
        [mat_chassis, mat_glass, mat_red],
        parent=cab_group, coll=col_vehicle, auto_smooth_deg=38,
    )

    # =========================================================================
    # 2. CHASSIS GROUP (Frame rails, tanks, cyclist guards, mudguards, rear bumper & lights)
    # =========================================================================
    bm = bmesh.new()
    # Twin longitudinal steel C-channel rails (X = +-0.42, Y from -2.90 to +3.04, Z center 0.68)
    for side in (-1, 1):
        add_box_tagged(bm, side * 0.42, 0.07, 0.68, 0.09, 5.94, 0.20, mat_idx=0, bevel=0.008)
    # Crossmembers
    for cy in (-2.18, -1.25, -0.30, 0.60, 1.55, 2.40, 3.00):
        add_box_tagged(bm, 0.0, cy, 0.68, 0.80, 0.09, 0.16, mat_idx=0, bevel=0.006)
    # Front and rear solid axle tubes & rear differential pumpkin
    add_cyl(bm, 0.0, -2.18, WHEEL_R, 0.065, 1.62, segs=16, axis="X", mat_idx=0)
    add_cyl(bm, 0.0, 1.55, WHEEL_R, 0.075, 1.56, segs=16, axis="X", mat_idx=0)
    add_cyl(bm, 0.0, 1.55, WHEEL_R, 0.18, 0.24, segs=16, axis="Y", mat_idx=0)
    # Longitudinal driveshaft
    add_cyl(bm, 0.0, -0.32, 0.44, 0.055, 3.60, segs=12, axis="Y", mat_idx=0)
    # Leaf spring packs
    for side in (-1, 1):
        add_box_tagged(bm, side * 0.48, 1.55, 0.50, 0.09, 1.15, 0.07, mat_idx=0, bevel=0.008)
    finalize_mesh("Chassis_Frame_Rails", bm, [mat_chassis], parent=chassis_group, coll=col_vehicle, auto_smooth_deg=38)

    # Chassis side equipment (fuel tank, battery box, cyclist guards, mudguards)
    bm = bmesh.new()
    # Aluminum fuel tank on left side (+X) with charcoal mounting straps
    add_box_tagged(bm, 0.72, 0.18, 0.58, 0.44, 1.02, 0.38, mat_idx=1, bevel=0.045, segs=3)
    for sy in (-0.12, 0.48):
        add_box_tagged(bm, 0.72, sy, 0.58, 0.46, 0.05, 0.40, mat_idx=0, bevel=0.006)
    # Fuel filler cap
    add_cyl(bm, 0.80, -0.18, 0.79, 0.045, 0.04, segs=12, axis="Z", mat_idx=0)
    # Battery & AdBlue/air tank box on right side (-X)
    add_box_tagged(bm, -0.72, -0.12, 0.58, 0.42, 0.62, 0.36, mat_idx=0, bevel=0.02, segs=2)
    add_cyl(bm, -0.72, 0.52, 0.58, 0.14, 0.50, segs=14, axis="Y", mat_idx=1)

    # Side underrun cyclist protection guards (both sides between axles)
    for side in (-1, 1):
        for gz in (0.44, 0.64):
            add_box_tagged(bm, side * 0.94, -0.18, gz, 0.035, 2.02, 0.075, mat_idx=1, bevel=0.008)
        for gy in (-1.00, -0.18, 0.64):
            add_box_tagged(bm, side * 0.91, gy, 0.64, 0.04, 0.055, 0.42, mat_idx=0, bevel=0.005)
        # Rear wheel mudguard fender arch + mudflap
        add_box_tagged(bm, side * 0.76, 1.55, 0.83, 0.49, 0.98, 0.035, mat_idx=0, bevel=0.01)
        add_box_tagged(bm, side * 0.76, 1.05, 0.68, 0.49, 0.04, 0.34, mat_idx=0, bevel=0.008)
        add_box_tagged(bm, side * 0.76, 2.05, 0.68, 0.49, 0.04, 0.34, mat_idx=0, bevel=0.008)
        add_box_tagged(bm, side * 0.76, 2.07, 0.38, 0.46, 0.022, 0.32, mat_idx=2)  # rubber mudflap
        # Front wheel rubber mudflap
        add_box_tagged(bm, side * 0.82, -1.70, 0.42, 0.30, 0.022, 0.28, mat_idx=2)
    finalize_mesh(
        "Chassis_Side_Equipment", bm,
        [mat_chassis, mat_rim, mat_rubber],
        parent=chassis_group, coll=col_vehicle, auto_smooth_deg=38,
    )

    # Rear underride bumper & tail light clusters
    bm = bmesh.new()
    add_box_tagged(bm, 0.0, 3.08, 0.56, 1.98, 0.14, 0.14, mat_idx=0, bevel=0.018, segs=2)
    # Bumper drop brackets to chassis rails
    for side in (-1, 1):
        add_box_tagged(bm, side * 0.42, 2.98, 0.68, 0.08, 0.20, 0.26, mat_idx=0, bevel=0.008)
        # Tail light housing pod
        add_box_tagged(bm, side * 0.78, 3.08, 0.72, 0.36, 0.10, 0.13, mat_idx=0, bevel=0.012)
        # Red brake/tail lamp
        add_box_tagged(bm, side * 0.86, 3.132, 0.72, 0.14, 0.02, 0.08, mat_idx=1, bevel=0.004)
        # Amber turn lamp
        add_box_tagged(bm, side * 0.72, 3.132, 0.72, 0.09, 0.02, 0.08, mat_idx=2, bevel=0.004)
        # White reverse lamp
        add_box_tagged(bm, side * 0.63, 3.132, 0.72, 0.06, 0.02, 0.08, mat_idx=3, bevel=0.004)
        # Reflective red bumper corner tape
        add_box_tagged(bm, side * 0.86, 3.152, 0.56, 0.20, 0.01, 0.05, mat_idx=1)
    # Rear center license plate holder
    add_box_tagged(bm, 0.0, 3.152, 0.56, 0.42, 0.012, 0.10, mat_idx=4, bevel=0.004)
    finalize_mesh(
        "Chassis_Rear_Bumper_And_Lights", bm,
        [mat_chassis, mat_taillight, mat_amber, mat_headlight, mat_rim],
        parent=chassis_group, coll=col_vehicle, auto_smooth_deg=38,
    )

    # =========================================================================
    # 3. WHEELS GROUP (Properly centered origins at axle centers for rotation!)
    # =========================================================================
    def build_single_wheel(name, x, y, z, side_sign):
        bm_w = bmesh.new()
        add_revolved_tire(
            bm_w, x, y, z,
            r_outer=WHEEL_R, r_rim=0.225, width=0.22,
            segs_rad=28, mat_tire=0, mat_rim=1,
            side_sign=side_sign, offset=(x, y, z),
        )
        finalize_mesh(name, bm_w, [mat_rubber, mat_rim], parent=wheels_group, coll=col_vehicle, origin=(x, y, z), auto_smooth_deg=42)

    def build_dual_wheel(name, x_center, y, z, side_sign):
        bm_w = bmesh.new()
        # Outer tire + inner tire separated by 4 cm commercial spacing
        x_out = x_center + side_sign * 0.12
        x_in = x_center - side_sign * 0.12
        add_revolved_tire(
            bm_w, x_out, y, z,
            r_outer=WHEEL_R, r_rim=0.225, width=0.20,
            segs_rad=26, mat_tire=0, mat_rim=1,
            side_sign=side_sign, offset=(x_center, y, z),
        )
        add_revolved_tire(
            bm_w, x_in, y, z,
            r_outer=WHEEL_R, r_rim=0.225, width=0.20,
            segs_rad=26, mat_tire=0, mat_rim=1,
            side_sign=-side_sign, offset=(x_center, y, z),
        )
        finalize_mesh(name, bm_w, [mat_rubber, mat_rim], parent=wheels_group, coll=col_vehicle, origin=(x_center, y, z), auto_smooth_deg=42)

    build_single_wheel("Wheel_Front_Left", 0.84, -2.18, WHEEL_R, +1)
    build_single_wheel("Wheel_Front_Right", -0.84, -2.18, WHEEL_R, -1)
    build_dual_wheel("Wheel_Rear_Left", 0.72, 1.55, WHEEL_R, +1)
    build_dual_wheel("Wheel_Rear_Right", -0.72, 1.55, WHEEL_R, -1)

    # =========================================================================
    # 4. MODULAR CARGO COMPARTMENT (Independent hideable walls, roof, doors)
    #    ZERO vertices inside X in (-0.95, +0.95), Y in (-1.24, +3.06), Z in (0.92, 2.87)!
    # =========================================================================
    box_x_out = CARGO_X_MAX + WALL_T   # 1.01
    box_y_front_out = CARGO_Y_FRONT - WALL_T  # -1.30
    box_y_rear_wall = CARGO_Y_REAR     # +3.06
    box_y_sill = CARGO_Y_REAR + DOOR_T  # +3.10
    box_z_floor_bot = CARGO_Z_FLOOR - FLOOR_T  # 0.84
    box_z_roof_top = CARGO_Z_ROOF + ROOF_T     # 2.94

    # 4a. Cargo_Floor (top surface strictly at Z = 0.9200)
    bm = bmesh.new()
    fl_len = box_y_sill - box_y_front_out
    fl_cy = (box_y_sill + box_y_front_out) * 0.5
    add_box_tagged(bm, 0.0, fl_cy, CARGO_Z_FLOOR - FLOOR_T * 0.5, box_x_out * 2.0, fl_len, FLOOR_T, mat_idx=0, bevel=0.008)
    # Red lower side skirts along exterior edge of floor
    for side in (-1, 1):
        add_box_tagged(bm, side * (box_x_out + 0.003), fl_cy, CARGO_Z_FLOOR - 0.045, 0.025, fl_len, 0.09, mat_idx=1, bevel=0.006)
        # Side amber marker lamps along skirt
        for my in (-0.85, 0.90, 2.65):
            add_box_tagged(bm, side * (box_x_out + 0.017), my, CARGO_Z_FLOOR - 0.045, 0.015, 0.09, 0.036, mat_idx=2, bevel=0.005)
    # Rear stainless steel door threshold sill lip (flush below Z=0.92)
    add_box_tagged(bm, 0.0, box_y_sill - 0.02, CARGO_Z_FLOOR - 0.02, CARGO_W + 0.12, 0.05, 0.04, mat_idx=3, bevel=0.004)
    finalize_mesh(
        "Cargo_Floor", bm,
        [mat_floor, mat_red, mat_amber, mat_rim],
        parent=cargo_group, coll=col_vehicle, auto_smooth_deg=35,
    )

    # 4b. Cargo_Wall_Left (+X) & Cargo_Wall_Right (-X)
    def build_side_wall(name, side_sign):
        bm_s = bmesh.new()
        uv_s = bm_s.loops.layers.uv.new("UVMap")
        wall_len = box_y_rear_wall - box_y_front_out  # 4.36m
        wall_cy = (box_y_rear_wall + box_y_front_out) * 0.5  # +0.88
        wall_cz = (CARGO_Z_FLOOR + CARGO_Z_ROOF) * 0.5       # 1.895

        # Outer red structural shell: occupies |X| in [0.972, 1.010]
        outer_cx = side_sign * (CARGO_X_MAX + WALL_T * 0.68)
        add_box_tagged(bm_s, outer_cx, wall_cy, wall_cz, WALL_T * 0.64, wall_len, CARGO_H, mat_idx=0, bevel=0.008)

        # Inner warm light-gray liner sheet: occupies |X| in [0.956, 0.972]
        inner_cx = side_sign * (CARGO_X_MAX + 0.014)
        add_box_tagged(bm_s, inner_cx, wall_cy, wall_cz, 0.016, wall_len - 0.04, CARGO_H - 0.02, mat_idx=1)

        # Horizontal interior scuff kick-plate & metallic E-track lashing rails (strictly |X| >= 0.950 -> ZERO intrusion!)
        add_box_tagged(bm_s, side_sign * (CARGO_X_MAX + 0.004), wall_cy, 1.00, 0.008, CARGO_L - 0.02, 0.16, mat_idx=2)  # dark scuff guard
        for sz in (1.42, 1.92, 2.42):
            add_box_tagged(bm_s, side_sign * (CARGO_X_MAX + 0.004), wall_cy, sz, 0.008, CARGO_L - 0.02, 0.048, mat_idx=2)  # dark lashing track
            # Subtle warm gray vertical stiffener seams behind liner
            for vi in range(1, 9):
                vy = box_y_front_out + vi * (wall_len / 9.0)
                add_box_tagged(bm_s, side_sign * (CARGO_X_MAX + 0.0055), vy, wall_cz, 0.003, 0.024, CARGO_H - 0.18, mat_idx=2)

        # Exterior architectural vertical stiffening ribs along red side wall
        num_ribs = 15
        for i in range(num_ribs):
            ry = box_y_front_out + 0.16 + i * ((wall_len - 0.32) / (num_ribs - 1))
            add_box_tagged(bm_s, side_sign * (box_x_out + 0.008), ry, wall_cz, 0.016, 0.055, CARGO_H - 0.10, mat_idx=0, bevel=0.004)

        # Top & bottom charcoal perimeter rail trims
        add_box_tagged(bm_s, side_sign * (box_x_out + 0.006), wall_cy, CARGO_Z_ROOF - 0.025, 0.024, wall_len, 0.05, mat_idx=2, bevel=0.005)
        add_box_tagged(bm_s, side_sign * (box_x_out + 0.006), wall_cy, CARGO_Z_FLOOR + 0.025, 0.024, wall_len, 0.05, mat_idx=2, bevel=0.005)

        # Rear portal jamb pillar (Y from 3.06 to 3.10) — hides automatically with wall!
        add_box_tagged(bm_s, side_sign * (CARGO_X_MAX + WALL_T * 0.5), CARGO_Y_REAR + DOOR_T * 0.5, wall_cz, WALL_T, DOOR_T, CARGO_H, mat_idx=2, bevel=0.005)
        # Front corner trim cap
        add_box_tagged(bm_s, side_sign * (box_x_out - 0.01), box_y_front_out + 0.02, wall_cz, 0.045, 0.06, CARGO_H, mat_idx=2, bevel=0.008)

        # Crisp FleetLoad Wordmark Branding Panel (4:1 aspect ratio: 2.20m x 0.55m -> top half of atlas!)
        px = side_sign * (box_x_out + 0.019)
        py_c = wall_cy
        pz_c = wall_cz + 0.06
        pw_half = 1.10  # 2.20 m total length
        ph_half = 0.275  # 0.55 m total height (exact 4.0:1 matching 1024x256 top atlas!)
        # Thin off-white backing plate thickness behind decal so panel pops cleanly over ribs
        add_box_tagged(bm_s, side_sign * (box_x_out + 0.012), py_c, pz_c, 0.012, pw_half * 2.0 + 0.06, ph_half * 2.0 + 0.06, mat_idx=2, bevel=0.006)
        if side_sign == 1:
            # Left side (+X): front(-Y) on viewer's left, rear(+Y) on viewer's right
            add_uv_quad(
                bm_s, uv_s,
                (px, py_c - pw_half, pz_c - ph_half),
                (px, py_c + pw_half, pz_c - ph_half),
                (px, py_c + pw_half, pz_c + ph_half),
                (px, py_c - pw_half, pz_c + ph_half),
                0.0, 0.5, 1.0, 1.0, mat_idx=3,
            )
        else:
            # Right side (-X): rear(+Y) on viewer's left, front(-Y) on viewer's right
            add_uv_quad(
                bm_s, uv_s,
                (px, py_c + pw_half, pz_c - ph_half),
                (px, py_c - pw_half, pz_c - ph_half),
                (px, py_c - pw_half, pz_c + ph_half),
                (px, py_c + pw_half, pz_c + ph_half),
                0.0, 0.5, 1.0, 1.0, mat_idx=3,
            )

        finalize_mesh(
            name, bm_s,
            [mat_red, mat_interior, mat_chassis, mat_brand],
            parent=cargo_group, coll=col_vehicle, auto_smooth_deg=35, skip_recalc_mats=(3,),
        )

    build_side_wall("Cargo_Wall_Left", +1)
    build_side_wall("Cargo_Wall_Right", -1)

    # 4c. Cargo_Wall_Front (inner face strictly at Y = -1.2400)
    bm = bmesh.new()
    wall_cz = (CARGO_Z_FLOOR + CARGO_Z_ROOF) * 0.5
    add_box_tagged(bm, 0.0, CARGO_Y_FRONT - WALL_T * 0.65, wall_cz, box_x_out * 2.0, WALL_T * 0.70, CARGO_H, mat_idx=0, bevel=0.008)
    # Inner warm gray liner recessed 6mm behind -1.240 so scuff plate & E-track rails NEVER z-fight!
    add_box_tagged(bm, 0.0, CARGO_Y_FRONT - 0.015, wall_cz, CARGO_W, 0.018, CARGO_H, mat_idx=1)
    # Interior front bulkhead scuff plate & lashing rails (strictly Y <= -1.240 -> ZERO intrusion!)
    add_box_tagged(bm, 0.0, CARGO_Y_FRONT - 0.004, 1.00, CARGO_W - 0.02, 0.008, 0.16, mat_idx=3)
    for sz in (1.42, 1.92, 2.42):
        add_box_tagged(bm, 0.0, CARGO_Y_FRONT - 0.004, sz, CARGO_W - 0.02, 0.008, 0.048, mat_idx=3)
    # Exterior vertical stiffening ribs on front bulkhead
    for rx in (-0.72, -0.36, 0.0, 0.36, 0.72):
        add_box_tagged(bm, rx, box_y_front_out - 0.006, wall_cz, 0.06, 0.016, CARGO_H - 0.14, mat_idx=0, bevel=0.004)
    # Top front amber clearance marker lights
    for lx in (-0.82, 0.82):
        add_box_tagged(bm, lx, box_y_front_out - 0.012, CARGO_Z_ROOF - 0.06, 0.12, 0.02, 0.045, mat_idx=2, bevel=0.006)
    finalize_mesh(
        "Cargo_Wall_Front", bm,
        [mat_red, mat_interior, mat_amber, mat_chassis],
        parent=cargo_group, coll=col_vehicle, auto_smooth_deg=35,
    )

    # 4d. Cargo_Roof (underside strictly at Z = 2.8700)
    bm = bmesh.new()
    roof_len = box_y_rear_wall - box_y_front_out
    roof_cy = (box_y_rear_wall + box_y_front_out) * 0.5
    add_box_tagged(bm, 0.0, roof_cy, CARGO_Z_ROOF + ROOF_T * 0.60, box_x_out * 2.0, roof_len, ROOF_T * 0.80, mat_idx=0, bevel=0.012)
    add_box_tagged(bm, 0.0, roof_cy, CARGO_Z_ROOF + 0.008, CARGO_W + 0.04, roof_len - 0.02, 0.016, mat_idx=1)
    # Subtle exterior longitudinal roof ribs
    for rx in (-0.72, -0.36, 0.0, 0.36, 0.72):
        add_box_tagged(bm, rx, roof_cy, box_z_roof_top + 0.004, 0.08, roof_len - 0.16, 0.014, mat_idx=0, bevel=0.004)
    # Perimeter dark aluminum cornice rail
    for side in (-1, 1):
        add_box_tagged(bm, side * (box_x_out + 0.004), roof_cy, CARGO_Z_ROOF + ROOF_T * 0.5, 0.026, roof_len, ROOF_T + 0.01, mat_idx=2, bevel=0.006)
    # Rear roof header beam + 3 upper red clearance lights
    add_box_tagged(bm, 0.0, CARGO_Y_REAR + DOOR_T * 0.5, CARGO_Z_ROOF + ROOF_T * 0.5, box_x_out * 2.0 + 0.02, DOOR_T + 0.004, ROOF_T + 0.01, mat_idx=2, bevel=0.006)
    for lx in (-0.78, 0.0, 0.78):
        add_box_tagged(bm, lx, box_y_sill + 0.010, CARGO_Z_ROOF + ROOF_T * 0.55, 0.10, 0.018, 0.036, mat_idx=3, bevel=0.005)
    finalize_mesh(
        "Cargo_Roof", bm,
        [mat_red, mat_interior, mat_chassis, mat_taillight],
        parent=cargo_group, coll=col_vehicle, auto_smooth_deg=35,
    )

    # 4e. Door_Rear_Left & Door_Rear_Right (origin strictly at hinge pivot!)
    def build_rear_door(name, side_sign):
        pivot = (side_sign * box_x_out, box_y_sill, (CARGO_Z_FLOOR + CARGO_Z_ROOF) * 0.5)
        bm_d = bmesh.new()
        # Door spans inward from hinge edge (with 5mm gap at center & 3mm top/bottom)
        x_hinge = side_sign * (box_x_out - 0.062)  # inner edge of jamb pillar at +/-0.95
        x_inner = side_sign * 0.005
        d_cx = (x_hinge + x_inner) * 0.5
        d_w = abs(x_hinge - x_inner)
        d_h = CARGO_H - 0.008
        d_cz = (CARGO_Z_FLOOR + CARGO_Z_ROOF) * 0.5
        # Exterior red door leaf
        add_box_tagged(bm_d, d_cx, CARGO_Y_REAR + DOOR_T * 0.65, d_cz, d_w, DOOR_T * 0.70, d_h, mat_idx=0, bevel=0.006, offset=pivot)
        # Interior warm gray door liner (inner face strictly at Y = +3.060!)
        add_box_tagged(bm_d, d_cx, CARGO_Y_REAR + 0.006, d_cz, d_w - 0.02, 0.012, d_h - 0.02, mat_idx=1, offset=pivot)
        # Black rubber seal border on inner meeting edge (strictly outside Y>=3.060 and non-overlapping at X=0!)
        seal_x = side_sign * 0.008
        add_box_tagged(bm_d, seal_x, CARGO_Y_REAR + DOOR_T * 0.5, d_cz, 0.014, DOOR_T, d_h, mat_idx=3, offset=pivot)
        # Stainless steel vertical cam lock rod & brackets
        rod_x = side_sign * 0.22
        rod_y = box_y_sill + 0.026
        add_cyl(bm_d, rod_x, rod_y, d_cz, 0.014, d_h - 0.08, segs=10, axis="Z", mat_idx=2, offset=pivot)
        for bz in (CARGO_Z_FLOOR + 0.14, d_cz, CARGO_Z_ROOF - 0.14):
            add_box_tagged(bm_d, rod_x, box_y_sill + 0.016, bz, 0.06, 0.036, 0.055, mat_idx=2, bevel=0.005, offset=pivot)
        # Locking lever handle
        add_box_tagged(bm_d, rod_x + side_sign * 0.10, box_y_sill + 0.040, CARGO_Z_FLOOR + 0.42, 0.20, 0.022, 0.042, mat_idx=3, bevel=0.005, offset=pivot)
        # 3 heavy hinge knuckles along outer edge at pivot
        for hz in (CARGO_Z_FLOOR + 0.24, d_cz, CARGO_Z_ROOF - 0.24):
            add_cyl(bm_d, pivot[0], pivot[1], hz, 0.022, 0.11, segs=10, axis="Z", mat_idx=2, offset=pivot)
            add_box_tagged(bm_d, side_sign * (box_x_out - 0.09), box_y_sill + 0.010, hz, 0.14, 0.018, 0.055, mat_idx=2, bevel=0.004, offset=pivot)

        return finalize_mesh(
            name, bm_d,
            [mat_red, mat_interior, mat_rim, mat_chassis],
            parent=cargo_group, coll=col_vehicle, origin=pivot, auto_smooth_deg=35,
        )

    door_l = build_rear_door("Door_Rear_Left", +1)
    door_r = build_rear_door("Door_Rear_Right", -1)

    # =========================================================================
    # 5. ATTACHMENT POINTS (All survive GLB export intact!)
    # =========================================================================
    make_empty("Cargo_Origin", (CARGO_X_MIN, CARGO_Y_REAR, CARGO_Z_FLOOR), parent=attach_group, coll=col_vehicle, size=0.18)
    make_empty("Cargo_Max", (CARGO_X_MAX, CARGO_Y_FRONT, CARGO_Z_ROOF), parent=attach_group, coll=col_vehicle, size=0.18)
    make_empty("Cargo_Center", (0.0, (CARGO_Y_FRONT + CARGO_Y_REAR) * 0.5, (CARGO_Z_FLOOR + CARGO_Z_ROOF) * 0.5), parent=attach_group, coll=col_vehicle, size=0.18, disp="PLAIN_AXES")
    make_empty("Cargo_Entry", (0.0, CARGO_Y_REAR, CARGO_Z_FLOOR), parent=attach_group, coll=col_vehicle, size=0.22)
    make_empty("Rear_Door_Pivot_Left", (box_x_out, box_y_sill, (CARGO_Z_FLOOR + CARGO_Z_ROOF) * 0.5), parent=attach_group, coll=col_vehicle, size=0.16)
    make_empty("Rear_Door_Pivot_Right", (-box_x_out, box_y_sill, (CARGO_Z_FLOOR + CARGO_Z_ROOF) * 0.5), parent=attach_group, coll=col_vehicle, size=0.16)

    # =========================================================================
    # 6. STUDIO ENVIRONMENT & 6 CAMERAS (Excluded from GLB export!)
    # =========================================================================
    # Matte off-white studio ground plane
    bm_g = bmesh.new()
    m_g = Matrix.Translation((0.0, 0.0, -0.002)) @ Matrix.Diagonal((40.0, 40.0, 0.004, 1.0))
    bmesh.ops.create_cube(bm_g, size=1.0, matrix=m_g)
    mat_ground = make_mat("Mat_Studio_Ground", "#F5F4F1", roughness=0.92, metallic=0.0)
    finalize_mesh("Studio_Ground", bm_g, [mat_ground], coll=col_studio)

    # Clean bright studio world background (matches FleetLoad #F5F4F1!)
    world = bpy.data.worlds.new("FleetLoad_Studio_World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = srgb_to_linear("#F5F4F1")
    bg.inputs["Strength"].default_value = 1.25

    def add_area_light(name, loc, target, energy, size, color="#FFFFFF"):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = srgb_to_linear(color)[:3]
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        direction = Vector(target) - Vector(loc)
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        col_studio.objects.link(lo)
        return lo

    # Three-point architectural softbox rig
    add_area_light("Studio_Key", (6.5, -5.5, 6.2), (0.0, 0.2, 1.3), 1150.0, 4.5, "#FFFDF9")
    add_area_light("Studio_Fill", (-6.0, -2.5, 4.5), (0.0, 0.2, 1.3), 480.0, 5.5, "#F2F5FA")
    add_area_light("Studio_Rim", (-3.5, 7.2, 5.4), (0.0, 0.5, 1.5), 620.0, 4.0, "#FFFFFF")

    def add_cam(name, loc, target, ortho=False, ortho_scale=8.0, lens=52.0):
        cd = bpy.data.cameras.new(name)
        cd.type = "ORTHO" if ortho else "PERSP"
        if ortho:
            cd.ortho_scale = ortho_scale
        else:
            cd.lens = lens
        cd.clip_start = 0.1
        cd.clip_end = 100.0
        co = bpy.data.objects.new(name, cd)
        co.location = loc
        direction = Vector(target) - Vector(loc)
        co.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        col_studio.objects.link(co)
        return co

    # Reproducible 6-camera suite (generous clean framing for ALL vehicles!)
    cam_persp = add_cam("Camera_Perspective", (8.8, -8.2, 3.65), (0.0, 0.15, 1.38), ortho=False, lens=44.0)
    cam_top = add_cam("Camera_Top", (0.0, 0.05, 12.0), (0.0, 0.05, 1.2), ortho=True, ortho_scale=8.2)
    cam_left = add_cam("Camera_Left", (11.0, 0.05, 1.48), (0.0, 0.05, 1.48), ortho=True, ortho_scale=8.0)
    cam_right = add_cam("Camera_Right", (-11.0, 0.05, 1.48), (0.0, 0.05, 1.48), ortho=True, ortho_scale=8.0)
    cam_rear = add_cam("Camera_Rear", (0.0, 11.5, 1.50), (0.0, 0.0, 1.48), ortho=True, ortho_scale=6.2)
    cam_front = add_cam("Camera_Front", (0.0, -11.5, 1.50), (0.0, 0.0, 1.48), ortho=True, ortho_scale=5.4)
    # Fix top camera up vector so vehicle front (-Y) is on the LEFT, rear (+Y) on the RIGHT (landscape blueprint!)
    cam_top.rotation_euler = (0.0, 0.0, math.pi / 2.0)
    scene.camera = cam_persp

    # Render engine settings (lightweight Eevee for RTX 5060 + limited RAM)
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

    # Ensure exterior mode defaults before saving .blend
    bpy.data.objects["Cargo_Wall_Left"].hide_render = False
    bpy.data.objects["Cargo_Roof"].hide_render = False
    door_l.rotation_euler = (0.0, 0.0, 0.0)
    door_r.rotation_euler = (0.0, 0.0, 0.0)

    # Save editable Blender source file (with packed textures)
    os.makedirs(os.path.dirname(BLEND_OUT), exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)

    # Export production GLB (ONLY Truck_Root and descendants!)
    os.makedirs(os.path.dirname(GLB_OUT), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")

    def select_tree(obj):
        obj.select_set(True)
        for ch in obj.children:
            select_tree(ch)

    select_tree(truck_root)
    bpy.context.view_layer.objects.active = truck_root

    bpy.ops.export_scene.gltf(
        filepath=GLB_OUT,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
        export_extras=False,
    )

    # Create cutaway helper camera (generous frame including full open rear doors!)
    add_cam("Camera_Perspective_Cutaway", (8.2, 7.2, 4.3), (0.0, 0.45, 1.45), ortho=False, lens=39.0)

    # Collect build stats
    def gather_meshes(obj):
        out = []
        if obj.type == "MESH":
            out.append(obj)
        for ch in obj.children:
            out.extend(gather_meshes(ch))
        return out

    meshes = gather_meshes(truck_root)
    tris = sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons)
    mats = {m.name for o in meshes for m in o.data.materials if m}
    print(f"BUILD_DONE blend={BLEND_OUT} glb={GLB_OUT} size={os.path.getsize(GLB_OUT)} tris={tris} mats={len(mats)} meshes={len(meshes)}")


def render_preview(shot_name: str):
    scene = bpy.context.scene
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    wall_l = bpy.data.objects["Cargo_Wall_Left"]
    roof = bpy.data.objects["Cargo_Roof"]
    door_l = bpy.data.objects["Door_Rear_Left"]
    door_r = bpy.data.objects["Door_Rear_Right"]

    shots = {
        "exterior": ("Camera_Perspective", "box_truck_perspective_exterior.png", False, False, 0.0),
        "cutaway": ("Camera_Perspective_Cutaway", "box_truck_perspective_cutaway.png", True, True, 118.0),
        "top": ("Camera_Top", "box_truck_top.png", False, True, 0.0),
        "left": ("Camera_Left", "box_truck_left.png", True, False, 0.0),
        "right": ("Camera_Right", "box_truck_right.png", False, False, 0.0),
        "rear": ("Camera_Rear", "box_truck_rear.png", False, False, 125.0),
    }
    cam_name, filename, hide_wall_l, hide_roof, open_doors_deg = shots[shot_name]
    wall_l.hide_render = hide_wall_l
    roof.hide_render = hide_roof
    door_l.rotation_euler = (0.0, 0.0, -math.radians(open_doors_deg))
    door_r.rotation_euler = (0.0, 0.0, math.radians(open_doors_deg))
    scene.camera = bpy.data.objects[cam_name]
    out_path = os.path.join(PREVIEW_DIR, filename)
    scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)

    # Always restore clean exterior state
    wall_l.hide_render = False
    roof.hide_render = False
    door_l.rotation_euler = (0.0, 0.0, 0.0)
    door_r.rotation_euler = (0.0, 0.0, 0.0)
    scene.camera = bpy.data.objects["Camera_Perspective"]
    print(f"RENDER_DONE {shot_name} -> {out_path} ({os.path.getsize(out_path)} bytes)")


if __name__ == "__main__":
    build_box_truck()
    for _shot in ("exterior", "cutaway", "top", "left", "right", "rear"):
        render_preview(_shot)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
