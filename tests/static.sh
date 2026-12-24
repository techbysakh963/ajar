#!/bin/bash
# Static checks that need no root and no desktop: shellcheck on every shell script,
# no function defined twice in one script (a later definition silently shadows the first),
# Python and JS syntax, JSON metadata.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
fail=0
shell_files=(packaging/arch/PKGBUILD packaging/arch/ajar.install install.sh tools/*.sh bin/ajar libexec/enable libexec/disable tests/*.sh tests/fixtures/*.sh)
shellcheck -x "${shell_files[@]:2}" || fail=1
# These two are parts of makepkg's and pacman's own scripts, so three warnings are wrong here:
# makepkg reads the variables (SC2034), sets $pkgdir (SC2154) and stops at a failed cd (SC2164).
shellcheck -s bash -e SC2034,SC2154,SC2164 "${shell_files[@]:0:2}" || fail=1
for f in "${shell_files[@]}"; do
    dups="$(grep -oE '^[A-Za-z_][A-Za-z0-9_]*\(\)' "$f" | sort | uniq -d)"
    [[ -z "$dups" ]] || { echo "FAIL  $f defines twice: $dups"; fail=1; }
done
for f in tray/ajar-tray share/ajar-ask; do
    python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read(), sys.argv[1])' "$f" || fail=1
done
for f in gnome-extension/*.js tests/*.js; do node --check "$f" || fail=1; done
python3 -m json.tool gnome-extension/metadata.json >/dev/null || fail=1
python3 -m json.tool noctalia-plugin/ajar/translations/en.json >/dev/null || fail=1
# only where Noctalia is installed: it ships the checker for its own plugins
if command -v noctalia >/dev/null; then noctalia plugins lint noctalia-plugin/ajar || fail=1; fi
# every published version string must match bin/ajar (links break silently otherwise)
ver="$(sed -n 's/^readonly VERSION="\(.*\)"/\1/p' bin/ajar)"
for f in README.md site/index.html gnome-extension/metadata.json; do
    stale="$(grep -noE '(v|ajar_|version-name": "|softwareVersion":"|Ajar )[0-9]+\.[0-9]+\.[0-9]+' "$f" | grep -v "$ver" || true)"
    [[ -z "$stale" ]] || { echo "FAIL  $f mentions a version other than $ver:"; echo "$stale"; fail=1; }
done
for f in packaging/arch/PKGBUILD:pkgver=$ver noctalia-plugin/ajar/plugin.toml:"version = \"$ver\""; do
    grep -qxF "${f#*:}" "${f%%:*}" || { echo "FAIL  ${f%%:*} does not say ${f#*:}"; fail=1; }
done
[[ $fail -eq 0 ]] && echo "static: all checks passed" || echo "static: FAILED"
exit $fail
