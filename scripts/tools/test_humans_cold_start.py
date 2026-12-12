#!/usr/bin/env python3
"""Exercise the game with imported assets but no editor class index."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[2]
    with tempfile.TemporaryDirectory(prefix="petersburg-walk-") as scratch:
        game = Path(scratch) / "game"
        game.mkdir()
        # Never rename or remove a developer's .godot folder or touch their saves.
        for folder in ("materials", "resources", "scenes", "scripts"):
            shutil.copytree(source / folder, game / folder)
        for file in ("project.godot", "default_bus_layout.tres", "icon.svg", "icon.svg.import"):
            shutil.copyfile(source / file, game / file)
        env = dict(os.environ, XDG_DATA_HOME=scratch, APPDATA=scratch, HOME=scratch)
        # Import the audio and textures, then withhold just the generated class index.
        subprocess.run(
            [args.godot, "--headless", "--editor", "--path", str(game), "--import"],
            env=env, stdout=subprocess.DEVNULL, check=True, timeout=180,
        )
        cache = game / ".godot/global_script_class_cache.cfg"
        cache.rename(Path(scratch) / "editor_index.cfg")
        for name, launch in (
            ("F5", ["--quit-after", "8"]),
            ("story", ["--quit-after", "8", "res://scenes/world/new_game.tscn"]),
            ("controls", ["--script", "res://scripts/tools/test_city_walking.gd"]),
        ):
            if cache.exists():
                raise RuntimeError("Unexpected editor cache in cold-start fixture")
            result = subprocess.run(
                [args.godot, "--headless", "--path", str(game), "--fixed-fps", "60", *launch],
                env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=180,
                text=True, encoding="utf-8", errors="replace",
            )
            # Godot can exit successfully despite a failed dependent GDScript.
            missing = name == "controls" and "CITY WALKING: 0 failures" not in result.stdout
            if result.returncode or "ERROR:" in result.stdout or missing:
                print(result.stdout[:3000])
                raise SystemExit(f"{name} failed without editor cache (exit {result.returncode})")
            print(f"{name} passed without editor cache")


if __name__ == "__main__":
    main()
