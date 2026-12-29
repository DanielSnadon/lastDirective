#!/usr/bin/env python3
"""Check or explicitly bump Last Directive's canonical semantic version."""
from __future__ import annotations

import argparse
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SEMVER = r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"
PROJECT_RE = re.compile(r'^config/version="([^"]+)"$', re.M)
README_RE = re.compile(r'^(# Last Directive · Последняя директива · )([^\n]+)$', re.M)
RELEASE_RE = re.compile(r'^## (' + SEMVER + r')$', re.M)

def read(root: Path):
    paths = [root / 'project.godot', root / 'README.md', root / 'docs/CHANGELOG.md']
    project, readme, changelog = (p.read_text(encoding='utf-8') for p in paths)
    match = PROJECT_RE.findall(project)
    if len(match) != 1 or not re.fullmatch(SEMVER, match[0]):
        raise ValueError('project.godot must have exactly one MAJOR.MINOR.PATCH version')
    version = match[0]
    titles = README_RE.findall(readme)
    releases = RELEASE_RE.findall(changelog)
    if len(titles) != 1 or titles[0][1] != version:
        raise ValueError('README title does not match project version')
    if not releases or releases[0] != version or len(set(releases)) != len(releases):
        raise ValueError('CHANGELOG must list the current version first, without duplicates')
    return version, paths, (project, readme, changelog)

def bump(root: Path, part: str, note: str) -> str:
    version, paths, (project, readme, changelog) = read(root)
    if not note.strip() or '\n' in note or '\r' in note:
        raise ValueError('a one-line release note is required')
    pieces = list(map(int, version.split('.')))
    i = ('major', 'minor', 'patch').index(part)
    pieces[i] += 1
    pieces[i+1:] = [0] * (2-i)
    result = '.'.join(map(str, pieces))
    if result in RELEASE_RE.findall(changelog):
        raise ValueError('target version already appears in CHANGELOG')
    values = (
        PROJECT_RE.sub(f'config/version="{result}"', project),
        README_RE.sub(lambda m: m[1]+result, readme),
        RELEASE_RE.sub(lambda m: f'## {result}\n\n- {note.strip()}\n\n{m[0]}', changelog, count=1),
    )
    for path, value in zip(paths, values):
        path.write_text(value, encoding='utf-8')
    read(root)
    return result

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('show')
    commands.add_parser('check')
    release = commands.add_parser('bump')
    release.add_argument('part', choices=['patch','minor','major'])
    release.add_argument('--note', required=True)
    args = parser.parse_args()
    try:
        version = bump(args.root, args.part, args.note) if args.command == 'bump' else read(args.root)[0]
    except (OSError, ValueError) as error:
        print(f'Version error: {error}', file=sys.stderr)
        return 1
    print(version)
    return 0

if __name__ == '__main__':
    sys.exit(main())
