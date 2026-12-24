#!/bin/bash
# Arch package test: install, state machine against Arch's real sudo, misuse, removal.
# Runs in a throwaway container. Like tests/matrix.sh it calls the root helper the way pkexec
# would, which is only possible as root inside the container. Nothing touches the host.
#
#   tools/build-arch.sh && tests/arch.sh
#   tests/arch.sh --inside <package>     (as root, in an Arch container you made yourself)
set -uo pipefail

if [[ "${1:-}" != --inside ]]; then
    repo="$(cd "$(dirname "$0")/.." && pwd)"
    engine="$(command -v docker || command -v podman)" || { echo "needs docker or podman" >&2; exit 2; }
    pkg="$(cd "$repo" && find dist -name 'ajar-*-any.pkg.tar.zst' | sort -V | tail -1)"
    [[ -n "$pkg" ]] || { echo "run tools/build-arch.sh first" >&2; exit 2; }
    exec "$engine" run --rm -v "$repo:/src:ro" archlinux:latest bash -c \
        "pacman -Syu --noconfirm --needed sudo polkit python python-gobject libnotify procps-ng >/dev/null 2>&1
         /src/tests/arch.sh --inside /src/$pkg"
fi

package="$2"; H=/usr/lib/ajar
pass=0; fail=0
ok(){ echo "PASS  $1"; pass=$((pass+1)); }
no(){ echo "FAIL  $1"; fail=$((fail+1)); }
t(){ local n="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$n"; else no "$n"; fi; }
f(){ local n="$1"; shift; if "$@" >/dev/null 2>&1; then no "$n"; else ok "$n"; fi; }
# shellcheck disable=SC2317,SC2329  # not unreachable: t and f call as and says by name
as(){ local u="$1"; shift; runuser -u "$u" -- "$@"; }
# shellcheck disable=SC2317,SC2329  # as above
says(){ local out; out="$(as alice ajar status --json)"; [[ "$out" == *"$1"* ]]; }
helper(){ env PKEXEC_UID="$(id -u "$1")" "$H/$2"; }

printf '%%wheel ALL=(ALL:ALL) ALL\n' > /etc/sudoers.d/10-wheel; chmod 440 /etc/sudoers.d/10-wheel
id alice >/dev/null 2>&1 || useradd -m -G wheel -s /bin/bash alice
id carol >/dev/null 2>&1 || useradd -m -s /bin/bash carol      # no sudo rights at all

echo "== install"
if pacman -U --noconfirm "$package" > /tmp/install.log 2>&1; then ok "pacman -U"; else
    no "pacman -U"; tail -20 /tmp/install.log
    exit 1   # every "refuses" check below would pass for the wrong reason
fi
t "helpers root-owned 0755"        test "$(stat -c '%a %U' $H/enable $H/disable | sort -u)" = "755 root"
t "policy names the Arch path"     grep -q '>/usr/lib/ajar/enable<' /usr/share/polkit-1/actions/io.github.techbysakh963.ajar.policy
f "no /usr/libexec left anywhere"  grep -rlF /usr/libexec /usr/bin/ajar /usr/share/polkit-1/actions/io.github.techbysakh963.ajar.policy
f "alice cannot look into sudoers.d (Arch's default)" as alice ls /etc/sudoers.d

echo "== state machine"
t "off at first"                   says '"state":"off","ours":false'
t "enable (as pkexec would)"       helper alice enable
t "on, and known to be Ajar's"     says '"state":"on","ours":true,"external":false'
t "alice really has passwordless sudo" as alice sudo -n true
t "rule is 0440 root"              test "$(stat -c '%a %U' /etc/sudoers.d/90-ajar-alice)" = "440 root"
echo 'alice ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/50-extra; chmod 440 /etc/sudoers.d/50-extra
t "another rule too: on + external" says '"state":"on","ours":true,"external":true'
t "disable (as pkexec would)"      helper alice disable
t "only the other rule: external"  says '"state":"external","ours":false,"external":true'
rm -f /etc/sudoers.d/50-extra
t "off again"                      says '"state":"off","ours":false'
f "alice needs a password again"   as alice sudo -n true

echo "== sudo refuses to list the rules (Defaults listpw=always)"
note=/home/alice/.local/state/ajar/on-since     # what `ajar on` leaves after the password dialog
as alice mkdir -p "$(dirname "$note")"; as alice touch "$note"
echo 'Defaults listpw=always' > /etc/sudoers.d/05-listpw; chmod 440 /etc/sudoers.d/05-listpw
t "off stays off, whatever the note says" says '"state":"off"'
helper alice enable
t "on is shown as unknown, never as off" says '"state":"unknown","ours":true'
helper alice disable
t "off again"                      says '"state":"off"'
rm -f /etc/sudoers.d/05-listpw "$note"

echo "== misuse"
f "enable refuses without pkexec"  $H/enable
f "enable refuses root"            env PKEXEC_UID=0 $H/enable
f "enable refuses a user without sudo rights" helper carol enable
f "  ...and wrote nothing"         test -e /etc/sudoers.d/90-ajar-carol
f "disable --all refused under pkexec" env PKEXEC_UID="$(id -u alice)" $H/disable --all

echo "== messages"
t "doctor knows wheel"             bash -c "runuser -u alice -- ajar doctor | grep -q 'admin group (wheel)'"
f "doctor never says apt"          bash -c "runuser -u alice -- ajar doctor | grep -q 'apt '"
t "uninstall says pacman"          bash -c "runuser -u alice -- ajar uninstall | grep -q 'pacman -Rs ajar'"

echo "== remove while it is still on"
helper alice enable
t "pacman -R"                      pacman -R --noconfirm ajar
f "removal closed the door"        test -e /etc/sudoers.d/90-ajar-alice
f "alice needs a password again"   as alice sudo -n true
left="$(find /etc /usr /var/lib -xdev \( -name '*ajar*' -o -name 'io.github.techbysakh963*' \) 2>/dev/null)"
if [[ -z "$left" ]]; then ok "nothing left behind"; else no "files left behind"; echo "$left"; fi
echo "---- $pass passed, $fail failed"
exit $((fail > 0))
