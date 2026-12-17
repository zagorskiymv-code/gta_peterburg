"""Protect the campaign while expanding the compressed capital (Shapely 2.x).

Compare a prior checkout or revision, not totals for the growing city.
Coordinates are Godot X/Z. Run test_campaign_seam.gd as the runtime half.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import subprocess

from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

from historic_sites import outline

ROOT = Path(__file__).resolve().parents[3]
PLAN = "scripts/world/capital1899/plan.json"
BASE = "ea9b057f7f96638019c9d05b7e44f666739692cf"
# The oblique far abutment of the original NevaBridge and five Z=-290
# street mouths. Guard 8 m on both sides, not just a single endpoint.
MOUTHS = [(-214, -260.09), (-72, -290), (-39, -290), (20, -290), (68, -290), (197, -290)]
GUARD = unary_union([box(-214, -290, 265, 140), *(Point(p).buffer(8) for p in MOUTHS)])
LAYERS = ("land", "streets", "walks", "timber_walks", "timber_streets", "gardens",
          "quays", "plazas", "yardstone", "lawns", "avenue", "trunk")
# The decorative crossings were added after the original twelve ground sheets.
OVERLAYS = ("peski_crossings",)
CORE = [
    "scenes/world/petersburg_district.tscn", "scenes/world/new_game.tscn",
    "scenes/world/district/main_street_block.tscn",
    "scenes/world/isaac_1899.tscn", "scripts/systems/mission_manager.gd",
    "scripts/npc/district_citizen_population.gd", "scripts/systems/district_traffic.gd",
    *("scripts/world/" + name + ".gd" for name in (
        "petersburg_district", "city_reconstruction", "new_holland_opening", "holland_motor_yard",
        "nevsky_avenue", "nevsky_start", "canal_plan", "district_edges", "district_interiors",
        "district_route_links", "petersburg_courtyards", "petersburg_infill",
        "petersburg_urban_blocks", "petersburg_landmarks", "palace_east_quarter",
        "horse_delivery", "constable_chase", "mission_conversation",
    )),
]


def surface(plan, layer):
    parts = []
    rings = plan.get(layer, ()) if layer in OVERLAYS else plan[layer]
    for ring in rings:
        poly = Polygon(ring)
        if GUARD.intersects(poly):
            parts.append(poly.buffer(0).intersection(GUARD))
    return unary_union(parts)


def inventory(plan):
    items = Counter()
    for key in ("lots", "courts", "palaces", "vatny_works", "fort_houses", "trinity", "arsenal",
                "kaz_parts", "matisov_works", "admiralty_works", "alexandrinsky", "fire_station",
                "salny_wings", "salny_annexes", "salny_piers"):
        for lot in plan.get(key, ()):
            if GUARD.intersects(outline(lot)):
                items[key, tuple(lot)] += 1
    if "salny_portal" in plan and GUARD.intersects(outline(plan["salny_portal"])):
        items["salny_portal", tuple(plan["salny_portal"])] += 1
    if "salny_bridge" in plan:
        bridge = plan["salny_bridge"]
        _, x, z, end_x, end_z, width = bridge
        deck = LineString([(x, z), (end_x, end_z)]).buffer(width / 2, cap_style=2)
        if GUARD.intersects(deck):
            items["salny_bridge", tuple(bridge)] += 1
    for span in plan.get("peski_church_fence", ()):
        if GUARD.intersects(LineString(span)):
            items["peski_church_fence", tuple(map(tuple, span))] += 1
    if "peski_church_bounds" in plan:
        bounds = plan["peski_church_bounds"]
        if GUARD.intersects(Polygon(bounds)):
            items["peski_church_bounds", tuple(map(tuple, bounds))] += 1
    for key in ("trees", "lights", "expanded_lights"):
        for point in plan.get(key, ()):
            if GUARD.covers(Point(point)):
                items[key, tuple(point)] += 1
    for a, b, c, d in plan["pedestrians"] + plan.get("expanded_walks", []):
        if GUARD.intersects(LineString([(a, b), (c, d)])):
            items["walker", (a, b, c, d)] += 1
    return items


def roads(plan, mouth):
    # Paths may grow at the other end; keep the local alignment and width.
    if len(plan["paths"]) != len(plan["widths"]):
        raise SystemExit("Unpaired street paths and widths")
    here = Point(mouth)
    return sorted((width, line.intersection(here.buffer(8)).normalize().wkt)
                  for points, width in zip(plan["paths"], plan["widths"])
                  if (line := LineString(points)).distance(here) < .001)


def audit(read_base, files):
    failures = []
    for path in files:
        if not (ROOT / path).is_file() or read_base(path) != (ROOT / path).read_bytes():
            failures.append("changed campaign asset: " + path)
    before = json.loads(read_base(PLAN))
    after = json.loads((ROOT / PLAN).read_bytes())
    for mouth in MOUTHS:
        expected = roads(before, mouth)
        if not expected or roads(after, mouth) != expected:
            failures.append(f"changed or missing approach at {mouth}")
    old, new = inventory(before), inventory(after)
    if old != new:
        failures.append(f"campaign inventory removed: {old-new}; added: {new-old}")
    for layer in LAYERS + OVERLAYS:
        # A remeshed street can be split into different rings without changing
        # its coverage. Compare occupied area, not ring or triangle indices.
        diff = surface(before, layer).symmetric_difference(surface(after, layer))
        if diff.area > 1e-6:
            failures.append(f"{layer}: {diff.area:.6f} m² changed within {diff.bounds}")
    if failures:
        raise SystemExit("\n".join(failures))
    print(f"Campaign seam OK: {len(files)} unchanged files, {len(MOUTHS)} approaches, "
          f"{len(LAYERS)} surface layers, visual overlays: {len(OVERLAYS)}; {sum(old.values())} nearby lots/props/routes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--base", default=BASE, help="Git revision of the unexpanded game")
    source.add_argument("--base-dir", type=Path, help="Use a baseline checkout without Git")
    args = parser.parse_args()
    sections = ("resources/missions", "scripts/world/isaac1899", "scripts/world/landmarks")
    if args.base_dir:
        def read_base(path):
            return (args.base_dir / path).read_bytes()
        recorded = [p.relative_to(args.base_dir).as_posix() for section in sections
                    for p in (args.base_dir / section).rglob("*") if p.is_file()]
    else:
        def git(*args):
            return subprocess.check_output(["git", *args], cwd=ROOT)
        commit = git("rev-parse", "--verify", "--end-of-options", args.base + "^{commit}").decode().strip()

        def read_base(path):
            return git("show", commit + ":" + path)
        recorded = git("ls-tree", "-r", "--name-only", commit, "--", *sections).decode().splitlines()
    files = CORE + sorted(p for p in recorded if p.endswith((".tres", ".gd", ".json", ".gdshader")))
    for section in sections:
        if not any(path.startswith(section + "/") for path in files):
            raise SystemExit("Incomplete baseline: " + section)
    audit(read_base, files)


if __name__ == "__main__":
    main()
