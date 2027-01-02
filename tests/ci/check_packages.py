"""Build a Lazarus consumer in a fresh directory with only its prerequisites."""

import argparse
import os
from pathlib import Path
import shutil
import tempfile
import xml.etree.ElementTree as ET

from check_core import ROOT, run
from check_files import NAMES, PINS, dependency

GROUPS = ["core", "shared", "sources", *NAMES]
PACKAGES = Path("packages/lazarus")


def package(group):
    return "config_fp" if group == "core" else "config_fp_" + group


def check_owners():
    seen = set()
    for group in GROUPS:
        pkg = ROOT / PACKAGES / (package(group) + ".lpk")
        for item in ET.parse(pkg).findall(".//Files/Item"):
            name = item.find("UnitName").get("Value")
            path = pkg.parent / item.find("Filename").get("Value")
            if name.lower() in seen or path.name not in os.listdir(path.parent):
                raise SystemExit(f"Duplicate owner or filename case mismatch for {name}")
            seen.add(name.lower())


def project(folder, group):
    if group in ("core", "sources"):
        example = "Basic" if group == "core" else "Deployment"
        source = (ROOT / "examples" / example / (example + ".lpr")).read_text()
    elif group == "full":
        source = """program Consumer;
{$mode objfpc}{$H+}
uses Classes, Config, Config.Environment, Config.CommandLine, Config.INI, Config.JSON,
     Config.TOML, Config.YAML, Config.DotEnv;
var
  Settings: TConfig;
  Input: TStringStream;
  Source: IConfigSource;
begin
  Settings := TConfig.Create;
  try
    Settings.AddSource(DotEnvText('APP_DB__PORT=5432', 'APP_'));
    Input := TStringStream.Create('APP_DB__HOST=localhost');
    try
      Source := DotEnvStream(Input, 4096, 'APP_');
    finally
      Input.Free;
    end;
    Settings.AddSource(Source);
    if (Settings.GetInteger('db.port') <> 5432) or
       (Settings.GetString('db.host') <> 'localhost') then Halt(1);
    WriteLn('All inputs available');
  finally
    Settings.Free;
  end;
end.
"""
    elif group == "shared":
        source = """program Consumer;
uses Config.EnvKeys, Config.Files;
begin
  if MapEnvironmentKey('APP_DB__HOST', 'APP_') <> 'db.host' then Halt(1);
end.
"""
    else:
        fmt = NAMES[group]
        source = f"""program Consumer;
{{$mode objfpc}}{{$H+}}
uses Config, Config.{fmt};
var C: TConfig;
begin
  C := TConfig.Create;
  try
    C.AddSource({fmt}File('absent', cfOptional));
    C.SetDefault('port', 8080);
    if C.GetInteger('port') <> 8080 then Halt(1);
  finally
    C.Free;
  end;
end.
"""
    (folder / "Consumer.lpr").write_text(source)
    (folder / "Consumer.lpi").write_text(f"""<?xml version="1.0" encoding="UTF-8"?>
<CONFIG>
  <ProjectOptions>
    <Version Value="12"/>
    <General><MainUnit Value="0"/></General>
    <BuildModes Count="1"><Item1 Name="Default" Default="True"/></BuildModes>
    <RequiredPackages Count="1">
      <Item1><PackageName Value="{package(group)}"/></Item1>
    </RequiredPackages>
    <Units Count="1">
      <Unit0><Filename Value="Consumer.lpr"/><IsPartOfProject Value="True"/></Unit0>
    </Units>
  </ProjectOptions>
  <CompilerOptions>
    <Version Value="11"/>
    <Target><Filename Value="Consumer"/></Target>
    <SearchPaths><UnitOutputDirectory Value="units"/></SearchPaths>
  </CompilerOptions>
</CONFIG>
""")


def check(folder, group, deps):
    args = ["lazbuild", f"--pcp={folder / 'pcp'}", "--cpu=x86_64",
            "--os=" + run(["fpc", "-iTO"]).strip(), "--compiler=" + shutil.which("fpc")]
    project(folder, group)
    (folder / PACKAGES).mkdir(parents=True)
    groups = ["core"]
    if group != "core":
        groups.append("shared")
    if group not in groups:
        groups.append(group)
    links = []
    if group in PINS:
        base = dependency(deps, group)
        dest = folder / base.name
        shutil.copytree(base / "src", dest / "src")
        lpk = PACKAGES / (group + "_fp.lpk")
        (dest / PACKAGES).mkdir(parents=True)
        shutil.copy(base / lpk, dest / lpk)
        links.append(dest / lpk)
    for item in groups:
        path = {"core": "src", "shared": "sources/shared",
                "sources": "sources/rtl"}.get(item, "adapters/" + item)
        shutil.copytree(ROOT / path, folder / path)
        lpk = PACKAGES / (package(item) + ".lpk")
        shutil.copy(ROOT / lpk, folder / lpk)
        links.append(folder / lpk)
    run([*args, "--add-package-link", *links], cwd=folder)
    log = run([*args, "--build-all", "--no-write-project", "Consumer.lpi"], cwd=folder)
    if "for x86_64" not in log or "3.2.2" not in log:
        raise SystemExit("Unexpected Lazarus toolchain\n" + log)
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith("APP_")}
    exe = folder / ("Consumer.exe" if os.name == "nt" else "Consumer")
    report = run([exe], cwd=folder, env=env)
    if group == "core" and "Listening on localhost:9000" not in report:
        raise SystemExit("Unexpected Basic output")
    if group == "sources" and "port=8080 source=default" not in report:
        raise SystemExit("Unexpected Deployment output")
    print("PASS", package(group), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", choices=["all", *GROUPS], default="all")
    parser.add_argument("--deps", type=Path, default=ROOT.parent)
    options = parser.parse_args()
    print("Lazarus", run(["lazbuild", "--version"]).strip(), flush=True)
    check_owners()
    for group in GROUPS if options.suite == "all" else [options.suite]:
        with tempfile.TemporaryDirectory(prefix="cfg-laz-") as tmp:
            check(Path(tmp).resolve(), group, options.deps)
