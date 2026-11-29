#!/usr/bin/env bash
# Ionity Business Mind Map (IBMM) | Ionity Global (Pty) Ltd | AEDI
# Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
# Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
#
# Builds the offline IBMM server package for a Raspberry Pi 5 (64-bit Debian 12/13) from the committed tree:
#
#   tools/make_pi_package.sh <out-dir> [--arch aarch64|x86_64] [--no-models] [--no-ollama]
#
# Writes two parts that unpack into the same folder IBMM_Pi_<date>_<commit>_<arch>/:
#   ..._core.tar.gz     install.sh, uninstall.sh, README.md, Python 3.13 (standalone), every wheel, the app with the
#                       built desktop UI, Ollama, config, systemd units, MANIFEST.txt, SHA256SUMS.txt  (about 0.3 GB)
#   ..._models.tar      models/: Gemma 4 E2B Q4_K_M + EmbeddingGemma 300M Q8_0 (GGUF, the same files as WABAKIPI)
#                       and faster-whisper-small, with models/SHA256SUMS.txt                             (about 4 GB)
# On the Pi: tar -xzf ..._core.tar.gz && tar -xf ..._models.tar && cd IBMM_Pi_* && sudo ./install.sh
#
# Needs: git, node + npm, uv, curl, python3 with pip. Internet for PyPI, Hugging Face and GitHub releases (Ollama
# and the standalone Python): GitHub Actions has all of them (.github/workflows/pi-package.yml).
# --no-ollama / --no-models build a keyless-only core (install.sh --keyless). --arch x86_64 builds the same package
# for a 64-bit Intel/AMD Debian machine (also how the installer is tested without arm64 hardware).
set -euo pipefail
out="${1:?usage: $0 <out-dir> [--arch aarch64|x86_64] [--no-models] [--no-ollama]}"; shift
ARCH=aarch64; MODELS=1; OLLAMA=1
OLLAMA_VERSION="${IBMM_OLLAMA_VERSION:-latest}"
PY_VERSION="${IBMM_PY_VERSION:-3.13}"
while [ $# -gt 0 ]; do
  case "$1" in
    --arch) ARCH="${2:?}"; shift ;;
    --no-models) MODELS=0 ;;
    --no-ollama) OLLAMA=0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
case "$ARCH" in aarch64) OARCH=arm64 ;; x86_64) OARCH=amd64 ;; *) echo "--arch: aarch64 or x86_64" >&2; exit 2 ;; esac

# model sources (pinned by repository and file; the SHA-256 Hugging Face publishes for each file is checked)
GEMMA_REPO="${IBMM_GEMMA_REPO:-unsloth/gemma-4-E2B-it-GGUF}";      GEMMA_FILE=gemma-4-E2B-it-Q4_K_M.gguf
EMBED_REPO="${IBMM_EMBED_REPO:-ggml-org/embeddinggemma-300M-GGUF}"; EMBED_FILE=embeddinggemma-300M-Q8_0.gguf
WHISPER_REPO="${IBMM_WHISPER_REPO:-Systran/faster-whisper-small}"
WHISPER_FILES="config.json model.bin tokenizer.json vocabulary.txt"
HF_REV="${IBMM_HF_REVISION:-main}"

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
commit="$(git rev-parse --short=7 HEAD)"
date_iso="${IBMM_PACKAGE_DATE:-$(date +%F)}"
name="IBMM_Pi_${date_iso}_${commit}_${ARCH}"
mkdir -p "$out"; out="$(cd "$out" && pwd)"
pkg="$out/$name"
[ -e "$pkg" ] && { echo "$pkg already exists: remove it or choose another out-dir" >&2; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$pkg"/{app,wheels,config,systemd}
say() { echo "== $*"; }
fetch() { curl -fL --retry 4 --retry-delay 3 --proto '=https' -o "$2" "$1"; }

say "app: git archive of $commit"
git archive --format=tar HEAD -- . \
  ':!NoteCad_Blueprint' ':!NoteCad_Blueprint.zip' ':!NoteCad_phase5.zip' ':!*.docx' ':!*.pdf' \
  ':!.claude' ':!docs/prompts' ':!docs/media' ':!apps/mobile/android' ':!apps/mobile/ios' ':!apps/desktop/src-tauri' \
  | tar -x -C "$pkg/app"

say "desktop UI: npm ci + build"
(cd apps/desktop && npm ci --include=dev --no-audit --no-fund >/dev/null && npm run build >/dev/null)
cp -a apps/desktop/dist "$pkg/app/apps/desktop/dist"

say "Python $PY_VERSION ($ARCH, standalone)"
uv python install --no-bin "cpython-$PY_VERSION-linux-$ARCH-gnu" --install-dir "$work/py" >/dev/null 2>&1
pydir="$(find "$work/py" -maxdepth 1 -type d -name "cpython-$PY_VERSION.*-linux-$ARCH-gnu" | head -1)"
[ -n "$pydir" ] || { echo "standalone Python not found in $work/py" >&2; exit 1; }
cp -a "$pydir" "$pkg/python"
[ -e "$pkg/python/bin/python3" ] || ln -s "python$PY_VERSION" "$pkg/python/bin/python3"
pyfull="$(basename "$pydir" | cut -d- -f2)"

say "wheels for cp${PY_VERSION/./} $ARCH"
python3 -m pip wheel --quiet --no-deps -w "$work/local" services/companion services/brain
plats=""
for g in 2_17 2_28 2_31 2_34 2_35 2_36; do plats="$plats --platform manylinux_${g}_${ARCH}"; done
plats="$plats --platform manylinux2014_${ARCH}"
# shellcheck disable=SC2086
python3 -m pip download --quiet --disable-pip-version-check --only-binary=:all: --python-version "$PY_VERSION" \
  --implementation cp $plats -d "$pkg/wheels" --find-links "$work/local" \
  "$(ls "$work"/local/notecad_brain-*.whl)[whisper]" "$(ls "$work"/local/notecad_companion-*.whl)"
# the two IBMM packages come from this tree only, by file: a same-named package on PyPI can never stand in
rm -f "$pkg"/wheels/notecad_*.whl
cp "$work"/local/*.whl "$pkg/wheels/"
[ "$(find "$pkg/wheels" -name 'notecad_*' | wc -l)" = 2 ] || { echo "unexpected notecad_* wheels in the package" >&2; exit 1; }

if [ "$OLLAMA" = 1 ]; then
  say "Ollama ($OLLAMA_VERSION, linux-$OARCH)"
  mkdir -p "$pkg/ollama"
  if [ "$OLLAMA_VERSION" = latest ]; then base="https://github.com/ollama/ollama/releases/latest/download"
  else base="https://github.com/ollama/ollama/releases/download/v${OLLAMA_VERSION#v}"; fi
  mkdir -p "$work/ollama"
  if fetch "$base/ollama-linux-$OARCH.tgz" "$work/ollama.tgz" 2>/dev/null; then
    tar -xzf "$work/ollama.tgz" -C "$work/ollama"
  else
    # newer releases ship .tar.zst
    fetch "$base/ollama-linux-$OARCH.tar.zst" "$work/ollama.tar.zst"
    tar --use-compress-program=unzstd -xf "$work/ollama.tar.zst" -C "$work/ollama"
  fi
  # a Pi has no NVIDIA or AMD GPU: the CUDA / ROCm / Jetson libraries (about 2.3 GB) stay out; Ollama runs on the CPU
  rm -rf "$work"/ollama/lib/ollama/cuda_* "$work"/ollama/lib/ollama/rocm* "$work"/ollama/lib/ollama/*jetpack*
  # check the unpacked file (a "tar -t | grep -q" pipe dies of SIGPIPE under pipefail once grep has its match)
  [ -x "$work/ollama/bin/ollama" ] || { echo "no bin/ollama in the Ollama archive" >&2; exit 1; }
  tar -czf "$pkg/ollama/ollama-linux.tgz" -C "$work/ollama" .   # .tgz: the Pi needs no zstd
fi

say "installer, config, systemd, docs"
cp packaging/pi/install.sh packaging/pi/uninstall.sh "$pkg/"
cp packaging/pi/config/* "$pkg/config/"
cp packaging/pi/systemd/* "$pkg/systemd/"
sed -e "s/@COMMIT@/$commit/g" -e "s/@DATE@/$date_iso/g" -e "s/@ARCH@/$ARCH/g" docs/pi/INSTALL.md > "$pkg/README.md"
echo "$ARCH" > "$pkg/ARCH"
echo "IBMM Pi server $date_iso ($commit, $ARCH, Python $pyfull)" > "$pkg/VERSION"
chmod +x "$pkg/install.sh" "$pkg/uninstall.sh"

if [ "$MODELS" = 1 ]; then
  say "models (Hugging Face, revision $HF_REV)"
  mkdir -p "$pkg/models/whisper/faster-whisper-small"
  hf_get() {  # repo, file, dest: download and check the SHA-256 Hugging Face publishes for the file (LFS oid)
    local want
    want="$(curl -fsSL "https://huggingface.co/api/models/$1/tree/$HF_REV" | python3 -c '
import json, sys
f = {x["path"]: x for x in json.load(sys.stdin)}.get(sys.argv[1], {})
print((f.get("lfs") or {}).get("oid", ""))' "$2")"
    fetch "https://huggingface.co/$1/resolve/$HF_REV/$2" "$3"
    if [ -n "$want" ]; then
      echo "$want  $3" | sha256sum --quiet -c - || { echo "checksum mismatch for $1/$2" >&2; exit 1; }
    fi
    echo "$1@$(curl -fsSL "https://huggingface.co/api/models/$1/revision/$HF_REV" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("sha","?"))')  $2" >> "$work/model-sources.txt"
  }
  hf_get "$GEMMA_REPO" "$GEMMA_FILE" "$pkg/models/$GEMMA_FILE"
  hf_get "$EMBED_REPO" "$EMBED_FILE" "$pkg/models/$EMBED_FILE"
  for f in $WHISPER_FILES; do hf_get "$WHISPER_REPO" "$f" "$pkg/models/whisper/faster-whisper-small/$f"; done
  cp "$work/model-sources.txt" "$pkg/models/SOURCES.txt"
  (cd "$pkg" && find models -type f ! -name SHA256SUMS.txt | LC_ALL=C sort | xargs -d '\n' sha256sum > models/SHA256SUMS.txt)
fi

# nothing that looks like a key (the one test that asserts a PEM header is allowed)
if grep -rIlE 'sk-ant-[A-Za-z0-9]|NC_BRAIN_DEEPGRAM_KEY=[A-Za-z0-9]{10}|NC_BRAIN_API_TOKEN=[A-Za-z0-9_-]{20}' "$pkg/app" "$pkg/config"; then
  echo "something that looks like a key is in the package: stopping" >&2; exit 1
fi

say "manifest and checksums"
(
  cd "$pkg"
  {
    cat VERSION
    echo "Source: github.com/dennisGIonity/Ionity_NoteCad_AI @ $commit"
    echo "Ollama: $([ "$OLLAMA" = 1 ] && echo "$OLLAMA_VERSION" || echo "not included (install.sh --keyless)")"
    echo "Models: $([ "$MODELS" = 1 ] && echo "models/ (see models/SOURCES.txt)" || echo "not included")"
    echo "Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved"
    echo
    echo "Wheels:"; (cd wheels && ls -1)
  } > MANIFEST.txt
  find . -type f ! -name SHA256SUMS.txt ! -path './models/*' | sed 's|^\./||' | LC_ALL=C sort | xargs -d '\n' sha256sum > SHA256SUMS.txt
)

say "archives"
tar -czf "$out/${name}_core.tar.gz" -C "$out" --exclude="$name/models" "$name"
if [ "$MODELS" = 1 ]; then tar -cf "$out/${name}_models.tar" -C "$out" "$name/models"; fi
(cd "$out" && sha256sum "${name}"_*.tar* > "${name}_SHA256SUMS.txt")
ls -la "$out/${name}"_*
echo "built $name ($(du -sh "$pkg" | cut -f1) unpacked)"
