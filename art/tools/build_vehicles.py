"""Build 9 detailed, original, copyright-free Berlin vehicle models with Blender 4/5.

Includes:
- 6 classic Berlin vehicles (Spree 3 Kompakt, Havel GT Limousine, Berliner Taxi,
  Kiez-Transporter, Pankow RS Sportcoupé, Streifenwagen Berlin)
- Grunewald X5 SUV (luxury Berlin SUV)
- Berliner Bau-LKW (orange construction dump truck with amber beacon)
- U6 SEV Doppeldecker-Bus (iconic yellow Berlin transit bus with glowing "U6 SEV" LED display)

Coordinate convention: Blender +Y forward, +Z up (1 unit = 1 meter).
Native glTF export maps this cleanly to Godot -Z forward, +Y up.
"""
import bpy
import bmesh
import json
import math
import pathlib
import sys
from mathutils import Matrix, Vector

BASE = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from gltf_utils import clear_scene, export_glb, make_pbr_material, set_smooth_with_angle

OUT_DIR = BASE / "assets/vehicles"
BLEND_DIR = BASE / "art/generated/vehicles"
TEX_DIR = BASE / "assets/textures"
OUT_DIR.mkdir(parents=True, exist_ok=True)
BLEND_DIR.mkdir(parents=True, exist_ok=True)


VEHICLE_SPECS = [
    {
        "id": "spree_compact",
        "name": "Spree 3 Kompakt",
        "paint": (0.14, 0.34, 0.56),
        "trim": (0.07, 0.08, 0.09),
        "length": 4.18,
        "width": 1.80,
        "wheel_r": 0.33,
        "wheel_w": 0.21,
        "wheelbase_f": 1.32,
        "wheelbase_r": -1.26,
        "profile_body": [
            (-2.06, 0.30, 0.90), (-1.94, 0.96, 0.86), (-1.20, 0.98, 0.90),
            (0.95, 0.97, 0.90), (1.88, 0.86, 0.86), (2.09, 0.62, 0.82),
            (2.06, 0.28, 0.86),
        ],
        "cabin": [(-1.55, 0.95, 0.78), (-1.28, 1.48, 0.66), (0.35, 1.50, 0.68), (0.98, 0.96, 0.80)],
        "taxi": False, "patrol": False, "spoiler": False,
        "max_speed": 26.0, "accel": 10.5, "handling": 1.65, "mass": 1220,
    },
    {
        "id": "havel_sedan",
        "name": "Havel GT Limousine",
        "paint": (0.18, 0.20, 0.23),
        "trim": (0.06, 0.06, 0.07),
        "length": 4.68,
        "width": 1.86,
        "wheel_r": 0.35,
        "wheel_w": 0.23,
        "wheelbase_f": 1.48,
        "wheelbase_r": -1.38,
        "profile_body": [
            (-2.32, 0.30, 0.90), (-2.26, 0.98, 0.86), (-1.50, 1.00, 0.92),
            (1.10, 0.98, 0.92), (2.18, 0.84, 0.86), (2.34, 0.58, 0.82),
            (2.28, 0.28, 0.88),
        ],
        "cabin": [(-1.42, 0.97, 0.80), (-0.98, 1.48, 0.67), (0.42, 1.50, 0.69), (1.06, 0.97, 0.81)],
        "taxi": False, "patrol": False, "spoiler": False,
        "max_speed": 31.0, "accel": 12.0, "handling": 1.50, "mass": 1480,
    },
    {
        "id": "havel_taxi",
        "name": "Berliner Taxi",
        "paint": (0.86, 0.80, 0.66),
        "trim": (0.08, 0.08, 0.09),
        "length": 4.68,
        "width": 1.86,
        "wheel_r": 0.35,
        "wheel_w": 0.23,
        "wheelbase_f": 1.48,
        "wheelbase_r": -1.38,
        "profile_body": [
            (-2.32, 0.30, 0.90), (-2.26, 0.98, 0.86), (-1.50, 1.00, 0.92),
            (1.10, 0.98, 0.92), (2.18, 0.84, 0.86), (2.34, 0.58, 0.82),
            (2.28, 0.28, 0.88),
        ],
        "cabin": [(-1.42, 0.97, 0.80), (-0.98, 1.48, 0.67), (0.42, 1.50, 0.69), (1.06, 0.97, 0.81)],
        "taxi": True, "patrol": False, "spoiler": False,
        "max_speed": 29.0, "accel": 11.2, "handling": 1.55, "mass": 1500,
    },
    {
        "id": "kiez_van",
        "name": "Kiez-Transporter",
        "paint": (0.87, 0.88, 0.89),
        "trim": (0.10, 0.11, 0.12),
        "length": 5.05,
        "width": 1.98,
        "wheel_r": 0.37,
        "wheel_w": 0.24,
        "wheelbase_f": 1.62,
        "wheelbase_r": -1.48,
        "profile_body": [
            (-2.50, 0.34, 0.98), (-2.48, 1.15, 0.96), (-1.50, 1.16, 0.98),
            (1.30, 1.15, 0.98), (2.30, 1.02, 0.92), (2.52, 0.66, 0.90),
            (2.48, 0.32, 0.94),
        ],
        "cabin": [(-2.46, 1.14, 0.96), (-2.38, 2.08, 0.88), (1.18, 2.08, 0.88), (1.88, 1.12, 0.92)],
        "taxi": False, "patrol": False, "spoiler": False,
        "max_speed": 23.0, "accel": 8.0, "handling": 1.25, "mass": 2150,
    },
    {
        "id": "pankow_coupe",
        "name": "Pankow RS Sportcoupé",
        "paint": (0.68, 0.08, 0.10),
        "trim": (0.05, 0.05, 0.06),
        "length": 4.46,
        "width": 1.92,
        "wheel_r": 0.35,
        "wheel_w": 0.25,
        "wheelbase_f": 1.42,
        "wheelbase_r": -1.34,
        "profile_body": [
            (-2.22, 0.24, 0.92), (-2.16, 0.90, 0.88), (-1.20, 0.94, 0.95),
            (1.05, 0.90, 0.95), (2.06, 0.72, 0.86), (2.23, 0.48, 0.82),
            (2.18, 0.22, 0.88),
        ],
        "cabin": [(-1.52, 0.89, 0.80), (-0.85, 1.32, 0.66), (0.30, 1.33, 0.67), (1.02, 0.88, 0.80)],
        "taxi": False, "patrol": False, "spoiler": True,
        "max_speed": 39.0, "accel": 16.0, "handling": 1.82, "mass": 1340,
    },
    {
        "id": "berlin_patrol",
        "name": "Streifenwagen Berlin",
        "paint": (0.76, 0.79, 0.83),
        "trim": (0.06, 0.18, 0.48),
        "length": 4.72,
        "width": 1.88,
        "wheel_r": 0.35,
        "wheel_w": 0.23,
        "wheelbase_f": 1.50,
        "wheelbase_r": -1.40,
        "profile_body": [
            (-2.34, 0.30, 0.90), (-2.28, 0.98, 0.86), (-1.50, 1.00, 0.92),
            (1.12, 0.98, 0.92), (2.20, 0.84, 0.86), (2.36, 0.58, 0.82),
            (2.30, 0.28, 0.88),
        ],
        "cabin": [(-1.44, 0.97, 0.80), (-0.98, 1.49, 0.67), (0.44, 1.51, 0.69), (1.08, 0.97, 0.81)],
        "taxi": False, "patrol": True, "spoiler": False,
        "max_speed": 35.0, "accel": 14.5, "handling": 1.68, "mass": 1560,
    },
    {
        "id": "grunewald_suv",
        "name": "Grunewald X5 SUV",
        "paint": (0.11, 0.13, 0.16),
        "trim": (0.06, 0.06, 0.07),
        "length": 4.88,
        "width": 2.02,
        "wheel_r": 0.41,
        "wheel_w": 0.27,
        "wheelbase_f": 1.54,
        "wheelbase_r": -1.44,
        "profile_body": [
            (-2.40, 0.38, 0.95), (-2.34, 1.18, 0.92), (-1.30, 1.20, 0.96),
            (1.15, 1.18, 0.96), (2.24, 1.06, 0.90), (2.42, 0.72, 0.88),
            (2.36, 0.38, 0.92),
        ],
        "cabin": [(-2.15, 1.16, 0.86), (-1.82, 1.82, 0.75), (0.58, 1.84, 0.76), (1.18, 1.16, 0.86)],
        "taxi": False, "patrol": False, "spoiler": False, "suv": True,
        "max_speed": 33.5, "accel": 13.0, "handling": 1.48, "mass": 2180,
    },
    {
        "id": "bau_kipper",
        "name": "Berliner Bau-LKW",
        "paint": (0.86, 0.36, 0.06),
        "trim": (0.12, 0.13, 0.14),
        "length": 6.40,
        "width": 2.26,
        "wheel_r": 0.46,
        "wheel_w": 0.30,
        "wheelbase_f": 1.98,
        "wheelbase_r": -1.85,
        "custom_builder": "bau_kipper",
        "taxi": False, "patrol": False, "spoiler": False,
        "max_speed": 22.0, "accel": 7.2, "handling": 1.15, "mass": 5200,
    },
    {
        "id": "berlin_bus_u6",
        "name": "U6 SEV Linienbus",
        "paint": (0.94, 0.74, 0.08),
        "trim": (0.11, 0.12, 0.13),
        "length": 11.40,
        "width": 2.52,
        "wheel_r": 0.50,
        "wheel_w": 0.32,
        "wheelbase_f": 3.45,
        "wheelbase_r": -3.15,
        "custom_builder": "u6_bus",
        "taxi": False, "patrol": False, "spoiler": False,
        "max_speed": 21.5, "accel": 6.6, "handling": 1.05, "mass": 12800,
    },
]


def add_lofted_shell(name, profile_pts, width, mat, bevel=0.045, parent=None):
    bm = bmesh.new()
    half_w = width * 0.5
    left_verts = []
    right_verts = []
    for y, z, wf in profile_pts:
        x = half_w * wf
        left_verts.append(bm.verts.new((-x, y, z)))
        right_verts.append(bm.verts.new((x, y, z)))
    bm.verts.ensure_lookup_table()
    n = len(profile_pts)
    bm.faces.new(list(reversed(left_verts)))
    bm.faces.new(right_verts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([left_verts[i], left_verts[j], right_verts[j], right_verts[i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    set_smooth_with_angle(obj, 38.0)
    if parent:
        obj.parent = parent
    return obj


def add_box(name, loc, dim, mat, bevel=0.02, parent=None, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(dim), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(dim) * 0.35), segments=2, affect="EDGES", clamp_overlap=True)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    set_smooth_with_angle(obj, 35.0)
    if parent:
        obj.parent = parent
    return obj


def add_uv_quad(name, corners, mat, parent=None):
    """Add a single UV-mapped textured quad (e.g. U6 SEV LED display board)."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(corners, [], [(0, 1, 2, 3)])
    uv_layer = mesh.uv_layers.new(name="UVMap")
    uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
    for loop_idx, uv in zip(mesh.polygons[0].loop_indices, uvs):
        uv_layer.data[loop_idx].uv = uv
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj


def join_children_to_single_mesh(parent_obj, merged_name, skip_names=()):
    to_join = [
        o for o in list(bpy.context.scene.objects)
        if o.type == "MESH" and o.parent == parent_obj and o.name not in skip_names
    ]
    if len(to_join) <= 1:
        return to_join[0] if to_join else None
    bpy.ops.object.select_all(action="DESELECT")
    for o in to_join:
        o.select_set(True)
    bpy.context.view_layer.objects.active = to_join[0]
    bpy.ops.object.join()
    merged = bpy.context.view_layer.objects.active
    merged.name = merged_name
    return merged


def build_wheel(name, radius, width, tire_mat, rim_mat, hub_mat, parent):
    wheel_root = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(wheel_root)
    wheel_root.parent = parent

    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=18,
        radius1=radius, radius2=radius, depth=width,
        matrix=Matrix.Rotation(math.pi / 2.0, 4, "Y"),
    )
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.028, segments=1, affect="EDGES", clamp_overlap=True)
    tire_mesh = bpy.data.meshes.new(name + "_Tire")
    bm.to_mesh(tire_mesh)
    bm.free()
    tire_obj = bpy.data.objects.new(name + "_Tire", tire_mesh)
    tire_obj.data.materials.append(tire_mat)
    bpy.context.collection.objects.link(tire_obj)
    tire_obj.parent = wheel_root
    set_smooth_with_angle(tire_obj, 42.0)

    bm2 = bmesh.new()
    bmesh.ops.create_cone(
        bm2, cap_ends=True, cap_tris=False, segments=16,
        radius1=radius * 0.64, radius2=radius * 0.64, depth=width * 1.03,
        matrix=Matrix.Rotation(math.pi / 2.0, 4, "Y"),
    )
    rim_mesh = bpy.data.meshes.new(name + "_Rim")
    bm2.to_mesh(rim_mesh)
    bm2.free()
    rim_obj = bpy.data.objects.new(name + "_Rim", rim_mesh)
    rim_obj.data.materials.append(rim_mat)
    bpy.context.collection.objects.link(rim_obj)
    rim_obj.parent = wheel_root
    set_smooth_with_angle(rim_obj, 35.0)

    for i in range(5):
        ang = i * (2.0 * math.pi / 5.0)
        sy = math.cos(ang) * radius * 0.30
        sz = math.sin(ang) * radius * 0.30
        add_box(
            f"{name}_Spoke{i}", (0.0, sy, sz), (width * 1.06, radius * 0.56, 0.045),
            hub_mat, bevel=0.008, parent=wheel_root, rot=(ang, 0.0, 0.0),
        )
    join_children_to_single_mesh(wheel_root, name + "_Mesh")
    return wheel_root


def build_u6_bus_body(spec, body_grp, mats):
    """Builds the iconic yellow Berlin double-decker U6 SEV bus (100% original, copyright-free)."""
    w = spec["width"]
    L = spec["length"]
    half_len = L * 0.5
    m_paint, m_trim, m_glass, m_chrome, m_head, m_tail, m_plate, m_plate_blue = (
        mats["paint"], mats["trim"], mats["glass"], mats["chrome"],
        mats["head"], mats["tail"], mats["plate"], mats["plate_blue"]
    )
    m_led = make_pbr_material(
        "U6SEVDisplay", (1.0, 0.85, 0.4), roughness=0.25,
        emission=(1.0, 0.72, 0.14), emission_strength=2.2,
        texture_path=TEX_DIR / "u6_sev_display.png", double_sided=True,
    )
    # Link texture to Emission Color as well so LED text glows crisply at night!
    nt = m_led.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex_node = next((n for n in nt.nodes if n.type == "TEX_IMAGE"), None)
    if tex_node and "Emission Color" in bsdf.inputs:
        nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Emission Color"])

    m_purple = make_pbr_material("U6Accent", (0.42, 0.22, 0.58), roughness=0.35)

    # Dark lower bumper/skirt band
    add_box("BusSkirt", (0.0, 0.0, 0.56), (w * 0.99, L - 0.10, 0.44), m_trim, bevel=0.04, parent=body_grp)
    # Lower deck yellow body
    add_box("BusLowerDeck", (0.0, 0.0, 1.32), (w, L - 0.06, 1.12), m_paint, bevel=0.06, parent=body_grp)
    # Lower deck tinted window ribbon
    add_box("BusLowerGlass", (0.0, 0.12, 1.62), (w + 0.03, L - 0.55, 0.78), m_glass, bevel=0.02, parent=body_grp)
    # Mid-deck belt (yellow + subtle U6 violet stripe)
    add_box("BusMidBelt", (0.0, 0.0, 2.22), (w, L - 0.08, 0.48), m_paint, bevel=0.04, parent=body_grp)
    add_box("BusU6Stripe", (0.0, 0.0, 2.20), (w + 0.03, L - 0.28, 0.12), m_purple, bevel=0.01, parent=body_grp)
    # Upper deck panoramic windows
    add_box("BusUpperGlass", (0.0, 0.06, 2.86), (w * 0.98 + 0.03, L - 0.42, 0.84), m_glass, bevel=0.02, parent=body_grp)
    # Upper deck yellow roof cap + white/gray HVAC pods
    add_box("BusRoof", (0.0, 0.0, 3.44), (w * 0.96, L - 0.16, 0.34), m_paint, bevel=0.08, parent=body_grp)
    add_box("BusHVAC_1", (0.0, 1.4, 3.68), (1.55, 2.20, 0.20), m_trim, bevel=0.03, parent=body_grp)
    add_box("BusHVAC_2", (0.0, -2.1, 3.68), (1.55, 2.40, 0.20), m_trim, bevel=0.03, parent=body_grp)

    # Vertical black window pillars along sides
    for py in (-4.4, -2.6, -0.8, 1.0, 2.8, 4.5):
        for sx in (-1.0, 1.0):
            add_box(f"Pillar_{sx}_{py}", (sx * (w * 0.505), py, 2.22), (0.04, 0.14, 2.25), m_trim, bevel=0.006, parent=body_grp)

    # Front windshield + glowing U6 SEV LED board above lower windshield & side!
    add_box("FrontGlassLow", (0.0, half_len - 0.02, 1.56), (w * 0.90, 0.08, 1.15), m_glass, bevel=0.015, parent=body_grp)
    add_box("FrontGlassHigh", (0.0, half_len - 0.04, 2.86), (w * 0.88, 0.08, 0.82), m_glass, bevel=0.015, parent=body_grp)
    add_box("FrontDisplayFrame", (0.0, half_len + 0.01, 2.28), (1.96, 0.06, 0.46), m_trim, bevel=0.01, parent=body_grp)
    add_uv_quad(
        "U6_LED_Front",
        [(-0.92, half_len + 0.055, 2.08), (0.92, half_len + 0.055, 2.08),
         (0.92, half_len + 0.055, 2.48), (-0.92, half_len + 0.055, 2.48)],
        m_led, parent=body_grp,
    )
    # Right-side (curbside) glowing U6 SEV destination board
    add_uv_quad(
        "U6_LED_SideR",
        [(w * 0.525, 1.85, 2.06), (w * 0.525, 3.45, 2.06),
         (w * 0.525, 3.45, 2.40), (w * 0.525, 1.85, 2.40)],
        m_led, parent=body_grp,
    )
    # Left-side U6 SEV board
    add_uv_quad(
        "U6_LED_SideL",
        [(-w * 0.525, 3.45, 2.06), (-w * 0.525, 1.85, 2.06),
         (-w * 0.525, 1.85, 2.40), (-w * 0.525, 3.45, 2.40)],
        m_led, parent=body_grp,
    )

    # Side mirrors (long bus arms)
    for sx, side in ((-1.0, "L"), (1.0, "R")):
        add_box(f"BusMirrorArm_{side}", (sx * (w * 0.56), half_len - 0.10, 2.05), (0.34, 0.06, 0.06), m_trim, bevel=0.01, parent=body_grp)
        add_box(f"BusMirror_{side}", (sx * (w * 0.62), half_len + 0.05, 1.85), (0.10, 0.14, 0.42), m_trim, bevel=0.015, parent=body_grp)

    # License plates
    for tag, py in (("Front", half_len + 0.05), ("Rear", -half_len - 0.05)):
        add_box(f"Plate_{tag}", (0.0, py, 0.56), (0.52, 0.02, 0.12), m_plate, bevel=0.003, parent=body_grp)
        add_box(f"PlateEU_{tag}", (-0.22, py + (0.008 if tag == "Front" else -0.008), 0.56), (0.06, 0.015, 0.11), m_plate_blue, bevel=0.002, parent=body_grp)

    # Headlights & Taillights
    head_grp = bpy.data.objects.new("Headlights", None)
    bpy.context.collection.objects.link(head_grp)
    head_grp.parent = body_grp
    tail_grp = bpy.data.objects.new("Brakelights", None)
    bpy.context.collection.objects.link(tail_grp)
    tail_grp.parent = body_grp
    for sx, side in ((-1.0, "L"), (1.0, "R")):
        add_box(f"Headlamp_{side}", (sx * w * 0.37, half_len - 0.01, 0.78), (0.38, 0.10, 0.18), m_head, bevel=0.02, parent=head_grp)
        add_box(f"Taillamp_{side}", (sx * w * 0.39, -half_len + 0.01, 0.92), (0.24, 0.09, 0.48), m_tail, bevel=0.02, parent=tail_grp)

    # Hinged entrance door on driver side for animation compatibility
    door_pivot = bpy.data.objects.new("Door_L", None)
    door_pivot.location = (-w * 0.50, half_len - 1.25, 1.22)
    bpy.context.collection.objects.link(door_pivot)
    door_pivot.parent = body_grp
    add_box("DoorPanel_L", (0.0, -0.50, 0.0), (0.07, 1.00, 1.85), m_glass, bevel=0.015, parent=door_pivot)

    join_children_to_single_mesh(body_grp, "ChassisMerged")
    join_children_to_single_mesh(head_grp, "HeadlightsMerged")
    join_children_to_single_mesh(tail_grp, "BrakelightsMerged")


def build_bau_kipper_body(spec, body_grp, mats):
    """Builds an orange Berlin construction dump truck with hazard stripes & amber strobe."""
    w = spec["width"]
    L = spec["length"]
    half_len = L * 0.5
    m_paint, m_trim, m_glass, m_chrome, m_head, m_tail = (
        mats["paint"], mats["trim"], mats["glass"], mats["chrome"], mats["head"], mats["tail"]
    )
    m_steel = make_pbr_material("BedSteel", (0.34, 0.36, 0.38), metallic=0.65, roughness=0.48)
    m_sand = make_pbr_material("GravelLoad", (0.52, 0.46, 0.36), roughness=0.95)
    m_amber = make_pbr_material("AmberBeacon", (1.0, 0.62, 0.04), roughness=0.15, emission=(1.0, 0.58, 0.04), emission_strength=4.5)
    m_hazard = make_pbr_material("TruckHazard", (0.9, 0.2, 0.15), roughness=0.45, texture_path=TEX_DIR / "hazard_stripes.png")

    # Heavy chassis frame
    add_box("ChassisFrame", (0.0, 0.0, 0.66), (w * 0.88, L - 0.15, 0.36), m_trim, bevel=0.03, parent=body_grp)
    # Forward cab
    add_box("CabLower", (0.0, 1.95, 1.38), (w * 0.96, 2.05, 1.12), m_paint, bevel=0.06, parent=body_grp)
    add_box("CabUpper", (0.0, 1.88, 2.22), (w * 0.92, 1.90, 0.78), m_paint, bevel=0.05, parent=body_grp)
    add_box("CabGlass", (0.0, 2.02, 2.18), (w * 0.94, 1.68, 0.62), m_glass, bevel=0.02, parent=body_grp)
    add_box("CabGrille", (0.0, half_len - 0.12, 1.24), (w * 0.72, 0.12, 0.62), m_trim, bevel=0.02, parent=body_grp)
    add_box("HazardBumper", (0.0, half_len - 0.04, 0.62), (w * 0.96, 0.22, 0.26), m_hazard, bevel=0.02, parent=body_grp)
    # Rear steel dump bed + gravel load
    add_box("DumpBed", (0.0, -1.08, 1.50), (w * 0.98, 3.85, 1.15), m_steel, bevel=0.04, parent=body_grp)
    add_box("Gravel", (0.0, -1.08, 2.08), (w * 0.84, 3.45, 0.32), m_sand, bevel=0.08, parent=body_grp)
    # Amber roof beacons
    add_box("Lightbar_Blue", (-0.55, 2.15, 2.70), (0.22, 0.22, 0.20), m_amber, bevel=0.04, parent=body_grp)
    add_box("Lightbar_Red", (0.55, 2.15, 2.70), (0.22, 0.22, 0.20), m_amber, bevel=0.04, parent=body_grp)

    head_grp = bpy.data.objects.new("Headlights", None)
    bpy.context.collection.objects.link(head_grp)
    head_grp.parent = body_grp
    tail_grp = bpy.data.objects.new("Brakelights", None)
    bpy.context.collection.objects.link(tail_grp)
    tail_grp.parent = body_grp
    for sx, side in ((-1.0, "L"), (1.0, "R")):
        add_box(f"Headlamp_{side}", (sx * w * 0.36, half_len - 0.08, 0.88), (0.34, 0.10, 0.16), m_head, bevel=0.02, parent=head_grp)
        add_box(f"Taillamp_{side}", (sx * w * 0.38, -half_len + 0.06, 0.78), (0.36, 0.10, 0.16), m_tail, bevel=0.02, parent=tail_grp)

    door_pivot = bpy.data.objects.new("Door_L", None)
    door_pivot.location = (-w * 0.48, 2.75, 1.50)
    bpy.context.collection.objects.link(door_pivot)
    door_pivot.parent = body_grp
    add_box("DoorPanel_L", (0.0, -0.50, 0.0), (0.07, 0.98, 1.05), m_paint, bevel=0.015, parent=door_pivot)

    join_children_to_single_mesh(body_grp, "ChassisMerged", skip_names=("Lightbar_Blue", "Lightbar_Red"))
    join_children_to_single_mesh(head_grp, "HeadlightsMerged")
    join_children_to_single_mesh(tail_grp, "BrakelightsMerged")


def build_vehicle(spec):
    clear_scene()
    root = bpy.data.objects.new("VehicleRoot", None)
    bpy.context.collection.objects.link(root)

    mats = {
        "paint": make_pbr_material("Paint", spec["paint"], metallic=0.35, roughness=0.22, coat=0.85),
        "trim": make_pbr_material("Trim", spec["trim"], metallic=0.1, roughness=0.55),
        "chrome": make_pbr_material("Chrome", (0.82, 0.84, 0.88), metallic=0.92, roughness=0.14),
        "glass": make_pbr_material("Glass", (0.06, 0.11, 0.15), metallic=0.1, roughness=0.08, coat=0.9, alpha=0.72),
        "tire": make_pbr_material("Tire", (0.04, 0.04, 0.045), metallic=0.0, roughness=0.88),
        "rim": make_pbr_material("AlloyRim", (0.72, 0.74, 0.78), metallic=0.85, roughness=0.22),
        "hub": make_pbr_material("HubDark", (0.16, 0.17, 0.19), metallic=0.6, roughness=0.35),
        "head": make_pbr_material("Headlight", (0.98, 0.96, 0.86), roughness=0.12, emission=(1.0, 0.95, 0.82), emission_strength=2.2),
        "tail": make_pbr_material("Taillight", (0.82, 0.05, 0.04), roughness=0.18, emission=(0.95, 0.08, 0.05), emission_strength=1.4),
        "plate": make_pbr_material("LicensePlate", (0.92, 0.92, 0.90), roughness=0.4),
        "plate_blue": make_pbr_material("PlateEU", (0.06, 0.18, 0.62), roughness=0.4),
        "patrol_blue": make_pbr_material("PatrolBlue", (0.06, 0.24, 0.68), metallic=0.2, roughness=0.28, coat=0.6),
        "taxi_sign": make_pbr_material("TaxiSign", (0.98, 0.78, 0.08), roughness=0.2, emission=(1.0, 0.80, 0.12), emission_strength=1.8),
        "blue_led": make_pbr_material("LightbarBlue", (0.08, 0.35, 1.0), roughness=0.12, emission=(0.12, 0.45, 1.0), emission_strength=4.5),
        "red_led": make_pbr_material("LightbarRed", (1.0, 0.12, 0.08), roughness=0.12, emission=(1.0, 0.15, 0.10), emission_strength=4.5),
    }

    body_grp = bpy.data.objects.new("Body", None)
    bpy.context.collection.objects.link(body_grp)
    body_grp.parent = root

    w = spec["width"]
    half_len = spec["length"] * 0.5

    if spec.get("custom_builder") == "u6_bus":
        build_u6_bus_body(spec, body_grp, mats)
    elif spec.get("custom_builder") == "bau_kipper":
        build_bau_kipper_body(spec, body_grp, mats)
    else:
        m_paint, m_trim, m_chrome, m_glass = mats["paint"], mats["trim"], mats["chrome"], mats["glass"]
        add_lofted_shell("ChassisLower", spec["profile_body"], w, m_paint, bevel=0.055, parent=body_grp)
        add_lofted_shell("CabinGlass", spec["cabin"], w * 0.94, m_glass, bevel=0.035, parent=body_grp)

        c = spec["cabin"]
        roof_y_mid = (c[1][0] + c[2][0]) * 0.5
        roof_len = abs(c[2][0] - c[1][0]) + 0.08
        roof_z = max(c[1][1], c[2][1]) + 0.015
        roof_w = w * 0.94 * min(c[1][2], c[2][2]) * 1.01
        add_box("RoofCap", (0.0, roof_y_mid, roof_z), (roof_w, roof_len, 0.065), m_paint, bevel=0.025, parent=body_grp)

        if spec.get("suv"):
            for sx in (-1.0, 1.0):
                add_box(f"RoofRail_{sx}", (sx * roof_w * 0.44, roof_y_mid, roof_z + 0.06), (0.06, roof_len * 0.85, 0.06), m_chrome, bevel=0.01, parent=body_grp)

        for sx in (-1.0, 1.0):
            for wy in (spec["wheelbase_f"], spec["wheelbase_r"]):
                add_box(
                    f"Fender_{'L' if sx < 0 else 'R'}_{'F' if wy > 0 else 'R'}",
                    (sx * (w * 0.49), wy, spec["wheel_r"] + 0.22),
                    (0.11, spec["wheel_r"] * 2.15, 0.18), m_trim, bevel=0.03, parent=body_grp,
                )

        add_box("BumperFront", (0.0, half_len - 0.02, 0.38), (w * 0.96, 0.22, 0.28), m_trim, bevel=0.04, parent=body_grp)
        add_box("BumperRear", (0.0, -half_len + 0.02, 0.40), (w * 0.96, 0.22, 0.28), m_trim, bevel=0.04, parent=body_grp)
        add_box("Grille", (0.0, half_len + 0.03, 0.62), (w * 0.44, 0.08, 0.20), m_trim, bevel=0.015, parent=body_grp)
        add_box("GrilleBar", (0.0, half_len + 0.07, 0.62), (w * 0.40, 0.02, 0.04), m_chrome, bevel=0.005, parent=body_grp)

        for tag, py in (("Front", half_len + 0.09), ("Rear", -half_len - 0.09)):
            add_box(f"Plate_{tag}", (0.0, py, 0.41), (0.50, 0.02, 0.11), mats["plate"], bevel=0.003, parent=body_grp)
            add_box(f"PlateEU_{tag}", (-0.21, py + (0.006 if tag == "Front" else -0.006), 0.41), (0.06, 0.015, 0.105), mats["plate_blue"], bevel=0.002, parent=body_grp)

        mirror_y = c[3][0] - 0.18
        mirror_z = c[3][1] + 0.05
        for sx, side in ((-1.0, "L"), (1.0, "R")):
            add_box(f"Mirror_{side}", (sx * (w * 0.53), mirror_y, mirror_z), (0.16, 0.11, 0.09), m_paint, bevel=0.02, parent=body_grp)

        add_box("Exhaust_L", (-w * 0.28, -half_len - 0.04, 0.26), (0.09, 0.14, 0.07), m_chrome, bevel=0.015, parent=body_grp)
        if spec["spoiler"]:
            add_box("Exhaust_R", (w * 0.28, -half_len - 0.04, 0.26), (0.09, 0.14, 0.07), m_chrome, bevel=0.015, parent=body_grp)
            add_box("RearSpoiler", (0.0, -half_len + 0.24, 1.04), (w * 0.88, 0.22, 0.05), m_trim, bevel=0.012, parent=body_grp)
            for sx in (-0.34, 0.34):
                add_box("SpoilerStrut", (sx * w, -half_len + 0.24, 0.96), (0.06, 0.14, 0.14), m_trim, bevel=0.008, parent=body_grp)

        head_grp = bpy.data.objects.new("Headlights", None)
        bpy.context.collection.objects.link(head_grp)
        head_grp.parent = body_grp
        tail_grp = bpy.data.objects.new("Brakelights", None)
        bpy.context.collection.objects.link(tail_grp)
        tail_grp.parent = body_grp
        for sx, side in ((-1.0, "L"), (1.0, "R")):
            add_box(f"Headlamp_{side}", (sx * w * 0.35, half_len - 0.02, 0.67), (0.34, 0.10, 0.14), mats["head"], bevel=0.02, parent=head_grp)
            add_box(f"Taillamp_{side}", (sx * w * 0.35, -half_len + 0.02, 0.76), (0.36, 0.09, 0.15), mats["tail"], bevel=0.02, parent=tail_grp)

        if spec["taxi"]:
            add_box("TaxiSign", (0.0, roof_y_mid + 0.15, roof_z + 0.11), (0.48, 0.18, 0.14), mats["taxi_sign"], bevel=0.025, parent=body_grp)

        if spec["patrol"]:
            for sx, side in ((-1.0, "L"), (1.0, "R")):
                add_box(f"PatrolStripe_{side}", (sx * (w * 0.465), 0.0, 0.68), (0.04, spec["length"] * 0.74, 0.22), mats["patrol_blue"], bevel=0.008, parent=body_grp)
            add_box("PatrolHoodAccent", (0.0, half_len * 0.62, 0.95), (w * 0.64, 1.05, 0.04), mats["patrol_blue"], bevel=0.01, parent=body_grp)
            add_box("LightbarBase", (0.0, roof_y_mid + 0.10, roof_z + 0.06), (1.10, 0.24, 0.06), m_trim, bevel=0.015, parent=body_grp)
            add_box("Lightbar_Blue", (-0.30, roof_y_mid + 0.10, roof_z + 0.12), (0.44, 0.20, 0.10), mats["blue_led"], bevel=0.02, parent=body_grp)
            add_box("Lightbar_Red", (0.30, roof_y_mid + 0.10, roof_z + 0.12), (0.44, 0.20, 0.10), mats["red_led"], bevel=0.02, parent=body_grp)

        door_len = 1.02
        door_hinge_y = c[3][0] - 0.16
        door_mat = mats["patrol_blue"] if spec["patrol"] else m_paint
        for sx, side in ((-1.0, "L"), (1.0, "R")):
            door_pivot = bpy.data.objects.new(f"Door_{side}", None)
            door_pivot.location = (sx * (w * 0.465), door_hinge_y, 0.68)
            bpy.context.collection.objects.link(door_pivot)
            door_pivot.parent = body_grp
            add_box(f"DoorPanel_{side}", (0.0, -door_len * 0.5, 0.0), (0.06, door_len, 0.52), door_mat, bevel=0.015, parent=door_pivot)
            add_box(f"DoorHandle_{side}", (sx * 0.045, -door_len * 0.78, 0.14), (0.03, 0.14, 0.035), m_chrome, bevel=0.005, parent=door_pivot)
            join_children_to_single_mesh(door_pivot, f"DoorMesh_{side}")

        join_children_to_single_mesh(body_grp, "ChassisMerged", skip_names=("Lightbar_Blue", "Lightbar_Red"))
        join_children_to_single_mesh(head_grp, "HeadlightsMerged")
        join_children_to_single_mesh(tail_grp, "BrakelightsMerged")

    # Separate steerable & spinning wheels
    track_half = w * 0.48
    wr = spec["wheel_r"]
    ww = spec["wheel_w"]
    for label, sx, wy, steerable in [
        ("FL", -1.0, spec["wheelbase_f"], True),
        ("FR", 1.0, spec["wheelbase_f"], True),
        ("RL", -1.0, spec["wheelbase_r"], False),
        ("RR", 1.0, spec["wheelbase_r"], False),
    ]:
        if steerable:
            steer_node = bpy.data.objects.new(f"Steer_{label}", None)
            steer_node.location = (sx * track_half, wy, wr)
            bpy.context.collection.objects.link(steer_node)
            steer_node.parent = root
            wheel = build_wheel(f"Wheel_{label}", wr, ww, mats["tire"], mats["rim"], mats["hub"], steer_node)
            wheel.location = (0.0, 0.0, 0.0)
        else:
            wheel = build_wheel(f"Wheel_{label}", wr, ww, mats["tire"], mats["rim"], mats["hub"], root)
            wheel.location = (sx * track_half, wy, wr)

    blend_path = BLEND_DIR / f"{spec['id']}.blend"
    glb_path = OUT_DIR / f"{spec['id']}.glb"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    export_glb(glb_path, export_animations=False)


def main():
    manifest = []
    for spec in VEHICLE_SPECS:
        build_vehicle(spec)
        manifest.append({
            "id": spec["id"],
            "name": spec["name"],
            "file": f"res://assets/vehicles/{spec['id']}.glb",
            "length": spec["length"],
            "width": spec["width"],
            "wheel_r": spec["wheel_r"],
            "max_speed": spec["max_speed"],
            "accel": spec["accel"],
            "handling": spec["handling"],
            "mass": spec["mass"],
            "taxi": spec.get("taxi", False),
            "patrol": spec.get("patrol", False),
            "bus": spec["id"] == "berlin_bus_u6",
        })
    (OUT_DIR / "vehicles_manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    print(f"BUILT {len(manifest)} detailed Berlin vehicles.")


if __name__ == "__main__":
    main()
