"""Build isolated file readers and the offline integration consumers."""

import argparse
import os
from pathlib import Path
import re
import shutil
import tempfile

from check_core import CORE, ROOT, PROBE, compile_program, loaded_units, run

NAMES = {"ini": "INI", "json": "JSON", "toml": "TOML", "yaml": "YAML", "dotenv": "DotEnv"}
PINS = {
    "toml": "895dede8f39a520cbbb342e40adf436459a79d63",
    "yaml": "3544fb46a68e7ee6afe27939eb001528e7bad161",
    "dotenv": "8a88f7d59acb45d48eee835c97a590f97c711fcd",
}
PACKAGES = {
    "ini": {"fcl-base"},
    "json": {"fcl-base", "fcl-json", "rtl-objpas"},
    "toml": {"rtl-objpas", "rtl-generics"},
    "yaml": set(),
    "dotenv": {"rtl-objpas"},
}
SUITES = ["files", *NAMES, "combined"]


def dependency(base, name):
    folder = (base / (name + "-fp")).resolve()
    if not (folder / "src").is_dir():
        raise SystemExit(f"Missing {folder}, see docs/Adapters.md")
    if (folder / ".git").exists():
        head = run(["git", "rev-parse", "HEAD"], cwd=folder).strip()
        if head != PINS[name] or run(["git", "status", "--porcelain"], cwd=folder):
            raise SystemExit(f"Expected a clean {name}-fp at {PINS[name]}")
    return folder


def run_program(output, name, checked):
    exe = output / (name + (".exe" if os.name == "nt" else ""))
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith("APP_")}
    args = []
    if name in ("Layered", "Weather"):
        for suffix in ("toml", "env"):
            shutil.copy(ROOT / "examples/Weather" / ("weather." + suffix), output)
        env.update(APP_WEATHER__CITY="Tokyo", APP_SERVER__PORT="9000")
        args = ["--set", "server.port=9100", "--set=weather.city=Lima"]
    report = run([exe, *args], cwd=output, env=env)
    print(report, end="")
    if checked and not re.search(r"^0 unfreed memory blocks\b", report, re.M):
        raise SystemExit("Missing clean heap report")
    if name == "Weather":
        expected = [
            "weather.city=Wellington (default)",
            "weather.endpoint=https://weather.example.test/forecast (TOML)",
            "weather.city=Oslo (DotEnv)",
            "weather.city=Tokyo (environment)",
            "weather.city=Lima (command line)",
        ]
        if [s for s in report.splitlines() if s.startswith("weather.")] != expected:
            raise SystemExit("Unexpected weather output")
    elif not re.search(r"^PASS: [1-9]\d* checks$", report, re.M):
        raise SystemExit("Missing test count")


def consumer(build, rtl, deps, source, formats, process=False):
    name = Path(source).stem
    paths = ["src", "sources/shared"]
    expected = (CORE if formats else {"config.types"}) | {"config.files"}
    if name != "Weather":
        paths.append("tests/rtl")
        expected.add("filecases")
    if name.endswith("Smoke") and formats:
        paths.append("tests/adapters")
        expected.add("adaptercases")
    if process:
        paths.append("sources/rtl")
        expected.update(["config.commandline", "config.environment", "config.envkeys"])
    if "dotenv" in formats:
        expected.add("config.envkeys")
    packages = {rtl}
    for fmt in formats:
        paths.append("adapters/" + fmt)
        expected.add("config." + fmt)
        packages.update(rtl.parent / package for package in PACKAGES[fmt])
        if fmt in PINS:
            src = dependency(deps, fmt) / "src"
            paths.append(src)
            expected.update(p.stem.lower() for p in src.glob("*.pas")
                            if p.stem.lower() != "yaml.json")
    flags = ["-n"] + [f"-Fu{p}" for p in [*sorted(packages), *paths]]
    for mode, options in [("checked", ["-gh", "-gl", "-Cr", "-Co", "-Ci"]), ("release", ["-O2"])]:
        output = build / (name + "-" + mode)
        print(name, mode, *flags, flush=True)
        log = compile_program(source, output, flags + options)
        units = set(loaded_units(log))
        if rtl / "system.ppu" not in units:
            raise SystemExit("No RTL evidence")
        for unit in units:
            if unit.parent not in packages and unit.parent != output:
                raise SystemExit(f"Unexpected dependency {unit}")
        compiled = {p.stem.lower() for p in output.glob("*.ppu")}
        if compiled != expected:
            raise SystemExit(f"Unexpected or missing units {compiled ^ expected}")
        print("Compiled", *sorted(compiled))
        print("Loaded", *sorted(str(p) for p in units))
        run_program(output, name, mode == "checked")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", choices=["all", *SUITES], default="all")
    parser.add_argument("--deps", type=Path, default=ROOT.parent)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="config-fp-") as tmp:
        build = Path(tmp).resolve()
        if run(["fpc", "-iV"]).strip() != "3.2.2" or run(["fpc", "-iTP"]).strip() != "x86_64":
            raise SystemExit("Requires FPC 3.2.2 x86_64")
        normal = compile_program(PROBE, build / "probe", [])
        rtl = next(p.parent for p in loaded_units(normal) if p.stem.lower() == "system")
        for suite in SUITES if args.suite == "all" else [args.suite]:
            if suite == "files":
                consumer(build, rtl, args.deps, "tests/rtl/FileSmoke.lpr", [])
            elif suite == "combined":
                consumer(build, rtl, args.deps, "tests/integration/Layered.lpr", NAMES, True)
                consumer(build, rtl, args.deps, "examples/Weather/Weather.lpr", ["toml", "dotenv"], True)
            else:
                source = f"tests/adapters/{suite}/{NAMES[suite]}Smoke.lpr"
                consumer(build, rtl, args.deps, source, [suite])


if __name__ == "__main__":
    main()
