"""Test the actual ZIP downloads in clean directories outside the checkout."""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import tempfile
from zipfile import ZipFile

from check_core import ROOT, run
from check_files import PINS, dependency
from check_packages import PACKAGES, project

DIST = ROOT / "build/dist"
ENV = {k: v for k, v in os.environ.items() if not k.upper().startswith("APP_")}
EXT = ".exe" if os.name == "nt" else ""


def example(folder, name, expected):
    path = Path("examples") / name
    run(["fpc", "-B", "@config-fp.cfg", path / (name + ".lpr")], cwd=folder)
    report = run([folder / path / (name + EXT)], cwd=folder / path, env=ENV)
    if expected not in report:
        raise SystemExit(f"{name}: unexpected output {report}")


def all_inputs(folder):
    project(folder, "full")
    run(["fpc", "-B", "@config-fp.cfg", "Consumer.lpr"], cwd=folder)
    if "All inputs available" not in run([folder / ("Consumer" + EXT)], cwd=folder):
        raise SystemExit("Full compiler configuration failed")
    # Keep Lazarus independent of the units produced by the command-line build.
    for output in [*folder.glob("*.ppu"), *folder.glob("*.o"), folder / ("Consumer" + EXT)]:
        output.unlink()
    args = ["lazbuild", f"--pcp={folder / 'pcp'}", "--cpu=x86_64",
            "--os=" + run(["fpc", "-iTO"]).strip(), "--compiler=" + shutil.which("fpc")]
    run([*args, "--add-package-link", PACKAGES / "config_fp_full.lpk"], cwd=folder)
    run([*args, "--build-all", "--no-write-project", "Consumer.lpi"], cwd=folder)
    if "All inputs available" not in run([folder / ("Consumer" + EXT)], cwd=folder):
        raise SystemExit("Full Lazarus package failed")
    demo = folder / "examples/LazarusSettings"
    run([*args, "--build-all", "--no-write-project", demo / "LazarusSettings.lpi"], cwd=folder)
    if run([demo / ("LazarusSettings" + EXT)], cwd=demo).strip() != "Exported 43 bytes":
        raise SystemExit("Unexpected LazarusSettings export")


def check(edition, folder, deps):
    path = DIST / f"config-fp-{edition}.zip"
    checksum = hashlib.sha256(path.read_bytes()).hexdigest()
    if f"{checksum}  {path.name}" not in (DIST / "SHA256SUMS").read_text().splitlines():
        raise SystemExit(f"Invalid checksum for {path}")
    with ZipFile(path) as archive:
        archive.extractall(folder)
    if not (folder / "LICENSE").is_file():
        raise SystemExit("Missing license")
    if edition == "core":
        for item in ["vendor", "adapters", "examples/Weather", "examples/LazarusSettings",
                     PACKAGES / "config_fp_full.lpk"]:
            if (folder / item).exists():
                raise SystemExit(f"Unexpected core content: {item}")
    else:
        for name in PINS:
            parser = folder / "vendor" / (name + "-fp")
            if not any(parser.glob("LICENSE*")) or not (parser / PACKAGES / (name + "_fp.lpk")).is_file():
                raise SystemExit(f"Incomplete parser: {name}")
            if deps:
                pinned = dependency(deps, name)
                for source in [*pinned.glob("LICENSE*"), *pinned.glob("src/*.pas"),
                               pinned / PACKAGES / (name + "_fp.lpk")]:
                    bundled = parser / source.relative_to(pinned)
                    # Git checkouts may use CRLF on the Windows runner.
                    if source.read_text(encoding="utf-8") != bundled.read_text(encoding="utf-8"):
                        raise SystemExit(f"Bundled file differs from pinned checkout: {bundled}")
        all_inputs(folder)
        example(folder, "Weather", "weather.city=Oslo (DotEnv)")
    example(folder, "Startup", "Ready on localhost:9000")
    example(folder, "Basic", "Listening on localhost:9000")
    example(folder, "Deployment", "port=8080 source=default")
    print("PASS", path.name, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--deps", type=Path, help="Compare Full with pinned parser checkouts")
    args = parser.parse_args()
    for edition in ("core", "full"):
        with tempfile.TemporaryDirectory(prefix="config fp ") as tmp:
            check(edition, Path(tmp).resolve(), args.deps)
