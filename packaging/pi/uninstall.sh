#!/usr/bin/env bash
# Ionity Business Mind Map (IBMM) | Ionity Global (Pty) Ltd | AEDI
# Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
# Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
#
# Removes the IBMM server from this machine:
#   sudo /opt/ibmm/uninstall.sh            services and program go; data (/var/lib/ibmm) and settings (/etc/ibmm) stay
#   sudo /opt/ibmm/uninstall.sh --purge    ... and the data, settings, models and the ibmm user too (asks first)
#   sudo /opt/ibmm/uninstall.sh --purge --yes   no question (scripts)
set -euo pipefail
PURGE=0; YES=0
for a in "$@"; do
  case "$a" in
    --purge) PURGE=1 ;;
    --yes) YES=1 ;;
    -h|--help) sed -n '6,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done
[ "$(id -u)" = 0 ] || { echo "run as root: sudo $0 $*" >&2; exit 1; }
DATA=/var/lib/ibmm

if command -v systemctl >/dev/null && [ -d /run/systemd/system ]; then
  # stop all (missing units are skipped), then disable only the units that exist: one missing unit (a keyless
  # install has no ibmm-ollama) would make a combined disable fail and leave every unit enabled
  systemctl stop ibmm.target ibmm-brain.service ibmm-companion.service ibmm-ollama.service 2>/dev/null || true
  for u in ibmm.target ibmm-brain.service ibmm-companion.service ibmm-ollama.service; do
    if [ -f "/etc/systemd/system/$u" ]; then systemctl disable --quiet "$u" 2>/dev/null || true; fi
  done
  rm -f /etc/systemd/system/ibmm.target /etc/systemd/system/ibmm-brain.service \
        /etc/systemd/system/ibmm-companion.service /etc/systemd/system/ibmm-ollama.service
  systemctl daemon-reload
fi
for f in "$DATA"/run/*.pid; do [ -f "$f" ] && { kill "$(cat "$f")" 2>/dev/null || true; rm -f "$f"; }; done
for port in 8788 8787 11434; do
  for _ in $(seq 1 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null || break; sleep 0.2; done
done
rm -rf /opt/ibmm
if command -v ufw >/dev/null && [[ "$(ufw status 2>/dev/null)" == *"9788/tcp"* ]]; then ufw delete allow 9788/tcp >/dev/null || true; fi
echo "  IBMM services and program removed."

if [ "$PURGE" = 1 ]; then
  if [ "$YES" != 1 ]; then
    read -r -p "  Delete ALL IBMM data in $DATA and the settings in /etc/ibmm? This cannot be undone. Type DELETE: " ans
    [ "$ans" = DELETE ] || { echo "  Kept $DATA and /etc/ibmm."; exit 0; }
  fi
  pkill -u ibmm 2>/dev/null || true; sleep 1
  rm -rf "$DATA" /etc/ibmm
  id ibmm >/dev/null 2>&1 && userdel ibmm 2>/dev/null || true
  echo "  Data, settings and the ibmm user removed."
else
  echo "  Kept: $DATA (the data and backups) and /etc/ibmm (settings and token). Remove them with --purge."
fi
