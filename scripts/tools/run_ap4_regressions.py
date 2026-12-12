#!/usr/bin/env python3
"""Run the requested production regression scripts. Never turn a failing Godot run green."""
import argparse, concurrent.futures, json, os, re, subprocess, time
from pathlib import Path

REQUIRED = """test_perimeter_court_geometry test_courtyard_world_audit test_courtyard_street_access
test_courtyard_address_book test_courtyard_render_chunks test_courtyard_gate_batches test_authentic_city
test_reconstructed_routes test_district_citizens test_immersive_world test_performance_streaming
test_palace_routes validate_city_layout""".split()
AP4 = """test_ap4_polygon_occlusion test_protected_zone_policy test_protected_ensembles test_ap4_protected_views
test_frontage_compositions test_cadastral_city test_authentic_street_life test_ap4_architecture_lab
test_ap4_walkthrough test_east_prison test_palace_east_quarter test_eastern_street_journey
test_vehicle_road_seams test_bridge_wheel_contact test_traffic_smooth_detours test_living_petersburg
test_city_render_and_sleep test_health test_city_driving test_isaac_bypass_clearance test_ap4_palace_matched""".split()

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project",type=Path,default=Path.cwd())
    parser.add_argument("--out",type=Path,required=True)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--jobs",type=int,choices=range(1,9),default=2)
    parser.add_argument("--timeout",type=int,default=2400)
    parser.add_argument("--extended",action="store_true")
    parser.add_argument("scripts",nargs="*")
    args=parser.parse_args(); project=args.project.resolve(); out=args.out.resolve();out.mkdir(exist_ok=True,parents=True)
    tests=args.scripts or REQUIRED + (AP4 if args.extended else [])
    def run(name):
        # A separate save/HLOD cache keeps concurrent scripts independent.
        env=dict(os.environ,XDG_DATA_HOME=str(out/"user-data"/name),GODOT_SILENCE_ROOT_WARNING="1")
        command=[args.godot,"--headless","--audio-driver","Dummy","--path",str(project),"--fixed-fps","60",
                 "--script","res://scripts/tools/"+name+".gd"]
        start=time.monotonic(); log=out/(name+".log")
        with log.open("wb") as stream:
            try: status=subprocess.run(command,stdout=stream,stderr=subprocess.STDOUT,env=env,timeout=args.timeout).returncode
            except subprocess.TimeoutExpired: status=124
        lines=log.read_text(errors="replace").splitlines()
        errors=[s for s in lines if s.startswith(("SCRIPT ERROR:", "ERROR:"))]
        script_errors=[s for s in errors if s.startswith("SCRIPT ERROR:")]
        return dict(script=name,exit_code=status,script_errors=script_errors,engine_diagnostics=errors,
                    elapsed_seconds=round(time.monotonic()-start,1),log=log.name)
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool: rows=list(pool.map(run,tests))
    (out/"results.json").write_text(json.dumps(rows,ensure_ascii=False,indent=2)+"\n")
    for row in rows: print(f"{row['script']}: exit={row['exit_code']} Godot diagnostics={len(row['engine_diagnostics'])}")
    return int(any(r['exit_code'] or r['script_errors'] for r in rows))

if __name__=="__main__": raise SystemExit(main())
