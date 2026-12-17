#!/usr/bin/env python3
"""Build fixed-metadata ZIPs with the standard library. Run from the source root."""
# SPDX-License-Identifier: GPL-3.0-only

import argparse
import re
import stat
from pathlib import Path
from zipfile import ZIP_STORED, ZipFile, ZipInfo


def source_files():
    # Include new, uncommitted sources. Never collect the checkout recursively:
    # it can contain signing configuration, build products and local evidence.
    paths = [Path(name) for name in (
        "LICENSE", "NOTICE", "README.md", "README.en.md",
        "ROADMAP.md", "ROADMAP.en.md", "CLAUDE.md", "RELEASING.md", ".gitignore",
        "build.sh", "release.sh", "test.sh", "packaging/product.zsh",
        "packaging/screennest.rb.template",
        "docs/.nojekyll", "docs/index.html", "docs/site.css", "docs/site.js", "docs/LICENSE.txt",
        "docs/assets/dawn.webp", "docs/assets/dusk.webp",
        "Resources/AppIcon.icns", "Resources/AppIcon.png",
    )]
    for locale in ("zh-Hans", "en"):
        for shot in ("displays", "brightness", "refresh"):
            paths.append(Path(f"docs/assets/readme/{shot}-{locale}.jpg"))
    for pattern in (
        "Sources/*.swift", "Tests/*.swift", "Resources/*.lproj/Localizable.strings",
        "docs/assets/*.png", "docs/assets/*.svg",
        "scripts/*.swift", "scripts/*.sh", "scripts/*.py",
    ):
        paths.extend(Path(".").glob(pattern))
    return paths


def app_files(root):
    # Reject unexpected private files, symlinks and extra executables.
    files = {Path("Contents") / name for name in (
        "Info.plist", "MacOS/ScreenNest", "_CodeSignature/CodeResources",
        "Resources/AppIcon.icns", "Resources/LICENSE", "Resources/NOTICE",
        "Resources/en.lproj/Localizable.strings", "Resources/tr.lproj/Localizable.strings",
        "Resources/zh-Hans.lproj/Localizable.strings",
    )}
    actual = {p.relative_to(root) for p in root.rglob("*") if p.is_symlink() or not p.is_dir()}
    if actual != files:
        raise ValueError(f"Unexpected bundle contents: {actual ^ files}")
    return files


def archive(destination, root, prefix, paths):
    with ZipFile(destination, "x", compression=ZIP_STORED) as output:
        for relative in sorted(paths):
            path = root / relative
            if not path.is_file() or path.is_symlink() or path.resolve() != root.resolve() / relative:
                raise ValueError(f"Expected a regular file inside the package: {path}")
            entry = ZipInfo(f"{prefix}/{relative.as_posix()}", (1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            mode = 0o755 if path.stat().st_mode & 0o111 else 0o644
            entry.external_attr = (stat.S_IFREG | mode) << 16
            output.writestr(entry, path.read_bytes())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    choice = parser.add_mutually_exclusive_group(required=True)
    choice.add_argument("--source-version")
    choice.add_argument("--local-app", type=Path)
    args = parser.parse_args()
    if args.source_version:
        if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", args.source_version):
            parser.error("Use a numeric x.y.z version")
        archive(args.output, Path("."), "ScreenNest-" + args.source_version, source_files())
    else:
        root = args.local_app
        if root.is_symlink() or not root.is_dir():
            parser.error("Expected a real app directory")
        archive(args.output, root, root.name, app_files(root))
