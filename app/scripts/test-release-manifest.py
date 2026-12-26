#!/usr/bin/env python3
"""Unit tests for app/scripts/build-release-manifest.py."""

from __future__ import annotations

import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS_DIR = Path(__file__).resolve().parent


def load_module(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, SCRIPTS_DIR / filename)
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


builder = load_module("build_release_manifest", "build-release-manifest.py")


class BuildReleaseManifestTests(unittest.TestCase):
    def test_path_filtering(self):
        self.assertTrue(builder.is_app_user_path("app/Sources/Kalo/UpdateWindow.swift"))
        self.assertTrue(builder.is_app_user_path("app/Sources/Kalo/Locales/ZH.swift"))
        self.assertTrue(builder.is_app_user_path("app/Resources/Info.plist"))

        self.assertFalse(builder.is_app_user_path("README.md"))
        self.assertFalse(builder.is_app_user_path("app/Sources/Kalo/SelfTest.swift"))
        self.assertFalse(builder.is_app_user_path("app/Sources/Kalo/Screenshots.swift"))
        self.assertFalse(builder.is_app_user_path("app/Sources/Kalo/Icon.swift"))
        self.assertFalse(builder.is_app_user_path("app/Resources/AppIcon.icns"))

    def test_sanitize_commit_subject(self):
        self.assertEqual(
            builder.sanitize_commit_subject("feat(updater): add release notes window (#42)"),
            "Add release notes window.",
        )
        self.assertEqual(
            builder.sanitize_commit_subject("Fix popover click reopening bug"),
            "Fix popover click reopening bug.",
        )
        self.assertEqual(
            builder.sanitize_commit_subject("fix: remove leak from a1b2c3d by dev@example.com"),
            "Remove leak from by.",
        )

    def test_deterministic_notes(self):
        maint = builder.build_deterministic_notes([])
        self.assertEqual(maint["kind"], "maintenance")
        self.assertIn("stability", maint["notes"])

        rel = builder.build_deterministic_notes(
            ["Add Apple Reminders integration.", "Fix status item click toggle."]
        )
        self.assertEqual(rel["kind"], "release")
        self.assertEqual(
            rel["notes"],
            "- Add Apple Reminders integration.\n- Fix status item click toggle.",
        )

    def test_llm_validator_guardrails(self):
        good = json.dumps({"kind": "release", "notes": "- Added an in-app update details window."})
        parsed, err = builder.normalize_and_validate_llm_output(good)
        self.assertIsNone(err)
        self.assertEqual(parsed, {"kind": "release", "notes": "- Added an in-app update details window."})

        for bad in (
            json.dumps({"kind": "release", "notes": "- Updated UpdateWindow.swift layout."}),
            json.dumps({"kind": "release", "notes": "- Fixed #12 by @alice."}),
            json.dumps({"kind": "release", "notes": "- \u65b0\u589e\u66f4\u65b0\u5f39\u7a97\u3002"}),
            "not json",
        ):
            parsed, err = builder.normalize_and_validate_llm_output(bad)
            self.assertIsNone(parsed)
            self.assertIsNotNone(err)

    def test_merge_and_build_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            dist = Path(tmp)
            (dist / "Kalo-darwin-arm64.zip").write_bytes(b"arm64-zip-data")
            (dist / "Kalo-darwin-amd64.zip").write_bytes(b"amd64-zip-data-longer")

            m1 = builder.build_manifest(
                dist_dir=dist,
                version="0.0.2",
                tag="v0.0.2",
                repo="godruoyi/Kalo",
                notes="- Added Chinese lunar calendar.",
                kind="release",
                published_at="2026-12-22T08:00:00Z",
            )
            self.assertEqual(m1["version"], "0.0.2")
            self.assertEqual(m1["archives"]["arm64"]["size"], len(b"arm64-zip-data"))
            self.assertEqual([e["tag"] for e in m1["releases"]], ["v0.0.2"])

            m2 = builder.build_manifest(
                dist_dir=dist,
                version="0.0.10",
                tag="v0.0.10",
                repo="godruoyi/Kalo",
                notes="- Added release notes update window.",
                kind="release",
                published_at="2026-12-25T08:00:00Z",
                existing_releases=builder.extract_existing_releases(m1),
            )
            self.assertEqual([e["tag"] for e in m2["releases"]], ["v0.0.10", "v0.0.2"])
            self.assertEqual(m2["notes"], "- Added release notes update window.")


if __name__ == "__main__":
    unittest.main(verbosity=2)
