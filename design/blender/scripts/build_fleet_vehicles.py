"""
FleetLoad Phase 2.3.1 — Checkpoint B Vehicle Collection Builder
Builds, exports, validates, and renders all 5 remaining FleetLoad vehicles:
  1. pickup            -> pickup.blend / pickup.glb
  2. light_duty_truck  -> light_duty_truck.blend / light_duty_truck.glb
  3. medium_duty_truck -> medium_duty_truck.blend / medium_duty_truck.glb
  4. heavy_duty_truck  -> heavy_duty_truck.blend / heavy_duty_truck.glb
  5. container_truck   -> container_truck.blend / container_truck.glb

All vehicles strictly adhere to approved Checkpoint A FleetLoad identity,
metric scale, zero-intrusion cargo bounds, modular hideable compartments,
glTF Y-up orientation, <=12 materials, <2 MB GLB, and 15k-38k tri targets.
"""

import json
import math
import os
import sys
import bmesh
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import fleet_common as fc


def _common_roots(col_vehicle):
    root = fc.make_empty("Truck_Root", (0, 0, 0), coll=col_vehicle, size=0.45)
    cab = fc.make_empty("Cab_Group", (0, 0, 0), parent=root, coll=col_vehicle, size=0.22)
    chassis = fc.make_empty("Chassis_Group", (0, 0, 0), parent=root, coll=col_vehicle, size=0.22)
    wheels = fc.make_empty("Wheels_Group", (0, 0, 0), parent=root, coll=col_vehicle, size=0.22)
    cargo = fc.make_empty("Cargo_Compartment_Group", (0, 0, 0), parent=root, coll=col_vehicle, size=0.22)
    attach = fc.make_empty("Attachment_Points", (0, 0, 0), parent=root, coll=col_vehicle, size=0.22)
    return root, cab, chassis, wheels, cargo, attach


def _add_rear_bumper_and_lights(mats, chassis_group, col_vehicle, width, y_rear, z_bumper, z_tail, max_bracket_z=None):
    bm = bmesh.new()
    fc.add_box_tagged(bm, 0.0, y_rear, z_bumper, width, 0.14, 0.14, mat_idx=0, bevel=0.018, segs=2)
    hw = width * 0.5
    b_top = min(z_bumper + 0.25, max_bracket_z) if max_bracket_z is not None else (z_bumper + 0.25)
    b_h = max(0.08, b_top - z_bumper)
    b_cz = z_bumper + b_h * 0.5
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * (hw * 0.44), y_rear - 0.10, b_cz, 0.08, 0.20, b_h, mat_idx=0, bevel=0.008)
        lx = side * (hw - 0.22)
        fc.add_box_tagged(bm, lx, y_rear, z_tail, 0.34, 0.10, 0.13, mat_idx=0, bevel=0.012)
        fc.add_box_tagged(bm, lx + side * 0.08, y_rear + 0.052, z_tail, 0.13, 0.02, 0.08, mat_idx=1, bevel=0.004)
        fc.add_box_tagged(bm, lx - side * 0.05, y_rear + 0.052, z_tail, 0.085, 0.02, 0.08, mat_idx=2, bevel=0.004)
        fc.add_box_tagged(bm, lx - side * 0.135, y_rear + 0.052, z_tail, 0.055, 0.02, 0.08, mat_idx=3, bevel=0.004)
        fc.add_box_tagged(bm, side * (hw - 0.14), y_rear + 0.072, z_bumper, 0.20, 0.01, 0.05, mat_idx=1)
    fc.add_box_tagged(bm, 0.0, y_rear + 0.072, z_bumper, 0.42, 0.012, 0.10, mat_idx=4, bevel=0.004)
    fc.finalize_mesh(
        "Chassis_Rear_Bumper_And_Lights", bm,
        [mats["chassis"], mats["taillight"], mats["amber"], mats["headlight"], mats["rim"]],
        parent=chassis_group, coll=col_vehicle, auto_smooth_deg=38,
    )


def _finalize_vehicle(slug, scene, truck_root, cams, cargo_box_blender, expected_dims_m, required_nodes, has_roof=True, is_tailgate=False):
    blend_path = os.path.join(fc.VEHICLES_BLEND_DIR, f"{slug}.blend")
    glb_path = os.path.join(fc.MODELS_TRUCKS_DIR, f"{slug}.glb")
    os.makedirs(fc.VEHICLES_BLEND_DIR, exist_ok=True)
    os.makedirs(fc.MODELS_TRUCKS_DIR, exist_ok=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    fc.export_vehicle_glb(truck_root, glb_path)
    report = fc.validate_vehicle_glb(slug, glb_path, required_nodes, cargo_box_blender, expected_dims_m)
    preview_paths = fc.render_vehicle_previews(slug, scene, cams, has_roof=has_roof, is_tailgate=is_tailgate)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"VEHICLE_DONE {slug} ok={report['reimport_ok']} tris={report['reimported_triangle_count']} mats={report['gltf_material_count']} size={report['file_size_bytes']} intruding={report['interior_intruding_vertex_count']}")
    return {"report": report, "previews": preview_paths, "blend_path": blend_path}


# =============================================================================
# 1. PICKUP (DEMO-F01: 240 x 160 x 110 cm = 2.40 x 1.60 x 1.10 m)
#    Open drop-side utility bed + tubular headache rack + bottom-hinged tailgate
# =============================================================================
def build_pickup():
    slug = "pickup"
    scene = fc.create_clean_scene("FleetLoad_Pickup_Scene")
    col_v = bpy.data.collections.new("Pickup_Vehicle")
    col_s = bpy.data.collections.new("Studio_Preview")
    scene.collection.children.link(col_v)
    scene.collection.children.link(col_s)
    mats = fc.create_fleet_materials()
    root, cab, chassis, wheels, cargo, attach = _common_roots(col_v)

    cargo_l, cargo_w, cargo_h = 2.40, 1.60, 1.10
    y_front, z_floor = -0.30, 0.72
    y_rear, z_top = y_front + cargo_l, z_floor + cargo_h  # +2.10, 1.82
    wall_t, floor_t, gate_h, door_t = 0.045, 0.06, 0.48, 0.04
    wheel_r, f_axle_y, r_axle_y = 0.33, -1.35, 1.18

    # Compact commercial single-cab
    fc.build_coe_cab(
        mats, cab, col_v,
        cab_w=1.64, y_rear=-0.42, y_front_nose=-1.96, z_skirt=0.58, z_roof=1.84,
        axle_y=f_axle_y, wheel_r=wheel_r, fairing_top_z=None, grille_slats=2,
        sun_visor=False, exhaust_stack=False, triple_steps=False, emblem_size=0.30,
    )

    # Chassis frame rails, axles, tank & mudguards
    bm = bmesh.new()
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.35, 0.12, 0.56, 0.08, 3.84, 0.15, mat_idx=0, bevel=0.008)
    for cy in (-1.35, -0.40, 0.45, 1.18, 1.98):
        fc.add_box_tagged(bm, 0.0, cy, 0.56, 0.66, 0.08, 0.13, mat_idx=0)
    fc.add_cyl(bm, 0.0, f_axle_y, wheel_r, 0.052, 1.44, segs=12, axis="X", mat_idx=0)
    fc.add_cyl(bm, 0.0, r_axle_y, wheel_r, 0.060, 1.44, segs=12, axis="X", mat_idx=0)
    fc.add_cyl(bm, 0.0, r_axle_y, wheel_r, 0.14, 0.20, segs=12, axis="Y", mat_idx=0)
    fc.add_cyl(bm, 0.0, -0.08, 0.38, 0.042, 2.50, segs=10, axis="Y", mat_idx=0)
    fc.finalize_mesh("Chassis_Frame_Rails", bm, [mats["chassis"]], parent=chassis, coll=col_v, auto_smooth_deg=38)

    bm = bmesh.new()
    fc.add_box_tagged(bm, 0.58, 0.25, 0.50, 0.34, 0.68, 0.26, mat_idx=1, bevel=0.03, segs=2)
    fc.add_box_tagged(bm, -0.58, 0.18, 0.50, 0.32, 0.48, 0.24, mat_idx=0, bevel=0.02, segs=2)
    for side in (-1, 1):
        # Compact rear mudguard + mudflaps
        fc.add_box_tagged(bm, side * 0.69, r_axle_y, 0.66, 0.28, 0.78, 0.03, mat_idx=0, bevel=0.008)
        fc.add_box_tagged(bm, side * 0.69, r_axle_y + 0.40, 0.38, 0.28, 0.02, 0.30, mat_idx=2)
        fc.add_box_tagged(bm, side * 0.69, f_axle_y + 0.38, 0.36, 0.24, 0.02, 0.24, mat_idx=2)
    fc.finalize_mesh("Chassis_Side_Equipment", bm, [mats["chassis"], mats["rim"], mats["rubber"]], parent=chassis, coll=col_v, auto_smooth_deg=38)
    _add_rear_bumper_and_lights(mats, chassis, col_v, width=1.66, y_rear=2.12, z_bumper=0.48, z_tail=0.60, max_bracket_z=z_floor - floor_t - 0.005)

    # 4 single wheels
    fc.build_single_wheel("Wheel_Front_Left", 0.69, f_axle_y, wheel_r, 0.19, +1, mats, wheels, col_v, segs_rad=24)
    fc.build_single_wheel("Wheel_Front_Right", -0.69, f_axle_y, wheel_r, 0.19, -1, mats, wheels, col_v, segs_rad=24)
    fc.build_single_wheel("Wheel_Rear_Left", 0.69, r_axle_y, wheel_r, 0.19, +1, mats, wheels, col_v, segs_rad=24)
    fc.build_single_wheel("Wheel_Rear_Right", -0.69, r_axle_y, wheel_r, 0.19, -1, mats, wheels, col_v, segs_rad=24)

    # Modular open bed (ZERO vertices inside X in (-0.80,0.80), Y in (-0.30,2.10), Z in (0.72,1.82))
    x_max = cargo_w * 0.5
    box_x_out = x_max + wall_t
    box_y_front_out = y_front - wall_t
    box_y_sill = y_rear + door_t
    fl_len = box_y_sill - box_y_front_out
    fl_cy = (box_y_sill + box_y_front_out) * 0.5

    bm = bmesh.new()
    fc.add_box_tagged(bm, 0.0, fl_cy, z_floor - floor_t * 0.5, box_x_out * 2.0, fl_len, floor_t, mat_idx=0, bevel=0.008)
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * (box_x_out + 0.002), fl_cy, z_floor - 0.032, 0.022, fl_len, 0.068, mat_idx=1, bevel=0.005)
        for my in (0.05, 1.05, 1.85):
            fc.add_box_tagged(bm, side * (box_x_out + 0.015), my, z_floor - 0.032, 0.014, 0.08, 0.032, mat_idx=2, bevel=0.004)
    fc.finalize_mesh("Cargo_Floor", bm, [mats["floor"], mats["red"], mats["amber"]], parent=cargo, coll=col_v, auto_smooth_deg=35)

    def make_drop_gate(name, side_sign):
        bm_s = bmesh.new()
        uv_s = bm_s.loops.layers.uv.new("UVMap")
        wl = y_rear - box_y_front_out
        wcy = (y_rear + box_y_front_out) * 0.5
        wcz = z_floor + gate_h * 0.5
        fc.add_box_tagged(bm_s, side_sign * (x_max + wall_t * 0.65), wcy, wcz, wall_t * 0.70, wl, gate_h, mat_idx=0, bevel=0.008)
        fc.add_box_tagged(bm_s, side_sign * (x_max + 0.009), wcy, wcz, 0.018, wl - 0.02, gate_h - 0.02, mat_idx=1)
        # Exterior stamped ribs + charcoal top cap rail
        for ry in (-0.06, 0.42, 0.90, 1.38, 1.86):
            fc.add_box_tagged(bm_s, side_sign * (box_x_out + 0.007), ry, wcz, 0.014, 0.045, gate_h - 0.08, mat_idx=0, bevel=0.004)
        fc.add_box_tagged(bm_s, side_sign * (x_max + wall_t * 0.5), wcy, z_floor + gate_h + 0.012, wall_t, wl, 0.030, mat_idx=2, bevel=0.005)
        # Exterior latches
        for ly in (-0.12, 1.92):
            fc.add_box_tagged(bm_s, side_sign * (box_x_out + 0.016), ly, z_floor + gate_h * 0.62, 0.016, 0.045, 0.14, mat_idx=2, bevel=0.004)
        # Crisp 4:1 FleetLoad Wordmark (1.28 x 0.32 m)
        pw_h, ph_h = 0.64, 0.16
        px = side_sign * (box_x_out + 0.018)
        fc.add_box_tagged(bm_s, side_sign * (box_x_out + 0.011), wcy, wcz, 0.010, pw_h * 2.0 + 0.04, ph_h * 2.0 + 0.04, mat_idx=2, bevel=0.004)
        if side_sign == 1:
            fc.add_uv_quad(bm_s, uv_s, (px, wcy - pw_h, wcz - ph_h), (px, wcy + pw_h, wcz - ph_h), (px, wcy + pw_h, wcz + ph_h), (px, wcy - pw_h, wcz + ph_h), 0.0, 0.5, 1.0, 1.0, mat_idx=3)
        else:
            fc.add_uv_quad(bm_s, uv_s, (px, wcy + pw_h, wcz - ph_h), (px, wcy - pw_h, wcz - ph_h), (px, wcy - pw_h, wcz + ph_h), (px, wcy + pw_h, wcz + ph_h), 0.0, 0.5, 1.0, 1.0, mat_idx=3)
        fc.finalize_mesh(name, bm_s, [mats["red"], mats["interior"], mats["chassis"], mats["brand"]], parent=cargo, coll=col_v, auto_smooth_deg=35, skip_recalc_mats=(3,))

    make_drop_gate("Cargo_Wall_Left", +1)
    make_drop_gate("Cargo_Wall_Right", -1)

    # Front bed bulkhead + charcoal tubular headache rack up to Z = 1.82
    bm = bmesh.new()
    fc.add_box_tagged(bm, 0.0, y_front - wall_t * 0.60, z_floor + gate_h * 0.5, box_x_out * 2.0, wall_t * 0.80, gate_h, mat_idx=0, bevel=0.008)
    fc.add_box_tagged(bm, 0.0, y_front - 0.009, z_floor + gate_h * 0.5, cargo_w, 0.018, gate_h, mat_idx=1)
    for side in (-1, 1):
        fc.add_cyl(bm, side * (x_max + 0.022), y_front - 0.022, z_floor + (cargo_h + gate_h) * 0.5, 0.022, cargo_h - gate_h, segs=10, axis="Z", mat_idx=2)
    fc.add_box_tagged(bm, 0.0, y_front - 0.022, z_top - 0.022, cargo_w + 0.088, 0.044, 0.044, mat_idx=2, bevel=0.006)
    for bz in (z_floor + gate_h + 0.18, z_floor + gate_h + 0.38):
        fc.add_box_tagged(bm, 0.0, y_front - 0.022, bz, cargo_w + 0.04, 0.026, 0.026, mat_idx=2, bevel=0.004)
    fc.finalize_mesh("Cargo_Wall_Front", bm, [mats["red"], mats["interior"], mats["chassis"]], parent=cargo, coll=col_v, auto_smooth_deg=35)

    # Bottom-hinged tailgate (origin at outer sill (0, +2.132, 0.72), rotates -95 deg around X to open outward/down!)
    pivot = (0.0, y_rear + door_t * 0.80, z_floor)
    bm = bmesh.new()
    fc.add_box_tagged(bm, 0.0, y_rear + door_t * 0.65, z_floor + gate_h * 0.5, cargo_w - 0.012, door_t * 0.70, gate_h - 0.006, mat_idx=0, bevel=0.006, offset=pivot)
    fc.add_box_tagged(bm, 0.0, y_rear + 0.006, z_floor + gate_h * 0.5, cargo_w - 0.028, 0.012, gate_h - 0.02, mat_idx=1, offset=pivot)
    fc.add_box_tagged(bm, 0.0, y_rear + door_t * 0.5, z_floor + gate_h + 0.010, cargo_w, door_t, 0.026, mat_idx=2, bevel=0.004, offset=pivot)
    fc.add_box_tagged(bm, 0.0, box_y_sill + 0.008, z_floor + gate_h - 0.10, 0.18, 0.022, 0.048, mat_idx=2, bevel=0.004, offset=pivot)
    for hx in (-0.58, 0.0, 0.58):
        fc.add_cyl(bm, hx, pivot[1], pivot[2] - 0.010, 0.013, 0.10, segs=8, axis="X", mat_idx=3, offset=pivot)
    fc.finalize_mesh("Door_Rear_Tailgate", bm, [mats["red"], mats["interior"], mats["chassis"], mats["rim"]], parent=cargo, coll=col_v, origin=pivot, auto_smooth_deg=35)

    # Attachment points
    fc.make_empty("Cargo_Origin", (-x_max, y_rear, z_floor), parent=attach, coll=col_v, size=0.16)
    fc.make_empty("Cargo_Max", (x_max, y_front, z_top), parent=attach, coll=col_v, size=0.16)
    fc.make_empty("Cargo_Center", (0.0, (y_front + y_rear) * 0.5, (z_floor + z_top) * 0.5), parent=attach, coll=col_v, size=0.16, disp="PLAIN_AXES")
    fc.make_empty("Cargo_Entry", (0.0, y_rear, z_floor), parent=attach, coll=col_v, size=0.20)
    fc.make_empty("Rear_Door_Pivot_Bottom", pivot, parent=attach, coll=col_v, size=0.16)

    cams = fc.setup_studio_and_cameras(scene, col_s, y_min=-2.10, y_max=2.22, z_max=1.90, width_max=2.02)
    req = [
        "Truck_Root", "Cab_Group", "Chassis_Group", "Wheels_Group",
        "Wheel_Front_Left", "Wheel_Front_Right", "Wheel_Rear_Left", "Wheel_Rear_Right",
        "Cargo_Compartment_Group", "Cargo_Floor", "Cargo_Wall_Left", "Cargo_Wall_Right",
        "Cargo_Wall_Front", "Door_Rear_Tailgate", "Attachment_Points",
        "Cargo_Origin", "Cargo_Max", "Cargo_Center", "Cargo_Entry", "Rear_Door_Pivot_Bottom",
    ]
    return _finalize_vehicle(
        slug, scene, root, cams,
        {"x_min": -x_max, "x_max": x_max, "y_front": y_front, "y_rear": y_rear, "z_floor": z_floor, "z_top": z_top},
        (cargo_l, cargo_w, cargo_h), req, has_roof=False, is_tailgate=True,
    )


# =============================================================================
# 2. LIGHT DUTY TRUCK (DEMO-F03: 490 x 210 x 220 cm = 4.90 x 2.10 x 2.20 m)
# =============================================================================
def build_light_duty_truck():
    slug = "light_duty_truck"
    scene = fc.create_clean_scene("FleetLoad_LightDuty_Scene")
    col_v = bpy.data.collections.new("LightDuty_Vehicle")
    col_s = bpy.data.collections.new("Studio_Preview")
    scene.collection.children.link(col_v)
    scene.collection.children.link(col_s)
    mats = fc.create_fleet_materials()
    root, cab, chassis, wheels, cargo, attach = _common_roots(col_v)

    cargo_l, cargo_w, cargo_h = 4.90, 2.10, 2.20
    y_front, z_floor = -1.45, 0.98
    y_rear, z_top = y_front + cargo_l, z_floor + cargo_h  # +3.45, 3.18
    wheel_r, f_axle_y, r_axle_y = 0.42, -2.42, 1.85

    fc.build_coe_cab(
        mats, cab, col_v,
        cab_w=2.04, y_rear=-1.60, y_front_nose=-3.30, z_skirt=0.72, z_roof=2.40,
        axle_y=f_axle_y, wheel_r=wheel_r, fairing_top_z=3.20, grille_slats=3,
        sun_visor=False, exhaust_stack=False, triple_steps=False, emblem_size=0.38,
    )

    bm = bmesh.new()
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.44, 0.14, 0.72, 0.09, 6.62, 0.22, mat_idx=0, bevel=0.008)
    for cy in (-2.42, -1.45, -0.35, 0.75, 1.85, 2.75, 3.40):
        fc.add_box_tagged(bm, 0.0, cy, 0.72, 0.84, 0.09, 0.17, mat_idx=0)
    fc.add_cyl(bm, 0.0, f_axle_y, wheel_r, 0.068, 1.78, segs=14, axis="X", mat_idx=0)
    fc.add_cyl(bm, 0.0, r_axle_y, wheel_r, 0.078, 1.70, segs=14, axis="X", mat_idx=0)
    fc.add_cyl(bm, 0.0, r_axle_y, wheel_r, 0.19, 0.26, segs=14, axis="Y", mat_idx=0)
    fc.add_cyl(bm, 0.0, -0.28, 0.48, 0.056, 4.15, segs=10, axis="Y", mat_idx=0)
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.50, r_axle_y, 0.54, 0.09, 1.24, 0.08, mat_idx=0, bevel=0.008)
    fc.finalize_mesh("Chassis_Frame_Rails", bm, [mats["chassis"]], parent=chassis, coll=col_v, auto_smooth_deg=38)

    bm = bmesh.new()
    fc.add_box_tagged(bm, 0.78, 0.15, 0.62, 0.46, 1.22, 0.40, mat_idx=1, bevel=0.045, segs=3)
    for sy in (-0.22, 0.52):
        fc.add_box_tagged(bm, 0.78, sy, 0.62, 0.48, 0.05, 0.42, mat_idx=0)
    fc.add_box_tagged(bm, -0.78, -0.18, 0.62, 0.44, 0.68, 0.38, mat_idx=0, bevel=0.02, segs=2)
    fc.add_cyl(bm, -0.78, 0.52, 0.62, 0.15, 0.58, segs=12, axis="Y", mat_idx=1)
    for side in (-1, 1):
        for gz in (0.46, 0.68):
            fc.add_box_tagged(bm, side * 1.02, -0.18, gz, 0.036, 2.38, 0.078, mat_idx=1, bevel=0.008)
        for gy in (-1.15, -0.18, 0.80):
            fc.add_box_tagged(bm, side * 0.99, gy, 0.68, 0.04, 0.055, 0.46, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.83, r_axle_y, 0.89, 0.52, 1.06, 0.038, mat_idx=0, bevel=0.01)
        fc.add_box_tagged(bm, side * 0.83, r_axle_y - 0.53, 0.72, 0.52, 0.04, 0.36, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.83, r_axle_y + 0.53, 0.72, 0.52, 0.04, 0.36, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.83, r_axle_y + 0.56, 0.40, 0.48, 0.024, 0.34, mat_idx=2)
        fc.add_box_tagged(bm, side * 0.90, f_axle_y + 0.51, 0.44, 0.30, 0.024, 0.30, mat_idx=2)
    fc.finalize_mesh("Chassis_Side_Equipment", bm, [mats["chassis"], mats["rim"], mats["rubber"]], parent=chassis, coll=col_v, auto_smooth_deg=38)
    _add_rear_bumper_and_lights(mats, chassis, col_v, width=2.16, y_rear=3.48, z_bumper=0.60, z_tail=0.77)

    fc.build_single_wheel("Wheel_Front_Left", 0.92, f_axle_y, wheel_r, 0.23, +1, mats, wheels, col_v, segs_rad=24)
    fc.build_single_wheel("Wheel_Front_Right", -0.92, f_axle_y, wheel_r, 0.23, -1, mats, wheels, col_v, segs_rad=24)
    fc.build_dual_wheel("Wheel_Rear_Left", 0.80, r_axle_y, wheel_r, 0.21, 0.04, +1, mats, wheels, col_v, segs_rad=20)
    fc.build_dual_wheel("Wheel_Rear_Right", -0.80, r_axle_y, wheel_r, 0.21, 0.04, -1, mats, wheels, col_v, segs_rad=20)

    fc.build_enclosed_cargo_box(
        mats, cargo, attach, col_v,
        cargo_l=cargo_l, cargo_w=cargo_w, cargo_h=cargo_h, z_floor=z_floor, y_front=y_front,
        num_ribs=17, wordmark_w=2.40, double_lock_bars=False, num_hinges=3,
    )
    cams = fc.setup_studio_and_cameras(scene, col_s, y_min=-3.42, y_max=3.60, z_max=3.26, width_max=2.45)
    req = [
        "Truck_Root", "Cab_Group", "Chassis_Group", "Wheels_Group",
        "Wheel_Front_Left", "Wheel_Front_Right", "Wheel_Rear_Left", "Wheel_Rear_Right",
        "Cargo_Compartment_Group", "Cargo_Floor", "Cargo_Wall_Left", "Cargo_Wall_Right",
        "Cargo_Wall_Front", "Cargo_Roof", "Door_Rear_Left", "Door_Rear_Right",
        "Attachment_Points", "Cargo_Origin", "Cargo_Max", "Cargo_Center", "Cargo_Entry",
        "Rear_Door_Pivot_Left", "Rear_Door_Pivot_Right",
    ]
    return _finalize_vehicle(
        slug, scene, root, cams,
        {"x_min": -cargo_w * 0.5, "x_max": cargo_w * 0.5, "y_front": y_front, "y_rear": y_rear, "z_floor": z_floor, "z_top": z_top},
        (cargo_l, cargo_w, cargo_h), req,
    )


# =============================================================================
# 3. MEDIUM DUTY TRUCK (DEMO-F04: 640 x 230 x 245 cm = 6.40 x 2.30 x 2.45 m)
# =============================================================================
def build_medium_duty_truck():
    slug = "medium_duty_truck"
    scene = fc.create_clean_scene("FleetLoad_MediumDuty_Scene")
    col_v = bpy.data.collections.new("MediumDuty_Vehicle")
    col_s = bpy.data.collections.new("Studio_Preview")
    scene.collection.children.link(col_v)
    scene.collection.children.link(col_s)
    mats = fc.create_fleet_materials()
    root, cab, chassis, wheels, cargo, attach = _common_roots(col_v)

    cargo_l, cargo_w, cargo_h = 6.40, 2.30, 2.45
    y_front, z_floor = -2.05, 1.10
    y_rear, z_top = y_front + cargo_l, z_floor + cargo_h  # +4.35, 3.55
    wheel_r, f_axle_y, r_axle_y = 0.48, -3.12, 2.52

    fc.build_coe_cab(
        mats, cab, col_v,
        cab_w=2.24, y_rear=-2.22, y_front_nose=-4.08, z_skirt=0.80, z_roof=2.68,
        axle_y=f_axle_y, wheel_r=wheel_r, fairing_top_z=3.58, grille_slats=4,
        sun_visor=True, exhaust_stack=False, triple_steps=False, emblem_size=0.40,
    )

    bm = bmesh.new()
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.46, 0.25, 0.80, 0.10, 8.20, 0.24, mat_idx=0, bevel=0.008)
    for cy in (-3.12, -2.05, -0.80, 0.45, 1.55, 2.52, 3.45, 4.28):
        fc.add_box_tagged(bm, 0.0, cy, 0.80, 0.88, 0.10, 0.18, mat_idx=0)
    fc.add_cyl(bm, 0.0, f_axle_y, wheel_r, 0.075, 1.96, segs=14, axis="X", mat_idx=0)
    fc.add_cyl(bm, 0.0, r_axle_y, wheel_r, 0.088, 1.88, segs=14, axis="X", mat_idx=0)
    fc.add_cyl(bm, 0.0, r_axle_y, wheel_r, 0.22, 0.28, segs=14, axis="Y", mat_idx=0)
    fc.add_cyl(bm, 0.0, -0.30, 0.54, 0.062, 5.55, segs=10, axis="Y", mat_idx=0)
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.52, r_axle_y, 0.62, 0.10, 1.38, 0.09, mat_idx=0, bevel=0.008)
    fc.finalize_mesh("Chassis_Frame_Rails", bm, [mats["chassis"]], parent=chassis, coll=col_v, auto_smooth_deg=38)

    bm = bmesh.new()
    fc.add_box_tagged(bm, 0.86, 0.12, 0.68, 0.50, 1.52, 0.44, mat_idx=1, bevel=0.05, segs=3)
    for sy in (-0.36, 0.60):
        fc.add_box_tagged(bm, 0.86, sy, 0.68, 0.52, 0.055, 0.46, mat_idx=0)
    fc.add_box_tagged(bm, -0.86, -0.32, 0.68, 0.48, 0.82, 0.40, mat_idx=0, bevel=0.02, segs=2)
    fc.add_cyl(bm, -0.86, 0.58, 0.68, 0.17, 0.72, segs=12, axis="Y", mat_idx=1)
    for side in (-1, 1):
        for gz in (0.48, 0.72):
            fc.add_box_tagged(bm, side * 1.12, -0.22, gz, 0.04, 3.25, 0.082, mat_idx=1, bevel=0.008)
        for gy in (-1.55, -0.22, 1.12):
            fc.add_box_tagged(bm, side * 1.09, gy, 0.74, 0.042, 0.06, 0.52, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.90, r_axle_y, 1.02, 0.58, 1.18, 0.04, mat_idx=0, bevel=0.01)
        fc.add_box_tagged(bm, side * 0.90, r_axle_y - 0.59, 0.80, 0.58, 0.04, 0.44, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.90, r_axle_y + 0.59, 0.80, 0.58, 0.04, 0.44, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.90, r_axle_y + 0.62, 0.44, 0.54, 0.025, 0.38, mat_idx=2)
        fc.add_box_tagged(bm, side * 1.00, f_axle_y + 0.58, 0.48, 0.34, 0.025, 0.32, mat_idx=2)
    fc.finalize_mesh("Chassis_Side_Equipment", bm, [mats["chassis"], mats["rim"], mats["rubber"]], parent=chassis, coll=col_v, auto_smooth_deg=38)
    _add_rear_bumper_and_lights(mats, chassis, col_v, width=2.36, y_rear=4.38, z_bumper=0.64, z_tail=0.84)

    fc.build_single_wheel("Wheel_Front_Left", 1.01, f_axle_y, wheel_r, 0.25, +1, mats, wheels, col_v, segs_rad=22)
    fc.build_single_wheel("Wheel_Front_Right", -1.01, f_axle_y, wheel_r, 0.25, -1, mats, wheels, col_v, segs_rad=22)
    fc.build_dual_wheel("Wheel_Rear_Left", 0.88, r_axle_y, wheel_r, 0.23, 0.04, +1, mats, wheels, col_v, segs_rad=18)
    fc.build_dual_wheel("Wheel_Rear_Right", -0.88, r_axle_y, wheel_r, 0.23, 0.04, -1, mats, wheels, col_v, segs_rad=18)

    fc.build_enclosed_cargo_box(
        mats, cargo, attach, col_v,
        cargo_l=cargo_l, cargo_w=cargo_w, cargo_h=cargo_h, z_floor=z_floor, y_front=y_front,
        num_ribs=21, wordmark_w=2.80, double_lock_bars=False, num_hinges=3,
    )
    cams = fc.setup_studio_and_cameras(scene, col_s, y_min=-4.22, y_max=4.52, z_max=3.64, width_max=2.66)
    req = [
        "Truck_Root", "Cab_Group", "Chassis_Group", "Wheels_Group",
        "Wheel_Front_Left", "Wheel_Front_Right", "Wheel_Rear_Left", "Wheel_Rear_Right",
        "Cargo_Compartment_Group", "Cargo_Floor", "Cargo_Wall_Left", "Cargo_Wall_Right",
        "Cargo_Wall_Front", "Cargo_Roof", "Door_Rear_Left", "Door_Rear_Right",
        "Attachment_Points", "Cargo_Origin", "Cargo_Max", "Cargo_Center", "Cargo_Entry",
        "Rear_Door_Pivot_Left", "Rear_Door_Pivot_Right",
    ]
    return _finalize_vehicle(
        slug, scene, root, cams,
        {"x_min": -cargo_w * 0.5, "x_max": cargo_w * 0.5, "y_front": y_front, "y_rear": y_rear, "z_floor": z_floor, "z_top": z_top},
        (cargo_l, cargo_w, cargo_h), req,
    )


# =============================================================================
# 4. HEAVY DUTY TRUCK (10-wheel 6x4 Tronton: 7.60 x 2.40 x 2.50 m)
# =============================================================================
def build_heavy_duty_truck():
    slug = "heavy_duty_truck"
    scene = fc.create_clean_scene("FleetLoad_HeavyDuty_Scene")
    col_v = bpy.data.collections.new("HeavyDuty_Vehicle")
    col_s = bpy.data.collections.new("Studio_Preview")
    scene.collection.children.link(col_v)
    scene.collection.children.link(col_s)
    mats = fc.create_fleet_materials()
    root, cab, chassis, wheels, cargo, attach = _common_roots(col_v)

    cargo_l, cargo_w, cargo_h = 7.60, 2.40, 2.50
    y_front, z_floor = -2.45, 1.18
    y_rear, z_top = y_front + cargo_l, z_floor + cargo_h  # +5.15, 3.68
    wheel_r = 0.50
    f_axle_y, m_axle_y, r_axle_y = -3.77, 2.02, 3.38

    fc.build_coe_cab(
        mats, cab, col_v,
        cab_w=2.38, y_rear=-2.74, y_front_nose=-4.80, z_skirt=0.86, z_roof=2.92,
        axle_y=f_axle_y, wheel_r=wheel_r, fairing_top_z=3.72, grille_slats=4,
        sun_visor=True, exhaust_stack=True, triple_steps=True, emblem_size=0.44,
    )

    bm = bmesh.new()
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.48, 0.30, 0.84, 0.11, 9.76, 0.26, mat_idx=0, bevel=0.008)
    for cy in (-3.65, -2.45, -1.00, 0.50, 2.02, 3.38, 4.35, 5.10):
        fc.add_box_tagged(bm, 0.0, cy, 0.84, 0.92, 0.11, 0.19, mat_idx=0)
    for ay in (f_axle_y, m_axle_y, r_axle_y):
        fc.add_cyl(bm, 0.0, ay, wheel_r, 0.085, 1.98, segs=12, axis="X", mat_idx=0)
    for ay in (m_axle_y, r_axle_y):
        fc.add_cyl(bm, 0.0, ay, wheel_r, 0.23, 0.28, segs=12, axis="Y", mat_idx=0)
    fc.add_cyl(bm, 0.0, -0.25, 0.56, 0.065, 6.70, segs=10, axis="Y", mat_idx=0)
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.54, (m_axle_y + r_axle_y) * 0.5, 0.66, 0.11, 2.68, 0.09, mat_idx=0, bevel=0.008)
    fc.finalize_mesh("Chassis_Frame_Rails", bm, [mats["chassis"]], parent=chassis, coll=col_v, auto_smooth_deg=38)

    bm = bmesh.new()
    # Dual aluminum fuel tanks + air brake reservoirs
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.90, -0.58, 0.72, 0.52, 1.62, 0.48, mat_idx=1, bevel=0.05, segs=3)
        for sy in (-1.08, -0.08):
            fc.add_box_tagged(bm, side * 0.90, sy, 0.72, 0.54, 0.055, 0.50, mat_idx=0)
        for gz in (0.50, 0.76):
            fc.add_box_tagged(bm, side * 1.18, -0.58, gz, 0.04, 3.60, 0.085, mat_idx=1, bevel=0.008)
        for gy in (-2.00, -0.58, 0.85):
            fc.add_box_tagged(bm, side * 1.15, gy, 0.78, 0.045, 0.06, 0.56, mat_idx=0)
        # Tandem rear mudguard canopy
        t_cy = (m_axle_y + r_axle_y) * 0.5
        fc.add_box_tagged(bm, side * 0.93, t_cy, 1.07, 0.62, 2.62, 0.042, mat_idx=0, bevel=0.01)
        fc.add_box_tagged(bm, side * 0.93, m_axle_y - 0.62, 0.82, 0.62, 0.04, 0.48, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.93, r_axle_y + 0.62, 0.82, 0.62, 0.04, 0.48, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.93, r_axle_y + 0.65, 0.44, 0.56, 0.025, 0.40, mat_idx=2)
        fc.add_box_tagged(bm, side * 1.06, f_axle_y + 0.62, 0.48, 0.36, 0.025, 0.34, mat_idx=2)
    fc.finalize_mesh("Chassis_Side_Equipment", bm, [mats["chassis"], mats["rim"], mats["rubber"]], parent=chassis, coll=col_v, auto_smooth_deg=38)
    _add_rear_bumper_and_lights(mats, chassis, col_v, width=2.46, y_rear=5.18, z_bumper=0.66, z_tail=0.88)

    # 3 axles / 10 tires (optimized radial segments to keep GLB snappy & light!)
    fc.build_single_wheel("Wheel_Front_Left", 1.07, f_axle_y, wheel_r, 0.27, +1, mats, wheels, col_v, segs_rad=20)
    fc.build_single_wheel("Wheel_Front_Right", -1.07, f_axle_y, wheel_r, 0.27, -1, mats, wheels, col_v, segs_rad=20)
    fc.build_dual_wheel("Wheel_Mid_Left", 0.92, m_axle_y, wheel_r, 0.25, 0.04, +1, mats, wheels, col_v, segs_rad=16)
    fc.build_dual_wheel("Wheel_Mid_Right", -0.92, m_axle_y, wheel_r, 0.25, 0.04, -1, mats, wheels, col_v, segs_rad=16)
    fc.build_dual_wheel("Wheel_Rear_Left", 0.92, r_axle_y, wheel_r, 0.25, 0.04, +1, mats, wheels, col_v, segs_rad=16)
    fc.build_dual_wheel("Wheel_Rear_Right", -0.92, r_axle_y, wheel_r, 0.25, 0.04, -1, mats, wheels, col_v, segs_rad=16)

    fc.build_enclosed_cargo_box(
        mats, cargo, attach, col_v,
        cargo_l=cargo_l, cargo_w=cargo_w, cargo_h=cargo_h, z_floor=z_floor, y_front=y_front,
        num_ribs=23, wordmark_w=3.20, double_lock_bars=True, num_hinges=4,
    )
    cams = fc.setup_studio_and_cameras(scene, col_s, y_min=-4.85, y_max=5.32, z_max=3.78, width_max=2.82)
    req = [
        "Truck_Root", "Cab_Group", "Chassis_Group", "Wheels_Group",
        "Wheel_Front_Left", "Wheel_Front_Right", "Wheel_Mid_Left", "Wheel_Mid_Right",
        "Wheel_Rear_Left", "Wheel_Rear_Right",
        "Cargo_Compartment_Group", "Cargo_Floor", "Cargo_Wall_Left", "Cargo_Wall_Right",
        "Cargo_Wall_Front", "Cargo_Roof", "Door_Rear_Left", "Door_Rear_Right",
        "Attachment_Points", "Cargo_Origin", "Cargo_Max", "Cargo_Center", "Cargo_Entry",
        "Rear_Door_Pivot_Left", "Rear_Door_Pivot_Right",
    ]
    return _finalize_vehicle(
        slug, scene, root, cams,
        {"x_min": -cargo_w * 0.5, "x_max": cargo_w * 0.5, "y_front": y_front, "y_rear": y_rear, "z_floor": z_floor, "z_top": z_top},
        (cargo_l, cargo_w, cargo_h), req,
    )


# =============================================================================
# 5. CONTAINER TRUCK (DEMO-F05: 40-ft HC ISO 1200 x 235 x 269 cm = 12.0 x 2.35 x 2.69 m)
# =============================================================================
def build_container_truck():
    slug = "container_truck"
    scene = fc.create_clean_scene("FleetLoad_Container_Scene")
    col_v = bpy.data.collections.new("Container_Vehicle")
    col_s = bpy.data.collections.new("Studio_Preview")
    scene.collection.children.link(col_v)
    scene.collection.children.link(col_s)
    mats = fc.create_fleet_materials()
    root, cab, chassis, wheels, cargo, attach = _common_roots(col_v)

    cargo_l, cargo_w, cargo_h = 12.00, 2.35, 2.69
    y_front, z_floor = -4.45, 1.26
    y_rear, z_top = y_front + cargo_l, z_floor + cargo_h  # +7.55, 3.95
    wheel_r = 0.50

    # Semi-tractor cab (high-roof aero semi tractor matching FleetLoad hero aesthetic!)
    tf_axle, tr_axle = -5.92, -3.10
    fc.build_coe_cab(
        mats, cab, col_v,
        cab_w=2.42, y_rear=-4.80, y_front_nose=-7.00, z_skirt=0.88, z_roof=3.26,
        axle_y=tf_axle, wheel_r=wheel_r, fairing_top_z=3.92, grille_slats=4,
        sun_visor=True, exhaust_stack=False, triple_steps=True, emblem_size=0.44,
    )

    # Tractor frame + fifth-wheel + skeletal 40-ft trailer chassis + landing gear
    bm = bmesh.new()
    # Tractor rails
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.44, -4.60, 0.84, 0.10, 4.42, 0.24, mat_idx=0, bevel=0.008)
    # Fifth-wheel coupler saddle under container front
    fc.add_cyl(bm, 0.0, tr_axle - 0.15, 1.06, 0.48, 0.12, segs=16, axis="Z", mat_idx=0)
    # Trailer skeletal main I-beam rails running full 40-ft container length
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.52, 1.55, 1.04, 0.11, 12.10, 0.26, mat_idx=0, bevel=0.008)
    for cy in (-4.40, -2.50, -0.50, 1.50, 3.30, 4.60, 5.90, 7.50):
        fc.add_box_tagged(bm, 0.0, cy, 1.04, 2.28 if cy in (-4.40, 7.50) else 0.96, 0.14, 0.18, mat_idx=0)
    # Tractor axles + tri-axle trailer axles
    for ay in (tf_axle, tr_axle, 3.30, 4.62, 5.94):
        fc.add_cyl(bm, 0.0, ay, wheel_r, 0.082, 1.98, segs=10, axis="X", mat_idx=0)
    fc.add_cyl(bm, 0.0, tr_axle, wheel_r, 0.22, 0.28, segs=10, axis="Y", mat_idx=0)
    fc.add_cyl(bm, 0.0, -4.55, 0.56, 0.062, 2.80, segs=8, axis="Y", mat_idx=0)
    # Retractable front trailer landing gear legs
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.86, -1.65, 0.68, 0.11, 0.11, 0.88, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.86, -1.65, 0.24, 0.24, 0.22, 0.04, mat_idx=0)
    fc.add_cyl(bm, 0.0, -1.65, 0.82, 0.032, 1.72, segs=8, axis="X", mat_idx=0)
    fc.finalize_mesh("Chassis_Frame_Rails", bm, [mats["chassis"]], parent=chassis, coll=col_v, auto_smooth_deg=38)

    bm = bmesh.new()
    # Tractor aluminum side fuel tanks + deck catwalk
    for side in (-1, 1):
        fc.add_box_tagged(bm, side * 0.90, -4.48, 0.72, 0.50, 1.15, 0.46, mat_idx=1, bevel=0.05, segs=2)
        for sy in (-4.82, -4.14):
            fc.add_box_tagged(bm, side * 0.90, sy, 0.72, 0.52, 0.05, 0.48, mat_idx=0)
        # Tractor rear mudguards
        fc.add_box_tagged(bm, side * 0.92, tr_axle, 1.04, 0.58, 1.18, 0.04, mat_idx=0)
        # Trailer side underrun cyclist guards (between landing gear and tri-axle)
        for gz in (0.54, 0.78):
            fc.add_box_tagged(bm, side * 1.14, 0.82, gz, 0.04, 3.30, 0.085, mat_idx=1, bevel=0.008)
        for gy in (-0.65, 0.82, 2.28):
            fc.add_box_tagged(bm, side * 1.11, gy, 0.80, 0.045, 0.06, 0.58, mat_idx=0)
        # Tri-axle trailer fender canopy + mudflaps
        fc.add_box_tagged(bm, side * 0.92, 4.62, 1.08, 0.60, 3.88, 0.042, mat_idx=0)
        fc.add_box_tagged(bm, side * 0.92, 6.58, 0.48, 0.56, 0.025, 0.42, mat_idx=2)
        fc.add_box_tagged(bm, side * 1.05, tf_axle + 0.60, 0.48, 0.34, 0.025, 0.34, mat_idx=2)
    fc.finalize_mesh("Chassis_Side_Equipment", bm, [mats["chassis"], mats["rim"], mats["rubber"]], parent=chassis, coll=col_v, auto_smooth_deg=38)
    _add_rear_bumper_and_lights(mats, chassis, col_v, width=2.42, y_rear=7.58, z_bumper=0.68, z_tail=0.92)

    # 5 axles / 18 tires (streamlined segments to keep total triangles right in 24k–30k target!)
    fc.build_single_wheel("Wheel_Tractor_Front_Left", 1.07, tf_axle, wheel_r, 0.27, +1, mats, wheels, col_v, segs_rad=18, detail=True)
    fc.build_single_wheel("Wheel_Tractor_Front_Right", -1.07, tf_axle, wheel_r, 0.27, -1, mats, wheels, col_v, segs_rad=18, detail=True)
    fc.build_dual_wheel("Wheel_Tractor_Rear_Left", 0.92, tr_axle, wheel_r, 0.24, 0.04, +1, mats, wheels, col_v, segs_rad=16, detail=True)
    fc.build_dual_wheel("Wheel_Tractor_Rear_Right", -0.92, tr_axle, wheel_r, 0.24, 0.04, -1, mats, wheels, col_v, segs_rad=16, detail=True)
    for idx_a, ay in enumerate((3.30, 4.62, 5.94), start=1):
        fc.build_dual_wheel(f"Wheel_Trailer_Axle{idx_a}_Left", 0.92, ay, wheel_r, 0.24, 0.04, +1, mats, wheels, col_v, segs_rad=14, detail=False)
        fc.build_dual_wheel(f"Wheel_Trailer_Axle{idx_a}_Right", -0.92, ay, wheel_r, 0.24, 0.04, -1, mats, wheels, col_v, segs_rad=14, detail=False)

    # Corrugated 40-ft HC ISO red container
    fc.build_enclosed_cargo_box(
        mats, cargo, attach, col_v,
        cargo_l=cargo_l, cargo_w=cargo_w, cargo_h=cargo_h, z_floor=z_floor, y_front=y_front,
        num_ribs=34, wordmark_w=3.60, double_lock_bars=True, num_hinges=4, iso_container=True,
    )
    cams = fc.setup_studio_and_cameras(scene, col_s, y_min=-7.20, y_max=7.78, z_max=4.04, width_max=2.84)
    req = [
        "Truck_Root", "Cab_Group", "Chassis_Group", "Wheels_Group",
        "Wheel_Tractor_Front_Left", "Wheel_Tractor_Front_Right",
        "Wheel_Tractor_Rear_Left", "Wheel_Tractor_Rear_Right",
        "Wheel_Trailer_Axle1_Left", "Wheel_Trailer_Axle1_Right",
        "Wheel_Trailer_Axle2_Left", "Wheel_Trailer_Axle2_Right",
        "Wheel_Trailer_Axle3_Left", "Wheel_Trailer_Axle3_Right",
        "Cargo_Compartment_Group", "Cargo_Floor", "Cargo_Wall_Left", "Cargo_Wall_Right",
        "Cargo_Wall_Front", "Cargo_Roof", "Door_Rear_Left", "Door_Rear_Right",
        "Attachment_Points", "Cargo_Origin", "Cargo_Max", "Cargo_Center", "Cargo_Entry",
        "Rear_Door_Pivot_Left", "Rear_Door_Pivot_Right",
    ]
    return _finalize_vehicle(
        slug, scene, root, cams,
        {"x_min": -cargo_w * 0.5, "x_max": cargo_w * 0.5, "y_front": y_front, "y_rear": y_rear, "z_floor": z_floor, "z_top": z_top},
        (cargo_l, cargo_w, cargo_h), req,
    )
