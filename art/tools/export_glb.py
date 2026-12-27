"""Minimal dependency-free static mesh GLB exporter for generated Blender meshes."""
import bpy, json, struct, pathlib, array, sys
def export_static(path):
    blob=bytearray(); views=[]; accessors=[]; meshes=[]; nodes=[]; materials=[]; mat_ids={}
    def append(values, code, typ, count, bounds=None):
        while len(blob)%4:blob.append(0)
        data=array.array(code,values)
        if sys.byteorder!="little":data.byteswap()
        offset=len(blob);blob.extend(data.tobytes())
        i=len(views);views.append({"buffer":0,"byteOffset":offset,"byteLength":len(blob)-offset})
        acc={"bufferView":i,"componentType":5126 if code=="f" else 5125,"count":count,"type":typ}
        if bounds:acc.update({"min":bounds[0],"max":bounds[1]})
        accessors.append(acc);return len(accessors)-1
    def xyz(v):return (v.x,v.z,-v.y)
    def material(m):
        key=m.name if m else "default"
        if key not in mat_ids:
            c=list(m.diffuse_color) if m else [.5,.5,.5,1]
            mat_ids[key]=len(materials)
            materials.append({"name":key,"doubleSided":True,"pbrMetallicRoughness":{"baseColorFactor":c,"metallicFactor":0,"roughnessFactor":.85}})
        return mat_ids[key]
    for obj in bpy.context.scene.objects:
        if obj.type!="MESH" or not obj.data.polygons:continue
        mesh=obj.data;mesh.calc_loop_triangles()
        groups={}
        for tri in mesh.loop_triangles:groups.setdefault(tri.material_index,[]).append(tri)
        primitives=[];normal_matrix=obj.matrix_world.to_3x3().inverted_safe().transposed()
        for mat_index,tris in groups.items():
            pos=[];normals=[]
            for tri in tris:
                n=xyz((normal_matrix@tri.normal).normalized())
                for vi in tri.vertices:
                    pos.extend(xyz(obj.matrix_world@mesh.vertices[vi].co));normals.extend(n)
            count=len(pos)//3
            lo=[min(pos[i::3]) for i in range(3)];hi=[max(pos[i::3]) for i in range(3)]
            mat=mesh.materials[mat_index] if mat_index<len(mesh.materials) else None
            primitives.append({"attributes":{"POSITION":append(pos,"f","VEC3",count,(lo,hi)),"NORMAL":append(normals,"f","VEC3",count)},"mode":4,"material":material(mat)})
        meshes.append({"name":obj.name,"primitives":primitives})
        nodes.append({"name":obj.name,"mesh":len(meshes)-1,"extras":{"geometry_role":obj.get("geometry_role","prop")}})
    gltf={"asset":{"version":"2.0","generator":"OpenBerlin3D static exporter"},"scene":0,"scenes":[{"nodes":list(range(len(nodes)))}],"nodes":nodes,"meshes":meshes,"materials":materials,"buffers":[{"byteLength":len(blob)}],"bufferViews":views,"accessors":accessors}
    doc=json.dumps(gltf,separators=(",",":")).encode()
    doc+=b" "*((-len(doc))%4);blob+=b"\x00"*((-len(blob))%4)
    raw=struct.pack("<4sII",b"glTF",2,12+8+len(doc)+8+len(blob))+struct.pack("<I4s",len(doc),b"JSON")+doc+struct.pack("<I4s",len(blob),b"BIN\0")+blob
    path=pathlib.Path(path);tmp=path.with_suffix(".tmp");tmp.write_bytes(raw);tmp.replace(path)
    print("GLB",path,len(raw),"bytes",len(meshes),"meshes")
