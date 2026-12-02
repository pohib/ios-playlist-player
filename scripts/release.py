#!/usr/bin/env python3
"""Prepare a semantic iOS release from commits since the stable ios-latest tag."""
from __future__ import annotations
import argparse, os, re, subprocess
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT_FILE = ROOT / "project.yml"
CHANGELOG_FILE = ROOT / "CHANGELOG.md"
VERSION_RE = re.compile(r"(?m)^\s*MARKETING_VERSION:\s*['\"]?(\d+\.\d+\.\d+)['\"]?\s*$")
CONVENTIONAL_RE = re.compile(r"^(?P<type>[a-zA-Z][a-zA-Z0-9_-]*)(?:\([^)]*\))?(?P<breaking>!)?:\s*(?P<subject>.+)$")

@dataclass
class Commit:
    subject: str
    body: str

def git(*args: str) -> str:
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()

def read_version() -> tuple[int, int, int]:
    match = VERSION_RE.search(PROJECT_FILE.read_text(encoding="utf-8"))
    if not match:
        raise SystemExit("Не удалось прочитать MARKETING_VERSION из project.yml")
    return tuple(int(part) for part in match.group(1).split("."))

def version_string(version: tuple[int, int, int]) -> str:
    return ".".join(str(part) for part in version)

def bump_version(version: tuple[int, int, int], level: str) -> tuple[int, int, int]:
    major, minor, patch = version
    if level == "major":
        return major + 1, 0, 0
    if level == "minor":
        return major, minor + 1, 0
    return major, minor, patch + 1

def app_code_changed() -> bool:
    try:
        changed = git("diff", "--name-only", "ios-latest..HEAD").splitlines()
    except subprocess.CalledProcessError:
        changed = []
    return any(path.startswith("Sources/") or path in {"project.yml", "Info.plist"} for path in changed)

def localize_subject(subject: str, prefix: str, category_hint: str | None = None) -> str:
    """Keep release notes in Russian even when commit subjects use English."""
    normalized = re.sub(r"\s+", " ", subject).strip()
    if not re.search(r"[A-Za-z]", normalized):
        return normalized
    known = {
        "clear installer error when installation method changes":
            "Сообщение об ошибке установщика скрывается при смене способа установки.",
        "add custom sleep timer duration":
            "Добавлена настройка произвольной длительности таймера сна.",
        "keep changelog and timer ui localized":
            "Возвращена русификация журнала изменений; исправлено отображение таймера.",
        "correct changelog localization pattern":
            "Исправлен шаблон перевода заметок о выпусках на русский язык.",
    }
    key = normalized.lower().rstrip(".")
    if key in known:
        return known[key]
    conventional = re.match(
        r"^[a-zA-Z][a-zA-Z0-9_-]*(?:\((?P<scope>[^)]+)\))?(?:!)?:\s*(?P<subject>.+)$",
        normalized
    )
    scope = conventional.group("scope").lower() if conventional and conventional.group("scope") else ""
    if conventional:
        normalized = conventional.group("subject").strip()
        key = normalized.lower().rstrip(".")
        if key in known:
            return known[key]
    # If there is no explicit translation, keep the real commit subject.
    # A specific English change is more useful than a fabricated generic sentence.
    return normalized


def classify(commit: Commit) -> tuple[str | None, str, str]:
    text = (commit.subject + "\n" + commit.body).strip()
    lowered = text.lower()
    if "[skip release]" in lowered or "no-release" in lowered:
        return None, "Changed", ""
    explicit_bump = re.search(r"\bbump\s*:\s*(major|minor|patch)\b", lowered) or re.match(
        r"^bump(?:\s|$)", commit.subject.lower()
    )
    breaking = re.search(r"(?im)^BREAKING CHANGE:", commit.body) or bool(
        re.match(r"^[^:]+!:", commit.subject)
    )
    # Release tooling, tests and documentation must not create an app release
    # unless the same commit range contains an actual app-code change or an
    # explicit version bump / breaking-change declaration.
    if not app_code_changed() and not explicit_bump and not breaking:
        return None, "Changed", ""
    match = CONVENTIONAL_RE.match(commit.subject)
    prefix = match.group("type").lower() if match else ""
    if re.search(r"(?im)^BREAKING CHANGE:", commit.body) or (match and match.group("breaking")):
        kind = "major"
    else:
        explicit = re.search(r"\bbump\s*:\s*(major|minor|patch)\b", lowered)
        if explicit:
            kind = explicit.group(1)
        elif prefix in {"bump", "fix", "bug", "bugfix", "hotfix", "patch", "perf", "performance",
                        "security", "refactor", "revert", "update", "improve", "change", "remove",
                        "feat", "feature", "add", "new"}:
            # Feature commits are PATCH by default; MINOR requires explicit bump:minor.
            kind = "patch"
        elif prefix in {"docs", "doc", "chore", "ci", "test", "tests", "style", "build", "release"}:
            return None, "Changed", ""
        elif re.search(r"\bbump\b", lowered):
            kind = "patch"
        elif re.search(r"\b(feat|feature|add|new)\b|добав|нов(ая|ый|ое|ые)? функция", lowered):
            kind = "minor"
        elif re.search(r"\b(fix|bug|bugfix|hotfix|patch|update|improve|refactor|perf|security)\b|исправ|улучш|обнов|измен|оптимиз|рефактор", lowered):
            kind = "patch"
        else:
            kind = "patch" if app_code_changed() else None
    subject = match.group("subject").strip() if match else commit.subject.strip()
    if prefix == "bump" or re.search(r"\bbump\b", lowered):
        subject = subject or "Обновление версии приложения"
    if prefix in {"feat", "feature", "add", "new"} or re.search(r"\b(feat|feature|add|new)\b|добав", lowered):
        category = "Added"
    elif prefix in {"fix", "bug", "bugfix", "hotfix", "patch"} or re.search(r"\b(fix|bug|bugfix|hotfix|patch)\b|исправ", lowered):
        category = "Fixed"
    elif prefix == "security" or "security" in lowered or "безопас" in lowered:
        category = "Security"
    elif prefix == "remove" or "удал" in lowered:
        category = "Removed"
    else:
        category = "Changed"
    subject = localize_subject(commit.subject, prefix, category)
    return kind, category, subject

def commits_since_release() -> list[Commit]:
    try:
        raw = git("log", "--no-merges", "--reverse", "--format=%s%x1f%b%x1e", "ios-latest..HEAD")
    except subprocess.CalledProcessError:
        raw = ""
    result = []
    for record in raw.split("\x1e"):
        record = record.strip()
        if record:
            subject, separator, body = record.partition("\x1f")
            result.append(Commit(subject.strip(), body.strip() if separator else ""))
    return result

def pending_release(commits: list[Commit]) -> str | None:
    for commit in commits:
        match = re.match(r"^chore\(release\):\s*v?(\d+\.\d+\.\d+)", commit.subject, re.I)
        if match:
            return match.group(1)
    return None

def prepend_changelog(old: str, notes: str) -> str:
    """Insert release notes after the existing localized top-level heading."""
    heading = re.search(r"(?m)^#\\s+(?:Changelog|Журнал изменений)\\s*$", old, re.IGNORECASE)
    if not heading:
        raise SystemExit("В CHANGELOG.md не найден заголовок # Changelog или # Журнал изменений")
    title = heading.group(0)
    prefix = old[:heading.start()]
    rest = old[heading.end():].lstrip("\\n")
    return prefix + title + "\\n\\n" + notes.rstrip() + "\\n\\n" + rest

def changelog_section(version: str, entries: list[tuple[str, str]]) -> str:
    lines = [f"## {version}", ""]
    order = ["Added", "Fixed", "Security", "Changed", "Removed"]
    labels = {"Added": "Добавлено", "Fixed": "Исправлено", "Security": "Безопасность",
              "Changed": "Изменено", "Removed": "Удалено"}
    for category in order:
        items = [subject for group, subject in entries if group == category and subject]
        if items:
            lines.extend([f"### {labels[category]}", *[f"- {item}" for item in items], ""])
    if len(lines) == 2:
        lines.extend(["### Изменено", "- Обновление версии приложения.", ""])
    return "\n".join(lines).rstrip() + "\n"

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--output", default=os.environ.get("GITHUB_OUTPUT"))
    args = parser.parse_args()
    commits = commits_since_release()
    current = read_version()
    pending = pending_release(commits)
    if pending:
        version = pending
        changelog = CHANGELOG_FILE.read_text(encoding="utf-8")
        found = re.search(rf"(?ms)^##\s+{re.escape(version)}\s*$\n.*?(?=^##\s+|\Z)", changelog)
        notes = found.group(0).strip() if found else f"## {version}\n\nРелиз Playlist Player."
        should_release = True
    else:
        classified = [classify(commit) for commit in commits]
        levels = [item[0] for item in classified if item[0]]
        if not levels and not args.force:
            should_release, version, notes = False, version_string(current), ""
        else:
            level = "major" if "major" in levels else "minor" if "minor" in levels else "patch"
            version = version_string(bump_version(current, level))
            entries = [(category, subject) for kind, category, subject in classified if kind]
            notes = changelog_section(version, entries)
            project = PROJECT_FILE.read_text(encoding="utf-8")
            updated, count = VERSION_RE.subn(f'MARKETING_VERSION: "{version}"', project, count=1)
            if count != 1:
                raise SystemExit("Не удалось обновить MARKETING_VERSION в project.yml")
            PROJECT_FILE.write_text(updated, encoding="utf-8")
            old = CHANGELOG_FILE.read_text(encoding="utf-8")
            CHANGELOG_FILE.write_text(prepend_changelog(old, notes), encoding="utf-8")
            should_release = True
    if args.output:
        with open(args.output, "a", encoding="utf-8") as output:
            output.write(f"version={version}\nshould_release={'true' if should_release else 'false'}\n")
            output.write("notes<<RELEASE_NOTES_EOF\n" + notes.rstrip() + "\nRELEASE_NOTES_EOF\n")
    Path("release-notes.md").write_text(notes, encoding="utf-8")
    print(f"Release: {'yes' if should_release else 'no'}; version: {version}")
    if notes:
        print(notes)

if __name__ == "__main__":
    main()
