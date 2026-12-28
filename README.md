# Winy Simulator

A Godot 4.7 game (GDScript, Compatibility renderer). You verify identities at Winy Company Ltd.

## Play

Run `WinySimulator-<version>-Setup.exe` from [Releases](https://github.com/flamingofan9000/winy-simulator/releases/latest), or use the zip:

1. Download `WinySimulator-<version>-Windows.zip` from [Releases](https://github.com/flamingofan9000/winy-simulator/releases/latest).
2. Extract the whole zip.
3. Double-click `WinySimulator.exe`. Keep `WinySimulator.pck` beside it.

The exe is the Godot engine with the game packed next to it.

## Auto-update

Off unless you turn it on (main menu > Auto-update). It checks this repository's latest release, downloads the new `.pck`, checks its SHA-256 and restarts into it. Whoever controls this repository can then run code on your PC, so only enable it if you trust them.

To publish an update: raise `config/version` in `project.godot`, export the pack, and make a release tagged `v<version>` with `WinySimulator.pck` attached.

## Classic and Immersive

The game asks which way to play when it starts. Both use the same rules, visitors, money, story, endings and save file, so you can switch between days.

- **Classic**: the original 2D desk and WinyOS, with the first-person Day 16.
- **Immersive**: everything on foot. The main menu is the reception of Winy Industries; each day you arrive, clock in, take the elevator to floor 1, sit at a desk with a working computer, and clock out. Ground floor to floor 5, the basement and the outside can all be walked.

To change your mind: Settings > Game > Presentation, or `Switch to Classic mode` in the reception directory. Hold `Shift` while the game starts to see the choice again.

## Controls

| Where | Action | Default |
|---|---|---|
| Desk | Pick up a stamp, then click the entry form | `1` `2` `3` `4` or click |
| Desk | Move windows and cards; drop a card on the scanner | mouse |
| On foot | Move / look | `WASD` / mouse |
| On foot | Sprint / interact (hold at terminals) | `Shift` / `E` |
| On foot | Attack / block (block just in time to parry) | left / right mouse |
| Anywhere | Pause | `Esc` |
| Immersive, on foot | Directory: quick start and quick end of shift, elevator floors, menus | `Tab` |
| Immersive, at the desk | Use the computer / take a break | `F` / `B` (or click them) |
| Immersive, at the desk | Move round the desk by keyboard, then use | `Tab`, then `E` |
| Immersive, at the computer | Leave the computer | `Esc` |

Keys, volumes, FOV, mouse sensitivity, render resolution, difficulty and accessibility options are in Settings.

## Quotas and debt

Each day the department owes a number of correct verdicts (60, 70 or 80% of
the visitors, by difficulty). Each one short is fined from the company money.
In debt the store is out of reach and 10% interest is added overnight; past
-$200 the company closes. Day 1 is a free practice day.

## Beautiful graphics

Settings > Video > 3D graphics. "Beautiful" restarts the game on Forward+ with
real lamps, shadows and reflections; "everything on" adds bounced light and
haze and wants a strong graphics card. Immersive mode and the 3D chases only,
and not in the browser version.

## Multiplayer

Main menu > **Multiplayer**. Two to four players; the host's game decides everything. Versions that differ can still play together:
see Compatibility Mode below.

| Method | Host does | Others do |
|---|---|---|
| LAN | Host LAN Session | Join Session > Search the local network, or type the host's IP |
| Tailscale | Sign in to Tailscale yourself, then Host via Tailscale | Join with the host's 100.x address or MagicDNS name |
| Cloudflare Quick Tunnel | Install `cloudflared` yourself, then Host via Cloudflare Quick Tunnel (password required) | Join by pasting the https link. No install needed |

- Default ports: 24843 (game, UDP for LAN and Tailscale) and 24844 (LAN discovery). Windows may ask to allow the game through the firewall.
- Tunnel links are temporary. Copy the new invite each time you host. The password is what keeps strangers out.
- The game never changes Tailscale settings and never downloads programs.
- Modes: co-op campaign (Days 1-15 and the shared Day 16), boss replay with modifiers, and Verification Department Showdown.
- In the headquarters, hold `E` beside a fallen colleague to revive them. If everyone is down, you restart at the checkpoint.
- Connection Diagnostics shows addresses, port checks and what was found.

In Immersive mode shared sessions work the same way: Immersive and Classic players can play together. Immersive players see each other, share the elevator and take breaks separately. The shared Day 16 is the original headquarters fight.

### Compatibility Mode

From 1.1.1, co-op works across versions 1.0.0, 1.1.0 and newer. Whoever is behind the newest version in the session is marked `LOW-VER`, and shared features they do not have are switched off for everyone until they leave. With a 1.0.0 player that means no daily quotas, fines or interest.

- If the newer player hosts, the older one may be told the version is different the first time. Pressing Join again gets them in. An older copy never says its version first, so the host tries one number at a time.
- If the older player hosts, the newer one just joins.
- 2.x builds from before the version numbers restarted are not supported.

## Saves

`%APPDATA%\Godot\app_userdata\Winy Simulator\winy_save.json`, with a `.bak` of the previous good save.
The game saves after every decision and at each boss phase. Starting a new game keeps a dated copy of the old one.

Multiplayer campaigns are separate: three slots in the `multiplayer` folder beside the single-player save, kept by the host. Single-player saves are not read into or overwritten by them.

## Project layout

| Folder | Contents |
|---|---|
| `scripts/` | game code, grouped by system |
| `scenes/` | menus, office, headquarters, boss, endings |
| `resources/` | characters, dialogue, days, upgrades, events (`.tres`) |
| `assets/` | original sprites, textures, music and sound effects |
| `tools/` | scripts that generate `assets/` and `resources/` |
| `tests/` | automated tests |

To change characters, days, upgrades or events, edit `tools/build_resources.gd` and run:

```powershell
& C:\Godot\godot.exe --headless --path . -s res://tools/build_resources.gd | Out-String
```

## Tests

Run from this folder. They use their own save file.

```powershell
& C:\Godot\godot.exe --headless --path . res://tests/test_runner.tscn -- --testmode | Out-String
```

Immersive mode has its own tests (groups `modes`, `reception`, `floors`, `walk`, `desk`, `break`, `mirror`, `campaign`, `day15`, `day16`, `endings`):

```powershell
& C:\Godot\godot.exe --headless --path . res://tests/immersive_runner.tscn -- --testmode | Out-String
```

Multiplayer tests (`tests/mp_bot.tscn`, `tests/mp_immersive.tscn`) start several copies of the game on one PC.

Add `--only=day16` (or `data`, `save`, `menus`, `settings`, `office`, `desktop`, `events`, `incident`, `clicks`) to run one group.
