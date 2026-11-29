#!/usr/bin/env bash
# Ionity Business Mind Map (IBMM) | Ionity Global (Pty) Ltd | AEDI
# Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
# Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
#
# Installs the IBMM server on a Raspberry Pi 5 (or any 64-bit Debian 12/13 machine of the package's architecture),
# fully offline: everything it needs is in this package. Run it from the unpacked package folder:
#
#   sudo ./install.sh --org-name "Acme Workshop"          install (or upgrade) and start, models included
#   sudo ./install.sh --keyless                           no models: rules router, typed notes only (small boards)
#   sudo ./install.sh --about "We repair trucks and run a parts store"   ... and let Gemma draft the first branches
#   sudo ./install.sh --demo                              ... and add the showcase example workspace (a farm)
#   sudo ./install.sh --models /media/usb/models          the models from another folder (the two-part download)
#
# Layout: /opt/ibmm (program, replaced on upgrade), /var/lib/ibmm (data: kept), /etc/ibmm/ibmm.env (settings and
# secrets: written once, never overwritten). Services: ibmm.target = ibmm-ollama + ibmm-companion + ibmm-brain.
# An upgrade stops IBMM and copies /var/lib/ibmm to /var/lib/ibmm/archive/pre-upgrade-<time>/ first; it stops if
# that copy is incomplete. Nothing here needs the internet; nothing secret is printed.
set -euo pipefail

PKG="$(cd "$(dirname "$0")" && pwd)"
PREFIX=/opt/ibmm
DATA=/var/lib/ibmm
ETC=/etc/ibmm
KEYLESS=0; DEMO=0; SYSTEMD=1; ORG="My organisation"; OWNER="Owner"; ABOUT=""; MODELS=""
STAMP="$(date +%Y%m%d-%H%M%S)"

usage() { sed -n '6,18p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }
while [ $# -gt 0 ]; do
  case "$1" in
    --keyless) KEYLESS=1 ;;
    --demo) DEMO=1 ;;
    --no-systemd) SYSTEMD=0 ;;   # containers and CI: the same services as background processes
    --org-name) ORG="${2:?--org-name needs a name}"; shift ;;
    --owner-name) OWNER="${2:?--owner-name needs a name}"; shift ;;
    --about) ABOUT="${2:?--about needs a sentence}"; shift ;;
    --models) MODELS="${2:?--models needs a folder}"; shift ;;
    -h|--help) usage 0 ;;
    *) echo "unknown option: $1" >&2; usage 2 ;;
  esac
  shift
done

c_bad=$'\e[31m'; c_warn=$'\e[33m'; c_dim=$'\e[2m'; c_hi=$'\e[36m'; c_off=$'\e[0m'
[ -t 1 ] || { c_bad=; c_warn=; c_dim=; c_hi=; c_off=; }
step() { echo "${c_hi}  $*${c_off}"; }
info() { echo "${c_dim}        $*${c_off}"; }
warn() { echo "${c_warn}        $*${c_off}"; }
die()  { echo "${c_bad}  $*${c_off}" >&2; exit 1; }

# ------------------------------------------------------------------ 1. checks
step "[1/8] Checks"
[ "$(id -u)" = 0 ] || die "run as root: sudo $0 $*"
ARCH="$(cat "$PKG/ARCH" 2>/dev/null || echo aarch64)"
[ "$(uname -m)" = "$ARCH" ] || die "this package is for $ARCH; this machine is $(uname -m)"
if [ -r /etc/os-release ]; then . /etc/os-release; info "${PRETTY_NAME:-unknown OS}"; fi
case "${VERSION_CODENAME:-}" in bookworm|trixie) ;; *) warn "tested on Debian 12 (bookworm) and 13 (trixie); continuing" ;; esac
[ -x "$PKG/python/bin/python3" ] || die "the package is incomplete: python/ is missing"
if [ -f "$PKG/SHA256SUMS.txt" ]; then
  (cd "$PKG" && sha256sum --quiet -c SHA256SUMS.txt) || die "the package is damaged: SHA256SUMS.txt does not match"
  info "package checksums OK"
fi
mem_gb=$(awk '/MemTotal/ { printf "%d", $2 / 1048576 + 0.5 }' /proc/meminfo)
info "memory ${mem_gb} GB, $(nproc) cores"
[ -n "$MODELS" ] || MODELS="$PKG/models"
if [ "$KEYLESS" = 0 ]; then
  [ -f "$PKG/ollama/ollama-linux.tgz" ] || die "no ollama/ in this package: use --keyless, or the full package"
  for f in gemma-4-E2B-it-Q4_K_M.gguf embeddinggemma-300M-Q8_0.gguf whisper/faster-whisper-small/model.bin; do
    [ -f "$MODELS/$f" ] || die "model $f not found in $MODELS (the models part of the download): pass --models <folder> or use --keyless"
  done
  if [ -f "$MODELS/SHA256SUMS.txt" ]; then
    (cd "$(dirname "$MODELS")" && sed "s#  models/#  $(basename "$MODELS")/#" "$MODELS/SHA256SUMS.txt" | sha256sum --quiet -c -) \
      || die "the models are damaged: $MODELS/SHA256SUMS.txt does not match"
    info "model checksums OK"
  fi
  [ "$mem_gb" -ge 7 ] || warn "Gemma 4 E2B wants 8 GB of memory; this board has ${mem_gb} GB. Consider --keyless."
fi
gb() { du -scBG "$@" 2>/dev/null | awk 'END { gsub("G", "", $1); print $1 + 0 }'; }
need_gb=$(( $(gb "$PKG/python" "$PKG/wheels" "$PKG/app") * 2 + 1 ))
[ "$KEYLESS" = 1 ] || need_gb=$(( need_gb + $(gb "$PKG/ollama") * 3 + $(gb "$MODELS") * 2 ))
if [ -d "$DATA/brain" ] || [ -d "$DATA/companion" ]; then need_gb=$(( need_gb + $(gb "$DATA/brain" "$DATA/companion") )); fi
free_gb=$(df -P -BG "$(dirname "$DATA")" | awk 'NR==2 { gsub("G", "", $4); print $4 }')
[ "$free_gb" -ge "$need_gb" ] || die "${free_gb} GB free on $(dirname "$DATA"); IBMM needs about ${need_gb} GB"
info "${free_gb} GB free"

# ------------------------------------------------------------------ 2. user, folders, stop and back up an old install
step "[2/8] User and folders"
id ibmm >/dev/null 2>&1 || useradd --system --home-dir "$DATA" --shell /usr/sbin/nologin --user-group ibmm
stop_ibmm() {
  if [ "$SYSTEMD" = 1 ] && command -v systemctl >/dev/null; then
    systemctl stop ibmm.target ibmm-brain.service ibmm-companion.service ibmm-ollama.service 2>/dev/null || true
  fi
  for f in "$DATA"/run/*.pid; do [ -f "$f" ] && { kill "$(cat "$f")" 2>/dev/null || true; rm -f "$f"; }; done
  for port in 8788 8787 11434; do
    for _ in $(seq 1 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null || break; sleep 0.2; done
  done
}
if [ -d "$DATA/brain" ] || [ -d "$DATA/companion" ]; then
  info "an earlier install is here: stopping it and backing up its data first"
  stop_ibmm
  bak="$DATA/archive/pre-upgrade-$STAMP"
  mkdir -p "$bak"
  srcs=()
  for d in brain companion; do
    [ -d "$DATA/$d" ] || continue
    srcs+=("$DATA/$d")
    cp -a "$DATA/$d" "$bak/" || { rm -rf "$bak"; die "backup to $bak failed (disk full?): nothing was changed"; }
  done
  src=$(find "${srcs[@]}" -type f | wc -l)
  dst=$(find "$bak" -type f | wc -l)
  [ "$src" = "$dst" ] || die "backup incomplete ($dst of $src files in $bak): nothing was changed"
  info "backup: $bak ($dst files)"
fi
install -d -o ibmm -g ibmm -m 0750 "$DATA" "$DATA/brain" "$DATA/brain/logs" "$DATA/companion" "$DATA/ollama" \
  "$DATA/archive" "$DATA/run" "$DATA/tmp"
install -d -o root -g ibmm -m 0750 "$ETC"

# ------------------------------------------------------------------ 3. program: Python, packages, app
step "[3/8] Program ($PREFIX)"
stop_ibmm   # the program folder is replaced as a whole (the data stays in $DATA)
rm -rf "$PREFIX"
install -d "$PREFIX"
cp -a "$PKG/python" "$PKG/app" "$PKG/config" "$PKG/systemd" "$PREFIX/"
cp "$PKG/uninstall.sh" "$PKG/VERSION" "$PREFIX/"
"$PREFIX/python/bin/python3" -m venv "$PREFIX/venv"
extras=$([ "$KEYLESS" = 1 ] && echo "" || echo "[whisper]")
brain_whl="$(ls "$PKG"/wheels/notecad_brain-*.whl)"; comp_whl="$(ls "$PKG"/wheels/notecad_companion-*.whl)"
"$PREFIX/venv/bin/python" -m pip install --quiet --disable-pip-version-check --no-index --find-links "$PKG/wheels" \
  "$comp_whl" "$brain_whl$extras" || die "installing the Python packages failed (see above); re-run when fixed"
info "$("$PREFIX/venv/bin/python" -c 'import fastapi, notecad_brain, notecad_companion; print("FastAPI", fastapi.__version__)')"
chown -R root:root "$PREFIX"
chmod -R go-w "$PREFIX"

# ------------------------------------------------------------------ 4. models (or keyless)
step "[4/8] Models"
if [ "$KEYLESS" = 1 ]; then
  install -m 0640 -o root -g ibmm "$PREFIX/config/keyless.env" "$ETC/mode.env"
  info "keyless: rules router, hash search, typed notes only"
else
  rm -f "$ETC/mode.env"
  install -d "$PREFIX/ollama" "$PREFIX/models/whisper"
  tar -xzf "$PKG/ollama/ollama-linux.tgz" -C "$PREFIX/ollama"
  [ -x "$PREFIX/ollama/bin/ollama" ] || die "ollama did not unpack to $PREFIX/ollama/bin/ollama"
  cp -a "$MODELS/whisper/faster-whisper-small" "$PREFIX/models/whisper/"
  chown -R root:root "$PREFIX/ollama" "$PREFIX/models"
  chmod -R u+rwX,go+rX,go-w "$PREFIX/ollama" "$PREFIX/models"   # the services run as ibmm
  info "Ollama $("$PREFIX/ollama/bin/ollama" --version 2>/dev/null | awk '{print $NF}'), Whisper small"
fi

# ------------------------------------------------------------------ 5. settings
step "[5/8] Settings ($ETC/ibmm.env)"
if [ ! -f "$ETC/ibmm.env" ]; then
  install -m 0640 -o root -g ibmm "$PREFIX/config/ibmm.env.example" "$ETC/ibmm.env"
  info "written from the example; edit it any time, then: systemctl restart ibmm.target"
else
  info "kept as it is"
fi
cur="$(sed -n 's/^NC_BRAIN_API_TOKEN=//p' "$ETC/ibmm.env" | tail -n1 | tr -d "\"' \t\r")"
if [ "${#cur}" -lt 16 ]; then   # empty, quoted-empty or too short: write a new one
  tok="$("$PREFIX/venv/bin/python" -c 'import secrets; print(secrets.token_urlsafe(32))')"
  if grep -q '^NC_BRAIN_API_TOKEN=' "$ETC/ibmm.env"; then
    sed -i "s#^NC_BRAIN_API_TOKEN=.*#NC_BRAIN_API_TOKEN=$tok#" "$ETC/ibmm.env"
  else
    echo "NC_BRAIN_API_TOKEN=$tok" >> "$ETC/ibmm.env"
  fi
  unset tok
  info "a new network token is in $ETC/ibmm.env (not shown here)"
fi
unset cur
chown root:ibmm "$ETC/ibmm.env"; chmod 0640 "$ETC/ibmm.env"

# ------------------------------------------------------------------ 6. services
step "[6/8] Services"
units="ibmm-companion.service ibmm-brain.service ibmm.target"
[ "$KEYLESS" = 1 ] || units="ibmm-ollama.service $units"
start_bg() {  # name, workdir, command...: the same environment files systemd reads, as background processes
  local name="$1" wd="$2"; shift 2
  local files="$PREFIX/config/$name.env"
  if [ "$name" = ollama ]; then files="$files $ETC/ollama.env"; else files="$files $ETC/ibmm.env $ETC/mode.env"; fi
  # shellcheck disable=SC2016  # the inner script is single-quoted on purpose: it runs as ibmm
  runuser -u ibmm -- bash -c '
    q="$(printf "\047")"
    for f in '"$files"'; do
      [ -f "$f" ] || continue
      while IFS= read -r l || [ -n "$l" ]; do
        case "$l" in ""|"#"*|";"*) continue ;; esac
        k="${l%%=*}"; v="${l#*=}"
        case "$v" in \"*\"|"$q"*"$q") [ "${#v}" -ge 2 ] && v="${v:1:${#v}-2}" ;; esac
        export -- "$k=$v"
      done < "$f"
    done
    if [ "$1" = brain-guard ]; then shift; [ -n "${NC_BRAIN_API_TOKEN:-}" ] || { echo "NC_BRAIN_API_TOKEN is empty: refusing to listen on the network" >&2; exit 1; }; fi
    cd "$0" && exec "$@"' "$wd" "$@" >"$DATA/run/$name.out" 2>&1 &
  echo $! > "$DATA/run/$name.pid"
}
wait_url() {  # url, name, seconds
  for _ in $(seq 1 "$3"); do
    if "$PREFIX/venv/bin/python" -c "import sys, urllib.request; urllib.request.urlopen(sys.argv[1], timeout=2)" "$1" 2>/dev/null; then return 0; fi
    sleep 1
  done
  return 1
}
if [ "$SYSTEMD" = 1 ]; then
  rm -f /etc/systemd/system/ibmm-ollama.service
  for u in $units; do install -m 0644 "$PREFIX/systemd/$u" "/etc/systemd/system/$u"; done
  systemctl daemon-reload
  [ "$KEYLESS" = 1 ] || systemctl start ibmm-ollama.service
else
  [ "$KEYLESS" = 1 ] || start_bg ollama "$DATA" "$PREFIX/ollama/bin/ollama" serve
fi
if [ "$KEYLESS" = 0 ]; then
  wait_url http://127.0.0.1:11434/api/version ollama 60 || die "Ollama did not start: journalctl -u ibmm-ollama"
  have="$("$PREFIX/venv/bin/python" -c 'import json, urllib.request
print(" ".join(m["name"] for m in json.load(urllib.request.urlopen("http://127.0.0.1:11434/api/tags"))["models"]))')"
  # the same models and settings as start_local.ps1 on a Windows PC; Ollama copies each file into its store
  for m in "notecad-gemma4-e2b|gemma-4-E2B-it-Q4_K_M.gguf|PARAMETER num_ctx 4096
PARAMETER temperature 0.6" "notecad-embeddinggemma|embeddinggemma-300M-Q8_0.gguf|"; do
    name="${m%%|*}"; rest="${m#*|}"; file="${rest%%|*}"; params="${rest#*|}"
    case " $have " in *" $name:latest "*|*" $name "*) info "$name already registered"; continue ;; esac
    install -m 0644 "$MODELS/$file" "$DATA/tmp/$file"
    printf 'FROM %s\n%s\n' "$DATA/tmp/$file" "$params" > "$DATA/tmp/$name.Modelfile"
    chown ibmm:ibmm "$DATA/tmp/$file" "$DATA/tmp/$name.Modelfile"
    runuser -u ibmm -- env OLLAMA_HOST=127.0.0.1:11434 HOME="$DATA" "$PREFIX/ollama/bin/ollama" create "$name" \
      -f "$DATA/tmp/$name.Modelfile" >/dev/null || die "registering $name with Ollama failed"
    rm -f "$DATA/tmp/$file" "$DATA/tmp/$name.Modelfile"
    info "$name registered"
  done
fi
if [ "$SYSTEMD" = 1 ]; then
  systemctl enable --quiet ibmm.target $units
  systemctl start ibmm.target
else
  start_bg companion "$PREFIX/app/services/companion" "$PREFIX/venv/bin/python" -m uvicorn notecad_companion.api:app \
    --host 127.0.0.1 --port 8787
  start_bg brain "$PREFIX/app/services/brain" brain-guard "$PREFIX/venv/bin/python" -m notecad_brain.serve --port 8788 --lan \
    --logs "$DATA/brain/logs"
fi
wait_url http://127.0.0.1:8787/health companion 60 || die "the companion did not start: journalctl -u ibmm-companion"
wait_url http://127.0.0.1:8788/health brain 120 || die "the brain did not start: journalctl -u ibmm-brain (or $DATA/brain/logs)"

# ------------------------------------------------------------------ 7. firewall, first workspace
step "[7/8] Network and first workspace"
if command -v ufw >/dev/null && [[ "$(ufw status 2>/dev/null)" == *"Status: active"* ]]; then
  ufw allow 9788/tcp comment "IBMM brain (HTTPS)" >/dev/null && info "ufw: 9788/tcp allowed"
fi
"$PREFIX/venv/bin/python" - "$ORG" "$OWNER" "$ABOUT" <<'PY'
import json, sys, urllib.request
org, owner, about = sys.argv[1:4]
base = "http://127.0.0.1:8788/v1"
def call(path, body=None, timeout=30):
    req = urllib.request.Request(base + path, data=None if body is None else json.dumps(body).encode(),
                                 headers={"content-type": "application/json"}, method="GET" if body is None else "POST")
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)
wss = call("/workspaces")
mine = [w for w in wss if w.get("id") not in ("showcase", "roles-showcase")]
if mine:
    print(f"        workspace kept: {mine[0].get('name')}")
else:
    ws = call("/workspaces", {"name": org, "owner_name": owner})
    print(f"        workspace created: {org}")
    if about:
        try:
            r = call(f"/workspaces/{ws['id']}/onboard", {"answer": about, "apply": True}, timeout=600)
            print(f"        first branches drafted from your description ({len(r.get('branches', []))} areas)")
        except Exception as ex:  # the map still works; branches can be added by voice or in the app
            print(f"        could not draft branches now ({type(ex).__name__}); add them in the app")
PY
if [ "$DEMO" = 1 ]; then
  (cd "$PREFIX/app/services/brain" && "$PREFIX/venv/bin/python" tools/seed_farm_showcase.py >/dev/null) \
    && info "showcase example added (workspace 'showcase')" || warn "the showcase example could not be added"
fi

# ------------------------------------------------------------------ 8. health table
step "[8/8] Health"
if "$PREFIX/venv/bin/python" - "$KEYLESS" "$DATA" <<'PY'
import json, socket, subprocess, sys, urllib.request
keyless, data = sys.argv[1] == "1", sys.argv[2]
tty = sys.stdout.isatty()
tags = {"OK": ("[ OK ]", "32"), "WARN": ("[WARN]", "33"), "FAIL": ("[FAIL]", "31"), "OFF": ("[ -- ]", "2")}
def get(url):
    try:
        with urllib.request.urlopen(url, timeout=5) as r:
            return json.load(r)
    except Exception:
        return None
rows = []
if keyless:
    rows.append(("Models", ":11434", "OFF", "keyless install: rules router, typed notes"))
else:
    listed = get("http://127.0.0.1:11434/api/tags") or {"models": []}
    have = [m["name"].removesuffix(":latest") for m in listed["models"]]
    miss = [m for m in ("notecad-gemma4-e2b", "notecad-embeddinggemma") if m not in have]
    rows.append(("Ollama", ":11434", "FAIL" if miss else "OK", f"missing {', '.join(miss)}" if miss else "Gemma 4 E2B + EmbeddingGemma"))
c = get("http://127.0.0.1:8787/health")
rows.append(("Companion", ":8787", "OK" if c else "FAIL", f"model {c.get('model') or 'none'}" if c else "not answering"))
b = get("http://127.0.0.1:8788/api/health")
if b:
    rows.append(("Brain", ":8788", "OK", f"{b.get('db')}, routers {str(b.get('routers', '')).removeprefix('chain:')}"))
    stt = b.get("stt")
    rows.append(("Speech", "", "OK" if stt else ("OFF" if keyless else "WARN"), stt or "voice notes off"))
else:
    rows.append(("Brain", ":8788", "FAIL", "not answering"))
try:
    from notecad_brain.tls import fingerprint
    fp = fingerprint(f"{data}/brain/tls/cert.pem")
except Exception:
    fp = None
try:
    ip = subprocess.run(["hostname", "-I"], capture_output=True, text=True).stdout.split()[0]
except Exception:
    ip = socket.gethostname()
rows.append(("Network", ":9788", "OK" if fp else "WARN", f"https://{ip}:9788/app/" if fp else "no certificate yet"))
for name, port, state, detail in rows:
    text, code = tags[state]
    tag = f"\033[{code}m{text}\033[0m" if tty else text
    print(f"  {tag} {name:<11}{port:<8}{detail}")
if fp:
    print(f"\n  Certificate SHA-256 (phones pin it): {fp}")
sys.exit(1 if any(r[2] == "FAIL" for r in rows) else 0)
PY
then ok=0; else ok=1; fi
echo
echo "  IBMM is installed. The settings and the network token are in $ETC/ibmm.env (sudo cat to read the token)."
echo "  Owner, first time: from your PC run  ssh -L 8788:127.0.0.1:8788 <user>@$(hostname)  and open http://127.0.0.1:8788/"
echo "  (this Pi's own address counts as the owner). Or open https://<pi-address>:9788/app/ and enter the token in settings."
echo "  Phones: Pair a phone in the app. Manage: sudo systemctl status|restart|stop ibmm.target; logs: journalctl -u ibmm-brain"
exit $ok
