#!/usr/bin/env python3
"""Generate Kalo release notes and latest.json with rolling multi-version history.

Used by .github/workflows/app-release.yml (and runnable locally for testing):

    python3 app/scripts/build-release-manifest.py \
        --version 0.0.4 --tag v0.0.4 --prev-tag v0.0.3 \
        --repo godruoyi/Kalo --dist-dir dist \
        --markdown-out release-meta/release-notes.md

Design:
1. Inspects only user-facing macOS app changes (`app/Sources/Kalo/`, `app/Resources/`),
   excluding test/dev generators (`SelfTest.swift`, `Screenshots.swift`, `Icon.swift`).
2. Produces concise user-facing English release notes:
   - Uses DeepSeek if `DEEPSEEK_API_KEY` is configured (with strict output guardrails).
   - Otherwise derives clean Markdown bullets directly from sanitized git commit subjects.
   - Classifies internal-only changes as `kind: "maintenance"`.
3. Merges the new entry into the rolling `releases` history (fetched from the previous
   `latest.json` and/or GitHub Releases API, up to 30 versions, sorted newest first)
   so users jumping across multiple versions see every intermediate release in the
   in-app Update Window.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ARCHES = ("arm64", "amd64")
DEFAULT_MAX_HISTORY = 30
DEFAULT_API_BASE = "https://api.deepseek.com"
DEFAULT_MODEL = "deepseek-chat"
MAINTENANCE_NOTE = "- Under-the-hood stability and reliability improvements."

APP_INCLUDE_PREFIXES = ("app/Sources/Kalo/", "app/Resources/")
EXCLUDED_BASENAMES = {
    "SelfTest.swift",
    "Screenshots.swift",
    "Icon.swift",
}

CONVENTIONAL_PREFIX_RE = re.compile(
    r"^(?:feat|fix|perf|refactor|style|chore|docs|build|ci|test)(?:\([^)]*\))?!?:\s*",
    re.IGNORECASE,
)

SANITIZE_COMMIT_PATTERNS = (
    re.compile(r"(?im)^(?:Co-Authored-By|Signed-off-by|Reviewed-by|Acked-by):.*$"),
    re.compile(r"\s*\(#\d+(?:[-–,\s]+#?\d+)*\)"),
    re.compile(r"\b(?:PR\s*)?#\d+(?:\s*[-–/]\s*#?\d+)*", re.IGNORECASE),
    re.compile(r"\b[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}\b"),
    re.compile(r"\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b"),
)

FORBIDDEN_LLM_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("email address", re.compile(r"\b[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}\b")),
    ("handle/mention", re.compile(r"(?<!\w)@[A-Za-z0-9_-]{2,}")),
    ("source/config filename", re.compile(r"\b[\w-]+\.(?:swift|py|yml|yaml|json|plist|sh)\b", re.IGNORECASE)),
    ("PR/issue number", re.compile(r"(?:PR\s*)?#\d+", re.IGNORECASE)),
    ("internal test reference", re.compile(r"\b(?:SelfTest|selftest|unit\s+tests?)\b", re.IGNORECASE)),
    ("git commit hash", re.compile(r"\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,40}\b")),
    ("non-English CJK text", re.compile(r"[\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]")),
)

SYSTEM_PROMPT = """You write concise, user-facing English release notes for Kalo, a lightweight macOS menu bar clock, calendar, reminders, and one-click meeting launcher app.

Rules:
1. Write ONLY in clear, natural English for end users.
2. Focus strictly on real user-visible features, UI improvements, performance improvements, and bug fixes evidenced in the provided changes. Never invent features.
3. Merge related commits into a single cohesive bullet point.
4. Return 1 to 6 concise bullets. Each bullet must start with "- " and an action verb like "Added", "Improved", "Fixed", or "Updated" (one sentence per bullet, <= 160 characters).
5. NEVER mention filenames, Swift/AppKit/SwiftUI identifiers, tests, CI, PR/issue numbers, commit hashes, or developer names.
6. If there are NO user-visible changes, return:
   {"kind": "maintenance", "notes": "- Under-the-hood stability and reliability improvements."}

Respond with a single JSON object matching this exact schema:
{"kind": "release" | "maintenance", "notes": "- ...\\n- ..."}"""


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def version_key(version: str) -> tuple[int, int, int]:
    cleaned = version.strip().lstrip("vV")
    cleaned = re.split(r"[-+]", cleaned, maxsplit=1)[0]
    parts = [int(p) for p in re.findall(r"\d+", cleaned)]
    while len(parts) < 3:
        parts.append(0)
    return (parts[0], parts[1], parts[2])


def run_git(args: list[str], cwd: Path | None = None) -> str:
    proc = subprocess.run(
        ["git", *args],
        cwd=str(cwd) if cwd else None,
        capture_output=True,
        text=True,
        check=True,
    )
    return proc.stdout


def is_app_user_path(path: str) -> bool:
    if not path.startswith(APP_INCLUDE_PREFIXES):
        return False
    base = Path(path).name
    if base in EXCLUDED_BASENAMES:
        return False
    if path.endswith((".icns", ".png", ".jpg", ".jpeg", ".pdf")):
        return False
    return True


def detect_prev_tag(to_ref: str, exclude_tag: str = "", cwd: Path | None = None) -> str:
    raw = run_git(["tag", "--list", "v*", "--merged", to_ref, "--sort=-v:refname"], cwd=cwd)
    for line in raw.splitlines():
        tag = line.strip()
        if not tag:
            continue
        if exclude_tag and tag == exclude_tag:
            continue
        return tag
    return ""


def changed_app_files(from_ref: str, to_ref: str, cwd: Path | None = None) -> list[str]:
    if from_ref:
        raw = run_git(["diff", "--name-only", f"{from_ref}..{to_ref}", "--", *APP_INCLUDE_PREFIXES], cwd=cwd)
    else:
        raw = run_git(["ls-files", "--", *APP_INCLUDE_PREFIXES], cwd=cwd)
    return [line.strip() for line in raw.splitlines() if line.strip() and is_app_user_path(line.strip())]


def sanitize_commit_subject(subject: str) -> str:
    cleaned = subject.strip()
    cleaned = CONVENTIONAL_PREFIX_RE.sub("", cleaned)
    for pat in SANITIZE_COMMIT_PATTERNS:
        cleaned = pat.sub("", cleaned)
    cleaned = re.sub(r"[ \t]{2,}", " ", cleaned).strip(" -:;.")
    if not cleaned:
        return ""
    if cleaned[0].islower():
        cleaned = cleaned[0].upper() + cleaned[1:]
    if not cleaned.endswith((".", "!", "?")):
        cleaned += "."
    return cleaned


def collect_commit_subjects(from_ref: str, to_ref: str, app_files: list[str], cwd: Path | None = None) -> list[str]:
    if not app_files:
        return []
    rev_range = f"{from_ref}..{to_ref}" if from_ref else to_ref
    raw = run_git(["log", rev_range, "--no-merges", "--format=%s", "--", *app_files], cwd=cwd)
    subjects: list[str] = []
    seen: set[str] = set()
    for line in raw.splitlines():
        cleaned = sanitize_commit_subject(line)
        key = cleaned.lower()
        if cleaned and key not in seen:
            seen.add(key)
            subjects.append(cleaned)
    return subjects


def build_deterministic_notes(subjects: list[str], max_bullets: int = 8) -> dict[str, str]:
    if not subjects:
        return {"kind": "maintenance", "notes": MAINTENANCE_NOTE}
    bullets = [f"- {s}" for s in subjects[:max_bullets]]
    return {"kind": "release", "notes": "\n".join(bullets)}


def resolve_endpoint(api_base: str) -> str:
    base = api_base.rstrip("/")
    if base.endswith("/chat/completions"):
        return base
    if base.endswith("/v1"):
        return f"{base}/chat/completions"
    return f"{base}/v1/chat/completions"


def normalize_and_validate_llm_output(raw_text: str) -> tuple[dict[str, str] | None, str | None]:
    text = raw_text.strip()
    if text.startswith("```"):
        text = re.sub(r"^```(?:json)?\s*", "", text)
        text = re.sub(r"\s*```$", "", text)
    try:
        obj = json.loads(text)
    except json.JSONDecodeError as exc:
        return None, f"invalid JSON: {exc}"
    if not isinstance(obj, dict):
        return None, "response must be a JSON object"
    kind = str(obj.get("kind", "")).strip().lower()
    if kind not in ("release", "maintenance"):
        return None, f"invalid kind: {kind!r}"
    raw_notes = str(obj.get("notes", "")).strip()
    if not raw_notes:
        return None, "notes field is empty"

    bullets: list[str] = []
    for line in raw_notes.splitlines():
        item = re.sub(r"^(?:[-*•]\s*|\d+\.\s*)", "", line.strip()).strip()
        if not item:
            continue
        if len(item) > 200:
            return None, f"bullet too long ({len(item)} chars)"
        bullets.append(f"- {item}")

    if not bullets or len(bullets) > 6:
        return None, f"unexpected bullet count ({len(bullets)})"
    normalized = "\n".join(bullets)
    for label, pattern in FORBIDDEN_LLM_PATTERNS:
        m = pattern.search(normalized)
        if m:
            return None, f"forbidden {label} detected ({m.group(0)!r})"
    if kind == "maintenance" and len(bullets) > 1:
        normalized = bullets[0]
    return {"kind": kind, "notes": normalized}, None


def try_generate_llm_notes(
    version: str,
    subjects: list[str],
    api_key: str,
    api_base: str = DEFAULT_API_BASE,
    model: str = DEFAULT_MODEL,
) -> dict[str, str] | None:
    if not api_key or not subjects:
        return None
    user_prompt = (
        f"Release version: v{version.lstrip('v')}\n\n"
        "## Commits touching the macOS app\n"
        + "\n".join(f"- {s}" for s in subjects)
    )
    payload = {
        "model": model,
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": user_prompt},
        ],
        "temperature": 0.2,
        "max_tokens": 500,
        "response_format": {"type": "json_object"},
    }
    req = urllib.request.Request(
        resolve_endpoint(api_base),
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "User-Agent": "Kalo-ReleaseNotes/1.0",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            body = json.loads(resp.read().decode("utf-8"))
        raw = str(body["choices"][0]["message"]["content"]).strip()
        result, err = normalize_and_validate_llm_output(raw)
        if result is not None:
            return result
        print(f"::warning::LLM release notes rejected ({err}); using commit summary", file=sys.stderr)
    except Exception as exc:  # noqa: BLE001
        print(f"::warning::LLM release notes failed ({exc}); using commit summary", file=sys.stderr)
    return None


def generate_notes(
    from_ref: str,
    to_ref: str,
    version: str,
    api_key: str = "",
    api_base: str = DEFAULT_API_BASE,
    model: str = DEFAULT_MODEL,
    cwd: Path | None = None,
) -> dict[str, str]:
    files = changed_app_files(from_ref, to_ref, cwd=cwd)
    if not files:
        return {"kind": "maintenance", "notes": MAINTENANCE_NOTE}
    subjects = collect_commit_subjects(from_ref, to_ref, files, cwd=cwd)
    if not subjects:
        return {"kind": "maintenance", "notes": MAINTENANCE_NOTE}
    llm_result = try_generate_llm_notes(
        version=version,
        subjects=subjects,
        api_key=api_key,
        api_base=api_base,
        model=model,
    )
    if llm_result is not None:
        return llm_result
    return build_deterministic_notes(subjects)


def normalize_release_entry(entry: dict) -> dict | None:
    if not isinstance(entry, dict):
        return None
    tag = str(entry.get("tag") or "").strip()
    version = str(entry.get("version") or tag.lstrip("vV")).strip()
    if not version:
        return None
    if not tag:
        tag = f"v{version}"
    published_at = str(entry.get("publishedAt") or entry.get("published_at") or "").strip()
    release_url = str(entry.get("releaseURL") or entry.get("release_url") or "").strip()
    kind = str(entry.get("kind") or "release").strip().lower()
    if kind not in ("release", "maintenance"):
        kind = "release"
    notes = str(entry.get("notes") or "").strip()

    normalized: dict[str, str] = {
        "version": version,
        "tag": tag,
        "kind": kind,
        "notes": notes,
    }
    if published_at:
        normalized["publishedAt"] = published_at
    if release_url:
        normalized["releaseURL"] = release_url
    return normalized


def extract_existing_releases(existing_manifest: dict | None) -> list[dict]:
    if not isinstance(existing_manifest, dict):
        return []
    raw_list = existing_manifest.get("releases")
    entries: list[dict] = []
    if isinstance(raw_list, list):
        for item in raw_list:
            norm = normalize_release_entry(item)
            if norm is not None:
                entries.append(norm)
    elif existing_manifest.get("version"):
        top_notes = str(existing_manifest.get("notes") or "").strip()
        if top_notes:
            norm = normalize_release_entry(
                {
                    "version": existing_manifest.get("version"),
                    "tag": existing_manifest.get("tag"),
                    "publishedAt": existing_manifest.get("publishedAt") or existing_manifest.get("published_at"),
                    "releaseURL": existing_manifest.get("releaseURL") or existing_manifest.get("release_url"),
                    "kind": "release",
                    "notes": top_notes,
                }
            )
            if norm is not None:
                entries.append(norm)
    return entries


def merge_releases(
    existing: list[dict], new_entry: dict, max_history: int = DEFAULT_MAX_HISTORY
) -> list[dict]:
    by_version: dict[tuple[int, int, int], dict] = {}
    for item in existing:
        norm = normalize_release_entry(item)
        if norm is not None:
            by_version[version_key(norm["version"])] = norm
    norm_new = normalize_release_entry(new_entry)
    if norm_new is not None:
        by_version[version_key(norm_new["version"])] = norm_new

    merged = sorted(
        by_version.values(),
        key=lambda e: (version_key(e["version"]), e.get("publishedAt", "")),
        reverse=True,
    )
    if max_history > 0:
        merged = merged[:max_history]
    return merged


def fetch_json(url: str, headers: dict[str, str] | None = None, timeout: int = 12) -> object | None:
    req = urllib.request.Request(url, headers=headers or {"User-Agent": "Kalo-ReleaseBuilder/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except Exception:  # noqa: BLE001
        return None


def fetch_previous_releases(repo: str, history_file: str = "", gh_token: str = "") -> list[dict]:
    entries: list[dict] = []

    if history_file:
        path = Path(history_file)
        if path.is_file():
            try:
                data = json.loads(path.read_text(encoding="utf-8"))
                entries.extend(extract_existing_releases(data))
            except (OSError, json.JSONDecodeError) as exc:
                print(f"::warning::failed to parse history file {path}: {exc}", file=sys.stderr)
        return entries

    # 1. Fetch existing latest.json from the previous GitHub Release.
    latest_url = f"https://github.com/{repo}/releases/latest/download/latest.json"
    latest_data = fetch_json(latest_url)
    if isinstance(latest_data, dict):
        entries.extend(extract_existing_releases(latest_data))

    # 2. Backfill from GitHub Releases API (captures releases created before `releases[]` existed).
    api_headers = {
        "User-Agent": "Kalo-ReleaseBuilder/1.0",
        "Accept": "application/vnd.github+json",
    }
    if gh_token:
        api_headers["Authorization"] = f"Bearer {gh_token}"
    api_data = fetch_json(f"https://api.github.com/repos/{repo}/releases?per_page=30", headers=api_headers)
    if isinstance(api_data, list):
        existing_versions = {version_key(e["version"]) for e in entries}
        for item in api_data:
            if not isinstance(item, dict) or item.get("draft") or item.get("prerelease"):
                continue
            tag = str(item.get("tag_name") or "").strip()
            version = tag.lstrip("vV")
            if not version or version_key(version) in existing_versions:
                continue
            norm = normalize_release_entry(
                {
                    "version": version,
                    "tag": tag,
                    "publishedAt": item.get("published_at"),
                    "releaseURL": item.get("html_url"),
                    "kind": "release",
                    "notes": item.get("body") or "",
                }
            )
            if norm is not None:
                entries.append(norm)
                existing_versions.add(version_key(version))

    return entries


def build_manifest(
    dist_dir: Path,
    version: str,
    tag: str,
    repo: str,
    notes: str,
    kind: str = "release",
    published_at: str = "",
    existing_releases: list[dict] | None = None,
    max_history: int = DEFAULT_MAX_HISTORY,
) -> dict:
    archives: dict[str, dict] = {}
    for arch in ARCHES:
        zip_path = dist_dir / f"Kalo-darwin-{arch}.zip"
        if not zip_path.is_file():
            raise FileNotFoundError(f"Missing release archive: {zip_path}")
        archives[arch] = {
            "url": f"https://github.com/{repo}/releases/download/{tag}/{zip_path.name}",
            "sha256": sha256_file(zip_path),
            "size": zip_path.stat().st_size,
        }

    ts = published_at or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    release_url = f"https://github.com/{repo}/releases/tag/{tag}"
    current_entry = {
        "version": version,
        "tag": tag,
        "publishedAt": ts,
        "kind": kind if kind in ("release", "maintenance") else "release",
        "notes": notes.strip(),
        "releaseURL": release_url,
    }
    releases = merge_releases(existing_releases or [], current_entry, max_history=max_history)

    return {
        "version": version,
        "tag": tag,
        "publishedAt": ts,
        "releaseURL": release_url,
        "notes": notes.strip(),
        "archives": archives,
        "releases": releases,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Build Kalo release notes and latest.json.")
    parser.add_argument("--version", required=True, help="Release version without v prefix (e.g. 0.0.4)")
    parser.add_argument("--tag", default="", help="Release git tag (default: v<version>)")
    parser.add_argument("--prev-tag", default="", help="Previous release tag (default: auto-detect)")
    parser.add_argument("--to-ref", default="HEAD", help="Target git ref (default: HEAD)")
    parser.add_argument("--repo", default="godruoyi/Kalo", help="GitHub repository slug (owner/name)")
    parser.add_argument("--dist-dir", required=True, help="Directory containing Kalo-darwin-*.zip archives")
    parser.add_argument("--manifest-out", default="", help="Output path for latest.json (default: <dist-dir>/latest.json)")
    parser.add_argument("--markdown-out", default="", help="Optional output path for Markdown release notes")
    parser.add_argument("--history-file", default="", help="Optional local latest.json to merge release history from")
    parser.add_argument("--max-history", type=int, default=DEFAULT_MAX_HISTORY)
    parser.add_argument("--api-key", default=os.environ.get("DEEPSEEK_API_KEY", "").strip())
    parser.add_argument("--api-base", default=os.environ.get("DEEPSEEK_API_BASE", "").strip() or DEFAULT_API_BASE)
    parser.add_argument("--model", default=os.environ.get("DEEPSEEK_MODEL", "").strip() or DEFAULT_MODEL)
    parser.add_argument("--gh-token", default=os.environ.get("GH_TOKEN", "").strip())
    args = parser.parse_args()

    version = args.version.strip().lstrip("vV")
    tag = args.tag.strip() or f"v{version}"
    prev_tag = args.prev_tag.strip() or detect_prev_tag(args.to_ref, exclude_tag=tag)

    note_result = generate_notes(
        from_ref=prev_tag,
        to_ref=args.to_ref,
        version=version,
        api_key=args.api_key,
        api_base=args.api_base,
        model=args.model,
    )

    existing_releases = fetch_previous_releases(
        repo=args.repo,
        history_file=args.history_file,
        gh_token=args.gh_token,
    )

    dist_dir = Path(args.dist_dir).resolve()
    manifest = build_manifest(
        dist_dir=dist_dir,
        version=version,
        tag=tag,
        repo=args.repo,
        notes=note_result["notes"],
        kind=note_result["kind"],
        existing_releases=existing_releases,
        max_history=args.max_history,
    )

    manifest_out = Path(args.manifest_out) if args.manifest_out else dist_dir / "latest.json"
    manifest_out.parent.mkdir(parents=True, exist_ok=True)
    manifest_out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if args.markdown_out:
        md_path = Path(args.markdown_out)
        md_path.parent.mkdir(parents=True, exist_ok=True)
        md_path.write_text(note_result["notes"].strip() + "\n", encoding="utf-8")

    print(
        f"Generated {manifest_out} for {tag} "
        f"(kind={note_result['kind']}, history={len(manifest['releases'])})"
    )


if __name__ == "__main__":
    main()
