#!/usr/bin/env python3
"""Esporta Frequenza per Linux, Windows e macOS e affianca i dati geografici.

Uso:  python3 tools/release/package.py [--godot /percorso/godot] [--platforms Linux,Windows,macOS] [--link]

Struttura prodotta (pronta per un depot di Steam):
  build/linux/Frequenza.x86_64 + build/linux/data/world/...
  build/windows/Frequenza.exe  + build/windows/data/world/...
  build/macos/Frequenza.app/Contents/Resources/data/world/...
--link usa link simbolici al posto della copia (solo per prove locali).
"""
import argparse, os, shutil, subprocess, sys, zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DATA = os.path.join(ROOT, "data", "world")
OUT = {"Linux": "build/linux/Frequenza.x86_64", "Windows": "build/windows/Frequenza.exe", "macOS": "build/macos/Frequenza.zip"}


def place_data(dst, link):
    if os.path.lexists(dst):
        shutil.rmtree(dst) if os.path.isdir(dst) and not os.path.islink(dst) else os.remove(dst)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if link:
        os.symlink(DATA, dst)
    else:
        shutil.copytree(DATA, dst)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--godot", default=shutil.which("godot") or "/home/user/tools/godot")
    ap.add_argument("--platforms", default="Linux,Windows,macOS")
    ap.add_argument("--link", action="store_true")
    a = ap.parse_args()
    if not os.path.exists(os.path.join(DATA, "countries.json")):
        sys.exit("Dati mancanti: esegui prima tools/worldgen/build_world.py")
    # build/ non deve essere importato da Godot (conterrebbe una seconda copia dei dati)
    os.makedirs(os.path.join(ROOT, "build"), exist_ok=True)
    open(os.path.join(ROOT, "build", ".gdignore"), "w").close()
    for plat in a.platforms.split(","):
        out = os.path.join(ROOT, OUT[plat])
        os.makedirs(os.path.dirname(out), exist_ok=True)
        print(f"== Export {plat} -> {out}")
        subprocess.run([a.godot, "--headless", "--path", ROOT, "--export-release", plat, out], check=True)
        if plat == "macOS":
            app_dir = os.path.join(os.path.dirname(out))
            with zipfile.ZipFile(out) as z:
                z.extractall(app_dir)
            os.remove(out)
            app = next(d for d in os.listdir(app_dir) if d.endswith(".app"))
            exe_dir = os.path.join(app_dir, app, "Contents", "MacOS")
            for f in os.listdir(exe_dir):  # extractall perde i permessi di esecuzione
                os.chmod(os.path.join(exe_dir, f), 0o755)
            place_data(os.path.join(app_dir, app, "Contents", "Resources", "data", "world"), a.link)
        else:
            place_data(os.path.join(os.path.dirname(out), "data", "world"), a.link)
    print("Fatto.")


if __name__ == "__main__":
    main()
