#!/usr/bin/env bash
# Ionity Business Mind Map (IBMM) | Ionity Global (Pty) Ltd | AEDI
# Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
# Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
#
# Builds the Debian / Ubuntu package and its distribution zip from the committed tree (git archive of HEAD: nothing
# uncommitted, no data/, models/ or secrets):
#
#   tools/make_debian_package.sh <out-dir>
#
# Writes <out-dir>/IBMM_NoteCad_Debian_<version>.zip holding:
#   ibmm-notecad_<version>_amd64.deb   the app in /opt/ibmm-notecad, the `ibmm` command, a menu entry; the Python
#                                      environment is made on install from bundled wheels (Python 3.11-3.14, offline)
#   README_SETUP.md, README_PRODUCT_SCOPE_AND_LAYOUT.md, USER_MANUAL.md (docs/debian, @COMMIT@ / @DATE@ filled in)
#   MANIFEST.txt, SHA256SUMS.txt
# Needs: git, node + npm, python3 with pip, dpkg-deb, zip, internet (npm and PyPI).
set -euo pipefail
out="${1:?usage: $0 <out-dir>}"
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
commit="$(git rev-parse --short=7 HEAD)"
commit_date="$(git log -1 --format=%cd --date=format:'%-d %B %Y' HEAD)"
date_iso="${IBMM_PACKAGE_DATE:-$(date +%F)}"
date_long="$(date -d "$date_iso" +'%-d %B %Y')"
app_version="$(git show HEAD:apps/desktop/package.json | python3 -c 'import json,sys; print(json.load(sys.stdin)["version"])')"
version="${app_version}~beta1+git${commit}"
file_version="${app_version}-beta1-${commit}"
pyversions="${IBMM_PY_VERSIONS:-3.11 3.12 3.13 3.14}"

mkdir -p "$out"; out="$(cd "$out" && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
src="$work/src"; pkg="$work/pkg"; dist="$work/IBMM_NoteCad_Debian_$file_version"
mkdir -p "$src" "$pkg/DEBIAN" "$pkg/opt/ibmm-notecad" "$pkg/usr/bin" "$pkg/usr/share/applications" \
         "$pkg/usr/share/icons/hicolor/128x128/apps" "$pkg/usr/share/doc/ibmm-notecad" "$dist"
git archive --format=tar HEAD -- services/brain services/companion packages apps/desktop | tar -x -C "$src"

echo "== desktop app (npm ci && npm run build)"
( cd "$src/apps/desktop" && npm ci --include=dev --no-audit --no-fund >/dev/null && npm run build >/dev/null )

echo "== app files"
app="$pkg/opt/ibmm-notecad"
mkdir -p "$app/services" "$app/apps/desktop" "$app/packages"
for s in brain companion; do
  mkdir -p "$app/services/$s"
  cp -a "$src/services/$s/notecad_$s" "$src/services/$s/pyproject.toml" "$app/services/$s/"
  [ -f "$src/services/$s/README.md" ] && cp "$src/services/$s/README.md" "$app/services/$s/"
done
mkdir -p "$app/services/brain/tools"
cp "$src/services/brain/tools/seed_farm_showcase.py" "$app/services/brain/tools/"
cp -a "$src/packages/schema" "$app/packages/"
cp -a "$src/apps/desktop/dist" "$app/apps/desktop/dist"
find "$app" -name __pycache__ -type d -prune -exec rm -rf {} +
echo "$version" > "$app/VERSION"
install -m 755 packaging/debian/ibmm "$app/ibmm"
ln -s /opt/ibmm-notecad/ibmm "$pkg/usr/bin/ibmm"
install -m 644 packaging/debian/ibmm-notecad.desktop "$pkg/usr/share/applications/"
install -m 644 apps/desktop/src-tauri/icons/128x128.png "$pkg/usr/share/icons/hicolor/128x128/apps/ibmm-notecad.png"

echo "== requirements and wheels for Python $pyversions"
python3 - "$src" > "$app/requirements.txt" <<'PY'
import sys, tomllib
from pathlib import Path
src = Path(sys.argv[1])
out = []
for s in ("brain", "companion"):
    for d in tomllib.loads((src / "services" / s / "pyproject.toml").read_text())["project"]["dependencies"]:
        if d.startswith("notecad-") or "win32" in d:
            continue
        if d not in out:
            out.append(d)
print("\n".join(out))
PY
mkdir -p "$app/wheels"
for v in $pyversions; do
  python3 -m pip download -q --disable-pip-version-check --only-binary=:all: --implementation cp --python-version "$v" \
    --platform manylinux_2_28_x86_64 --platform manylinux_2_17_x86_64 --platform manylinux2014_x86_64 \
    -d "$app/wheels" -r "$app/requirements.txt"
done

echo "== docs"
fill() { sed -e "s/@COMMIT@/$commit/g" -e "s/@COMMIT_DATE@/$commit_date/g" -e "s/@DATE@/$date_long/g" \
             -e "s/@VERSION@/$version/g" -e "s/@FILE_VERSION@/$file_version/g" "$1" > "$2"; }
for f in README_SETUP.md README_PRODUCT_SCOPE_AND_LAYOUT.md USER_MANUAL.md; do
  fill "docs/debian/$f" "$dist/$f"
  cp "$dist/$f" "$pkg/usr/share/doc/ibmm-notecad/"
done
cat > "$pkg/usr/share/doc/ibmm-notecad/copyright" <<TXT
Ionity Business Mind Map (IBMM) - NoteCad $version
Copyright (c) 2026 Ionity Global (Pty) Ltd (2026/276325/07) - All rights reserved.
Policy 986 AED | License AED 900. Author: Dennis Grobler (Wabakipi).
Third-party Python wheels in /opt/ibmm-notecad/wheels keep their own licences (MIT, BSD, Apache-2.0).
TXT

echo "== control"
size="$(du -sk "$pkg" | cut -f1)"
cat > "$pkg/DEBIAN/control" <<TXT
Package: ibmm-notecad
Version: $version
Architecture: amd64
Maintainer: Dennis Grobler <dennis.g@ionity.digital>
Installed-Size: $size
Depends: python3 (>= 3.11), python3-venv, python3-pip, curl, ca-certificates
Recommends: xdg-utils
Suggests: ffmpeg
Section: office
Priority: optional
Homepage: https://www.ionity.today
Description: Ionity Business Mind Map (IBMM) - voice-first business mind map
 Talk or type one sentence; IBMM files it on a live mind map of your business as a
 note, task, alert, progress or a job for a named person. Runs on this computer,
 offline; optional local AI (Ollama + Gemma 4 E2B) and voice notes (Whisper).
 Beta 1. Source commit $commit.
TXT
install -m 755 packaging/debian/postinst packaging/debian/prerm packaging/debian/postrm "$pkg/DEBIAN/"

deb="ibmm-notecad_${file_version}_amd64.deb"
dpkg-deb --root-owner-group -Zxz --build "$pkg" "$dist/$deb" >/dev/null

if grep -rIlE 'sk-ant-[A-Za-z0-9]|NC_BRAIN_DEEPGRAM_KEY=[A-Za-z0-9]{10}|NC_BRAIN_API_TOKEN=[A-Za-z0-9_-]{20}' "$pkg" "$dist"; then
  echo "something that looks like a key is in the package: stopping" >&2; exit 1
fi

(
  cd "$dist"
  {
    echo "IBMM NoteCad for Debian / Ubuntu - $date_long"
    echo "Version $version, from github.com/dennisGIonity/Ionity_NoteCad_AI @ $commit ($commit_date)"
    echo "Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved"
    echo; echo "Files (bytes, path):"
    find . -type f ! -name MANIFEST.txt ! -name SHA256SUMS.txt | sed 's|^\./||' | LC_ALL=C sort | while read -r f; do
      printf '%10s  %s\n' "$(stat -c %s "$f")" "$f"; done
    echo; echo "Inside $deb:"; dpkg-deb -c "$deb" | awk '{print $6}' | grep -v '/$' | sed 's|^\./|  /|' | grep -v '/wheels/.' ; echo "  /opt/ibmm-notecad/wheels/ ($(ls "$pkg/opt/ibmm-notecad/wheels" | wc -l) wheels)"
  } > MANIFEST.txt
  find . -type f ! -name SHA256SUMS.txt | sed 's|^\./||' | LC_ALL=C sort | xargs -d '\n' sha256sum > SHA256SUMS.txt
)
zipname="IBMM_NoteCad_Debian_$file_version.zip"
(cd "$work" && rm -f "$out/$zipname" && zip -qr -9 "$out/$zipname" "$(basename "$dist")" && unzip -tq "$out/$zipname" >/dev/null)
echo "built $out/$zipname ($(du -h "$out/$zipname" | cut -f1)): $deb from $commit"
