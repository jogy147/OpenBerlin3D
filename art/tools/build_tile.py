"""Upgraded Blender 4/5 headless OSM tile builder for OpenBerlin3D (Stylized Realism).

Builds UV-textured Berlin architecture (Gründerzeit Altbau, Klinker, Modern blocks,
ground-floor shopfronts, pitched terracotta roofs, textured asphalt & Berlin granite
sidewalks, raised curbs, lane markings, water & parks), exports via Blender's native
glTF 2.0 exporter, AND exports an exact Godot-space road/sidewalk/prop/anchor graph
(`assets/tiles/<tile>_roads.json`) for AI traffic, pedestrians, police, and missions.
"""
import argparse
import json
import math
import pathlib
import re
import sys
import bpy
import bmesh
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

BASE = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from geo import project
from gltf_utils import clear_scene, export_glb, make_pbr_material

TEX_DIR = BASE / "assets/textures"


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--tile", required=True)
    p.add_argument("--fixture", action="store_true")
    p.add_argument("--render", action="store_true")
    return p.parse_args(argv)


def read_number(value, default):
    if value is None:
        return default
    m = re.match(r"^\s*(\d+(?:\.\d+)?)", str(value))
    return float(m.group(1)) if m else default


def clip_segment(a, b, half):
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    t0, t1 = 0.0, 1.0
    for p, q in [(-dx, a[0] + half), (dx, half - a[0]), (-dy, a[1] + half), (dy, half - a[1])]:
        if abs(p) < 1e-10:
            if q < 0:
                return None
            continue
        r = q / p
        if p < 0:
            t0 = max(t0, r)
        else:
            t1 = min(t1, r)
        if t0 > t1:
            return None
    return ((a[0] + t0 * dx, a[1] + t0 * dy), (a[0] + t1 * dx, a[1] + t1 * dy))


def polygon_clip(poly, half):
    for axis, sign in [(0, 1), (0, -1), (1, 1), (1, -1)]:
        if not poly:
            break
        clipped = []
        prev = poly[-1]
        prev_inside = sign * prev[axis] <= half
        for cur in poly:
            inside = sign * cur[axis] <= half
            if inside != prev_inside:
                denom = cur[axis] - prev[axis]
                if abs(denom) > 1e-10:
                    t = (sign * half - prev[axis]) / denom
                    clipped.append((prev[0] + t * (cur[0] - prev[0]), prev[1] + t * (cur[1] - prev[1])))
            if inside:
                clipped.append(cur)
            prev, prev_inside = cur, inside
        poly = clipped
    return poly


def polygon_area(poly):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1])) * 0.5


def polygon_centroid(poly):
    if not poly:
        return (0.0, 0.0)
    return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))


def main():
    args = parse_args()
    cfg = json.loads((BASE / "art/data/tiles.json").read_text())
    tile = next(t for t in cfg["tiles"] if t["id"] == args.tile)
    cx, cy = project(*tile["center"], cfg["origin"])
    half = cfg["tile_size_m"] / 2.0

    src = BASE / "art/data" / ("fixture.json" if args.fixture else f"osm/{args.tile}.json")
    data = json.loads(src.read_text())
    assert data.get("elements") and not data.get("remark"), f"Invalid OSM input: {src}"

    name = "fixture" if args.fixture else args.tile
    out_dir = BASE / "art/generated" / name
    out_dir.mkdir(parents=True, exist_ok=True)
    export_dir = BASE / "assets/tiles"
    export_dir.mkdir(parents=True, exist_ok=True)

    clear_scene()

    # Textured PBR materials
    mats = {
        "ground": make_pbr_material("ground", (0.18, 0.27, 0.16), roughness=0.92),
        "park": make_pbr_material("park", (0.17, 0.36, 0.16), roughness=0.90),
        "water": make_pbr_material("water", (0.07, 0.22, 0.34), metallic=0.1, roughness=0.14, coat=0.7),
        "asphalt": make_pbr_material("asphalt", (0.18, 0.19, 0.20), roughness=0.86, texture_path=TEX_DIR / "berlin_asphalt.jpg"),
        "sidewalk": make_pbr_material("sidewalk", (0.62, 0.62, 0.59), roughness=0.84, texture_path=TEX_DIR / "berlin_sidewalk.jpg"),
        "curb": make_pbr_material("curb", (0.48, 0.48, 0.46), roughness=0.85),
        "marking": make_pbr_material("marking", (0.90, 0.90, 0.84), roughness=0.65),
        "rail": make_pbr_material("rail", (0.34, 0.35, 0.36), metallic=0.6, roughness=0.45),
        "altbau": make_pbr_material("altbau", (0.82, 0.75, 0.63), roughness=0.78, texture_path=TEX_DIR / "berlin_altbau_facade.png"),
        "klinker": make_pbr_material("klinker", (0.56, 0.29, 0.22), roughness=0.82, texture_path=TEX_DIR / "berlin_klinker_facade.png"),
        "modern": make_pbr_material("modern", (0.70, 0.71, 0.70), roughness=0.76, texture_path=TEX_DIR / "berlin_modern_facade.png"),
        "shopfront": make_pbr_material("shopfront", (0.68, 0.65, 0.60), roughness=0.62, texture_path=TEX_DIR / "berlin_shopfront.png"),
        "roof_tile": make_pbr_material("roof_tile", (0.44, 0.22, 0.17), roughness=0.80, texture_path=TEX_DIR / "berlin_roof.jpg"),
        "roof_flat": make_pbr_material("roof_flat", (0.28, 0.29, 0.30), roughness=0.88),
        "cornice": make_pbr_material("cornice", (0.64, 0.60, 0.54), roughness=0.82),
    }

    # Batched UV-aware geometry buffers per material: key -> (verts, faces, face_uvs)
    batches = {}

    def add_face(mat_key, coords, uvs=None):
        v_list, f_list, uv_list = batches.setdefault(mat_key, ([], [], []))
        start = len(v_list)
        v_list.extend(coords)
        f_list.append(tuple(range(start, start + len(coords))))
        if uvs is None:
            uvs = [(c[0] * 0.12, c[1] * 0.12) for c in coords]
        uv_list.append(uvs)

    def add_quad(mat_key, a, b, c, d, uvs=None):
        add_face(mat_key, [a, b, c, d], uvs)

    def add_plane(mat_key, poly, z, uv_scale=0.10):
        if len(poly) < 3:
            return
        pts = [Vector((x, y, z)) for x, y in poly]
        for tri in tessellate_polygon([pts]):
            tri_pts = [pts[i] for i in tri] if isinstance(tri[0], int) else [Vector(v) for v in tri]
            coords = [(p.x, p.y, p.z) for p in tri_pts]
            uvs = [(p.x * uv_scale, p.y * uv_scale) for p in tri_pts]
            add_face(mat_key, coords, uvs)

    def add_road_strip(mat_key, a, b, width, z, uv_u_scale=0.14, uv_v_scale=0.14):
        dx = b[0] - a[0]
        dy = b[1] - a[1]
        l = math.hypot(dx, dy)
        if l < 0.05:
            return
        ox = -dy / l * width * 0.5
        oy = dx / l * width * 0.5
        p0 = (a[0] - ox, a[1] - oy, z)
        p1 = (b[0] - ox, b[1] - oy, z)
        p2 = (b[0] + ox, b[1] + oy, z)
        p3 = (a[0] + ox, a[1] + oy, z)
        uvs = [(0.0, 0.0), (0.0, l * uv_v_scale), (width * uv_u_scale, l * uv_v_scale), (width * uv_u_scale, 0.0)]
        add_quad(mat_key, p0, p1, p2, p3, uvs)

    def add_curb_wall(a, b, offset, z_bot, z_top):
        dx = b[0] - a[0]
        dy = b[1] - a[1]
        l = math.hypot(dx, dy)
        if l < 0.2:
            return
        ox = -dy / l * offset
        oy = dx / l * offset
        add_quad(
            "curb",
            (a[0] + ox, a[1] + oy, z_bot),
            (b[0] + ox, b[1] + oy, z_bot),
            (b[0] + ox, b[1] + oy, z_top),
            (a[0] + ox, a[1] + oy, z_top),
        )

    def build_building(poly, tags, identity):
        if len(poly) < 3 or abs(polygon_area(poly)) < 4.0:
            return
        if polygon_area(poly) < 0:
            poly = list(reversed(poly))

        levels = max(1, min(18, round(read_number(tags.get("building:levels"), 4))))
        height = max(3.2, min(68.0, read_number(tags.get("height"), levels * 3.2)))
        btype = tags.get("building", "yes")
        is_small = btype in ("garage", "shed", "roof", "hut", "kiosk")

        # Choose authentic Berlin facade style deterministically per building
        if is_small:
            wall_mat = "modern"
        else:
            wall_mat = ["altbau", "altbau", "klinker", "modern"][identity % 4]

        has_shopfront = (not is_small) and levels >= 3 and (identity % 3 != 0)
        shop_h = 3.6 if has_shopfront and height > 5.5 else 0.0

        # Build exterior walls with real-world UV tiling (12m horizontal, 12.8m per 4 floors)
        for a, b in zip(poly, poly[1:] + poly[:1]):
            l = math.hypot(b[0] - a[0], b[1] - a[1])
            if l < 0.08:
                continue
            u_rep = l / 11.5
            if shop_h > 0.0:
                add_quad(
                    "shopfront",
                    (a[0], a[1], 0.0), (b[0], b[1], 0.0),
                    (b[0], b[1], shop_h), (a[0], a[1], shop_h),
                    [(0.0, 0.0), (l / 12.0, 0.0), (l / 12.0, 1.0), (0.0, 1.0)],
                )
                upper_h = height - shop_h
                v_rep = upper_h / 12.8
                add_quad(
                    wall_mat,
                    (a[0], a[1], shop_h), (b[0], b[1], shop_h),
                    (b[0], b[1], height), (a[0], a[1], height),
                    [(0.0, 0.0), (u_rep, 0.0), (u_rep, v_rep), (0.0, v_rep)],
                )
            else:
                v_rep = height / 12.8
                add_quad(
                    wall_mat,
                    (a[0], a[1], 0.0), (b[0], b[1], 0.0),
                    (b[0], b[1], height), (a[0], a[1], height),
                    [(0.0, 0.0), (u_rep, 0.0), (u_rep, v_rep), (0.0, v_rep)],
                )

            # Top cornice trim band
            if not is_small and height >= 6.0:
                dx = b[0] - a[0]
                dy = b[1] - a[1]
                nx, ny = dy / l * 0.14, -dx / l * 0.14
                add_quad(
                    "cornice",
                    (a[0] + nx, a[1] + ny, height - 0.35),
                    (b[0] + nx, b[1] + ny, height - 0.35),
                    (b[0] + nx, b[1] + ny, height + 0.05),
                    (a[0] + nx, a[1] + ny, height + 0.05),
                )

        # Roofs: pitched hipped terracotta roof for classic Altbau/Klinker residential buildings
        area = abs(polygon_area(poly))
        use_pitched = (not is_small) and (wall_mat in ("altbau", "klinker")) and (height <= 22.0) and (area < 900.0) and (len(poly) <= 10)
        if use_pitched:
            rcx, rcy = polygon_centroid(poly)
            ridge_h = height + min(3.4, max(1.6, math.sqrt(area) * 0.14))
            apex = (rcx, rcy, ridge_h)
            for a, b in zip(poly, poly[1:] + poly[:1]):
                l = math.hypot(b[0] - a[0], b[1] - a[1])
                if l < 0.08:
                    continue
                slope = math.hypot(math.hypot(rcx - (a[0] + b[0]) * 0.5, rcy - (a[1] + b[1]) * 0.5), ridge_h - height)
                add_face(
                    "roof_tile",
                    [(a[0], a[1], height), (b[0], b[1], height), apex],
                    [(0.0, 0.0), (l * 0.25, 0.0), (l * 0.125, slope * 0.25)],
                )
        else:
            add_plane("roof_flat", poly, height, uv_scale=0.08)

    # Ground base
    add_plane("ground", [(-half, -half), (half, -half), (half, half), (-half, half)], -0.06, uv_scale=0.05)

    stats = {"roads": 0, "buildings": 0, "parks": 0, "water": 0, "tram": 0}
    street_names = set()

    # Road/Sidewalk/Prop graph exported in Godot local tile coords (gx = x, gz = -y)
    drivable_roads = []
    sidewalk_paths = []
    prop_anchors = {"lamp": [], "tree": [], "bench": [], "signal": [], "shelter": []}
    drivable_types = {"primary", "secondary", "tertiary", "residential", "unclassified", "trunk", "living_street", "service"}

    for e in data["elements"]:
        tags = e.get("tags", {})
        geom = e.get("geometry", [])
        if len(geom) < 2:
            continue
        poly = [(x - cx, y - cy) for x, y in (project(g["lat"], g["lon"], cfg["origin"]) for g in geom)]
        closed = math.dist(poly[0], poly[-1]) < 0.05
        if closed:
            poly.pop()

        if tags.get("building") and closed:
            clipped = polygon_clip(poly, half)
            if len(clipped) >= 3:
                build_building(clipped, tags, int(e["id"]))
                stats["buildings"] += 1
        elif (tags.get("natural") == "water" or tags.get("waterway") == "riverbank" or tags.get("leisure") == "park" or tags.get("landuse") in ("grass", "forest", "meadow")) and closed:
            mat_k = "water" if (tags.get("natural") == "water" or tags.get("waterway") == "riverbank") else "park"
            clipped = polygon_clip(poly, half)
            if len(clipped) >= 3:
                add_plane(mat_k, clipped, -0.02 if mat_k == "water" else -0.025, uv_scale=0.04)
                stats["water" if mat_k == "water" else "parks"] += 1
        elif tags.get("highway") or tags.get("railway") == "tram":
            h = tags.get("highway", "")
            tram = tags.get("railway") == "tram"
            if h in ("construction", "proposed", "steps", "bridleway"):
                continue
            if tags.get("tunnel") == "yes" or str(tags.get("layer", "0")).startswith("-"):
                continue
            default_w = (
                11.5 if h in ("primary", "trunk")
                else 9.5 if h == "secondary"
                else 8.0 if h == "tertiary"
                else 7.0 if h in ("residential", "unclassified")
                else 4.5 if h in ("service", "living_street")
                else 2.2
            )
            width = max(1.4, min(24.0, read_number(tags.get("width"), default_w)))
            sname = tags.get("name", "")
            if sname:
                street_names.add(sname)

            clipped_pts = []
            seg_iter = zip(poly, poly[1:] + ([poly[0]] if closed else []))
            dist_acc = 0.0
            for a, b in seg_iter:
                seg = clip_segment(a, b, half)
                if not seg:
                    continue
                sa, sb = seg
                l = math.dist(sa, sb)
                if l < 0.2:
                    continue
                if tram:
                    add_road_strip("rail", sa, sb, 1.50, 0.055)
                elif h in drivable_types:
                    # Raised sidewalks on both sides + curb walls + asphalt carriageway
                    sw_total = width + 4.4
                    add_road_strip("sidewalk", sa, sb, sw_total, 0.08, 0.25, 0.25)
                    add_road_strip("asphalt", sa, sb, width, 0.025, 0.18, 0.18)
                    add_curb_wall(sa, sb, width * 0.5, 0.02, 0.09)
                    add_curb_wall(sa, sb, -width * 0.5, 0.02, 0.09)

                    # Road markings (dashed centerline on >= 6.5m roads)
                    ux, uy = (sb[0] - sa[0]) / l, (sb[1] - sa[1]) / l
                    nx, ny = -uy, ux
                    if width >= 6.5 and h not in ("service", "living_street"):
                        for d in range(0, int(l), 8):
                            stop = min(l, d + 3.2)
                            add_road_strip(
                                "marking",
                                (sa[0] + ux * d, sa[1] + uy * d),
                                (sa[0] + ux * stop, sa[1] + uy * stop),
                                0.14, 0.036,
                            )

                    # Record road polyline & roadside props in Godot coords (x, -y)
                    if not clipped_pts or math.dist(clipped_pts[-1], (sa[0], -sa[1])) > 0.5:
                        clipped_pts.append([round(sa[0], 2), round(-sa[1], 2)])
                    clipped_pts.append([round(sb[0], 2), round(-sb[1], 2)])

                    # Place streetlamps & trees spaced cleanly along major/residential streets
                    if h in ("primary", "secondary", "tertiary", "residential"):
                        step = 28.0 if h in ("primary", "secondary") else 38.0
                        d = (step - (dist_acc % step)) if dist_acc > 0 else 10.0
                        yaw = math.atan2(ux, uy)  # Godot facing
                        while d < l - 4.0:
                            px = sa[0] + ux * d
                            py = sa[1] + uy * d
                            side = 1.0 if int((dist_acc + d) / step) % 2 == 0 else -1.0
                            off = width * 0.5 + 1.15
                            gx = round(px + nx * off * side, 2)
                            gz = round(-(py + ny * off * side), 2)
                            if len(prop_anchors["lamp"]) < 140:
                                prop_anchors["lamp"].append([gx, gz, round(yaw + (0.0 if side > 0 else math.pi), 2)])
                            if len(prop_anchors["tree"]) < 180 and int((dist_acc + d) / step) % 2 == 1:
                                toff = width * 0.5 + 1.55
                                prop_anchors["tree"].append([
                                    round(px - nx * toff * side, 2),
                                    round(-(py - ny * toff * side), 2),
                                    round((d * 1.7) % 6.28, 2),
                                ])
                            d += step
                        dist_acc += l
                else:
                    # Footway / cycleway / path
                    add_road_strip("sidewalk", sa, sb, width, 0.04, 0.25, 0.25)
                    if not clipped_pts or math.dist(clipped_pts[-1], (sa[0], -sa[1])) > 0.5:
                        clipped_pts.append([round(sa[0], 2), round(-sa[1], 2)])
                    clipped_pts.append([round(sb[0], 2), round(-sb[1], 2)])

            if len(clipped_pts) >= 2:
                if (not tram) and h in drivable_types and h != "service":
                    speed_mps = (
                        15.5 if h in ("primary", "trunk")
                        else 13.8 if h in ("secondary", "tertiary")
                        else 10.5
                    )
                    drivable_roads.append({
                        "name": sname or "Berliner Straße",
                        "type": h,
                        "width": round(width, 2),
                        "speed": speed_mps,
                        "oneway": tags.get("oneway") == "yes",
                        "pts": clipped_pts,
                    })
                    # Also generate parallel sidewalk paths on right side for pedestrians
                    if len(sidewalk_paths) < 220:
                        sw_pts = []
                        for idx_p in range(len(clipped_pts)):
                            p_cur = clipped_pts[idx_p]
                            p_next = clipped_pts[min(idx_p + 1, len(clipped_pts) - 1)]
                            p_prev = clipped_pts[max(idx_p - 1, 0)]
                            ddx = p_next[0] - p_prev[0]
                            ddz = p_next[1] - p_prev[1]
                            dl = math.hypot(ddx, ddz)
                            if dl > 0.01:
                                rx, rz = -ddz / dl, ddx / dl
                                off = width * 0.5 + 1.3
                                sw_pts.append([round(p_cur[0] + rx * off, 2), round(p_cur[1] + rz * off, 2)])
                        if len(sw_pts) >= 2:
                            sidewalk_paths.append(sw_pts)
                elif not tram:
                    if len(sidewalk_paths) < 260:
                        sidewalk_paths.append(clipped_pts)

            stats["tram" if tram else "roads"] += 1

    # Convert batched meshes to Blender objects with UV layers
    collision_roles = {"altbau", "klinker", "modern", "shopfront", "roof_tile", "roof_flat", "cornice"}
    for key, (vertices, faces, face_uvs) in batches.items():
        mesh = bpy.data.meshes.new(key)
        mesh.from_pydata(vertices, [], faces)
        mesh.validate()
        uv_layer = mesh.uv_layers.new(name="UVMap")
        for poly_obj, uvs in zip(mesh.polygons, face_uvs):
            for loop_idx, uv in zip(poly_obj.loop_indices, uvs):
                uv_layer.data[loop_idx].uv = uv
        mesh.update()
        obj = bpy.data.objects.new(key, mesh)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(mats[key])
        obj["geometry_role"] = "building" if key in collision_roles else key

    assert stats["roads"] > 0 or stats["buildings"] > 0, f"Insufficient tile geometry: {stats}"

    # Pick safe road spawn anchor, Ampel intersections, U6 SEV bus stops, Baustellen & enterable shops
    best_spawn = [0.0, 0.0]
    best_dist = 1e9
    mission_anchors = []
    for road in drivable_roads:
        pts = road["pts"]
        mid = pts[len(pts) // 2]
        d0 = math.hypot(mid[0], mid[1])
        if d0 < best_dist:
            best_dist = d0
            best_spawn = mid
        if len(mission_anchors) < 24 and (len(mission_anchors) == 0 or all(math.hypot(mid[0] - m["pos"][0], mid[1] - m["pos"][1]) > 140.0 for m in mission_anchors)):
            mission_anchors.append({"name": road["name"], "pos": mid, "type": road["type"]})

    # 1. Detect real OSM road intersections for working German traffic signals (Ampeln)
    node_buckets = {}
    for r_idx, road in enumerate(drivable_roads):
        if road["type"] not in ("primary", "trunk", "secondary", "tertiary", "residential"):
            continue
        pts = road["pts"]
        for i, pt in enumerate(pts):
            # Quantize to 3m grid cells to find shared junction nodes across different roads
            key = (round(pt[0] / 3.0), round(pt[1] / 3.0))
            nxt = pts[min(i + 1, len(pts) - 1)]
            prv = pts[max(i - 1, 0)]
            dx, dz = nxt[0] - prv[0], nxt[1] - prv[1]
            yaw = math.atan2(-dx, -dz) if math.hypot(dx, dz) > 0.1 else 0.0
            node_buckets.setdefault(key, []).append((r_idx, pt, yaw, road["type"], road["width"], road["name"]))

    intersections = []
    prio_rank = {"trunk": 4, "primary": 4, "secondary": 3, "tertiary": 2, "residential": 1}
    cand_intersections = []
    for entries in node_buckets.values():
        distinct_roads = {e[0] for e in entries}
        if len(distinct_roads) >= 2:
            best_e = max(entries, key=lambda e: prio_rank.get(e[3], 0))
            px, pz = best_e[1]
            if abs(px) < half - 35.0 and abs(pz) < half - 35.0:
                score = prio_rank.get(best_e[3], 1) * 10 + len(distinct_roads)
                cand_intersections.append((score, px, pz, best_e[2], best_e[4], best_e[5]))
    cand_intersections.sort(key=lambda x: -x[0])
    for score, px, pz, yaw, rw, rname in cand_intersections:
        if len(intersections) >= 12:
            break
        if all(math.hypot(px - it["pos"][0], pz - it["pos"][1]) > 95.0 for it in intersections):
            intersections.append({
                "pos": [round(px, 2), round(pz, 2)],
                "yaw": round(yaw, 3),
                "width": round(rw, 2),
                "road": rname,
            })

    # 2. Roadside bus stops (U6 SEV corridor + main Berlin streets), Baustellen, U-Bahn & enterable shops
    u6_tiles = {
        "tegel", "tegel_sued", "borsig", "holzhauser_sued", "scharnweber",
        "kurt_schumacher", "afrikanische_str", "muellerstrasse", "leopoldplatz", "wedding_mitte",
    }
    major_roads = [r for r in drivable_roads if r["type"] in ("primary", "trunk", "secondary", "tertiary")]
    if not major_roads:
        major_roads = drivable_roads

    def sample_road_spot(road, frac, extra_offset=0.0):
        pts = road["pts"]
        idx = min(len(pts) - 2, max(0, int(frac * (len(pts) - 1))))
        a, b = pts[idx], pts[idx + 1]
        px, pz = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
        dx, dz = b[0] - a[0], b[1] - a[1]
        l = math.hypot(dx, dz)
        if l < 0.2:
            return None
        ux, uz = dx / l, dz / l
        # Right-hand curb vector in Godot (x, z)
        rx, rz = -uz, ux
        yaw = math.atan2(-ux, -uz)
        off = road["width"] * 0.5 + extra_offset
        return [round(px + rx * off, 2), round(pz + rz * off, 2)], round(yaw, 3)

    bus_stops = []
    construction_sites = []
    ubahn_stops = []
    shop_anchors = []

    for r_i, road in enumerate(major_roads):
        if len(road["pts"]) < 2:
            continue
        sp = sample_road_spot(road, 0.45, extra_offset=1.8)
        if sp and abs(sp[0][0]) < half - 40 and abs(sp[0][1]) < half - 40:
            if len(bus_stops) < 5 and all(math.hypot(sp[0][0] - b["pos"][0], sp[0][1] - b["pos"][1]) > 190.0 for b in bus_stops):
                bus_stops.append({"pos": sp[0], "yaw": sp[1], "name": road["name"]})

        # Baustellen: 3 on U6 corridor tiles, 2 on other tiles, placed along road edge/shoulder
        max_bau = 3 if name in u6_tiles else 2
        if len(construction_sites) < max_bau:
            bp = sample_road_spot(road, 0.65, extra_offset=-road["width"] * 0.16)
            if bp and abs(bp[0][0]) < half - 55 and abs(bp[0][1]) < half - 55:
                if math.hypot(bp[0][0] - best_spawn[0], bp[0][1] - best_spawn[1]) > 35.0:
                    if all(math.hypot(bp[0][0] - c["pos"][0], bp[0][1] - c["pos"][1]) > 210.0 for c in construction_sites):
                        construction_sites.append({"pos": bp[0], "yaw": bp[1], "road": road["name"], "u6": name in u6_tiles})

        # U-Bahn entrance kiosks on U6 tiles
        if name in u6_tiles and len(ubahn_stops) < 2:
            up = sample_road_spot(road, 0.25, extra_offset=3.2)
            if up and abs(up[0][0]) < half - 55 and abs(up[0][1]) < half - 55:
                if all(math.hypot(up[0][0] - u["pos"][0], up[0][1] - u["pos"][1]) > 280.0 for u in ubahn_stops):
                    ubahn_stops.append({"pos": up[0], "yaw": up[1], "name": "U6 " + tile["name"]})

        # Enterable Kiez-Späti / Shop portals along sidewalk
        if len(shop_anchors) < 3:
            shp = sample_road_spot(road, 0.30, extra_offset=2.6)
            if shp and abs(shp[0][0]) < half - 50 and abs(shp[0][1]) < half - 50:
                if all(math.hypot(shp[0][0] - s["pos"][0], shp[0][1] - s["pos"][1]) > 220.0 for s in shop_anchors):
                    shop_anchors.append({"pos": shp[0], "yaw": shp[1], "street": road["name"]})

    # Save .blend and export textured .glb via native glTF 2.0 exporter
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{name}.blend"))
    export_glb(export_dir / f"{name}.glb", export_animations=False)

    # Export road/sidewalk/prop/intersection/baustelle/shop graph for Godot AI & gameplay
    road_graph = {
        "tile_id": name,
        "district": tile["name"] if not args.fixture else "Testbezirk",
        "grid": tile["grid"],
        "size_m": cfg["tile_size_m"],
        "spawn": best_spawn,
        "roads": drivable_roads,
        "sidewalks": sidewalk_paths,
        "props": prop_anchors,
        "anchors": mission_anchors,
        "intersections": intersections,
        "bus_stops": bus_stops,
        "construction_sites": construction_sites,
        "ubahn_stops": ubahn_stops,
        "shops": shop_anchors,
    }
    (export_dir / f"{name}_roads.json").write_text(json.dumps(road_graph, ensure_ascii=False))

    manifest = {
        "id": name,
        "name": tile["name"] if not args.fixture else "Synthetic test block, not Berlin",
        "source": "synthetic fixture" if args.fixture else "OpenStreetMap contributors (ODbL)",
        "tile_center_m": [cx, cy],
        "stats": stats,
        "drivable_roads": len(drivable_roads),
        "sidewalk_paths": len(sidewalk_paths),
        "streets": sorted(street_names),
        "mesh_objects": len(batches),
        "vertices": sum(len(v) for v, f, _ in batches.values()),
        "size_m": cfg["tile_size_m"],
    }
    (out_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2))
    print("TILE_RESULT", json.dumps(manifest, ensure_ascii=False))


if __name__ == "__main__":
    main()
