#!/bin/bash
# Build dist/ajar-<version>-1-any.pkg.tar.zst from this checkout, uncommitted changes included.
# Needs makepkg (base-devel). No root: installing is up to you, with `sudo pacman -U <file>`.
set -euo pipefail
cd "$(dirname "$0")/.."
ver="$(sed -n 's/^readonly VERSION="\(.*\)"/\1/p' bin/ajar)"
build="$(mktemp -d)"; trap 'rm -rf "$build"' EXIT
mkdir -p dist
cp packaging/arch/PKGBUILD packaging/arch/ajar.install "$build/"
# makepkg uses a source file that is already there instead of downloading it. Only files that
# still exist: git also lists ones deleted since the last commit.
git ls-files -co --exclude-standard -z \
    | while IFS= read -r -d '' f; do if [[ -e "$f" || -L "$f" ]]; then printf '%s\0' "$f"; fi; done \
    | tar --null -T - --transform "s|^|ajar-$ver/|S" -czf "$build/ajar-$ver.tar.gz"
(cd "$build" && PKGDEST="$build/out" makepkg -f --nodeps >&2)
pkg="$(find "$build/out" -name 'ajar-*.pkg.tar.*' ! -name '*.sig')"
cp "$pkg" dist/
echo "dist/$(basename "$pkg")"
