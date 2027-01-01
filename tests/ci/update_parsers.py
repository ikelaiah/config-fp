"""Find stable parser releases and prepare one review branch per parser version."""

import argparse
import json
from pathlib import Path
import re

from check_core import ROOT, run
from check_files import PARSERS

MANIFEST = Path("tests/ci/parsers.json")
VERSION = r"(?:0|[1-9][0-9]*)"
TAG = re.compile(rf"v({VERSION})\.({VERSION})\.({VERSION})")


def latest(tags):
    versions = [tuple(map(int, match.groups())) for tag in tags if (match := TAG.fullmatch(tag))]
    if not versions:
        raise SystemExit("No stable vMAJOR.MINOR.PATCH release found")
    return max(versions)


def resolve_tag(refs, tag):
    hashes = {ref: sha for sha, ref in (line.split() for line in refs.splitlines())}
    ref = "refs/tags/" + tag
    # An annotated tag names a tag object. Pin its peeled commit instead.
    sha = hashes.get(ref + "^{}", hashes.get(ref, ""))
    if not re.fullmatch("[0-9a-f]{40}", sha):
        raise SystemExit(f"Missing or invalid tag {tag}")
    return sha


def candidate(name):
    repo = f"ikelaiah/{name}-fp"
    tags = run(["gh", "api", "--paginate", f"repos/{repo}/releases?per_page=100",
                "--jq", ".[] | select(.draft == false and .prerelease == false) | .tag_name"])
    version = latest(tags.splitlines())
    current = PARSERS[name]
    previous = latest(["v" + current["version"]])
    if version < previous:
        raise SystemExit(f"{repo} latest release is older than the current pin")
    tag = "v" + ".".join(map(str, version))
    ref = "refs/tags/" + tag
    refs = run(["git", "ls-remote", "--tags", f"https://github.com/{repo}.git", ref, ref + "^{}"])
    sha = resolve_tag(refs, tag)
    if version == previous:
        if sha != current["commit"]:
            raise SystemExit(f"{repo} {tag} moved. Review the existing pin manually.")
        print(f"{repo} {tag} is current")
        return None
    return tag, sha


def update(root, name, tag, sha):
    manifest = root / MANIFEST
    parsers = json.loads(manifest.read_text(encoding="utf-8"))
    old = parsers[name]["version"]
    new = tag[1:]
    parsers[name] = {"version": new, "commit": sha}
    repo = f"https://github.com/ikelaiah/{name}-fp"
    changes = {}
    for path in [root / "README.md", root / "docs/Adapters.md"]:
        text = path.read_text(encoding="utf-8")
        replacements = [(f"{name}-fp {old}", f"{name}-fp {new}")]
        if path.name == "Adapters.md":
            replacements.extend([(f"{repo}/tree/v{old}", f"{repo}/tree/{tag}"),
                                 (f"--branch v{old} {repo}.git", f"--branch {tag} {repo}.git")])
        for before, after in replacements:
            if text.count(before) != 1:
                raise SystemExit(f"Expected exactly one {before!r} in {path}")
            text = text.replace(before, after)
        changes[path] = text
    changes[manifest] = json.dumps(parsers, indent=2) + "\n"
    for path, text in changes.items():
        path.write_text(text, encoding="utf-8")


def prepare(name, output):
    start = run(["git", "rev-parse", "HEAD"]).strip()
    release = candidate(name)
    if not release:
        return
    tag, sha = release
    branch = f"chore/deps/update-{name}-fp-{tag.replace('.', '-')}"
    print(f"{name}-fp {tag} at {sha}")
    if not output:
        return
    pulls = run(["gh", "api", f"repos/ikelaiah/config-fp/pulls?state=all&head=ikelaiah:{branch}"])
    if json.loads(pulls):
        print(f"Already proposed {branch}. Respecting the existing review decision.")
        return
    if run(["git", "ls-remote", "origin", f"refs/heads/{branch}"]).strip():
        raise SystemExit(f"Branch {branch} already exists without a PR. Inspect it manually.")
    if run(["git", "status", "--porcelain"]).strip():
        raise SystemExit("Expected a clean checkout")
    run(["git", "switch", "main"])
    run(["git", "pull", "--ff-only", "origin", "main"])
    if run(["git", "rev-parse", "HEAD"]).strip() != start:
        raise SystemExit("main changed during the release check. Rerun the workflow.")
    run(["git", "switch", "-c", branch])
    update(ROOT, name, tag, sha)
    with output.open("a", encoding="utf-8") as stream:
        print(f"branch={branch}", f"tag={tag}", f"sha={sha}", sep="\n", file=stream)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name", choices=PARSERS)
    parser.add_argument("--output", type=Path, help="Prepare changes and write Actions outputs")
    args = parser.parse_args()
    prepare(args.name, args.output)
