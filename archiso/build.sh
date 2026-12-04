#!/usr/bin/env bash
# Build the Onyx One installer ISO.
# Runs on Arch Linux (or an archlinux container) as root with archiso installed:
#   sudo pacman -S --needed archiso
#   sudo ./archiso/build.sh [version]          -> out/onyx-one-<version>-x86_64.iso
set -euo pipefail

REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
VERSION=${1:-${ONYX_VERSION:-dev-$(date +%Y%m%d)}}
WORK=${WORK_DIR:-/tmp/onyx-archiso}
OUT=${OUT_DIR:-$REPO/out}
RELENG=/usr/share/archiso/configs/releng

[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
[[ -d $RELENG ]] || { echo "archiso not installed ($RELENG missing)." >&2; exit 1; }

rm -rf "$WORK"; mkdir -p "$WORK" "$OUT"
PROFILE=$WORK/profile
cp -r "$RELENG" "$PROFILE"

# 1. Packages: releng + ours (deduplicated, comments stripped)
{ cat "$PROFILE/packages.x86_64"; grep -vE '^\s*(#|$)' "$REPO/archiso/packages.extra"; } \
  | grep -vE '^\s*(#|$)' | sort -u >"$PROFILE/packages.tmp"
mv "$PROFILE/packages.tmp" "$PROFILE/packages.x86_64"

# 2. Live filesystem overlay: installer, autostart, release tag, appliance payload
cp -r "$REPO/archiso/airootfs/." "$PROFILE/airootfs/"
cat "$REPO/archiso/zlogin.append" >>"$PROFILE/airootfs/root/.zlogin"
mkdir -p "$PROFILE/airootfs/etc"
echo "$VERSION" >"$PROFILE/airootfs/etc/onyx-release"
mkdir -p "$PROFILE/airootfs/opt/onyx-one"
for item in README.md gfn.conf install.sh phases files LICENSE; do
  [[ -e $REPO/$item ]] && cp -r "$REPO/$item" "$PROFILE/airootfs/opt/onyx-one/"
done

# 3. ISO identity + permissions (mkarchiso resets modes; set the ones that matter)
sed -i -E \
  -e 's|^iso_name=.*|iso_name="onyx-one"|' \
  -e "s|^iso_label=.*|iso_label=\"ONYX_\$(date --date=\"@\${SOURCE_DATE_EPOCH:-\$(date +%s)}\" +%Y%m)\"|" \
  -e 's|^iso_publisher=.*|iso_publisher="Onyx One <https://github.com/ParkPilot-AI/onyx-one>"|' \
  -e 's|^iso_application=.*|iso_application="Onyx One installer"|' \
  -e "s|^iso_version=.*|iso_version=\"$VERSION\"|" \
  "$PROFILE/profiledef.sh"
cat >>"$PROFILE/profiledef.sh" <<'PERMS'
file_permissions+=(
  ["/usr/local/bin/onyx-install"]="0:0:755"
  ["/opt/onyx-one/install.sh"]="0:0:755"
)
PERMS

# 4. Build
mkarchiso -v -w "$WORK/work" -o "$OUT" "$PROFILE"

iso=$(ls -t "$OUT"/onyx-one-*.iso | head -1)
(cd "$OUT" && sha256sum "$(basename "$iso")" >"$(basename "$iso").sha256")
echo "Built: $iso ($(du -h "$iso" | cut -f1))"
