"""Compile and run the public consumers with only the target RTL visible."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
PROBE = "tests/ci/FclProbe.lpr"
CORE = {"config", "config.types", "config.paths", "config.document"}
DEPLOYMENT = CORE | {"config.commandline", "config.environment", "config.envkeys"}


def run(args, *, expect_failure=False, env=None, cwd=ROOT):
    result = subprocess.run(args, cwd=cwd, env=env, text=True, errors="replace",
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    failed = result.returncode != 0
    if failed != expect_failure:
        raise SystemExit(f"Unexpected exit {result.returncode} for {args}\n{result.stdout}")
    return result.stdout


def compile_program(source, output, flags, *, expect_failure=False, cwd=ROOT):
    output.mkdir()
    return run(["fpc", *flags, "-B", "-vu", f"-FU{output}", f"-FE{output}", source],
               expect_failure=expect_failure, cwd=cwd)


def loaded_units(log):
    for name in re.findall(r"PPU Name:\s*(.+\.ppu)\s*$", log, re.I | re.M):
        yield (ROOT / name).resolve()


def audit(log, rtl, output, expected):
    # Newly compiled project units may be reported as source only.
    units = set(loaded_units(log))
    if rtl / "system.ppu" not in units:
        raise SystemExit("Missing RTL evidence in compiler trace")
    for unit in sorted(units):
        if unit.parent == rtl:
            continue
        if unit.parent != output or unit.stem.lower() not in expected:
            raise SystemExit(f"Unexpected dependency: {unit}")
    compiled = {p.stem.lower() for p in output.glob("*.ppu")}
    if compiled != expected:
        raise SystemExit(f"Unexpected compiled units: {compiled}")
    print("Project:", ", ".join(sorted(compiled)))
    print("RTL:", ", ".join(sorted(p.stem for p in units if p.parent == rtl)))


def run_test(exe, args, env, checked):
    # Linux FPC 3.2.2 can leave redirected stderr buffered at shutdown.
    # heaptrc closes its own log explicitly. Never reuse an earlier report.
    log = exe.parent / "heap.log"
    if checked:
        log.unlink(missing_ok=True)
        env = dict(os.environ if env is None else env, HEAPTRC="log=heap.log")
    report = run([exe, *args], env=env, cwd=exe.parent)
    print(report, end="")
    if checked:
        heap = log.read_text(errors="replace")
        print(heap, end="")
        if not re.search(r"^0 unfreed memory blocks\b", heap, re.M):
            raise SystemExit("Missing clean heap report")
    return report


def run_consumer(exe, mode):
    # Only the child sees these settings. Preserve unrelated system variables.
    clean = {k: v for k, v in os.environ.items()
             if not k.upper().startswith(("APP_", "CFP_TEST_"))}
    if exe.stem == "DeploymentSmoke":
        env = dict(clean, CFP_TEST_SERVER__PORT="9000", CFP_TEST_EMPTY="",
                   CFP_TEST_TOKEN=" a=b ", APP_SENTINEL="process")
        args = ["--child", "--set", "server.port=9100", "--set=token= a=b=c ",
                "--set=blank=", "--", "--set=after=1"]
        cases = [(env, args, "PASS: 61 checks")]
    elif exe.stem == "Deployment":
        env = dict(clean, APP_SERVER__PORT="9000")
        cases = [
            (clean, [], "port=8080 source=default"),
            (env, [], "port=9000 source=environment (APP_SERVER__PORT)"),
            (env, ["--set", "server.port=9100"], "port=9100 source=command line (argument 2)"),
        ]
    elif exe.stem == "Startup":
        cases = [(None, [], "Ready on localhost:9000")]
    elif exe.stem == "Basic":
        cases = [(None, [], "Listening on localhost:9000")]
    else:
        cases = [(None, [], None)]

    for env, args, expected in cases:
        report = run_test(exe, args, env, mode == "checked")
        if expected is None:
            if not re.search(r"^PASS: [1-9]\d* checks$", report, re.M):
                raise SystemExit("Missing check count")
        elif expected not in report.splitlines():
            raise SystemExit(f"Missing output: {expected}")


def check(build, suite):
    version = run(["fpc", "-iV"]).strip()
    target = run(["fpc", "-iTP"]).strip()
    if (version, target) != ("3.2.2", "x86_64"):
        raise SystemExit(f"Expected FPC 3.2.2 x86_64, got {version} {target}")
    print("FPC", version, target, run(["fpc", "-iTO"]).strip())

    # Discover the actual RTL directory on this machine, independent of installer.
    normal = compile_program(PROBE, build / "normal", [])
    paths = {p.stem.lower(): p for p in loaded_units(normal)}
    if "system" not in paths or "fpjson" not in paths:
        raise SystemExit("Expected system and fpjson in the normal compiler trace")
    rtl = paths["system"].parent
    print("RTL:", rtl, "Normal FCL:", paths["fpjson"])
    flags = ["-n", f"-Fu{rtl}", "-Fusrc"]
    negative = compile_program(PROBE, build / "negative", flags, expect_failure=True)
    if "can't find unit fpjson" not in negative.lower():
        raise SystemExit(f"Wrong reason for failing negative control:\n{negative}")
    print("PASS: fpjson excluded")

    modes = {"checked": ["-gh", "-gl", "-Cr", "-Co", "-Ci"], "release": ["-O2"]}
    programs = {}
    bare = build / "bare"
    if suite in ("all", "core"):
        programs.update({
            "tests/rtl/CoreSmoke.lpr": CORE,
            "tests/rtl/LayerSmoke.lpr": CORE,
            "tests/external-source/CustomSourceTest.lpr": CORE | {"customsource"},
            "examples/Basic/Basic.lpr": CORE,
            "examples/Startup/Startup.lpr": CORE,
        })
        # Rebuild Basic as a standalone distribution with no sources/ directory.
        (bare / "src").mkdir(parents=True)
        for unit in (ROOT / "src").glob("*.pas"):
            shutil.copyfile(unit, bare / "src" / unit.name)
        (bare / "examples/Basic").mkdir(parents=True)
        shutil.copyfile(ROOT / "examples/Basic/Basic.lpr", bare / "examples/Basic/Basic.lpr")
    if suite in ("all", "deployment"):
        programs["tests/rtl/DeploymentSmoke.lpr"] = DEPLOYMENT
        programs["examples/Deployment/Deployment.lpr"] = DEPLOYMENT

    for mode, options in modes.items():
        for source, expected in programs.items():
            name = Path(source).stem
            output = build / f"{mode}-{name}"
            print(mode, name)
            program_flags = flags + options
            if expected == DEPLOYMENT:
                program_flags.extend(["-Fusources/shared", "-Fusources/rtl"])
            log = compile_program(source, output, program_flags,
                                  cwd=bare if name == "Basic" else ROOT)
            audit(log, rtl, output, expected)
            exe = output / (name + (".exe" if os.name == "nt" else ""))
            run_consumer(exe, mode)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", choices=("core", "deployment", "all"), default="all")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="config-fp-") as directory:
        check(Path(directory).resolve(), args.suite)
