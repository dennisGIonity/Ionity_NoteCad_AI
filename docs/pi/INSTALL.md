<!--
  Ionity Business Mind Map (IBMM) | Ionity Global (Pty) Ltd | AEDI
  Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
  Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
  Web: https://www.ionity.today | Ref: https://www.ionity.co.za
-->

# IBMM offline server for Raspberry Pi

Package built @DATE@ from commit `@COMMIT@`, for `@ARCH@`. IBMM is a voice-first business mind map for any
organisation: people talk or type notes, and the brain files each one on the organisation's own map as notes, tasks,
alerts and progress. This package makes a Raspberry Pi the organisation's own offline server. Nothing leaves the
Pi unless an owner adds a cloud key and ticks the cloud transfer gate in the privacy notice.

## What you need

- A Raspberry Pi 5 with 8 GB of memory or more (16 GB is better). It runs Gemma 4 E2B, EmbeddingGemma and Whisper on the CPU.
  A Pi 4 or a Pi 5 with 4 GB can run the keyless mode (see below).
- 64-bit Raspberry Pi OS or Debian 12 (Bookworm) or 13 (Trixie). Nothing else needs to be installed: the package
  brings its own Python.
- About 10 GB of free disk: an SSD or a fast microSD card. The models take about 4 GB.
- The two parts of the download: `..._core.tar.gz` and `..._models.tar`.

## Install

Copy both parts to the Pi (USB stick, or `scp`), then:

```bash
tar -xzf IBMM_Pi_*_core.tar.gz
tar -xf IBMM_Pi_*_models.tar
cd IBMM_Pi_*/
sudo ./install.sh --org-name "Your organisation"
```

Options:

| Option | What it does |
|---|---|
| `--org-name "Name"` | The name of the first workspace (default "My organisation") |
| `--owner-name "Name"` | The owner's name (default "Owner") |
| `--about "What we do"` | Gemma drafts the first branches of the map from one sentence, e.g. "We repair trucks and run a parts store" |
| `--keyless` | No models: the rules router files notes, search uses simple vectors, voice notes are off (typed notes only). For small boards, about 2 GB of disk |
| `--models <folder>` | Where the unpacked models are, if not next to `install.sh` |
| `--demo` | Also adds the showcase example workspace (a farm with three sample notes) |

Installing takes about 5 minutes; registering the models with Ollama takes most of it. At the end the installer prints a
health table and the address of the app.

## What is installed where

| | Where |
|---|---|
| Program (replaced on upgrade) | `/opt/ibmm` (Python 3.13, the app, Ollama, Whisper small) |
| Data (kept) | `/var/lib/ibmm` (`brain/brain.db`, recordings, logs, `ollama/` models, `archive/` backups) |
| Settings and secrets | `/etc/ibmm/ibmm.env` (root:ibmm, 0640): written once, never overwritten |
| Services | `ibmm.target` = `ibmm-ollama` (:11434, loopback), `ibmm-companion` (:8787, loopback), `ibmm-brain` (:8788 loopback, **:9788 HTTPS on the network**) |

The services start at boot. Manage them with:

```bash
sudo systemctl status ibmm.target
```

```bash
sudo systemctl restart ibmm.target
```

```bash
journalctl -u ibmm-brain -f
```

## First use

- **Owner, from a PC:** open an SSH tunnel and use the app as the owner (the Pi's own address counts as the owner):

  ```bash
  ssh -L 8788:127.0.0.1:8788 <user>@<pi-address>
  ```

  Then open http://127.0.0.1:8788/ in the PC's browser.
- **Other PCs on the network:** open `https://<pi-address>:9788/app/`. The certificate is the Pi's own, so the
  browser asks you to accept it once. Enter the token in the app's settings, or join with an invite from People & seats.
  An owner can read the token with `sudo grep NC_BRAIN_API_TOKEN /etc/ibmm/ibmm.env`. Never send it in a chat or email.
- **Phones:** **Pair a phone** in the app shows a QR code. The phone trusts only this Pi's certificate, whose
  fingerprint is printed at the end of the install.
- The privacy notice opens until the owner accepts it. Each member reads it once before their first note.

## Upgrade

Unpack the new package and run `sudo ./install.sh` again. It stops IBMM and copies the data to
`/var/lib/ibmm/archive/pre-upgrade-<time>/` first, and stops if that copy is incomplete. It replaces `/opt/ibmm`,
keeps `/etc/ibmm/ibmm.env` and skips models Ollama already has.

## Back up

The data is `/var/lib/ibmm/brain` and `/var/lib/ibmm/companion`. Stop IBMM, then copy it off the Pi:

```bash
sudo systemctl stop ibmm.target
```

```bash
sudo tar -czf ibmm-data-$(date +%F).tar.gz -C /var/lib/ibmm brain companion
```

```bash
sudo systemctl start ibmm.target
```

## Remove

`sudo /opt/ibmm/uninstall.sh` removes the services and the program, and keeps the data and settings.
`--purge` also deletes the data, settings and the `ibmm` user. It asks first.

## Settings worth knowing (`/etc/ibmm/ibmm.env`, then `sudo systemctl restart ibmm.target`)

| Setting | Default | Meaning |
|---|---|---|
| `NC_BRAIN_ROUTERS` | `local,rules` | Gemma first, the rules router as the fallback; `rules` only for speed |
| `NC_BRAIN_STT` | `whisper` | `none` turns voice notes off |
| `NC_BRAIN_STT_LANGUAGES` | `en,af` | Languages Whisper picks from (empty: any) |
| `NC_BRAIN_RULES_FAST_PATH` | `1` | Plain reports the rules are sure of skip the model |
| `NC_BRAIN_SYNC_TARGET` | empty | Another IBMM brain or Edge AI Node to keep in step with |
| `ANTHROPIC_API_KEY`, `NC_BRAIN_DEEPGRAM_KEY` | empty | Cloud engines: used only with a key **and** the owner's tick in the privacy notice |

Values are taken literally, with no shell expansion. Ollama settings (for example `OLLAMA_KEEP_ALIVE`) go in an optional
`/etc/ibmm/ollama.env`, which Ollama reads instead of `ibmm.env`, so it never gets the keys or the token. The brain refuses to
start if `NC_BRAIN_API_TOKEN` is empty, because the token guards the network listener on :9788.
