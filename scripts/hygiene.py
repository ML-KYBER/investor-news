#!/usr/bin/env python3
import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
IMAGES = ROOT / "docs/images"
MEDIA = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".mp4", ".m4a"}
LARGEST_FILE = 4 * 1024 * 1024
LARGEST_TOTAL = 60 * 1024 * 1024
EM_DASH = "\u2014"
DOT_DIVIDER = " \u00b7 "
JUNK = re.compile(r"(^|/)(\._[^/]*|\.DS_Store|Thumbs\.db|xcuserdata|DerivedData|\.build)(/|$)")
FENCE = re.compile(r"^(```|~~~).*?^\1[^\n]*$", re.M | re.S)
CODE = re.compile(r"`[^`\n]*`")
MARKDOWN_LINK = re.compile(r"\]\(<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\)")
HTML_LINK = re.compile(r"\b(?:src|srcset|href|poster)=\"([^\"]+)\"")
HTML_ANCHOR = re.compile(r"\b(?:id|name)=\"([^\"]+)\"")
OUTSIDE = re.compile(r"^(?:[a-z][a-z0-9+.-]*:|//)", re.I)


def repository_files():
    command = ["git", "-C", str(ROOT), "ls-files", "-co", "--exclude-standard", "-z"]
    names = subprocess.run(command, capture_output=True, text=True, check=True).stdout.split("\0")
    return sorted({name for name in names if name and (ROOT / name).is_file()})


def with_folders(names):
    known = set(names)
    for name in names:
        known.update(str(parent) for parent in Path(name).parents)
    return known


def blank(match):
    return re.sub(r"[^\n]", " ", match.group())


def anchors(text):
    found, seen = set(HTML_ANCHOR.findall(text)), {}
    for line in FENCE.sub(blank, text).splitlines():
        heading = re.match(r"#{1,6}\s+(.*?)\s*#*$", line)
        if not heading:
            continue
        title = re.sub(r"!?\[([^\]]*)\]\([^)]*\)|<[^>]+>", r"\1", heading.group(1))
        slug = re.sub(r"[^\w\- ]", "", title.lower()).replace(" ", "-")
        count = seen.get(slug, 0)
        seen[slug] = count + 1
        found.add(f"{slug}-{count}" if count else slug)
    return found


def check_files(names):
    problems, media = [], 0
    for name in names:
        size = (ROOT / name).stat().st_size
        if JUNK.search(name):
            problems.append(f"{name}: does not belong in the repository")
        if size > LARGEST_FILE:
            problems.append(f"{name}: {size / 1048576:.1f} MB, the limit is {LARGEST_FILE // 1048576}")
        if Path(name).suffix.lower() in MEDIA:
            media += size
    if media > LARGEST_TOTAL:
        problems.append(f"pictures and films take {media / 1048576:.0f} MB, the limit is {LARGEST_TOTAL // 1048576}")
    return problems


def check_text(names):
    problems = []
    for name in names:
        if Path(name).suffix.lower() in MEDIA:
            continue
        try:
            lines = (ROOT / name).read_text(encoding="utf-8").splitlines()
        except UnicodeDecodeError:
            continue
        for number, line in enumerate(lines, 1):
            if EM_DASH in line:
                problems.append(f"{name}:{number}: a long dash")
            if name.endswith(".md") and DOT_DIVIDER in line:
                problems.append(f"{name}:{number}: a dot as a divider")
    return problems


def check_links(names):
    problems, known = [], with_folders(names)
    pages = {name: (ROOT / name).read_text(encoding="utf-8") for name in names if name.endswith(".md")}
    targets = {name: anchors(text) for name, text in pages.items()}
    count = 0
    for name, text in pages.items():
        text = CODE.sub(blank, FENCE.sub(blank, text))
        for match in [*MARKDOWN_LINK.finditer(text), *HTML_LINK.finditer(text)]:
            link = match.group(1)
            if OUTSIDE.match(link):
                continue
            count += 1
            where = f"{name}:{text.count(chr(10), 0, match.start()) + 1}"
            path, _, anchor = unquote(link).partition("#")
            target = name
            if path:
                full = (ROOT / name).parent.joinpath(path).resolve()
                target = str(full.relative_to(ROOT)) if full.is_relative_to(ROOT) else path
            if target not in known:
                problems.append(f"{where}: {link} leads nowhere")
            elif anchor and target in targets and anchor not in targets[target]:
                problems.append(f"{where}: {link} has no such heading")
    return problems, count


def check_pictures(names):
    problems, known = [], set(names)
    listed = set()
    for entry in json.loads((IMAGES / "index.json").read_text(encoding="utf-8")):
        for path in filter(None, (entry["file"], entry.get("poster"))):
            target = str((IMAGES / path).resolve().relative_to(ROOT))
            listed.add(target)
            if target not in known:
                problems.append(f"docs/images/index.json: {path} is missing")
    for name in names:
        if name.startswith(("docs/images/", "docs/films/")) and not name.endswith(".json") and name not in listed:
            problems.append(f"{name}: not in docs/images/index.json")
    return problems


def main():
    names = repository_files()
    links, count = check_links(names)
    problems = [*check_files(names), *check_text(names), *links, *check_pictures(names)]
    for problem in problems:
        print(problem)
    print(f"{len(names)} files and {count} links looked at, {len(problems) or 'no'} problem{'' if len(problems) == 1 else 's'}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
