<!--
  Ionity Business Mind Map (IBMM) - NoteCad for Debian / Ubuntu | Product scope and layout
  Ionity Global (Pty) Ltd | AEDI
  Author: Dennis Grobler (Wabakipi) <dennis.g@ionity.digital>
  Policy 986 AED | License AED 900 | (c) 2026 Ionity Global (Pty) Ltd - All rights reserved
  Web: https://www.ionity.today | Ref: https://www.ionity.co.za
  Classification: CONFIDENTIAL - BETA TESTERS ONLY
  Blueprint: ION-ARC-NOTECAD-2026-001 v1.2
-->

# IBMM NoteCad - Product scope and layout

Version `@VERSION@` (commit `@COMMIT@`, @DATE@) for Debian and Ubuntu.

## 1. In one paragraph

**Ionity Business Mind Map (IBMM)** is a voice-first workspace for people who run a business with their hands busy.
The first target is a farm. The owner (or a worker) talks or types one sentence: *"Wheel needs changing on tractor
John Deere 9550, number 1."* IBMM writes it down, works out where it belongs, and files it on a live **mind map of
the whole business** as a note, a task, an alert, progress or a job for a named person. The map shows at a glance
what is fine (green), what needs attention (amber) and what is broken (red), from one tractor up to the whole farm.
It runs **on the owner's own computer, offline**.

## 2. The problem it solves

People who run farms and field businesses keep the state of the business in their heads, on scraps of paper and in
WhatsApp threads. Nobody types into a form while standing next to a broken pump, so problems are forgotten, work is
not handed on, and nobody sees the whole picture. IBMM's bet: **one spoken sentence** is cheap enough to happen every
time, and software can do the filing.

## 3. How it works

```
 hold Space and talk,        speech to text           understand                     file                       see it
 or press / and type   ──►  Whisper (optional)  ──►  split into events ──► router chain ──► one transaction ──► live mind map
                             English + Afrikaans      find candidate       Gemma 4 E2B      note / task /        status colours
                                                      branches             (optional,       alert / progress /   roll up the tree
                                                                           local) → rules   delegation + Undo
                                     not sure? ──► Inbox: the owner picks the branch once, IBMM learns the word for it
```

- **Filing is checked.** Whatever a model proposes, guards check it: a model can never invent a top-level branch, a
  number that was not said, or a person who does not exist. When IBMM is unsure it asks (Inbox) instead of guessing.
- **Every note can be undone.** A note is one database transaction with its inverse kept; **Undo** removes exactly
  what it added.
- **Roles decide who sees what.** Owner, manager and employee; a branch can be restricted (for example *Financials*,
  owners only), and a restricted branch never reaches people below that level: not on the map, in search, in the
  companion's answers, in exports, or on their phone.
- **Privacy by design (South Africa's POPIA).** Data stays on the computer; cloud services are off unless an owner
  turns them on; a privacy notice before the first note; export or erase one person; logs blank out tokens.

## 4. Layout: what the package installs and how the parts talk

```
 Browser (Firefox / Chromium)                     http://127.0.0.1:8788/  - the IBMM app (recorder + mind map)
        │  HTTP + live events (SSE), loopback only
        ▼
 ┌─ brain  :8788 ───────────────────────────┐     ┌─ companion  :8787 ─────────────────────┐
 │ capture → (Whisper) → split → candidates │────►│ learns its owner's words and style;     │
 │ → router chain → validate → apply / Inbox│◄────│ answers "what is left to do?" from the  │
 │ SQLite: ~/.local/share/ibmm-notecad/brain│     │ brain's digest of the live map          │
 │ serves the app from /opt/.../dist        │     └─────────────────────────────────────────┘
 └──────────────┬───────────────────────────┘
                │ optional, local only
                ▼
 Ollama :11434  - notecad-gemma4-e2b (routing, chat), notecad-embeddinggemma (finding the right branch)
```

| Part | Where on disk | Port | Role |
|---|---|---|---|
| `ibmm` command | `/usr/bin/ibmm` → `/opt/ibmm-notecad/ibmm` | | Starts, stops, checks; sets everything up per user |
| Brain | `/opt/ibmm-notecad/services/brain` | 8788 | Capture pipeline, database, permissions, the app's web server, the API |
| Companion | `/opt/ibmm-notecad/services/companion` | 8787 | The personal assistant |
| Desktop app | `/opt/ibmm-notecad/apps/desktop/dist` | (8788/app) | React app: recorder pill, foldable mind map, node drawer |
| Action schema | `/opt/ibmm-notecad/packages/schema` | | The actions a router may propose, checked on every note |
| Python environment | `/opt/ibmm-notecad/venv` | | Built on install from `/opt/ibmm-notecad/wheels` |
| Your data | `~/.local/share/ibmm-notecad` | | `brain/brain.db`, `brain/audio`, `brain/logs`, `companion/`, `models/` |
| Menu entry | `/usr/share/applications/ibmm-notecad.desktop` | | "IBMM NoteCad" |
| Guides | `/usr/share/doc/ibmm-notecad/` | | These three documents |

Both services listen on **127.0.0.1 only** unless you start with `--lan` (phones), which adds HTTPS on port 9788 and
requires a token for every request that does not come from this computer.

## 5. What the proof of concept shows

| # | Claim | Evidence so far (reference PC: Windows 11, RTX 4060 8 GB; Linux CI runs the same code keyless) |
|---|---|---|
| H1 | One sentence is filed in the right place with the right action, without the user choosing | Showcase notes 3/3; 20 golden field notes **95.2 %** right first time with local Gemma + guards, **81 %** with rules alone |
| H2 | It runs on an owner's own computer, offline | Gemma 4 E2B, EmbeddingGemma and Whisper fit in 8 GB VRAM; basic mode needs no models at all |
| H3 | Fast enough to use in the moment | Typed notes about 2-4 s to "filed"; spoken notes about 3-5 s on an NVIDIA GPU |
| H4 | One sentence creates structure | "John Deere 9550 number 1" creates *Vehicles › Tractors › John Deere 9550 #1* if missing and never confuses #1 with #2; "fields south 704 to 708" creates five fields and rolls up planting progress |
| H5 | Mistakes are cheap | Undo per note; unsure notes go to the Inbox |
| H6 | It grows from one person to a team | Roles, restricted branches, invites with per-phone keys, sync between brains - built and tested |
| H7 | POPIA by design | 133 actions on personal information audited: 120 compliant in code, 13 waiting on human/legal decisions |
| H8 | Afrikaans works | Whisper picks English or Afrikaans by itself; Afrikaans word error rate 34.7 % (English 6.1 %): **not good enough yet** |

## 6. Scope of this Debian beta

### 6.1 In scope - please test

| Area | What |
|---|---|
| Install | `apt install ./ibmm-notecad_...deb` on Debian 12 / 13 or Ubuntu 24.04+; start, stop, status, upgrade, remove |
| Basic mode | Typed notes (`/`), filing by rules, Inbox, Undo, the mind map, the node drawer |
| Local AI (if you can) | Ollama + `ibmm setup-models`; filing quality and speed compared with basic mode; the companion |
| Voice (if you can) | `sudo ibmm setup-voice`; English and Afrikaans voice notes; CPU and NVIDIA |
| Mind map | Main areas, folding, keyboard navigation, zoom, radial / tree layout, search, light and dark mode |
| Roles | The roles demo farm: owner, manager and employee views; Financials restricted; invites; spoken admin commands |
| Privacy | The privacy notice; export and erasure of one person |
| Browsers | Firefox and Chromium on X11 and Wayland desktops |

### 6.2 Out of scope for this beta

| Area | Why |
|---|---|
| A native desktop window (Tauri) for Linux | The browser app is the same app; a native window is a later release |
| ARM (arm64) computers | The package is built for amd64 only |
| Starting with the computer (systemd service) | Start IBMM yourself with `ibmm start` for now |
| Cloud: Supabase, Claude, Deepgram | Off by default and waiting on operator agreements (POPIA) |
| Sync between separate computers, Edge AI Node | Not packaged for Linux in this beta |
| iPhone app; push notifications; billing | Later phases |
| Real business data | Use the demo farms or made-up data only |

### 6.3 Known limitations

- Basic mode files with rules only: more notes go to the Inbox than with local AI.
- The first voice note downloads the speech model (about 1.6 GB) and takes several minutes.
- Without an NVIDIA card, voice notes are noticeably slower; typed notes are not affected.
- Afrikaans accuracy is lower than English. Examples of what it got wrong are very useful.
- Employees cannot create new branches by design; their requests go to the owner's Inbox as proposals.

## 7. After this beta

| Next | Depends on |
|---|---|
| A signed Debian repository (`apt update` upgrades) and a native window | Beta feedback, signing key |
| A systemd user service (start with the computer) | Beta feedback |
| A more accurate Afrikaans speech model | Tester recordings |
| Cloud sync for multi-site farms (South African region) | Operator agreements and lawful-basis wording (POPIA) |

## 8. Words used in IBMM

| Word | Meaning |
|---|---|
| **Workspace** | One business and its map (e.g. the "showcase" demo farm) |
| **Main areas** | The top-level categories: Vehicles, Fields, Water, Livestock, Infrastructure, Admin, Financials |
| **Node / branch** | Anything on the map: a category, a group (Tractors), an asset (John Deere 9550 #1), a field, a person |
| **Capture** | One note, spoken or typed, from recording to "filed" |
| **Router** | What decides what a note means: Gemma (local AI) or rules |
| **Inbox** | Notes IBMM was not sure about, and employees' proposals waiting for an owner |
| **Status colours** | Green fine, amber needs attention, red broken or critical; a dot on a parent means something below needs attention |
| **Roll-up** | Status and progress of children carried up to their parents |
| **Companion** | The personal assistant that learns its owner |
| **Brain** | The local service that does the filing; everything else talks to it |

---
Policy 986 AED | License AED 900 | (c) 2018-2026 Antwerp Designs | Ionity Global (Pty) Ltd - All rights reserved.
