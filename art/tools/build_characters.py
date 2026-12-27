"""Build rigged & animated stylized-realistic Berlin characters in Blender 4/5.

Exports player, civilian, and police officer models with a full humanoid Armature
and baked NLA animations: Idle, Walk, Run, Jump, Drive, Action.
100% original procedural meshes & skeletal animation, zero copyrighted assets.
"""
import bpy
import bmesh
import math
import pathlib
import sys
from mathutils import Euler, Vector

BASE = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from gltf_utils import clear_scene, export_glb, make_pbr_material, set_smooth_with_angle

OUT_DIR = BASE / "assets/characters"
BLEND_DIR = BASE / "art/generated/characters"
OUT_DIR.mkdir(parents=True, exist_ok=True)
BLEND_DIR.mkdir(parents=True, exist_ok=True)

CHARACTER_PROFILES = [
    {
        "id": "player",
        "jacket": (0.14, 0.24, 0.36),
        "pants": (0.10, 0.12, 0.16),
        "shoes": (0.08, 0.08, 0.09),
        "skin": (0.76, 0.57, 0.44),
        "hair": (0.14, 0.10, 0.07),
        "cap": False,
    },
    {
        "id": "citizen",
        "jacket": (0.48, 0.22, 0.18),
        "pants": (0.14, 0.16, 0.20),
        "shoes": (0.12, 0.10, 0.09),
        "skin": (0.72, 0.54, 0.41),
        "hair": (0.22, 0.16, 0.10),
        "cap": False,
    },
    {
        "id": "officer",
        "jacket": (0.07, 0.16, 0.38),
        "pants": (0.06, 0.10, 0.22),
        "shoes": (0.04, 0.04, 0.05),
        "skin": (0.74, 0.56, 0.43),
        "hair": (0.10, 0.08, 0.06),
        "cap": True,
    },
]


def create_armature():
    arm_data = bpy.data.armatures.new("CharacterRig")
    arm_obj = bpy.data.objects.new("CharacterRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
        return b

    bone("Pelvis", (0, 0, 0.92), (0, 0, 1.06))
    bone("Spine", (0, 0, 1.06), (0, 0, 1.44), "Pelvis")
    bone("Head", (0, 0, 1.48), (0, 0, 1.76), "Spine")
    for s, side in ((-1.0, "L"), (1.0, "R")):
        bone(f"UpperArm_{side}", (s * 0.23, 0, 1.42), (s * 0.26, 0, 1.14), "Spine")
        bone(f"LowerArm_{side}", (s * 0.26, 0, 1.14), (s * 0.27, 0, 0.86), f"UpperArm_{side}")
        bone(f"Thigh_{side}", (s * 0.10, 0, 0.92), (s * 0.10, 0, 0.48), "Pelvis")
        bone(f"Shin_{side}", (s * 0.10, 0, 0.48), (s * 0.10, 0, 0.08), f"Thigh_{side}")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def add_body_part(name, loc, dim, mat, bone_name, arm_obj, sphere=False, bevel=0.025):
    bm = bmesh.new()
    if sphere:
        bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=10, radius=0.5)
    else:
        bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(dim), verts=bm.verts)
    if not sphere and bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(dim) * 0.35), segments=2, affect="EDGES", clamp_overlap=True)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    set_smooth_with_angle(obj, 42.0)

    # Parent to armature with rigid vertex-group binding to bone_name
    obj.parent = arm_obj
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    return obj


def bake_action(arm_obj, name, frame_end, pose_fn):
    action = bpy.data.actions.new(name=name)
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = action
    pb = arm_obj.pose.bones
    for b in pb:
        b.rotation_mode = "XYZ"

    for frame in range(0, frame_end + 1, 2):
        t = frame / float(frame_end)
        for b in pb:
            b.location = (0, 0, 0)
            b.rotation_euler = Euler((0, 0, 0), "XYZ")
        pose_fn(pb, t)
        for b in pb:
            b.keyframe_insert(data_path="rotation_euler", frame=frame)
            if b.name == "Pelvis":
                b.keyframe_insert(data_path="location", frame=frame)

    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 0, action)
    strip.action_frame_start = 0
    strip.action_frame_end = frame_end
    arm_obj.animation_data.action = None


def build_character(profile):
    clear_scene()
    arm = create_armature()

    m_jacket = make_pbr_material("Jacket", profile["jacket"], roughness=0.72)
    m_pants = make_pbr_material("Pants", profile["pants"], roughness=0.78)
    m_shoes = make_pbr_material("Shoes", profile["shoes"], roughness=0.55)
    m_skin = make_pbr_material("Skin", profile["skin"], roughness=0.62)
    m_hair = make_pbr_material("Hair", profile["hair"], roughness=0.75)
    m_cap = make_pbr_material("OfficerCap", (0.05, 0.13, 0.34), roughness=0.45)

    # Sculpted segments bound cleanly to bones
    add_body_part("PelvisMesh", (0, 0, 0.95), (0.36, 0.22, 0.18), m_pants, "Pelvis", arm)
    add_body_part("Torso", (0, 0, 1.24), (0.42, 0.24, 0.44), m_jacket, "Spine", arm)
    add_body_part("Collar", (0, 0, 1.46), (0.20, 0.18, 0.08), m_jacket, "Spine", arm)
    add_body_part("Neck", (0, 0, 1.50), (0.11, 0.11, 0.10), m_skin, "Head", arm)
    add_body_part("HeadMesh", (0, 0.01, 1.64), (0.21, 0.23, 0.25), m_skin, "Head", arm, sphere=True)
    add_body_part("HairCap", (0, -0.01, 1.71), (0.22, 0.23, 0.15), m_hair, "Head", arm, sphere=True)
    if profile["cap"]:
        add_body_part("CapCrown", (0, 0.0, 1.77), (0.24, 0.25, 0.09), m_cap, "Head", arm)
        add_body_part("CapVisor", (0, 0.14, 1.73), (0.19, 0.11, 0.025), m_shoes, "Head", arm, bevel=0.008)

    for s, side in ((-1.0, "L"), (1.0, "R")):
        add_body_part(f"UpperArmMesh_{side}", (s * 0.25, 0, 1.28), (0.13, 0.13, 0.30), m_jacket, f"UpperArm_{side}", arm)
        add_body_part(f"LowerArmMesh_{side}", (s * 0.26, 0, 1.00), (0.11, 0.11, 0.26), m_jacket, f"LowerArm_{side}", arm)
        add_body_part(f"HandMesh_{side}", (s * 0.27, 0, 0.85), (0.09, 0.10, 0.10), m_skin, f"LowerArm_{side}", arm, sphere=True)
        add_body_part(f"ThighMesh_{side}", (s * 0.10, 0, 0.70), (0.16, 0.17, 0.44), m_pants, f"Thigh_{side}", arm)
        add_body_part(f"ShinMesh_{side}", (s * 0.10, 0, 0.28), (0.13, 0.14, 0.40), m_pants, f"Shin_{side}", arm)
        add_body_part(f"ShoeMesh_{side}", (s * 0.10, 0.04, 0.06), (0.13, 0.25, 0.11), m_shoes, f"Shin_{side}", arm, bevel=0.02)

    # Join all body parts into 1 single multi-material skinned mesh (18x fewer draw calls!)
    mesh_objs = [o for o in list(bpy.context.scene.objects) if o.type == "MESH"]
    if len(mesh_objs) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for o in mesh_objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = mesh_objs[0]
        bpy.ops.object.join()
        merged = bpy.context.view_layer.objects.active
        merged.name = "CharacterMesh"

    # Animations (24 fps)
    def anim_idle(pb, t):
        s = math.sin(t * 2.0 * math.pi)
        pb["Spine"].rotation_euler.x = 0.02 * s
        pb["UpperArm_L"].rotation_euler.z = 0.08
        pb["UpperArm_R"].rotation_euler.z = -0.08

    def anim_walk(pb, t):
        w = math.sin(t * 2.0 * math.pi)
        pb["Pelvis"].location.z = abs(w) * 0.035
        pb["Spine"].rotation_euler.x = 0.06
        pb["Thigh_L"].rotation_euler.x = 0.55 * w
        pb["Thigh_R"].rotation_euler.x = -0.55 * w
        pb["Shin_L"].rotation_euler.x = max(0.0, -0.55 * w)
        pb["Shin_R"].rotation_euler.x = max(0.0, 0.55 * w)
        pb["UpperArm_L"].rotation_euler.x = -0.45 * w
        pb["UpperArm_R"].rotation_euler.x = 0.45 * w
        pb["LowerArm_L"].rotation_euler.x = -0.25
        pb["LowerArm_R"].rotation_euler.x = -0.25

    def anim_run(pb, t):
        w = math.sin(t * 2.0 * math.pi)
        pb["Pelvis"].location.z = abs(w) * 0.07
        pb["Spine"].rotation_euler.x = 0.22
        pb["Thigh_L"].rotation_euler.x = 0.95 * w
        pb["Thigh_R"].rotation_euler.x = -0.95 * w
        pb["Shin_L"].rotation_euler.x = max(0.1, -0.95 * w)
        pb["Shin_R"].rotation_euler.x = max(0.1, 0.95 * w)
        pb["UpperArm_L"].rotation_euler.x = -0.85 * w
        pb["UpperArm_R"].rotation_euler.x = 0.85 * w
        pb["LowerArm_L"].rotation_euler.x = -0.85
        pb["LowerArm_R"].rotation_euler.x = -0.85

    def anim_jump(pb, t):
        pb["Thigh_L"].rotation_euler.x = 0.55
        pb["Thigh_R"].rotation_euler.x = 0.35
        pb["Shin_L"].rotation_euler.x = -0.65
        pb["Shin_R"].rotation_euler.x = -0.45
        pb["UpperArm_L"].rotation_euler.x = -0.85
        pb["UpperArm_R"].rotation_euler.x = -0.85

    def anim_drive(pb, t):
        pb["Pelvis"].location.z = -0.35
        pb["Thigh_L"].rotation_euler.x = 1.35
        pb["Thigh_R"].rotation_euler.x = 1.35
        pb["Shin_L"].rotation_euler.x = -1.25
        pb["Shin_R"].rotation_euler.x = -1.25
        pb["UpperArm_L"].rotation_euler.x = 0.85
        pb["UpperArm_R"].rotation_euler.x = 0.85

    def anim_action(pb, t):
        punch = math.sin(t * math.pi)
        pb["Spine"].rotation_euler.z = -0.35 * punch
        pb["UpperArm_R"].rotation_euler.x = 1.35 * punch
        pb["LowerArm_R"].rotation_euler.x = 0.25 * punch

    bake_action(arm, "Idle", 24, anim_idle)
    bake_action(arm, "Walk", 20, anim_walk)
    bake_action(arm, "Run", 14, anim_run)
    bake_action(arm, "Jump", 12, anim_jump)
    bake_action(arm, "Drive", 12, anim_drive)
    bake_action(arm, "Action", 12, anim_action)

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_DIR / f"{profile['id']}.blend"))
    export_glb(OUT_DIR / f"{profile['id']}.glb", export_animations=True)


def main():
    for profile in CHARACTER_PROFILES:
        build_character(profile)
    print(f"BUILT {len(CHARACTER_PROFILES)} rigged animated Berlin characters.")


if __name__ == "__main__":
    main()
