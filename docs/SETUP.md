# Brainrot Factory — Setup & Publishing Guide

This guide takes you from a fresh clone to a published, monetized, save-enabled Roblox game. Everything in this repo is procedural Luau synced with **Rojo 7.4.4** (pinned in `aftman.toml` via aftman).

---

## Démarrage rapide (FR)

> Le guide complet en anglais commence juste après. Voici le chemin le plus court pour lancer le jeu.

1. **Installer Aftman puis Rojo** — téléchargez [Aftman](https://github.com/LPGhatguy/aftman) depuis ses releases GitHub, puis à la racine du dépôt :
   ```bash
   aftman install        # installe Rojo 7.4.4 (épinglé dans aftman.toml)
   ```
2. **Lancer le serveur de synchronisation** :
   ```bash
   rojo serve            # sert default.project.json sur localhost:34872
   ```
3. **Ouvrir le projet dans Roblox Studio** — installez une fois le plugin Rojo (commande `rojo plugin install`, ou téléchargez-le depuis les releases GitHub de Rojo), ouvrez un place, puis dans le plugin cliquez **Connect**. Les scripts du dépôt apparaissent dans l'explorateur et restent synchronisés.
4. **Activer les DataStores** — *Game Settings → Security → Enable Studio Access to API Services* (sinon la sauvegarde ne fonctionne pas, même en test).
5. **Publier** — *File → Publish to Roblox As…*, choisissez un nom et une description. C'est parti : 8 bases, 12 créatures, vols, verrous, boucliers, Rebirth ×2 — bon jeu !

---

## 1. Install

### Prerequisites

| Tool | Why | Get it |
| --- | --- | --- |
| **Roblox Studio** | The target editor | [create.roblox.com](https://create.roblox.com) → any published/unpublished place |
| **Aftman** | Tool version manager; installs the exact Rojo version pinned in `aftman.toml` | [github.com/LPGhatguy/aftman](https://github.com/LPGhatguy/aftman) releases |
| **Rojo 7.4.4** | File-system ⇄ Studio sync and `.rbxlx` builds | Installed by Aftman below |
| **VS Code + Rojo extension** *(optional)* | Syntax highlighting + Luau linting while editing | Extensions marketplace: "Rojo" |

### Steps

1. Install Aftman for your OS (Windows / macOS / Linux binaries are on its releases page) and make sure it is on your `PATH`:
   ```bash
   aftman --version
   ```
2. From the repository root, install the pinned toolchain:
   ```bash
   aftman install          # installs rojo-rbx/rojo@7.4.4 exactly as pinned in aftman.toml
   rojo --version          # verify: 7.4.4
   ```
   Aftman writes the binary into a local `bin/` directory and shims it, so the whole team always builds with the same Rojo version — no "works on my machine" sync bugs.
3. Optional but recommended: open the folder in VS Code with the Rojo extension for Luau highlighting and live diagnostics.

You now have two ways to get the code into Studio:

```bash
rojo serve              # Mode A: live sync server on localhost:34872
rojo build -o BrainrotFactory.rbxlx   # Mode B: one-shot .rbxlx file
```

- **Mode A (recommended while developing):** edit files in your editor and watch Studio update in real time.
- **Mode B (fastest first look):** open the generated `BrainrotFactory.rbxlx` in Studio and press Play — no plugin needed.

> Which place should you open? Either a brand-new Baseplate (Rojo will create the synced instances inside it) or the built `BrainrotFactory.rbxlx`. Both work; the `.rbxlx` also carries the project's Lighting settings from `default.project.json`.

## 2. Sync into Studio

1. **Install the Rojo plugin once:**
   ```bash
   rojo plugin install
   ```
   This writes the current plugin build into Studio. (Alternative: download `rojo.rbxm` / `rojo-studio-extension.zip` from the [Rojo GitHub releases](https://github.com/rojo-rbx/rojo/releases) and install it via Studio's *Plugins* tab.)
2. **Start the sync server** (Mode A):
   ```bash
   rojo serve
   ```
   Keep the terminal open. The server listens on `localhost:34872` by default.
3. **Connect:** open Studio → the **Rojo** plugin tab → click **Connect**. The widget lists the synced tree from `default.project.json`.
4. **What syncs where** (defined by `default.project.json`):

   | Repository path | In Studio |
   | --- | --- |
   | `src/ReplicatedStorage/Shared` | `ReplicatedStorage/Shared` (Config, Util) |
   | `src/ServerScriptService/Server` | `ServerScriptService/Server` (Main.server.lua + Modules) |
   | `src/StarterPlayer/StarterPlayerScripts/Client` | `StarterPlayer/StarterPlayerScripts/Client` |
   | `default.project.json` `$properties` | `Lighting` (ClockTime 14, Brightness 3, shadows, ambient) |

5. **First-connect sanity check:** after connecting you should see `Shared` under `ReplicatedStorage`, `Server` under `ServerScriptService`, and `Client` under `StarterPlayerScripts`. If any of them is missing, the terminal running `rojo serve` will name the offending path.
6. **Workflow rule:** treat Studio as the *viewer*, not the editor. Edit `.lua` files on disk; Rojo re-syncs on save. Changes made directly to synced scripts inside Studio will be overwritten on the next sync.
7. **Disconnecting** (plugin → *Disconnect*) leaves the synced instances in place — the code keeps working without the server. Reconnect whenever you edit files again.
8. **Updating the plugin later:** re-run `rojo plugin install` after upgrading Rojo so the Studio-side plugin matches the CLI version.

> If an edit "does not appear" in Studio: confirm the file is under a path mapped in `default.project.json` (i.e. somewhere inside `src/`), that it was saved on disk, and that the `rojo serve` terminal shows the sync event.

## 3. Enable API services (DataStores)

The game persists `Cash`, `Rebirths`, `TotalCollected`, the 10 `Slots` and the 10 `Locks` in a DataStore named **`BrainrotFactory_v1`**, and feeds two global leaderboards via OrderedDataStores (`BrainrotCashGlobal_v1`, `BrainrotRebirthGlobal_v1`). DataStore calls from Studio only work after enabling API access:

1. Publish the place once (**File → Publish to Roblox As…**) — Studio requires a published place before API services can be toggled.
2. **Home → Game Settings → Security → Enable Studio Access to API Services** → ON.
3. **HTTP requests: not needed.** The game never uses `HttpService`; leave *Allow HTTP Requests* off.

Without step 2 you will see DataStore errors (502/403) in Output and the leaderboards will stay empty in Studio tests.

### Verifying the toggle took effect

- Play the game once and watch **Output**: a clean boot shows the street/base build logs and *no* red DataStore errors.
- If *Game Settings* appears grayed out or the toggle refuses to save: the place has never been published — complete section 5.1 first, then come back.
- The toggle only affects **Studio** sessions; live servers always have DataStore access once the game is published.

### What gets saved, and when

| Field | Where | Notes |
| --- | --- | --- |
| `Cash` | `BrainrotFactory_v1` | Main currency; resets to 0 on rebirth by design |
| `Rebirths` | `BrainrotFactory_v1` | Permanent; drives the `2 ^ Rebirths` income multiplier |
| `TotalCollected` | `BrainrotFactory_v1` | Lifetime stat |
| `Slots` (10) | `BrainrotFactory_v1` | `{ speciesId, mutation }` per slot — restores your creatures on rejoin |
| `Locks` (10) | `BrainrotFactory_v1` | Per-slot lock flags — restores the cages on rejoin |
| `Gamepasses` | `BrainrotFactory_v1` | `{ DoubleCash, VIP, SpeedBoost }` ownership flags (only checked for IDs > 0) |
| Top-10 cash / rebirths | `BrainrotCashGlobal_v1`, `BrainrotRebirthGlobal_v1` | OrderedDataStores feeding the two street boards |

Save moments: on join (load), on leave, every **60 s** (autosave), and on server shutdown (`BindToClose`). Every place / sell / lock / shield updates the data table immediately, so autosave always captures the latest roster. Every DataStore call is `pcall`-wrapped with **3 retries** — transient 502s in Output are usually retried successfully and are not a bug.

## 4. Test locally

### Running a 2-player local server

1. With the place open (synced via Rojo), go to the **Test** tab in Studio.
2. Set **Players** to `2` and **Server** to `Local Server`, then click **Start**. Studio boots one server + two client windows.
3. Switch between the two players with the **Client** dropdown (or the *Current: Client* / *Server* toggle under the viewport).
4. Other modes: **Run (F8)** = one server, no players (good for watching the street fill to its 24-creature cap); **Play** = single player; **Team Test** = a live server against the published place, great for DataStore + leaderboard verification.

While testing, keep **Output** open (View → Output) — all server logs, DataStore retries and remote errors land there.

### Two-player specifics (this game needs them)

- Each player claims a **different** base — slots, locks, income and shields are strictly per-player.
- The **steal test requires two players**: player 2 touches a creature standing on one of player 1's *unlocked* slots → player 2 now carries it (walk speed 10) → player 1 touches the floating creature to recover it and stun player 2 for 1.5 s. Then repeat with a *locked* slot to confirm the cage blocks the theft.
- Stop one client (its window) and rejoin it — its creatures must come back **on their slots, with the same mutations**, locks included.

### Test checklist

Work through this checklist (each player claims a *different* base):

| # | Check | Expected |
| --- | --- | --- |
| 1 | **Claim** | Step on a green claim pad → toast + claim sound, base assigned, pad disappears, owner sign shows your name |
| 2 | **First buy** | Walk onto the street and touch a Commun creature — your 50 starting cash buys exactly one **Pomodoro Sprinto** → toast, mutation line if lucky (5% Or), creature stands on slot 1 |
| 3 | **Income ticks** | HUD `$X/sec` reflects every filled slot; cash counts up every 1 s tick |
| 4 | **Lock a slot** | Touch the small orange lock pad beside a filled slot → 200 cash for slot 1 → neon cage bars appear, toast, slot persists as locked |
| 5 | **Shield** | Touch the blue shield pad near the sign → 5,000 cash → transparent sphere over the base for 60 s; pad refuses reuse for 300 s after |
| 6 | **Sell** | Touch your own slot creature (carrying nothing) → its "VENDE $X" billboard pays out **60% of price × mutation mult**, creature removed, lock stays |
| 7 | **Steal** (2 players) | Player 2 touches player 1's *unlocked* creature → victim gets alarm toast, thief carries at speed 10 with the creature overhead; deposit on own empty slot pad OR victim recovers by touching the floating creature (thief stunned 1.5 s) |
| 8 | **Rebirth** | Cash ≥ 750,000 → REBIRTH button → cash 0, all creatures + locks wiped, Rebirths = 1, income ×2 |
| 9 | **Persistence** | Leave and rejoin (or restart the local server): cash, rebirths, **creatures on their slots with mutations, and locks** are restored from `BrainrotFactory_v1` |
| 10 | **Autosave** | Wait 60 s with Output open — autosave fires without errors |

## 5. Publish

### 5.1 First publish

1. **File → Publish to Roblox As…**:
   - **Name:** `Brainrot Factory`
   - **Description (ready to paste, FR):**
     ```
     Revendique ta base et regarde défiler les créatures : touche-les pour les acheter, installe-les sur tes slots et encaisse leur revenu chaque seconde. Méfie-toi des autres joueurs — ils peuvent voler tes créatures non verrouillées et les ramener chez eux ! Verrouille tes slots, active ton bouclier, chasse les mutations Or, Diamant et Arc-en-ciel, vends au meilleur moment, puis fais un Rebirth pour un revenu ×2 permanent. 12 créatures originales, 4 raretés, vols, boucliers, classements mondiaux.
     ```
   - **Genre:** All (the steal-a category charts as All/Adventure on Roblox).
2. This first publish also unlocks the API-services toggle (section 3) — enable it right after.

### 5.2 Branding

Art assets live in the Creator Dashboard under your experience (*Asset Groups*):

- **Game icon:** 512×512 PNG — one bold creature on the neon street reads best at tile size.
- **Thumbnails:** 1920×1080 PNG, **up to 10** — show the creature parade, a full base of slots, and a thief carrying a Légendaire (the fantasy in one frame).
- **Trailer:** optional video; even a 15-second capture of a gold-ring Légendaire walking down while two players race for it performs well.
- Re-use one visual identity across icon + thumbnails (the accent orange `255,170,0` + neon street) — recognizability in the chart tiles is worth more than variety.

### 5.3 Going live

1. **Access:** Creator Dashboard → *Settings → Permissions* → make the experience **Public**.
2. Verify in a **live** (not Studio) server: leaderboards populate, DataStores write, and the first claim + street buy work from a cold join.

Pre-launch sweep — run down this list once before telling anyone the link:

| ✔ | Item |
| --- | --- |
| ☐ | `rojo --version` is 7.4.4 and the last sync had no errors |
| ☐ | API Services toggle is ON and a Studio session saved once without red errors |
| ☐ | 2-player local checklist (section 4) passes end-to-end, including a steal + recovery |
| ☐ | Leave-rejoin keeps cash, rebirths, creatures (with mutations) and locks |
| ☐ | Leaderboards show rows in a live server |
| ☐ | Monetization IDs pasted (or intentionally still `0` for a soft launch) |
| ☐ | Icon + at least one 1920×1080 thumbnail uploaded |
| ☐ | Experience is Public and joinable from a private browser session |

### 5.4 Publishing updates

- **While `rojo serve` is connected:** edit files → they sync → **File → Publish to Roblox** pushes the running place as a new version.
- **Without Studio:** `rojo build -o BrainrotFactory.rbxlx`, then upload via Open Cloud (section 7) or open + publish manually.
- Changes to `Config.lua` only need a server restart (a new server in a live game) — no place re-publish required for balance patches, since the values live in scripts.

## 6. Monetization setup

Full walkthrough in [`docs/MONETIZATION.md`](MONETIZATION.md). Summary:

1. **Create the passes** (Creator Dashboard → your experience → *Monetization → Passes*): DoubleCash (income ×2), VIP (income ×1.5 + gold name sign), SpeedBoost (+25% walk speed, also while carrying).
2. **Create the developer products** (*Monetization → Developer Products*): Cash Pack 1, Cash Pack 2.
3. **Paste the IDs** into `src/ReplicatedStorage/Shared/Config.lua`:
   ```lua
   Config.Gamepasses = { DoubleCash = 1234567, VIP = 1234568, SpeedBoost = 1234569 }
   Config.DevProducts = { CashPack1 = 7654321, CashPack2 = 7654322 }
   ```
   `0` means *disabled* — the hooks are inert until real IDs are present.
4. **Re-sync** (save the file; Rojo pushes it, or run `rojo serve` again). Gamepasses are checked on join and after purchase; dev products are credited through `ProcessReceipt` (rewards already scale by `2 ^ Rebirths`).
5. Price sensibly (see `MONETIZATION.md`); nothing in the game requires spending — every species, lock, shield and rebirth is buyable with earned cash.
6. Keep pass names short (DoubleCash, VIP, SpeedBoost) — they appear verbatim inside the Roblox purchase dialog.
7. Re-run test checklist rows 7–9 after pasting IDs, and remember only a **live server** can complete real transactions (Studio prompts are simulated).

> Studio note: purchase dialogs inside Studio tests are simulated and cannot complete real Robux transactions — use a live server (or a test account purchase) to validate end-to-end granting. The wiring itself (`MonetizationService.IsOwned`, `ProcessReceipt`) can be verified at any time in Output logs.

## 7. Optional: Open Cloud automation

For CI-style publishing (build → upload without opening Studio), use Roblox **Open Cloud** with an API key:

1. Go to [create.roblox.com](https://create.roblox.com) → **Open Cloud → API Keys** → *Create API Key*.
2. Scope it narrowly: select your universe and enable **`universe:write`** (place-version upload). Avoid broad scopes.
3. Build the artifact and upload the `.rbxlx` to your place's versions endpoint (Open Cloud "Publish place" REST API), e.g.:
   ```bash
   rojo build -o BrainrotFactory.rbxlx
   curl -X POST \
     -H "x-api-key: $ROBLOX_API_KEY" \
     -F "file=@BrainrotFactory.rbxlx" \
     "https://apis.roblox.com/universes/v1/<UNIVERSE_ID>/places/<PLACE_ID>/versions?versionType=Published"
   ```
4. **The key stays PRIVATE.** Keep it in an environment variable or a secret store, never in the repository. Add it to `.gitignore`'d files (e.g. `.env`) if you script against it, and rotate immediately if it ever leaks:
   ```gitignore
   # .gitignore
   .env
   *.key
   ```

Key hygiene: one key per environment (dev/CI), minimum scopes (`universe:write` only), and an expiry date where supported. Anyone with the key can publish to your place — treat it like a password.

What this unlocks: a one-command publish pipeline (`rojo build` → upload) that runs from any machine or CI runner, with no Studio install — useful for scheduled balance patches that only touch `Config.lua`.

This step is entirely optional — Studio + the Rojo plugin is the daily driver; Open Cloud is for automated pipelines.

## 8. Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Client logs *"Remotes … nil"* / `RF_GetStats` times out (15 s) | `ReplicatedStorage.Remotes` folder missing | Confirm Rojo synced (`ReplicatedStorage/Shared` present) and `RemoteService.Init()` ran — check Output for boot errors in `Server/Main` |
| DataStore errors **502 / 403** in Output | Studio API access disabled | Game Settings → Security → **Enable Studio Access to API Services** (and publish once first, section 3) |
| **Base not restoring after rejoin** (creatures/locks missing) | `data.Slots` / `data.Locks` didn't make it into a save | Every place/sell/lock updates the table, but force-closing before an autosave (60 s) can drop the last change — wait one autosave tick before closing; check Output for retry warnings and confirm the rejoin actually loads `BrainrotFactory_v1` |
| **Creature touch not buying** | Touch needs physical contact — glancing at the street from the edge isn't enough | Walk *onto* the street into the creature so your character collides with it; also confirm cash ≥ price and an empty slot (a locked slot still accepts your own placement) |
| **Thief stuck slow** after being caught/stunned | WalkSpeed restore raced a leave or a second carry started | WalkSpeed is restored on recovery, death and leave — if a client ever sticks at 10, rejoin: the server resets speed and clears carried state on load |
| Purchases never grant | IDs are still `0` (disabled) in `Config.Gamepasses` / `Config.DevProducts` | Create the passes/products, paste real IDs, re-sync (section 6) |
| Leaderboard boards empty in a live server | Game not published, or OrderedDataStores unreachable | Publish the game; OrderedDataStore writes need a live universe (Studio testing is limited by design) |
| No creatures spawning on the street | Nothing wrong — spawn cadence is 1 per 5 s and the cap is 24 | Wait a few seconds; check Output for `CreatureService` boot logs; confirm `Config.Economy.SpawnInterval` wasn't edited to something huge |
| Rebirth button does nothing | Requirements unmet: no claimed base, or cash < threshold | Claim a base and bank the threshold shown on the HUD (750,000 at 0 rebirths); the server check is authoritative |
| Steal does nothing on a locked slot | Working as designed | Locks block thieves — steal from unlocked slots, or wait out the shield |
| Rojo plugin can't connect | `rojo serve` not running or port mismatch | Restart `rojo serve` (default port 34872); use *Connect* in the plugin; verify no firewall block on localhost |
| Rojo version drift / sync quirks | Local Rojo ≠ pinned 7.4.4 | `aftman install` at the repo root; confirm with `rojo --version` |
| No sound on buy/steal/rebirth | Sound name typo | `SoundController.Play` accepts exactly `"buy"`, `"steal"`, `"rebirth"` (built-in rbxasset ids only) |
| `aftman: command not found` | Aftman not on `PATH` | Re-run its installer, reopen the terminal, confirm with `aftman --version` |
| Lighting looks different after building | Synced Lighting properties | That is `default.project.json` (`ClockTime 14`, `Brightness 3`, shadows, ambient) — adjust there, not in Studio |
| Client HUD blank ~15 s then gives up | Server never answered `RF_GetStats` | The client retries for 15 s max — check the server booted (`Server/Main` logs) and that `DataManager.Init()` completed |

## Appendix A — command reference

| Command | Purpose |
| --- | --- |
| `aftman install` | Install the pinned toolchain (Rojo 7.4.4) |
| `rojo serve` | Live-sync `default.project.json` to Studio on `localhost:34872` |
| `rojo build -o BrainrotFactory.rbxlx` | Produce a ready-to-open place file |
| `rojo plugin install` | Install/update the Studio plugin |
| `rojo --version` | Verify the toolchain version |

## Appendix B — where does X live?

| I want to change… | Edit this |
| --- | --- |
| Species, prices, income, colors, accessories | `Config.Species` in `src/ReplicatedStorage/Shared/Config.lua` |
| Spawn odds per rarity | `Config.RarityWeights` (58 / 26 / 12 / 4) |
| Mutation chances / multipliers | `Config.Mutations` (Or 5% ×4, Diamant 1% ×9, Arc-en-ciel 0.2% ×20) |
| Starting cash, spawn interval, sell ratio, rebirth, locks, shield, carry speed, stun | `Config.Economy` in the same file |
| Street length/width, walk speed, 24-creature cap, base count/layout | `Config.Game` |
| Colors (accent, street, bases, locks, shield, claim…) | `Config.Theme` |
| Gamepass / dev product IDs and cash-pack rewards | `Config.Gamepasses`, `Config.DevProducts`, `Config.DevProductRewards` |
| Remote names | `Config.Remotes` (single source of truth for client + server) |
| Save storage / leaderstats | `DataManager.lua` (DataStore name `BrainrotFactory_v1`) |
| Leaderboard cadence / board layout | `LeaderboardService.lua` (upload every 120 s, refresh every 60 s) |
| Street, spawns, creature models, touch-buy | `CreatureService.lua` |
| Bases, slots, locks, shields, sell, income loop | `BaseService.lua` |
| Steal, carry, defend, deposit rules | `StealService.lua` |
| HUD layout / toast look / carried banner | `UIController.lua`, `Notifications.lua` (client, code-built) |
| Sounds | `SoundController.lua` (`buy`, `steal`, `rebirth`) |
| Module wiring & payloads (read-only contract) | `docs/INTERFACES.md` |

## Appendix C — FAQ

**Do I need any Robux to run or test this?** No. All 12 species, locks, shields and rebirths work without monetization; the five monetization hooks stay disabled while their IDs are `0`.

**Can two players own the same base?** No — a claim pad assigns its base to one player; the other player gets any of the remaining pads.

**Can I steal a locked creature?** No — locks block thieves. The *owner* can still fill and sell their own locked slots.

**When do mutations roll?** At acquisition — buying on the street *or* completing a steal — never on the street and never for Robux.

**Does rebirth wipe gamepasses?** No. Rebirth resets cash to 0 and wipes creatures + locks; rebirth count, gamepass ownership and TotalCollected persist forever.

**Why does the rebirth threshold matter if rebirth zeroes my cash?** The threshold is a *requirement* (you must hold that much cash), not a price — rebirthing zeroes it out. Both behaviors come from `Config.GetRebirthCost` / `DataManager.ApplyRebirth`.

**Do I have to rebuild the game after editing `Config.lua`?** Only sync (Rojo) and restart the server — balance values are read from the module at runtime, no place re-publish needed.

**Is the game safe against exploiters?** All economy actions are server-authoritative: buys, steals, sells, locks, shields and rebirth math run on the server; touches are throttled (buy 0.3 s, steal 0.5 s) and external calls are pcall-wrapped.

**Can I add a 13th species?** Yes — append an entry to `Config.Species` and its id to the matching rarity list in `Config.SpeciesByRarity`. The street, HUD and payloads adapt automatically.

Happy stealing — and remember: every number you might want to change (prices, incomes, odds, thresholds, colors, street speed) lives in `src/ReplicatedStorage/Shared/Config.lua`. Change values, not code.
