# SPDX-License-Identifier: GPL-3.0-or-later
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from Scripts import release


class ReleaseTests(unittest.TestCase):
    def test_install_window(self):
        settings = release.image_settings()
        self.assertEqual(settings["files"], ["build/Noon.app"])
        self.assertEqual(settings["symlinks"], {"Applications": "/Applications"})
        width, height = settings["window_rect"][1]
        icon = settings["icon_size"]
        app, target = (settings["icon_locations"][key] for key in ("Noon.app", "Applications"))
        self.assertGreaterEqual(icon, 100)
        self.assertEqual(app[1], target[1])
        self.assertEqual(app[0] + target[0], width)
        self.assertLess(app[0] + icon, target[0])
        self.assertGreaterEqual(app[0], icon / 2)
        self.assertGreaterEqual(height - app[1], icon / 2 + 24)

    def test_first_launch_help(self):
        notes = release.release_notes("owner/noon", "v1.0.0")
        self.assertIn("仍要打开", notes)
        self.assertIn("support.apple.com/", notes)

    def test_versions(self):
        self.assertEqual(release.version("v1.2.3"), "1.2.3")
        for stage in ["alpha", "beta", "rc"]:
            tag = f"v1.2.3-{stage}.4"
            self.assertEqual(release.image_path(tag).name, f"Noon-1.2.3-{stage}.4-arm64.dmg")
        for tag in ["1.2.3", "v1.2", "v01.2.3", "v1.2.3-rc", "v1.2.3-x.2", "v1.2.3/extra", "v1.2.3\n"]:
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                release.version(tag)

    def test_annotated_tag(self):
        with patch.object(release, "api", side_effect=[
            {"object": {"type": "tag", "sha": "tag-object"}},
            {"object": {"type": "commit", "sha": "tested"}},
        ]) as api:
            release.check_target("owner/noon", "v1.0.0", "tested")
            api.assert_called_with("repos/owner/noon/git/tags/tag-object")

    def simulate(self, tag, failure=None):
        with tempfile.TemporaryDirectory() as folder:
            image = Path(folder) / release.image_path(tag).name
            image.write_bytes(b"tested disk image")
            digest = release.sha256(image)
            target = "a" * 64
            draft = {"id": 10, "assets": [], "html_url": "https://example.com/release"}
            endpoint = "repos/owner/noon/releases"

            def api(path, *, method="GET", data=None, upload=None, pages=False):
                if "/git/ref/tags/" in path:
                    moved = failure == "moved" and bool(draft["assets"])
                    return {"object": {"type": "commit", "sha": "other" if moved else target}}
                if pages:
                    if failure in ("exists", "draft"):
                        return [[dict(draft, tag_name=tag, draft=failure == "draft")]]
                    return [[]]
                if path == endpoint and method == "POST":
                    self.assertTrue(data["draft"])
                    self.assertIn(image.name, data["body"])
                    self.assertNotIn(".sha256", data["body"])
                    draft.update(data)
                elif upload:
                    self.assertEqual(upload, image)
                    self.assertTrue(draft["draft"])
                    draft["assets"].append({
                        "name": image.name, "state": "uploaded", "size": image.stat().st_size,
                        "digest": "wrong" if failure == "upload" else "sha256:" + digest,
                    })
                elif method == "PATCH":
                    self.assertFalse(failure)
                    self.assertEqual(len(draft["assets"]), 1)
                    draft.update(data)
                return dict(draft)

            with patch.object(release, "api", side_effect=api), patch.object(release, "image_path", return_value=image):
                checksum = "wrong" if failure == "transfer" else digest
                release.publish(tag, "owner/noon", target, checksum)
            return draft

    def test_only_one_verified_asset(self):
        for tag, preview in [("v1.2.3", False), ("v1.2.3-beta.1", True)]:
            published = self.simulate(tag)
            self.assertFalse(published["draft"])
            self.assertEqual(published["prerelease"], preview)
            self.assertEqual(len(published["assets"]), 1)

    def test_existing_release_is_untouched(self):
        self.assertNotIn("tag_name", self.simulate("v1.2.3", "exists"))

    def test_existing_draft_is_not_replaced(self):
        with self.assertRaisesRegex(RuntimeError, "draft already exists"):
            self.simulate("v1.2.3", "draft")

    def test_bad_file_or_moved_tag_stops_before_publish(self):
        for failure in ["transfer", "upload", "moved"]:
            with self.subTest(failure=failure), self.assertRaises(RuntimeError):
                self.simulate("v1.2.3", failure)
