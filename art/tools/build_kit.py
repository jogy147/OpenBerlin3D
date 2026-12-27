"""Build upgraded stylized-realistic Berlin street props & Baustellen construction kit in Blender 4/5.

Assets:
- streetlamp, bench, street_tree, bus_shelter, ubahn_entrance
- traffic_signal (German 3-aspect Ampel with named Ampel_Red / Ampel_Yellow / Ampel_Green + cantilever)
- construction_barrier (red-white Berlin Absperrschranke + blinking amber WarningLamp)
- traffic_cone (orange-white Leitkegel)
- construction_container (Berlin Baucontainer)
- excavator (compact yellow Baustellen-Bagger)
- baustelle_board (Berlin "BAUSTELLE U6 · SCHIENENERSATZVERKEHR" sign board)
"""
import bpy
import bmesh
import json
import math
import pathlib
import sys
from mathutils import Vector

BASE = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from gltf_utils import clear_scene, export_glb, make_pbr_material, set_smooth_with_angle

OUT = BASE / "assets/kit"
BLENDS = BASE / "art/generated/kit"
TEX_DIR = BASE / "assets/textures"
OUT.mkdir(parents=True, exist_ok=True)
BLENDS.mkdir(parents=True, exist_ok=True)


def add_box(name, loc, dim, mat, bevel=0.015, rot=(0, 0, 0)):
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
    set_smooth_with_angle(obj, 36.0)
    return obj


def add_cyl(name, loc, r1, r2, depth, mat, segs=14, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    set_smooth_with_angle(obj, 40.0)
    return obj


def add_uv_quad(name, corners, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(corners, [], [(0, 1, 2, 3)])
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for loop_idx, uv in zip(mesh.polygons[0].loop_indices, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
        uv_layer.data[loop_idx].uv = uv
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def join_all_except(keep_names=()):
    to_join = [o for o in list(bpy.context.scene.objects) if o.type == "MESH" and o.name not in keep_names]
    if len(to_join) <= 1:
        return
    bpy.ops.object.select_all(action="DESELECT")
    for o in to_join:
        o.select_set(True)
    bpy.context.view_layer.objects.active = to_join[0]
    bpy.ops.object.join()
    bpy.context.view_layer.objects.active.name = "StaticBody"


def build_asset(name, fn):
    clear_scene()
    fn()
    bpy.ops.wm.save_as_mainfile(filepath=str(BLENDS / f"{name}.blend"))
    export_glb(OUT / f"{name}.glb", export_animations=False)


def streetlamp():
    steel = make_pbr_material("LampSteel", (0.20, 0.24, 0.25), metallic=0.65, roughness=0.38)
    lamp_glow = make_pbr_material("LampGlow", (1.0, 0.93, 0.72), roughness=0.15, emission=(1.0, 0.90, 0.65), emission_strength=3.0)
    add_cyl("Base", (0, 0, 0.45), 0.14, 0.10, 0.90, steel, 12)
    add_cyl("Pole", (0, 0, 3.60), 0.085, 0.055, 5.60, steel, 12)
    add_box("Arm", (0, 0.68, 6.45), (0.09, 1.45, 0.09), steel, bevel=0.02, rot=(0.12, 0, 0))
    add_box("Hood", (0, 1.32, 6.54), (0.34, 0.56, 0.11), steel, bevel=0.03)
    add_box("Bulb", (0, 1.32, 6.46), (0.26, 0.44, 0.05), lamp_glow, bevel=0.01)
    join_all_except()


def bench():
    iron = make_pbr_material("CastIron", (0.10, 0.12, 0.13), metallic=0.72, roughness=0.42)
    wood = make_pbr_material("BenchWood", (0.44, 0.24, 0.11), roughness=0.72)
    for x in (-0.78, 0.78):
        add_box(f"Leg_{x}", (x, 0, 0.23), (0.07, 0.56, 0.46), iron, bevel=0.012)
        add_box(f"BackStrut_{x}", (x, -0.24, 0.58), (0.06, 0.08, 0.66), iron, bevel=0.01, rot=(-0.18, 0, 0))
        add_box(f"Armrest_{x}", (x, 0.0, 0.60), (0.07, 0.52, 0.05), iron, bevel=0.012)
    for y in (-0.18, 0.0, 0.18):
        add_box(f"Seat_{y}", (0, y, 0.47), (1.88, 0.14, 0.055), wood, bevel=0.01)
    for z in (0.68, 0.85):
        add_box(f"Back_{z}", (0, -0.26, z), (1.88, 0.055, 0.13), wood, bevel=0.01, rot=(-0.16, 0, 0))
    join_all_except()


def street_tree():
    bark = make_pbr_material("Bark", (0.26, 0.17, 0.11), roughness=0.92)
    leaf1 = make_pbr_material("LindenLeafA", (0.14, 0.34, 0.13), roughness=0.78)
    leaf2 = make_pbr_material("LindenLeafB", (0.19, 0.40, 0.15), roughness=0.76)
    add_cyl("Trunk", (0, 0, 1.85), 0.24, 0.14, 3.70, bark, 10)
    for ang in (0.0, 2.1, 4.2):
        add_cyl(f"Branch_{ang:.1f}", (math.cos(ang) * 0.45, math.sin(ang) * 0.45, 3.35), 0.09, 0.04, 1.35, bark, 8, rot=(math.sin(ang) * 0.55, -math.cos(ang) * 0.55, 0))
    crowns = [
        ((0.0, 0.0, 4.55), (1.75, 1.75, 1.65), leaf1),
        ((1.05, 0.45, 4.10), (1.25, 1.20, 1.15), leaf2),
        ((-0.95, 0.55, 4.25), (1.20, 1.25, 1.10), leaf1),
        ((0.15, -1.05, 4.05), (1.25, 1.20, 1.15), leaf2),
        ((-0.35, -0.25, 5.45), (1.25, 1.25, 1.05), leaf2),
    ]
    for i, (loc, scale, m) in enumerate(crowns):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        bmesh.ops.scale(bm, vec=Vector(scale), verts=bm.verts)
        mesh = bpy.data.meshes.new(f"Crown_{i}")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(f"Crown_{i}", mesh)
        obj.location = loc
        obj.data.materials.append(m)
        bpy.context.collection.objects.link(obj)
        set_smooth_with_angle(obj, 55.0)
    join_all_except()


def traffic_signal():
    """Berlin Ampel with cantilever arm + independently controllable Ampel_Red/Yellow/Green lenses."""
    steel = make_pbr_material("SignalSteel", (0.24, 0.27, 0.28), metallic=0.62, roughness=0.38)
    box_m = make_pbr_material("SignalHousing", (0.06, 0.07, 0.08), roughness=0.48)
    band_w = make_pbr_material("SignalBandWhite", (0.90, 0.90, 0.88), roughness=0.45)
    red = make_pbr_material("AmpelRed", (0.98, 0.08, 0.06), emission=(1.0, 0.08, 0.05), emission_strength=4.2)
    yel = make_pbr_material("AmpelYellow", (0.98, 0.72, 0.06), emission=(1.0, 0.72, 0.06), emission_strength=4.0)
    grn = make_pbr_material("AmpelGreen", (0.10, 0.92, 0.28), emission=(0.10, 0.95, 0.30), emission_strength=4.2)

    add_cyl("Pole", (0, 0, 2.75), 0.095, 0.075, 5.5, steel, 12)
    add_cyl("PoleBand", (0, 0, 1.55), 0.10, 0.10, 0.45, band_w, 12)
    # Cantilever overhang arm reaching over carriageway
    add_box("Arm", (1.25, 0, 5.35), (2.60, 0.11, 0.11), steel, bevel=0.02)
    # Main post-mounted housing + overhead housing
    add_box("HousingLow", (0, 0.16, 3.35), (0.36, 0.28, 1.02), box_m, bevel=0.025)
    add_box("HousingHigh", (2.15, 0.16, 4.78), (0.38, 0.28, 1.06), box_m, bevel=0.025)

    for z, visor_z in [(3.04, 3.14), (3.35, 3.45), (3.66, 3.76)]:
        add_box(f"VisorL_{z}", (0, 0.36, visor_z), (0.26, 0.18, 0.03), box_m, bevel=0.005)
    for z, visor_z in [(4.45, 4.55), (4.78, 4.88), (5.11, 5.21)]:
        add_box(f"VisorH_{z}", (2.15, 0.36, visor_z), (0.28, 0.18, 0.03), box_m, bevel=0.005)

    # Keep the 3 color lens meshes separate (low + high paired per color) so Godot toggles visibility cleanly!
    def build_lens_pair(name, z_low, z_high, mat):
        o1 = add_cyl(name + "_a", (0, 0.30, z_low), 0.105, 0.105, 0.04, mat, 14, rot=(math.pi / 2.0, 0, 0))
        o2 = add_cyl(name + "_b", (2.15, 0.30, z_high), 0.115, 0.115, 0.04, mat, 14, rot=(math.pi / 2.0, 0, 0))
        bpy.ops.object.select_all(action="DESELECT")
        o1.select_set(True)
        o2.select_set(True)
        bpy.context.view_layer.objects.active = o1
        bpy.ops.object.join()
        bpy.context.view_layer.objects.active.name = name

    build_lens_pair("Ampel_Green", 3.04, 4.45, grn)
    build_lens_pair("Ampel_Yellow", 3.35, 4.78, yel)
    build_lens_pair("Ampel_Red", 3.66, 5.11, red)
    join_all_except(("Ampel_Red", "Ampel_Yellow", "Ampel_Green"))


def bus_shelter():
    steel = make_pbr_material("ShelterSteel", (0.16, 0.19, 0.21), metallic=0.65, roughness=0.36)
    glass = make_pbr_material("ShelterGlass", (0.14, 0.22, 0.26), roughness=0.10, alpha=0.45)
    accent = make_pbr_material("ShelterYellow", (0.94, 0.74, 0.08), roughness=0.32)
    purple = make_pbr_material("ShelterU6", (0.44, 0.22, 0.60), roughness=0.35)
    wood = make_pbr_material("ShelterWood", (0.42, 0.25, 0.13), roughness=0.72)
    for x in (-1.65, 0.0, 1.65):
        add_box(f"Post_{x}", (x, -0.75, 1.25), (0.09, 0.09, 2.50), steel, bevel=0.01)
    add_box("Roof", (0, -0.10, 2.52), (3.70, 1.75, 0.10), steel, bevel=0.02)
    add_box("RoofStripe", (0, 0.75, 2.52), (3.68, 0.06, 0.11), accent, bevel=0.01)
    add_box("BackGlass", (0, -0.75, 1.25), (3.25, 0.04, 2.10), glass, bevel=0.005)
    add_box("SideGlass", (-1.65, -0.10, 1.25), (0.04, 1.25, 2.10), glass, bevel=0.005)
    add_box("StopSignPole", (2.05, 0.35, 1.45), (0.07, 0.07, 2.90), steel, bevel=0.008)
    add_box("StopSignHeader", (2.05, 0.35, 2.75), (0.50, 0.06, 0.50), accent, bevel=0.015)
    add_box("StopSignU6", (2.05, 0.39, 2.35), (0.44, 0.05, 0.20), purple, bevel=0.01)
    add_box("BenchSeat", (0, -0.46, 0.48), (2.40, 0.36, 0.06), wood, bevel=0.01)
    join_all_except()


def ubahn_entrance():
    stone = make_pbr_material("MetroStone", (0.46, 0.45, 0.42), roughness=0.82)
    iron = make_pbr_material("MetroIron", (0.11, 0.20, 0.26), metallic=0.65, roughness=0.38)
    blue = make_pbr_material("MetroBlue", (0.08, 0.26, 0.62), roughness=0.25, emission=(0.08, 0.26, 0.62), emission_strength=1.1)
    add_box("CurbL", (-1.55, 0, 0.55), (0.24, 4.6, 1.10), stone, bevel=0.02)
    add_box("CurbR", (1.55, 0, 0.55), (0.24, 4.6, 1.10), stone, bevel=0.02)
    add_box("CurbBack", (0, -2.25, 0.55), (3.34, 0.24, 1.10), stone, bevel=0.02)
    for x in (-1.55, 1.55):
        add_box(f"ArchPost_{x}", (x, 2.15, 1.65), (0.14, 0.14, 3.30), iron, bevel=0.015)
    add_box("ArchBeam", (0, 2.15, 3.25), (3.30, 0.22, 0.44), blue, bevel=0.02)
    join_all_except()


def construction_barrier():
    """Berlin red-white roadworks barrier (Absperrschranke) with blinking amber WarningLamp."""
    base_m = make_pbr_material("BarrierFoot", (0.08, 0.08, 0.09), roughness=0.85)
    steel = make_pbr_material("BarrierSteel", (0.55, 0.58, 0.60), metallic=0.6, roughness=0.4)
    hazard = make_pbr_material("HazardStripe", (0.9, 0.2, 0.15), roughness=0.45, texture_path=TEX_DIR / "hazard_stripes.png")
    amber = make_pbr_material("WarnAmber", (1.0, 0.66, 0.05), roughness=0.15, emission=(1.0, 0.62, 0.04), emission_strength=4.5)
    for x in (-0.85, 0.85):
        add_box(f"Foot_{x}", (x, 0, 0.06), (0.28, 0.68, 0.12), base_m, bevel=0.015)
        add_cyl(f"Post_{x}", (x, 0, 0.60), 0.03, 0.03, 1.12, steel, 8)
    add_box("BoardTop", (0, 0, 0.96), (2.10, 0.06, 0.26), hazard, bevel=0.01)
    add_box("BoardLow", (0, 0, 0.54), (2.10, 0.05, 0.14), hazard, bevel=0.01)
    add_box("WarningLamp", (0.85, 0, 1.24), (0.14, 0.14, 0.18), amber, bevel=0.02)
    join_all_except(("WarningLamp",))


def traffic_cone():
    base_m = make_pbr_material("ConeBase", (0.08, 0.08, 0.09), roughness=0.85)
    orange = make_pbr_material("ConeOrange", (0.95, 0.30, 0.04), roughness=0.42)
    white = make_pbr_material("ConeReflect", (0.96, 0.96, 0.96), roughness=0.25, emission=(0.6, 0.6, 0.6), emission_strength=0.4)
    add_box("Base", (0, 0, 0.025), (0.38, 0.38, 0.05), base_m, bevel=0.01)
    add_cyl("BodyLow", (0, 0, 0.19), 0.15, 0.10, 0.28, orange, 12)
    add_cyl("Band", (0, 0, 0.40), 0.10, 0.07, 0.16, white, 12)
    add_cyl("BodyTop", (0, 0, 0.58), 0.07, 0.035, 0.22, orange, 12)
    join_all_except()


def construction_container():
    """Berlin Baucontainer (20ft site office / storage container)."""
    blue = make_pbr_material("ContainerBlue", (0.10, 0.28, 0.54), metallic=0.35, roughness=0.52)
    frame = make_pbr_material("ContainerFrame", (0.86, 0.86, 0.84), metallic=0.3, roughness=0.45)
    glass = make_pbr_material("ContainerGlass", (0.12, 0.20, 0.26), roughness=0.12)
    add_box("Hull", (0, 0, 1.32), (2.44, 6.05, 2.58), blue, bevel=0.04)
    add_box("RoofRim", (0, 0, 2.60), (2.50, 6.12, 0.10), frame, bevel=0.02)
    add_box("Door", (1.23, 1.40, 1.12), (0.04, 0.95, 2.05), frame, bevel=0.01)
    add_box("Window", (1.23, -1.10, 1.50), (0.05, 1.55, 0.95), glass, bevel=0.01)
    join_all_except()


def excavator():
    """Compact yellow Berlin Baustellen-Bagger (excavator)."""
    yellow = make_pbr_material("BaggerYellow", (0.92, 0.66, 0.06), metallic=0.2, roughness=0.38)
    dark = make_pbr_material("BaggerTrack", (0.10, 0.11, 0.12), roughness=0.82)
    steel = make_pbr_material("BaggerSteel", (0.28, 0.30, 0.32), metallic=0.72, roughness=0.40)
    glass = make_pbr_material("BaggerGlass", (0.09, 0.15, 0.19), roughness=0.10, alpha=0.72)
    for sx in (-0.82, 0.82):
        add_box(f"Track_{sx}", (sx, 0, 0.34), (0.48, 2.85, 0.66), dark, bevel=0.14)
    add_box("TurretBase", (0, -0.10, 0.98), (1.92, 2.45, 0.68), yellow, bevel=0.06)
    add_box("Counterweight", (0, -1.25, 1.15), (1.88, 0.62, 0.86), dark, bevel=0.08)
    add_box("Cab", (-0.42, 0.25, 1.92), (1.02, 1.48, 1.24), yellow, bevel=0.05)
    add_box("CabGlass", (-0.42, 0.35, 1.98), (1.05, 1.28, 0.92), glass, bevel=0.02)
    add_box("Boom1", (0.35, 1.45, 1.85), (0.26, 2.45, 0.32), yellow, bevel=0.03, rot=(0.58, 0, 0))
    add_box("Boom2", (0.35, 2.82, 1.75), (0.22, 1.85, 0.24), yellow, bevel=0.02, rot=(-0.92, 0, 0))
    add_box("Bucket", (0.35, 3.28, 0.68), (0.72, 0.68, 0.56), steel, bevel=0.04, rot=(0.35, 0, 0))
    join_all_except()


def baustelle_board():
    """Berlin 'BAUSTELLE U6 · SCHIENENERSATZVERKEHR' sign board on steel frame."""
    steel = make_pbr_material("SignSteel", (0.36, 0.38, 0.40), metallic=0.6, roughness=0.42)
    sign_m = make_pbr_material("BaustelleSign", (0.95, 0.95, 0.92), roughness=0.38, texture_path=TEX_DIR / "baustelle_sign.png", double_sided=True)
    for x in (-0.95, 0.95):
        add_box(f"Foot_{x}", (x, 0, 0.06), (0.30, 0.72, 0.12), steel, bevel=0.015)
        add_cyl(f"Pole_{x}", (x, 0, 1.25), 0.035, 0.035, 2.45, steel, 8)
    add_box("BackPlate", (0, -0.02, 1.85), (2.26, 0.05, 1.16), steel, bevel=0.01)
    add_uv_quad("FrontFace", [(-1.10, 0.02, 1.30), (1.10, 0.02, 1.30), (1.10, 0.02, 2.40), (-1.10, 0.02, 2.40)], sign_m)
    add_uv_quad("BackFace", [(1.10, -0.06, 1.30), (-1.10, -0.06, 1.30), (-1.10, -0.06, 2.40), (1.10, -0.06, 2.40)], sign_m)
    join_all_except()


def main():
    assets = [
        ("streetlamp", streetlamp),
        ("bench", bench),
        ("street_tree", street_tree),
        ("traffic_signal", traffic_signal),
        ("bus_shelter", bus_shelter),
        ("ubahn_entrance", ubahn_entrance),
        ("construction_barrier", construction_barrier),
        ("traffic_cone", traffic_cone),
        ("construction_container", construction_container),
        ("excavator", excavator),
        ("baustelle_board", baustelle_board),
    ]
    for name, fn in assets:
        build_asset(name, fn)
    (BLENDS / "manifest.json").write_text(json.dumps({
        "assets": len(assets),
        "scale": "1m per unit",
        "status": "OpenBerlin3D 0.3 Berlin street & Baustellen kit (copyright-free)",
        "axis": "Blender +Y forward -> Godot -Z forward",
    }, indent=2))
    print(f"BUILT {len(assets)} upgraded Berlin street & Baustellen props.")


if __name__ == "__main__":
    main()
