"""Release-mode medians. One fresh process per repetition isolates heap peaks."""

import os
from pathlib import Path
from statistics import median
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]

with tempfile.TemporaryDirectory() as tmp:
    subprocess.run(["fpc", "-B", "-O2", "-Fusrc", f"-FU{tmp}", f"-FE{tmp}",
                    "tests/benchmarks/ConfigBench.lpr"], cwd=ROOT, check=True)
    exe = Path(tmp) / ("ConfigBench.exe" if os.name == "nt" else "ConfigBench")
    print("settings load_ms merge_ms reads_ms before_peak_bytes merge_peak_bytes")
    for size in (100, 1000, 10000):
        rows = []
        for _ in range(5):
            result = subprocess.check_output([exe, str(size)], text=True)
            n, load, merge, reads, hz, before, peak = map(int, result.split())
            if n != size or peak < before:
                raise SystemExit("Invalid measurements")
            rows.append([1000 * t / hz for t in (load, merge, reads)] + [before, peak])
        print(size, *(round(median(column), 3) for column in zip(*rows)), flush=True)
