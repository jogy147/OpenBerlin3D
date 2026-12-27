#!/usr/bin/env python3
"""Download one bounded OSM tile at a time with mirror fallback; reuse validated cache."""
import argparse
import json
import os
import pathlib
import time
import urllib.parse
import urllib.request
from geo import bounds

BASE = pathlib.Path(__file__).resolve().parents[2]
ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://lz4.overpass-api.de/api/interpreter",
]


def valid(data):
    return isinstance(data, dict) and isinstance(data.get("elements"), list) and not data.get("remark") and bool(data["elements"])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tile", required=True)
    parser.add_argument("--endpoint", default=None)
    parser.add_argument("--refresh", action="store_true")
    args = parser.parse_args()

    cfg = json.loads((BASE / "art/data/tiles.json").read_text())
    tile = next(t for t in cfg["tiles"] if t["id"] == args.tile)
    dest = BASE / "art/data/osm" / f"{args.tile}.json"
    dest.parent.mkdir(parents=True, exist_ok=True)

    if dest.exists() and not args.refresh:
        try:
            if valid(json.loads(dest.read_text())):
                print(f"Cached: {dest}")
                return
        except (OSError, ValueError):
            pass

    bbox = ",".join(f"{n:.6f}" for n in bounds(tile, cfg))
    q = f"""[out:json][timeout:120];(
      way["highway"]({bbox});
      way["building"]({bbox});
      way["natural"="water"]({bbox});
      way["waterway"="riverbank"]({bbox});
      way["leisure"="park"]({bbox});
      way["landuse"~"grass|forest|meadow"]({bbox});
      way["railway"="tram"]({bbox});
      );out geom;"""

    urls = [args.endpoint] if args.endpoint else ENDPOINTS
    payload = urllib.parse.urlencode({"data": q}).encode()
    headers = {"User-Agent": "OpenBerlin3D/0.2 (bounded 1km OSM tile builder)"}

    for attempt, delay in enumerate((0, 15, 45, 90)):
        if delay:
            time.sleep(delay)
        ep = urls[attempt % len(urls)]
        req = urllib.request.Request(ep, data=payload, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=150) as res:
                data = json.load(res)
            if not valid(data):
                raise ValueError("Empty or incomplete Overpass response")
            tmp = dest.with_suffix(".tmp")
            tmp.write_text(json.dumps(data, ensure_ascii=False))
            os.replace(tmp, dest)
            print(f"{args.tile}: {len(data['elements'])} features via {ep} -> {dest}")
            return
        except (OSError, ValueError) as e:
            print(f"Overpass attempt {attempt + 1} ({ep}) failed: {e}", flush=True)

    raise SystemExit(f"No validated OSM data for {args.tile}. No synthetic replacement will be labeled Berlin.")


if __name__ == "__main__":
    main()
