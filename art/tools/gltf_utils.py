"""Shared Blender 4.x/5.x glTF 2.0 export and PBR material helpers for OpenBerlin3D."""
import bpy
import pathlib


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_material(
    name,
    color=(0.5, 0.5, 0.5, 1.0),
    metallic=0.0,
    roughness=0.6,
    coat=0.0,
    alpha=1.0,
    emission=None,
    emission_strength=0.0,
    texture_path=None,
    uv_scale=(1.0, 1.0),
    double_sided=False,
):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = not double_sided
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (400, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (80, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    rgba = tuple(color) if len(color) == 4 else (*color, 1.0)
    mat.diffuse_color = rgba

    def set_inp(key, val):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = val

    set_inp("Base Color", rgba)
    set_inp("Metallic", metallic)
    set_inp("Roughness", roughness)
    if coat > 0.0:
        set_inp("Coat Weight", coat)
        set_inp("Clearcoat", coat)
    if alpha < 0.999:
        set_inp("Alpha", alpha)
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    if emission is not None and emission_strength > 0.0:
        em_rgba = tuple(emission) if len(emission) == 4 else (*emission, 1.0)
        set_inp("Emission Color", em_rgba)
        set_inp("Emission", em_rgba)
        set_inp("Emission Strength", emission_strength)

    if texture_path is not None:
        p = pathlib.Path(texture_path)
        if p.exists():
            img = bpy.data.images.load(str(p), check_existing=True)
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            tex.location = (-360, 120)
            if uv_scale != (1.0, 1.0):
                tc = nt.nodes.new("ShaderNodeTexCoord")
                tc.location = (-780, 120)
                mp = nt.nodes.new("ShaderNodeMapping")
                mp.location = (-580, 120)
                mp.inputs["Scale"].default_value = (uv_scale[0], uv_scale[1], 1.0)
                nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
                nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    return mat


def set_smooth_with_angle(obj, angle_deg=35.0):
    mesh = obj.data
    if not hasattr(mesh, "polygons"):
        return
    for poly in mesh.polygons:
        poly.use_smooth = True
    if hasattr(mesh, "use_auto_smooth"):
        mesh.use_auto_smooth = True
        mesh.auto_smooth_angle = angle_deg * 3.14159265 / 180.0
    else:
        # Blender 4.1+/5.x: use Smooth by Angle modifier if available or edge split
        mod = obj.modifiers.new(name="EdgeSplit", type="EDGE_SPLIT")
        mod.split_angle = angle_deg * 3.14159265 / 180.0
        mod.use_edge_angle = True


def export_glb(filepath, export_animations=False):
    filepath = pathlib.Path(filepath)
    filepath.parent.mkdir(parents=True, exist_ok=True)
    rna_props = set(bpy.ops.export_scene.gltf.get_rna_type().properties.keys())
    wanted = {
        "filepath": str(filepath),
        "export_format": "GLB",
        "export_materials": "EXPORT",
        "export_texcoords": True,
        "export_normals": True,
        "export_yup": True,
        "export_apply": not export_animations,
        "export_animations": export_animations,
        "export_skins": export_animations,
        "export_image_format": "AUTO",
    }
    kwargs = {k: v for k, v in wanted.items() if k in rna_props}
    bpy.ops.export_scene.gltf(**kwargs)
    size = filepath.stat().st_size if filepath.exists() else 0
    print(f"GLB_EXPORT {filepath} ({size} bytes)")
