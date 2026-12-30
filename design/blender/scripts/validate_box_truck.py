"""
FleetLoad Phase 2.3.1 — GLB Re-import & Binary Structure Validator
Inspects exported assets/models/trucks/box_truck.glb directly (glTF JSON chunk)
AND re-imports it into a fresh Blender scene to measure actual runtime stats.
"""

import json
import os
import re
import struct
import bpy
from mathutils import Vector

GLB_PATH = r"c:\Users\User\Documents\Fleetload\assets\models\trucks\box_truck.glb"
REPORT_OUT = r"c:\Users\User\Documents\Fleetload\design\asset-specs\box_truck_validation.json"

REQUIRED_NODES = [
    "Truck_Root",
    "Cab_Group",
    "Chassis_Group",
    "Wheels_Group",
    "Wheel_Front_Left",
    "Wheel_Front_Right",
    "Wheel_Rear_Left",
    "Wheel_Rear_Right",
    "Cargo_Compartment_Group",
    "Cargo_Floor",
    "Cargo_Wall_Left",
    "Cargo_Wall_Right",
    "Cargo_Wall_Front",
    "Cargo_Roof",
    "Door_Rear_Left",
    "Door_Rear_Right",
    "Attachment_Points",
    "Cargo_Origin",
    "Cargo_Max",
    "Cargo_Center",
    "Cargo_Entry",
    "Rear_Door_Pivot_Left",
    "Rear_Door_Pivot_Right",
]

GENERIC_RE = re.compile(r"^(Cube|Mesh|Object|Empty|Plane|Sphere|Cylinder)(\.\d+)?$")


def read_glb_json(path):
    with open(path, "rb") as f:
        magic, version, length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67, f"Invalid GLB magic: {hex(magic)}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        assert chunk_type == 0x4E4F534A, "First chunk is not JSON"
        data = f.read(chunk_len)
        return json.loads(data.decode("utf-8")), version, length


def b_to_gltf(v):
    # Blender Z-up (x, y, z) -> glTF Y-up (x, z, -y)
    return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]


def validate():
    assert os.path.exists(GLB_PATH), f"GLB missing: {GLB_PATH}"
    gltf_json, gltf_ver, glb_len = read_glb_json(GLB_PATH)

    raw_nodes = [n.get("name", "") for n in gltf_json.get("nodes", [])]
    raw_mats = [m.get("name", "") for m in gltf_json.get("materials", [])]
    raw_anims = [a.get("name", "") for a in gltf_json.get("animations", [])]

    missing_nodes = [n for n in REQUIRED_NODES if n not in raw_nodes]
    generic_nodes = [n for n in raw_nodes if GENERIC_RE.match(n)]
    has_draco = "KHR_draco_mesh_compression" in gltf_json.get("extensionsRequired", [])
    has_meshopt = "EXT_meshopt_compression" in gltf_json.get("extensionsRequired", [])

    # Build parent lookup & world matrix map directly from glTF JSON nodes (verify exact exported coords!)
    nodes_raw = gltf_json.get("nodes", [])
    children_map = {}
    for idx, n in enumerate(nodes_raw):
        for ch in n.get("children", []):
            children_map[ch] = idx

    def node_local_pos(idx):
        n = nodes_raw[idx]
        if "translation" in n:
            return Vector(n["translation"])
        if "matrix" in n:
            return Vector((n["matrix"][12], n["matrix"][13], n["matrix"][14]))
        return Vector((0.0, 0.0, 0.0))

    def node_world_pos_gltf(name):
        idx = next(i for i, n in enumerate(nodes_raw) if n.get("name") == name)
        acc = node_local_pos(idx)
        cur = idx
        while cur in children_map:
            cur = children_map[cur]
            acc += node_local_pos(cur)
        return [round(acc.x, 4), round(acc.y, 4), round(acc.z, 4)]

    attach_gltf = {
        k: node_world_pos_gltf(k)
        for k in (
            "Cargo_Origin", "Cargo_Max", "Cargo_Center", "Cargo_Entry",
            "Rear_Door_Pivot_Left", "Rear_Door_Pivot_Right",
            "Wheel_Front_Left", "Wheel_Front_Right", "Wheel_Rear_Left", "Wheel_Rear_Right",
        )
    }

    # Re-import into a fresh temporary scene (preserve active production scene!)
    orig_scene = bpy.context.window.scene
    val_scene = bpy.data.scenes.new("FleetLoad_Validation_Tmp")
    bpy.context.window.scene = val_scene
    try:
        bpy.ops.import_scene.gltf(filepath=GLB_PATH)
        meshes = [o for o in val_scene.objects if o.type == "MESH"]
        total_tris = 0
        total_verts = 0
        used_mats = set()

        min_b = Vector((1e9, 1e9, 1e9))
        max_b = Vector((-1e9, -1e9, -1e9))
        intruding_verts = []

        # Usable interior region in Blender coords (strictly inset by 0.002 m tolerance)
        eps = 0.002
        ux_min, ux_max = -0.95 + eps, 0.95 - eps
        uy_min, uy_max = -1.24 + eps, 3.06 - eps
        uz_min, uz_max = 0.92 + eps, 2.87 - eps

        for o in meshes:
            me = o.data
            me.calc_loop_triangles()
            total_tris += len(me.loop_triangles)
            total_verts += len(me.vertices)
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
                if (ux_min < wp.x < ux_max) and (uy_min < wp.y < uy_max) and (uz_min < wp.z < uz_max):
                    intruding_verts.append((o.name, [round(wp.x, 4), round(wp.y, 4), round(wp.z, 4)]))

        dims_b = max_b - min_b
        # glTF extents: X=width, Y=height, Z=length
        min_g = b_to_gltf((min_b.x, max_b.y, min_b.z))
        max_g = b_to_gltf((max_b.x, min_b.y, max_b.z))

        c_orig = Vector(attach_gltf["Cargo_Origin"])
        c_max = Vector(attach_gltf["Cargo_Max"])
        cargo_ext = c_max - c_orig

        result = {
            "glb_path": GLB_PATH,
            "glb_version": gltf_ver,
            "file_size_bytes": glb_len,
            "total_nodes": len(raw_nodes),
            "missing_required_nodes": missing_nodes,
            "generic_node_names": generic_nodes,
            "extensions_required": gltf_json.get("extensionsRequired", []),
            "has_draco_or_meshopt": has_draco or has_meshopt,
            "gltf_materials": raw_mats,
            "gltf_material_count": len(raw_mats),
            "reimported_mesh_count": len(meshes),
            "reimported_material_count": len(used_mats),
            "reimported_vertex_count": total_verts,
            "reimported_triangle_count": total_tris,
            "animation_clips": raw_anims,
            "bbox_blender_min": [round(min_b.x, 4), round(min_b.y, 4), round(min_b.z, 4)],
            "bbox_blender_max": [round(max_b.x, 4), round(max_b.y, 4), round(max_b.z, 4)],
            "bbox_gltf_min": min_g,
            "bbox_gltf_max": max_g,
            "vehicle_dimensions_m": {
                "length": round(dims_b.y, 3),
                "width_with_mirrors": round(dims_b.x, 3),
                "height": round(dims_b.z, 3),
            },
            "cargo_bounds_gltf": {
                "min": attach_gltf["Cargo_Origin"],
                "max": attach_gltf["Cargo_Max"],
                "measured_width_x": round(abs(cargo_ext.x), 4),
                "measured_height_y": round(abs(cargo_ext.y), 4),
                "measured_length_z": round(abs(cargo_ext.z), 4),
            },
            "attachment_nodes_gltf": attach_gltf,
            "interior_intruding_vertex_count": len(intruding_verts),
            "interior_intrusion_samples": intruding_verts[:5],
            "reimport_ok": (
                len(missing_nodes) == 0
                and len(generic_nodes) == 0
                and len(intruding_verts) == 0
                and not (has_draco or has_meshopt)
                and abs(abs(cargo_ext.x) - 1.90) < 0.005
                and abs(abs(cargo_ext.y) - 1.95) < 0.005
                and abs(abs(cargo_ext.z) - 4.30) < 0.005
                and abs(min_b.z) < 0.015
            ),
        }
    finally:
        bpy.context.window.scene = orig_scene
        for o in list(val_scene.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.scenes.remove(val_scene)

    with open(REPORT_OUT, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    validate()
