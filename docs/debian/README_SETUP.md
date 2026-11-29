<!--
  Ionity Business Mind Map (IBMM) - NoteCad for Debian / Ubuntu | Setup
  Ionity Global (Pty) Ltd | AEDI
  Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
  Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
  Web: https://www.ionity.today | Ref: https://www.ionity.co.za
  Classification: CONFIDENTIAL - BETA TESTERS ONLY
-->

# IBMM NoteCad for Debian - Setup

**Building Tomorrow, Today.**

| | |
|---|---|
| Product | Ionity Business Mind Map (IBMM), development name **NoteCad** |
| Package | `ibmm-notecad_@FILE_VERSION@_amd64.deb` (version `@VERSION@`) |
| Source | Git `main` at commit `@COMMIT@` (@COMMIT_DATE@) |
| Package date | @DATE@ |
| Contact | Dennis Grobler - dennis.g@ionity.digital - Ionity Global (Pty) Ltd (2026/276325/07) - +27 646 999 877 |

This guide takes a Debian or Ubuntu computer to a running IBMM in about 10 minutes, or about 30-60 minutes with the
optional local AI and voice notes (mostly downloads). Read `README_PRODUCT_SCOPE_AND_LAYOUT.md` for what IBMM is, and
`USER_MANUAL.md` for how to use it.

## 1. What is in this zip

```
IBMM_NoteCad_Debian_@FILE_VERSION@/
├── ibmm-notecad_@FILE_VERSION@_amd64.deb      the application package
├── README_SETUP.md                            this guide
├── README_PRODUCT_SCOPE_AND_LAYOUT.md         what IBMM is, what is in scope, how it is laid out
├── USER_MANUAL.md                             how to use the app, and how to report problems
├── MANIFEST.txt                               every file, and what the .deb installs
└── SHA256SUMS.txt                             checksums, to confirm nothing was damaged in transfer
```

## 2. Requirements

| | Minimum | Recommended |
|---|---|---|
| System | Debian 12 (bookworm), Debian 13 (trixie), Ubuntu 24.04 LTS or newer; **64-bit Intel/AMD (amd64)** | Debian 13 or Ubuntu 24.04 |
| Python | 3.11 (comes with Debian 12) | 3.12 / 3.13 (Ubuntu 24.04 / Debian 13) |
| CPU / RAM | 2 cores, 4 GB (basic mode) | 8 cores, 16 GB (local AI and voice) |
| Graphics | none | NVIDIA with 8 GB VRAM and the proprietary driver, for fast local AI and voice |
| Free disk | 1 GB (basic mode) | 10 GB (with Gemma models and the Whisper speech model) |
| Browser | Firefox or Chromium, current | Chromium / Chrome (the automated tests use Chromium) |
| Rights | `sudo` once, to install | |

ARM computers (Raspberry Pi, Apple Silicon VMs) are not supported by this package.

## 3. Check the download (optional)

```bash
cd IBMM_NoteCad_Debian_@FILE_VERSION@
sha256sum -c SHA256SUMS.txt
```

Every line should end in `OK`.

## 4. Install

```bash
sudo apt update
sudo apt install ./ibmm-notecad_@FILE_VERSION@_amd64.deb
```

`apt` installs the few system packages IBMM needs (`python3-venv`, `python3-pip`, `curl`), puts the app in
`/opt/ibmm-notecad`, and builds its Python environment from the wheels inside the package: **no internet is needed for
this step** on Python 3.11 to 3.14. You should see:

```
IBMM: Python 3.x environment ready (offline, bundled wheels)
IBMM installed. Start it with:  ibmm start --showcase    (then open http://127.0.0.1:8788/)
```

Then start it, with the demo farm loaded:

```bash
ibmm start --showcase
```

```
  IBMM 0.3.0~beta1+git@COMMIT@ - mode: basic, voice notes: off
  OK   companion up: http://127.0.0.1:8787/health
  OK   brain up: http://127.0.0.1:8788/health
  loading the demo farms (showcase with its three notes, roles-showcase)
  OK   demo farms ready: http://127.0.0.1:8788/?ws=showcase&view=map
```

The app opens in your browser at **http://127.0.0.1:8788/** (or open it yourself). You can also start IBMM from the
applications menu: **IBMM NoteCad**.

Each Linux user has their own business data in `~/.local/share/ibmm-notecad`. Run `ibmm` as yourself, never with
`sudo` (except the two `setup-voice` steps below).

### 4.1 The three modes

IBMM works out what the computer can do every time it starts, and `ibmm status` shows it:

| Mode | What you get | What it needs |
|---|---|---|
| **Basic** (straight after install) | Typed notes, the mind map, Inbox, Undo, roles, privacy tools. Notes are filed by IBMM's rules (about 81 % right first time on the golden field notes) | Nothing more |
| **+ Local AI** | Notes filed by Gemma 4 E2B with guards (about 95 % right first time), a companion that chats | Ollama and two models (section 5) |
| **+ Voice notes** | Hold Space and talk, English and Afrikaans | Whisper (section 6) |

## 5. Optional: local AI (Ollama + Gemma)

1. Install Ollama, the official runtime, from https://ollama.com/download/linux. Their one-line installer is:

   ```bash
   curl -fsSL https://ollama.com/install.sh | sh
   ```

   (Read the script first if you prefer: it installs `/usr/local/bin/ollama` and a systemd service, and the NVIDIA
   or AMD GPU libraries when it finds a card.)
2. Download the two models (about 3.4 GB, into `~/.local/share/ibmm-notecad/models`) and register them in Ollama:

   ```bash
   ibmm setup-models
   ```
3. Restart IBMM:

   ```bash
   ibmm restart
   ```

   The first line now says `mode: local AI`.

## 6. Optional: voice notes (Whisper)

```bash
sudo ibmm setup-voice          # CPU (any computer)
sudo ibmm setup-voice --gpu    # NVIDIA card with the proprietary driver: much faster
ibmm restart
```

This installs faster-whisper from PyPI into the app's environment (internet needed, a few minutes). The speech model
(Whisper large-v3-turbo, about 1.6 GB) downloads by itself on the **first voice note**, so that first note takes a few
minutes. The browser asks for the microphone the first time: choose **Allow**.

Without an NVIDIA card a voice note takes several seconds longer than a typed one; typed notes are always fast.

## 7. Optional: phones on the farm network

IBMM can take notes from the Android app over HTTPS on the local network (port 9788). This beta's phone set-up is
documented for Windows; on Linux:

```bash
export NC_BRAIN_API_TOKEN="$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')"
echo "$NC_BRAIN_API_TOKEN" > ~/.local/share/ibmm-notecad/phone-token && chmod 600 ~/.local/share/ibmm-notecad/phone-token
ibmm restart --lan
sudo ufw allow 9788/tcp     # only if you use ufw
```

Then **Pair a phone** from the status chip in the app. Keep the token secret; start with
`NC_BRAIN_API_TOKEN="$(cat ~/.local/share/ibmm-notecad/phone-token)" ibmm start --lan` next time. Phones are
optional for this beta.

## 8. Everyday commands

| Command | Does |
|---|---|
| `ibmm start` | Start (add `--showcase` to reload the demo farms, `--no-open` to skip the browser) |
| `ibmm stop` | Stop |
| `ibmm restart` | Stop and start |
| `ibmm status` | Health table: companion, brain, Ollama, voice, where your data is |
| `ibmm open` | Open the app in the browser |
| `ibmm showcase` | Reload the demo farms (archives the old ones first) |
| `ibmm logs` / `ibmm logs companion` | The last lines of the logs |
| `ibmm version` | The installed version |

IBMM does not start with the computer. Start it when you want to use it.

Settings you can change with environment variables before `ibmm start`: `IBMM_BRAIN_PORT` (8788),
`IBMM_COMPANION_PORT` (8787), `IBMM_DATA` (data folder), `IBMM_TIMEZONE` (Africa/Johannesburg).

## 9. Where things are, upgrading and removing

| What | Where |
|---|---|
| The app (read-only) | `/opt/ibmm-notecad` (Python environment in `/opt/ibmm-notecad/venv`) |
| The command | `/usr/bin/ibmm` |
| **Your business data** | `~/.local/share/ibmm-notecad/brain/brain.db` (SQLite), recordings in `brain/audio`, removed workspaces in `brain/archive` |
| Logs | `~/.local/share/ibmm-notecad/brain/logs/api.log` (weekly, 4 weeks kept, tokens blanked), `brain/serve.out`, `companion/serve.out` |
| Models | `~/.local/share/ibmm-notecad/models` |
| Guides | `/usr/share/doc/ibmm-notecad/` |

**Back up** by copying `~/.local/share/ibmm-notecad` while IBMM is stopped.

**Upgrade:** `ibmm stop`, then `sudo apt install ./ibmm-notecad_<new version>_amd64.deb`. Your data stays; the
database moves to the new version by itself on the next start.

**Remove the app:** `ibmm stop; sudo apt remove ibmm-notecad`. Your data stays. To delete it as well (not
reversible): `rm -rf ~/.local/share/ibmm-notecad`. If you installed Ollama and no longer want it, follow the uninstall steps in
Ollama's Linux documentation (ollama.com/download/linux).

## 10. Troubleshooting

| Problem | Fix |
|---|---|
| `port 8788 is in use by another program` | Another program (or another user's IBMM) uses the port. Stop it, or `IBMM_BRAIN_PORT=8790 IBMM_COMPANION_PORT=8791 ibmm start` |
| `brain stopped while starting` | `ibmm logs` shows why. Send it to Dennis (section 11) |
| `the app's Python environment is missing` | `sudo dpkg-reconfigure ibmm-notecad` rebuilds it |
| Install says `no bundled wheels for Python 3.x` | Your Python is newer than 3.14; it installs from PyPI instead (needs internet). That is fine |
| The page is blank or "Not Found" | Open exactly http://127.0.0.1:8788/ (other host names need a token) |
| `mode: basic` although Ollama is installed | `ibmm status`: if the models are missing, `ibmm setup-models`; if Ollama is off, `sudo systemctl start ollama` |
| Voice: the pill says it cannot hear you | Allow the microphone in the browser (the lock icon in the address bar); check the input in system sound settings |
| Voice notes very slow | Normal without an NVIDIA card. Use `sudo ibmm setup-voice --gpu` if you have one, or type notes with `/` |
| Something else | `ibmm status` and `ibmm logs`, then section 11 |

## 11. Reporting problems

Email **dennis.g@ionity.digital**, subject `IBMM Debian Beta 1 - <short title>`, with what you did, what you expected,
what happened, and `ibmm status` plus `ibmm logs`. To attach the log files (no database, no recordings):

```bash
tar -czf ~/IBMM_logs_$(hostname)_$(date +%Y%m%d-%H%M).tar.gz -C ~/.local/share/ibmm-notecad brain/logs brain/serve.out companion/serve.out
```

The full report template is in section 8 of `USER_MANUAL.md`.

---
Policy 986 AED | License AED 900 | (c) 2018-2026 Antwerp Designs | Ionity Global (Pty) Ltd - All rights reserved.
