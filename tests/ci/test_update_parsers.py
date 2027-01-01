"""Exercise release selection and pin edits without pushing branches or calling GitHub."""

import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import update_parsers as updater


class ReleaseChecks(unittest.TestCase):
    def test_stable_versions_are_numeric(self):
        tags = ["v1.9.0", "v1.10.0", "v2.0.0-rc.1", "v3.0.0\nother", "not-a-tag"]
        self.assertEqual(updater.latest(tags), (1, 10, 0))
        with self.assertRaises(SystemExit):
            updater.latest(["v1.0.0-beta"])

    def test_annotated_and_lightweight_tags(self):
        ref = "refs/tags/v1.0.0"
        refs = "a" * 40 + "\t" + ref
        self.assertEqual(updater.resolve_tag(refs, "v1.0.0"), "a" * 40)
        refs += "\n" + "b" * 40 + "\t" + ref + "^{}"
        self.assertEqual(updater.resolve_tag(refs, "v1.0.0"), "b" * 40)
        with self.assertRaises(SystemExit):
            updater.resolve_tag(refs, "v1.1.0")

    @patch("update_parsers.run")
    def test_current_moved_and_older_releases(self, run):
        current = updater.PARSERS["toml"]
        tag = "v" + current["version"]
        ref = "\trefs/tags/" + tag
        run.side_effect = [tag, current["commit"] + ref, tag, "0" * 40 + ref, "v0.0.0"]
        self.assertIsNone(updater.candidate("toml"))
        with self.assertRaisesRegex(SystemExit, "moved"):
            updater.candidate("toml")
        with self.assertRaisesRegex(SystemExit, "older"):
            updater.candidate("toml")

    @patch("update_parsers.candidate", return_value=("v9.0.0", "b" * 40))
    @patch("update_parsers.run")
    def test_skip_existing_pr_and_protect_unowned_branch(self, run, candidate):
        run.side_effect = ["head", '[{"state":"closed"}]', "head", "[]", "existing"]
        with patch("update_parsers.update") as edit:
            updater.prepare("yaml", Path("unused"))
            with self.assertRaisesRegex(SystemExit, "already exists"):
                updater.prepare("yaml", Path("unused"))
            edit.assert_not_called()

    @patch("update_parsers.run")
    def test_prepare_new_release(self, run):
        sha = "c" * 40
        run.side_effect = ["head", "v99.0.0", sha + "\trefs/tags/v99.0.0",
                           "[]", "", "", "", "", "head", ""]
        with tempfile.TemporaryDirectory() as tmp, patch("update_parsers.update") as edit:
            output = Path(tmp) / "outputs"
            updater.prepare("dotenv", output)
            branch = "chore/deps/update-dotenv-fp-v99-0-0"
            run.assert_called_with(["git", "switch", "-c", branch])
            edit.assert_called_once_with(updater.ROOT, "dotenv", "v99.0.0", sha)
            self.assertEqual(output.read_text().splitlines(),
                             ["branch=" + branch, "tag=v99.0.0", "sha=" + sha])

    def test_update_each_parser_in_isolation(self):
        self.assertEqual(set(updater.PARSERS), {"toml", "yaml", "dotenv"})
        for name, pin in updater.PARSERS.items():
            with self.subTest(name=name), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                for path in [updater.MANIFEST, Path("README.md"), Path("docs/Adapters.md")]:
                    (root / path).parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(updater.ROOT / path, root / path)
                self.assertRegex(pin["commit"], "^[0-9a-f]{40}$")
                updater.update(root, name, "v99.0.0", "b" * 40)
                expected = dict(updater.PARSERS)
                expected[name] = {"version": "99.0.0", "commit": "b" * 40}
                self.assertEqual(json.loads((root / updater.MANIFEST).read_text()), expected)
                docs = (root / "docs/Adapters.md").read_text(encoding="utf-8")
                self.assertIn(f"{name}-fp/tree/v99.0.0", docs)
                self.assertIn(f"--branch v99.0.0 https://github.com/ikelaiah/{name}-fp.git", docs)
                self.assertIn(f"{name}-fp 99.0.0", (root / "README.md").read_text(encoding="utf-8"))
                with self.assertRaisesRegex(SystemExit, "Expected exactly one"):
                    (root / "docs/Adapters.md").write_text("")
                    updater.update(root, name, "v100.0.0", "c" * 40)
                self.assertEqual(json.loads((root / updater.MANIFEST).read_text()), expected)


if __name__ == "__main__":
    unittest.main()
