"""Assemble source distributions from tracked files and pinned parser revisions."""

import argparse
import hashlib
from pathlib import Path
import re
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED

from check_core import ROOT, run
from check_files import NAMES, PINS, dependency

OUTPUT = ROOT / "build/dist"
PACKAGES = "packages/lazarus"
COMMON = ["LICENSE", "README.md", "CHANGELOG.md", "docs/*.md", "docs/assets/config-fp.svg",
          "src/*.pas", "sources/*/*.pas", "examples/Basic/Basic.lpr",
          "examples/Deployment/Deployment.lpr", "examples/Startup/Startup.lpr"]
CORE_PACKAGES = ["config_fp", "config_fp_shared", "config_fp_sources"]
FULL = ["adapters/*/*.pas", "examples/Weather/Weather.lpr",
        "examples/LazarusSettings/LazarusSettings.lpr", "examples/LazarusSettings/LazarusSettings.lpi",
        "examples/Weather/weather.env", "examples/Weather/weather.toml"]


def add_files(archive, folder, patterns, prefix=""):
    files = run(["git", "ls-files", "--", *patterns], cwd=folder).splitlines()
    for path in files:
        archive.write(folder / path, prefix + path)


def fetch(base):
    for name, revision in PINS.items():
        folder = base / (name + "-fp")
        run(["git", "init", folder])
        run(["git", "fetch", "--depth=1", f"https://github.com/ikelaiah/{name}-fp.git",
             revision], cwd=folder)
        run(["git", "checkout", "--detach", "FETCH_HEAD"], cwd=folder)


def build(edition, deps):
    paths = ["src", "sources/shared", "sources/rtl"]
    packages = CORE_PACKAGES.copy()
    files = COMMON.copy()
    if edition == "full":
        files.extend(FULL)
        packages.extend("config_fp_" + name for name in NAMES)
        paths.extend("adapters/" + name for name in NAMES)
    files.extend(f"{PACKAGES}/{name}.lpk" for name in packages)
    target = OUTPUT / f"config-fp-{edition}.zip"
    with ZipFile(target, "w", ZIP_DEFLATED) as archive:
        add_files(archive, ROOT, files)
        if edition == "full":
            for name in PINS:
                folder = dependency(deps, name)
                if not (folder / ".git").exists():
                    raise SystemExit(f"Cannot verify revision of {folder}")
                prefix = f"vendor/{name}-fp/"
                add_files(archive, folder, ["src/*.pas", "LICENSE", "LICENSE.md",
                                            f"{PACKAGES}/{name}_fp.lpk"], prefix)
                paths.append(prefix + "src")
            # Expose search paths without making a second package own the units.
            units = ";".join("$(PkgDir)../../" + path for path in paths)
            archive.writestr(f"{PACKAGES}/config_fp_full.lpk", f"""<CONFIG>
  <Package Version="5">
    <Name Value="config_fp_full"/>
    <Type Value="RunTime"/>
    <License Value="MIT"/>
    <RequiredPkgs><Item><PackageName Value="FCL"/></Item></RequiredPkgs>
    <UsageOptions><UnitPath Value="{units}"/></UsageOptions>
  </Package>
</CONFIG>
""")
        archive.writestr("config-fp.cfg", "".join(f"-Fu{path}\n" for path in paths))
    return target


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--deps", type=Path, help="Reuse clean pinned parser checkouts")
    parser.add_argument("--tag", help="Require the release tag to match the changelog")
    args = parser.parse_args()
    section = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8").split("\n## ")[1]
    heading, notes = section.split("\n", 1)
    version = heading.split()[0]
    if not re.fullmatch(r"\d+\.\d+\.\d+", version) or (args.tag and args.tag != "v" + version):
        raise SystemExit(f"Release tag {args.tag} does not match {heading}")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        deps = args.deps.resolve() if args.deps else Path(tmp)
        if not args.deps:
            fetch(deps)
        archives = [build(edition, deps) for edition in ("full", "core")]
    checksums = "".join(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n"
                        for p in archives)
    (OUTPUT / "SHA256SUMS").write_bytes(checksums.encode("ascii"))
    (OUTPUT / "notes.md").write_text(notes.strip() + "\n", encoding="utf-8")
    print(checksums)
