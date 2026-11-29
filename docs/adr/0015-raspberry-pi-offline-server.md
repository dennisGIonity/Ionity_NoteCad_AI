<!--
  Ionity Business Mind Map (IBMM) | Ionity Global (Pty) Ltd | AEDI
  Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
  Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
  Web: https://www.ionity.today | Ref: https://www.ionity.co.za
-->

# ADR 0015: Raspberry Pi 5 as an offline IBMM server

Status: accepted (built and tested in containers and on arm64 CI runners; awaiting a real Pi). Date: 29 November 2026.

## Context

IBMM ran on one Windows PC (WABAKIPI) with an RTX 4060, plus a phone app and an optional Edge AI Node. The owner
wants an organisation's own server that runs fully offline on a Raspberry Pi 5 (8 or 16 GB, 64-bit Debian 12/13),
starts at boot, and installs from one package on a machine with no internet. IBMM is for any organisation, not only
farms, so the server and the apps should not say "farm".

## Decisions

| Question | Decision | Why |
|---|---|---|
| Python on the Pi | A standalone CPython 3.13 (python-build-standalone, via `uv python install`) inside the package | Debian 12 has 3.11 and 13 has 3.13; one interpreter means one wheel set (cp313 aarch64) and no `python3-venv` or apt packages on an offline Pi |
| Dependencies | Every wheel for manylinux aarch64 cp313, installed with `pip --no-index` | All of them, faster-whisper, CTranslate2, onnxruntime and PyAV included, publish aarch64 wheels: nothing compiles on the Pi |
| Local models | Ollama linux-arm64 with the same GGUFs as WABAKIPI (Gemma 4 E2B Q4_K_M, EmbeddingGemma 300M Q8_0), registered with the same Modelfile settings | Same behaviour as the desktop; no Smart App Control on Linux, but Ollama keeps one engine for both targets |
| Speech | faster-whisper **small**, int8, CPU, loaded from a folder (`NC_BRAIN_WHISPER_MODEL=/opt/ibmm/models/whisper/faster-whisper-small`, `HF_HUB_OFFLINE=1`) | large-v3-turbo is too slow on a Pi CPU; small keeps Afrikaans usable; to be measured on a Pi |
| Small boards | `install.sh --keyless`: rules router, hash vectors, typed notes only | A Pi 4 or a Pi 5 with 4 GB still gets a working server |
| Service | systemd `ibmm.target` = `ibmm-ollama`, `ibmm-companion`, `ibmm-brain`, user `ibmm`, hardened (`ProtectSystem=strict`, `NoNewPrivileges`); settings in env files shared with the `--no-systemd` test runner | One set of settings for systemd and for the container tests |
| Layout | `/opt/ibmm` program (replaced), `/var/lib/ibmm` data (kept), `/etc/ibmm/ibmm.env` settings and secrets (0640 root:ibmm, written once) | Upgrades never touch data or settings; an upgrade copies the data to `archive/pre-upgrade-<time>/` first and stops if the copy is incomplete |
| Network | The brain as on WABAKIPI: HTTP on loopback, HTTPS :9788 with its own certificate (`--lan`); ufw opened if active | The POPIA review's transport rules hold unchanged; the owner's first session goes through an SSH tunnel to loopback |
| Build | `tools/make_pi_package.sh` builds a core part (about 0.3 GB: Ollama without its CUDA/ROCm libraries, which a Pi cannot use) and a models part (about 4 GB); the two IBMM wheels go in by file, never by name from PyPI; `.github/workflows/pi-package.yml` builds on GitHub and installs on ubuntu-24.04-arm in Debian 12 and 13 containers | This session's proxy blocks GitHub release downloads (Ollama); the runners reach everything, and arm64 runners are real hardware of the Pi's architecture |
| Wording | User-visible "farm" becomes "organisation" / "workspace" / "your network"; the Whisper keyterm prompt becomes "Notes about {terms}" ("Notas oor ..."); the farm showcase stays as an example (`install.sh --demo`) | IBMM serves any organisation; the onboarding packs (farm, workshop, office, study, household) already cover more than farming |

## Consequences

- A second deployment target to keep working: CI builds and installs it when `packaging/pi`, the builder or its docs
  change, and on every `pi-v*` tag.
- Whisper keyterm prompt wording changed: re-measure Afrikaans and English WER on WABAKIPI (`tools/afrikaans_wer.py`)
  and on a Pi.
- Not measured yet: Gemma and Whisper speed on a real Pi 5, a power cut during a write (SQLite WAL), and microSD wear.
  Recommend an SSD.
- Found while testing, already red on `main`: the roles e2e shows an employee's export carrying restricted node names
  inside `capture_events.candidates`. Raised as a separate fix.
