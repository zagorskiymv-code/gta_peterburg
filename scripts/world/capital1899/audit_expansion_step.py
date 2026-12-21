"""Compare two *successive* releases of the compressed city (Shapely 2.x).

New homes, courts, street axes and real accessible land are counted once. A
total for the whole city is not enough: each specified district must grow.
Role areas are explicit exported polygons, not arbitrary coordinate cut-offs.
For the southern campaign proof also run audit_campaign_seam.py against #40.
"""
import argparse
import json
from pathlib import Path
import subprocess

from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[3]
PLAN = "scripts/world/capital1899/plan.json"


def polygon(ring):
    return Polygon(ring).buffer(0)


def land(plan):
    return unary_union([polygon(ring) for ring in plan["land"]])


# Owners, people and lighting retain their save/load and generation ordinals.
# Polygon lists for shared surfaces must *not* be compared by index: a valid
# neighbouring parcel may retriangulate the same old street or quay.
ANCHORED = (
    "lots", "courts", "lights", "expanded_lights", "paths", "widths", "trees",
    "pedestrians", "expanded_walks", "matisov_works", "vatny_works", "palaces",
    "arsenal", "fort_houses", "north_links", "piers", "admiralty_works",
    "alexandrinsky", "expansion_destinations",
)


def anchored_prefixes(old, new):
    """Report retained rows, naming the exact first changed owner on failure."""
    counts = {}
    for key in ANCHORED:
        if key not in old:  # an address book can start in a later release
            continue
        past, now = old[key], new.get(key)
        assert isinstance(now,list) and len(now) >= len(past), ("truncated records",key)
        for index,row in enumerate(past):
            assert row == now[index], ("moved or reordered record",key,index)
        counts[key] = len(past)
    return counts


def coverage(old, new, tags, preserve_existing=False):
    before, after = land(old), land(new)
    extra = after.difference(before)
    assert extra.area > 0, "no additional dry land"
    regions = dict(new["estate_shores"])
    regions.update(dict(new["expansion_areas"]))
    cells = []
    for group in tags:
        assert group and all(key in regions for key in group), group
        cells.append(unary_union([polygon(regions[key]) for key in group]))
    for i, area in enumerate(cells):
        for other in cells[:i]:
            assert area.intersection(other).area < .01, "overlapping district definitions"
    # Difference is measured from the shipped polygons rounded to millimetres,
    # not from a guessed width or the overseas distance of an actual street.
    added = [extra.intersection(s) for s in cells]
    assert all(geom.area > 1 for geom in added), [(tags[i], g.area) for i, g in enumerate(added)]
    residual = extra.difference(unary_union(cells)).area
    # Allow sub-millimetre polygon / constrained-triangulation roundoff, not
    # a fourth block or a street surface claimed by no district's evidence.
    assert residual < max(1., extra.area*0.00005), ("unattributed land",residual)
    for name in ("paths","widths","pedestrians","expanded_walks","trees"):
        prefix = old.get(name, [])
        assert prefix == new[name][:len(prefix)], ("non-additive release", name)
    for name in ("core_paths","core_lots","core_courts"):
        extent = old.get(name,len(old[name.removeprefix("core_")]))
        assert extent == new[name], ("changed original extent",name)
    rows=[]
    for group,zone,gain in zip(tags,cells,added):
        count=lambda key:sum(zone.covers(Point(*row[:2])) for row in new[key][len(old.get(key,[])):])
        paths=new["paths"][len(old["paths"]):]
        axes=sum(LineString(path).intersection(zone).length>2. for path in paths)
        dwellings,courts,routes = (count(k) for k in ("lots","courts","expanded_walks"))
        assert axes and routes, (group,"new street or resident paths missing")
        rows.append({"zone":group,"added_land_m2":round(gain.area,2),
                     "new_street_axes_touching_zone":axes,"new_lots":dwellings,
                     "new_courts":courts,"new_resident_routes":routes})
    retained = {}
    if preserve_existing:
        lost = before.difference(after).area
        # Land coordinates in the actual game are rounded to millimetres.
        # A re-triangulated junction may shed a sliver, not an old plot.
        assert lost <= max(.01, before.length*.0005), ("old shoreline cut away",lost)
        retained = {"removed_old_land_m2":round(lost,4),"anchored_records":anchored_prefixes(old,new)}
    return {**retained,"aggregate_area_before_m2":round(before.area,2),
            "aggregate_area_after_m2":round(after.area,2),
            "unassigned_area_m2":round(residual,4),"zones":rows}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    source=parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--base",help="Git revision of the immediately previous main")
    source.add_argument("--base-plan",type=Path,help="plan.json from the immediately previous release")
    parser.add_argument("--plan",type=Path,default=ROOT/PLAN,help="candidate plan.json (default: current game)")
    parser.add_argument("--zone",action="append",required=True,nargs="+",
                        help="one or more exact surveyed area names; repeat for center, island, mainland")
    parser.add_argument("--preserve-existing",action="store_true",
                        help="also require previous land, parcels, recorded houses, lamps and population identities "
                             "to survive in place (second and later additive releases)")
    parser.add_argument("--single-zone",action="store_true",
                        help="audit one district instead of a three-district release")
    args=parser.parse_args()
    expected = 1 if args.single_zone else 3
    if len(args.zone)!=expected:
        parser.error(f"supply exactly {expected} independently surveyed sector(s)")
    if args.base_plan:
        old=json.loads(args.base_plan.read_bytes())
    else:
        sha=subprocess.check_output(["git","rev-parse","--verify","--end-of-options",args.base+"^{commit}"],
                                    cwd=ROOT,text=True).strip()
        old=json.loads(subprocess.check_output(["git","show",sha+":"+PLAN],cwd=ROOT))
    new=json.loads(args.plan.read_bytes())
    print(json.dumps(coverage(old,new,args.zone,args.preserve_existing),ensure_ascii=False,indent=2))


if __name__=="__main__":
    main()
