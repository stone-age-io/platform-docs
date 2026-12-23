#!/usr/bin/env python3
"""Check that every relative link in docs/ points at a page and heading that exist.

    scripts/check-links.py [docs-dir]

External links are not checked, so this needs no network. Heading ids follow
pb-wiki: like GitHub's, with repeated hyphens collapsed.
"""
import re
import sys
from pathlib import Path

root = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent.parent / "docs").resolve()


def slug(heading):
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", heading)  # a link keeps its text
    text = re.sub(r"[^\w\s-]", "", text.lower())
    return re.sub(r"[\s-]+", "-", text).strip("-")


def parse(path):
    """Return (heading ids, [(line number, link)]), skipping fenced code."""
    ids, links, fenced = set(), [], False
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if re.match(r"\s*(```|~~~)", line):
            fenced = not fenced
        if fenced:
            continue
        if m := re.match(r"#{1,6}\s+(.*)", line):
            base = name = slug(m[1])
            n = 0
            while name in ids:  # a repeated heading gets -1, -2, ...
                n += 1
                name = f"{base}-{n}"
            ids.add(name)
        links += [(number, link) for link in re.findall(r"\]\(([^)\s]+)\)", line)]
    return ids, links


pages = {p.resolve(): parse(p) for p in root.rglob("*.md")}
checked = broken = 0
for page, (_, links) in sorted(pages.items()):
    for number, link in links:
        if re.match(r"[a-z]+:|/", link):
            continue
        checked += 1
        target, _, anchor = link.partition("#")
        dest = (page.parent / target).resolve() if target else page
        if dest not in pages:
            problem = "no such page"
        elif anchor and re.sub(r"-+", "-", anchor).strip("-") not in pages[dest][0]:
            problem = "no such heading"
        else:
            continue
        broken += 1
        print(f"{page.relative_to(root)}:{number}: {problem}: {link}")

print(f"{checked} links checked, {broken} broken")
sys.exit(1 if broken or not checked else 0)
