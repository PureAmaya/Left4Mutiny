# Left4Mutiny — L4D2 Co-op Casual Betrayal Plugin Suite

[简体中文](README.md) | [English](README_EN.md)

> [!IMPORTANT]
> **Before Installing**
> This plugin suite is designed purely for **casual entertainment**, not competitive or balanced Versus play.
> **Recommended for private servers with friends** who know each other well and enjoy playful chaos during Co-op campaigns.
> **Not recommended for public servers with strangers**: features such as temporary betrayal as Special Infected / Tank, friendly-fire announcements, and wipe blame boards can easily cause friction or arguments in public lobbies.

**Left4Mutiny** is a modular SourceMod plugin suite for *Left 4 Dead 2* Co-op (`coop`) and Realism (`realism`) modes. Without disrupting normal campaign progression, players can temporarily switch to the Infected team as Special Infected or a Tank, while an AI bot safely hosts their Survivor in place. Once out of lives, after the Tank dies, or when all Survivors reach the end saferoom, players return smoothly to the Survivor team.

---

## Screenshots

| Unified Control Menu (`!mmenu`) | Infected View & Survivor Glow |
| :---: | :---: |
| ![Main Menu](docs/screenshots/01-main-menu.png)<br><sub>All-in-one menu for voluntary mutiny, personal opt-in preferences, chapter vote toggle, blame board, stats, and admin tools</sub> | ![Infected View](docs/screenshots/02-infected-view.png)<br><sub>Versus-style HUD, through-wall Survivor glow outlines, and climbable ladder guide beams while playing Infected</sub> |

| Ghost Mode & Free Respawn | Tank Takeover & Transfer (`!mpasstank`) |
| :---: | :---: |
| ![Infected Respawn](docs/screenshots/03-infected-respawn.png)<br><sub>Cycle Special Infected classes with `R`, warp near Survivors with `E`, and spawn from hidden spots with LMB</sub> | ![Tank Takeover](docs/screenshots/04-tank-takeover.png)<br><sub>Automatic Tank takeover prompt with transfer menu (pick player / random / hand back to AI) and inactivity return</sub> |

| Friendly-Fire Records (`!mffstats`) | Mutiny Campaign Stats (`!mstats`) |
| :---: | :---: |
| ![Friendly Fire Stats](docs/screenshots/05-ff-stats.png)<br><sub>Real-time friendly-fire callouts with weapon & hitgroup details, leaderboards, and optional counter-mutiny invites</sub> | ![Mutiny Stats](docs/screenshots/06-mutiny-stats.png)<br><sub>On-demand and chapter/finale summaries tracking mutinies, SI damage, pins, Witch clean kills, and fun awards</sub> |

---

## Key Features

- **Unified Control Menu (`!mmenu`)**: Access voluntary mutiny, Tank transfers, personal opt-in settings, chapter vote toggle, blame actions, and stats from one menu. Admin actions are available in both `!mmenu` and SourceMod's native **`!admin` menu**.
- **Persistent Personal Opt-In (`!mpref`)**: Toggle Special Infected and Tank opt-in preferences independently. Saved via `ClientPrefs` with a SteamID session cache, and shown once in chat upon joining.
- **Chapter Vote Toggle (`!mvotemutiny`)**: Players can start a vote to temporarily pause Left4Mutiny for the current chapter (e.g. during a tough finale) and automatically resume on the next chapter, or vote to resume early.
- **Voluntary Mutiny (`!mutiny` / `!mturn`)**: Alive Survivors can turn into a Special Infected after a room-wide countdown warning, then spawn in Ghost mode (LMB spawn, `E` warp near Survivors, `R` cycle class).
- **Tank Takeover & Transfer (`!mpasstank` / `!mtank`)**: Announces incoming Tanks and assigns control to an eligible Survivor. Includes a unified transfer menu (pick teammate / random teammate / hand back to AI), opt-out filtering, Versus-style inactivity hand-back, and automatic skipping of scripted/custom Boss Tanks on third-party maps.
- **Death Infected (`!mrevenge`)**: Dead Survivors can play as Special Infected while waiting for rescue, with optional revenge callouts if team-killed.
- **Friendly Fire Reporter, Stats & Counter-Mutiny (`!mffstats` / `!mffrank`)**: Real-time chat callouts with weapon and hitgroup names (burst/fire merged to avoid spam), chapter/campaign summaries, and an optional **friendly-fire counter-mutiny invite** when cumulative FF damage taken reaches a configurable threshold (respects SI slot limits & opt-in preferences, with clear success/failure notices).
- **Wipe Blame Ceremony (`!mblame`)**: Fun round recap on team wipe (Witch startles only count when the Witch actually deals damage) and manual teammate blame.
- **Campaign Awards (`!mstats`)**: Tracks mutinies, SI damage, human SI kills, Tank plays, and clean Witch crowns (no Witch damage dealt to any Survivor).
- **Full Trilingual Localization**: Simplified Chinese (`chi`), Traditional Chinese (`zho`), and English (`en`), rendered per receiving client's language.
- **Co-op Safety & Self-Healing**:
  - Automatic end-saferoom recall, map-transition stranded-Infected recovery, first-person viewmodel arms refresh after returning, Charger ring-out save, and IDLE-bot protection.
- **Optional Update Checker**: When `SteamWorks` is installed, checks GitHub Releases once on map start/boot and notifies admins if a newer version is available (silently skipped without SteamWorks).

---

## Commands

### Player Commands

| Command | Description |
| :--- | :--- |
| `!mmenu` | Open the Left4Mutiny main menu |
| `!mpref` / `!mutinyopt` | Toggle personal SI and Tank opt-in preferences |
| `!mvotemutiny` | Vote to pause or resume Left4Mutiny for the current chapter |
| `!mutiny` / `!mturn` | Voluntarily turn into a Special Infected while alive |
| `!mcancel` | Cancel mutiny countdown or return to Survivor early |
| `!mback` | End mutiny early and return to the Survivor team |
| `!mpasstank` / `!mtank` | Open Tank transfer menu (pick player / random / hand to AI) |
| `!mrevenge` | Play as Special Infected while dead |
| `!mffstats` / `!mffrank` | View friendly fire leaderboard & console table |
| `!mblame [player]` | View blame leaderboard or blame a teammate |
| `!mstats` | View current campaign mutiny stats |
| `!mhelp` | Show gameplay help & command list |

### Admin Commands (also in `!mmenu` and `!admin`)

| Command | Description |
| :--- | :--- |
| `!mforceturn` / `!mutiny_force_turn [player] [class]` | Open player picker or force a player into SI / Tank |
| `!mforceback` / `!mutiny_force_back [player]` | Force recall a specific or all mutinied players |
| `!mtoggle` / `!mutiny_toggle [0\|1]` | Enable or disable Left4Mutiny live without restart |
| `!mreload` / `!mutiny_reload` | Recall active players and hot-reload all modules & configs |

---

## Compatibility

| Requirement | Version / Status | Notes |
| :--- | :--- | :--- |
| **SourceMod** | `1.11` / `1.12` | Uses built-in `clientprefs`, `sdktools`, `sdkhooks` |
| **Left 4 DHooks Direct** | `1.155` – `1.168+` | Backward-compatible with older versions; **`1.168+` recommended** to enable optional `L4D_NavArea_IsBlocked`, PVS visibility pre-checks, non-resetting respawn, and `L4D_OnLeft4DHooks_OnMapStart` |
| **Admin Menu (`adminmenu.smx`)** | Optional | Registers the **Left4Mutiny Admin** category inside `!admin` when loaded |
| **SteamWorks Extension** | Optional | Enables GitHub Releases update notification for admins; silently skipped if absent |

- **Multiplayer & Co-op Plugins**: Verified alongside `bots(coop)`, `Transition Restore Fix`, `Survivor Chat Select`, `Common Infected Regulator`, `WeaponHandling`, `Charger_Collision_Patch`, `Witch_Target_Patch`, and `Defib_Fix`.
- **Custom Campaigns**: Automatically detects and skips scripted, named, custom-model, or prop-carrying Boss Tanks so map triggers and item drops remain intact.

---

## Installation

1. Download a release archive from [GitHub Releases](https://github.com/PureAmaya/Left4Mutiny/releases):
   - **Fresh install**: `Left4Mutiny-vX.Y.Z.zip` (plugins, translations, and default configs).
   - **Upgrade (keep configs)**: `Left4Mutiny-vX.Y.Z-nocfg.zip`.
2. Merge `Left4Mutiny/left4dead2/` into your server's `left4dead2/` directory.
3. Restart the server or change map.

---

## Building From Source

```bash
bash scripts/setup_deps.sh   # Fetch SourceMod compiler & latest Left 4 DHooks headers
bash scripts/compile.sh      # Compile all 7 plugins into build/plugins/
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for architecture details and [LICENSE](LICENSE) for the **MIT + NO CLAUDE License (MITNC-1.0)**.
