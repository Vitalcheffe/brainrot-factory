# Brainrot Factory — Game Design Document

| | |
| --- | --- |
| **Game** | Brainrot Factory |
| **Platform** | Roblox (PC, mobile, tablet) |
| **Version** | 1.0 — v1.1 roadmap at the end |
| **Status** | Implemented per `docs/INTERFACES.md`; all numbers live in `src/ReplicatedStorage/Shared/Config.lua` |
| **Audience of this doc** | Designers, developers, anyone tuning the economy |

---

## 1. High concept

The "Steal a Brainrot" formula is the current top-earning meta on Roblox — the genre leader holds **117k+ concurrent players**, and the loop it runs is now a proven moneymaker: collectible creatures walk down a central street, players buy them by touching, the creatures generate cash/sec on the player's base, and players can steal creatures from each other's bases. **Brainrot Factory copies the LOOP, not the assets.** Every creature name and look here is 100% original — which removes the genre's biggest liability (meme-IP takedown exposure) while keeping the entire psychological engine intact.

**Elevator pitch:** weird creatures parade down a neon street. Touch them to buy. Park them on your base and they pay you every second. Guard them — because any player can steal the ones sitting on your unlocked slots and carry them home. Lock slots, shield your base, sell at 60%, chase mutations up to ×20, and rebirth for a permanent ×2 income. The street is the shop, the base is the wallet, and every other player in the server is a threat.

### What we copy, what we don't

| From the genre leader | From us |
| --- | --- |
| Street-parade shop (creatures walk, you touch to buy) | **100% original creature names + looks** (procedural bodies, no meme IP) |
| Slots generate cash/sec on a claimed base | Server-authoritative economy, every number in `Config.lua` |
| Steal from unlocked slots, carry home | Asymmetric risk tuning (10 vs 16 walk speed, 1.5 s stun counter-play) |
| Locks, shields, sell, rebirth ×2 | Verified economy: 60,850 full roster, 1,865/s max base, 750k first rebirth |
| Live-service creature cadence | Shipped complete: 8 bases, 12 species, leaderboards, DataStores, monetization hooks |

### Design pillars

1. **A street you can read from spawn** — every price, income and rarity is visible on the creature's billboard; the shop is the level.
2. **Asymmetric steal thrill** — stealing must feel possible but costly; defending must feel active, not passive.
3. **Permanent progression** — rebirth wipes your stuff, never your power; players always leave richer.
4. **Everything is a number in Config** — the entire economy is tunable without touching code, so live balancing is instant.

### Player fantasy

"I own a sidewalk of weird money-printing creatures, I stole the best one in the server from the guy next door, and I'll rebuild twice as fast after rebirth." The game sells visible compounding plus social friction: your base is a trophy case everyone can raid.

## 2. Target audience

| Trait | Detail |
| --- | --- |
| **Primary age** | 9–14 |
| **Secondary** | Older casual simulator fans who enjoy collection + light PvP tension |
| **Play context** | After-school sessions with 2–8 players per server; rivalry is the content |
| **Device** | Mobile-first majority; all UI uses scale-based sizing so it holds on phones |
| **Reading level** | Short labels, big numbers, color-coded rarities — no text walls |
| **Prior experience** | The steal-a grammar (touch to buy, steal, lock) is already native to this audience |

Implications: the first buy must happen within seconds of joining (50 starting cash = exactly one creature), feedback must be instant (toast + sound on every action), and loss must never feel total (locks, shield, stun counter-play, 60% sell refund, autosave every 60 s).

## 3. Core loop

```text
        ┌───────────────────────────────────────────────────────────────────┐
        │                                  (rebirth resets)                 │
        ▼                                                                   │
          ┌──────────┐     ┌──────────┐     ┌──────────┐     ┌──────────┐   │
          │  CLAIM   │ ──► │   BUY    │ ──► │ GENERATE │ ──► │ SELL /   │   │
          │green pad │     │ touch a  │     │ income   │     │ REBUILD  │   │
          │10 slots  │     │ street   │     │ 1/s per  │     │ 60% of   │   │
          │+ shield  │     │creature  │     │  slot    │     │  price   │   │
          └──────────┘     └──────────┘     └─────┬────┘     └──────────┘   │
                                                  │                         │
                                                  ▼                         │
                                    ┌─────────────┬┐                        │
                                    │ STEAL /     │  steal unlocked,        │
                                    │ DEFEND      │  carry at 10,           │
                                    │             │  chase + lock,          │
                                    └──────┬──────┘                         │
                                           │                                │
                                           ▼                                │
                                    ┌──────┬───────┐                        │
                                    │ REBIRTH     │  cash ≥ threshold →     │
                                    │             │  wipe cash+creatures    │
                                    │             │  + locks, income ×2     │
                                    │             │  permanent ─────────────┘
                                    └──────┴───────┘
```

### Three nested loops

| Loop | Length | What keeps it interesting |
| --- | --- | --- |
| **Micro** | 1 s | Income tick on every filled slot; cash count-up on the HUD |
| **Meso** | 5–80 s | A creature worth buying walks past; grab it before the despawn zone |
| **Macro** | one session | Fill 10 slots → 750,000 → rebirth → rebuild at ×2 income |

### The first 5 minutes

| Clock | Event | Notes |
| --- | --- | --- |
| 0:00 | Spawn near the street; HUD loads; stats arrive via `RF_GetStats` | No loading screens |
| 0:00–0:05 | Step on any free green **claim pad** | Base assigned server-side: 10 slots, lock pads, shield pad |
| 0:05–0:20 | Commun creatures are already walking (one spawns every 5 s). Walk onto the street and touch one — the 50-cash starting bank buys exactly one **Pomodoro Sprinto** (2/s) | First buy inside the first 30 seconds, by doing |
| ≈0:30 | Mutation rolls at acquisition: 5% Or (×4), 1% Diamant (×9), 0.2% Arc-en-ciel (×20) | A first-touch Or (8/s instead of 2/s) is the early dopamine bomb |
| ≈1:00–5:00 | Buy Banane Eclair (80) and Gnome Turbo (120) → all three Commun slots filled, income 10/s base; first lock (200) on the best slot | Each touch = toast + sound |
| 5:00 snapshot | 3–5 slots filled, income ≈ 10–30/s, first Rare on the radar, and the player has *seen* someone carrying a stolen creature | Full grammar learned: claim → buy → generate → defend |

## 4. Content — the roster

### 4.1 The street (the shop)

- 200-stud street, creatures walk at 2.5 studs/s → **80 s of presence per creature**.
- One spawn every 5 s (12/min), capped at **24 creatures on street** (~2 minutes of rolling stock).
- Rarity is rolled per spawn by weights, then a species of that rarity is picked uniformly.
- Prices and income/s float over every creature; a rarity ring colors its feet.

### 4.2 The 12 species (exact `Config.Species` values)

| # | Name | Rarity | Price | Income/s | Payback | Look |
| --- | --- | --- | ---: | ---: | ---: | --- |
| 1 | Pomodoro Sprinto | Commun | 50 | 2 | 25 s | Tomato-red torso, leaf-green head, twin antennas |
| 2 | Banane Eclair | Commun | 80 | 3 | 27 s | Banana-yellow torso, cocoa-brown head, traffic cone |
| 3 | Gnome Turbo | Commun | 120 | 5 | 24 s | Cobalt-blue torso, snow-white head, antenna |
| 4 | Panda Fritto | Rare | 300 | 12 | 25 s | White torso, charcoal head, flapping wings |
| 5 | Taco Tornado | Rare | 500 | 18 | 28 s | Tortilla-orange torso, salsa-red head, cone |
| 6 | Flamingo Disco | Rare | 800 | 25 | 32 s | Bubblegum-pink torso, pale-pink head, wings |
| 7 | Pieuvre Elastique | Épique | 1,500 | 55 | 27 s | Violet torso, turquoise head, antenna |
| 8 | Rhino-Girafe | Épique | 2,500 | 80 | 31 s | Granite-grey torso, giraffe-gold head, crown |
| 9 | Micro-Onde Samourai | Épique | 4,000 | 120 | 33 s | Gunmetal torso, pearl-silver head, crown |
| 10 | Dino Fritte | Légendaire | 10,000 | 320 | 31 s | Frog-green torso, amber-orange head, wings |
| 11 | Cactus Roi | Légendaire | 16,000 | 480 | 33 s | Cactus-green torso, sun-gold head, crown |
| 12 | Champignon Volant | Légendaire | 25,000 | 750 | 33 s | Ivory torso, toadstool-red head, wings |

**Buying the full roster: 60,850 cash. Max base income: 1,865/s** (the 10 best of the 12 species — a base has 10 slots). Paybacks sit in a tight 24–33 s band by design: every species pays for itself in about half a minute, so the "which one do I buy" answer is always *the best one you can afford right now*.

### 4.3 Rarity ecosystem

| Rarity | Spawn weight | Per-species odds | Ring color | Tier total |
| --- | ---: | ---: | --- | ---: |
| Commun | 58% | ≈19.3% each | Silver-grey | 250 cash / 10/s |
| Rare | 26% | ≈8.7% each | Blue | 1,600 cash / 55/s |
| Épique | 12% | 4% each | Purple | 8,000 cash / 255/s |
| Légendaire | 4% | ≈1.33% each | Gold | 51,000 cash / 1,550/s |

The street is a weighted slot machine: 58% of spawns are filler you buy on day one, 4% are jackpot Légendaires that the whole server chases.

### 4.4 Mutations

Rolled **at acquisition** (buying on the street *or* completing a steal) — never on the street, never purchasable:

| Mutation | Chance | Multiplier | Color |
| --- | ---: | ---: | --- |
| Normal | 93.8% | ×1 | species colors |
| Or | 5% | ×4 | Gold |
| Diamant | 1% | ×9 | Ice-blue |
| Arc-en-ciel | 0.2% (1 in 500) | ×20 | Bright pink |

**Expected value per acquisition:**

```text
E[mult] = 0.05×4 + 0.01×9 + 0.002×20 + 0.938×1
        = 0.20 + 0.09 + 0.04 + 0.938
        = 1.268
```

Every acquisition is worth **×1.27 in expectation** — a ~27% income buff spread across the roster. The tail is what matters emotionally: an **Arc-en-ciel Champignon Volant earns 15,000/s** and resells for 300,000 — one lucky touch beats minutes of grinding. A mutated creature keeps its multiplier when stolen, so mutations also become *trophies worth stealing*.

## 5. Pacing analysis

### 5.1 Spawn gating (the acquisition throttle)

The street is the only faucet, and it is deliberately slow:

- One spawn every 5 s; a *specific* Légendaire appears with probability 4% ÷ 3 ≈ 1.33% per spawn → **expected ≈75 spawns ≈ 6 minutes of street time** for the Légendaire you actually want.
- When it finally walks, it stays buyable for 80 s (200 studs ÷ 2.5 studs/s) — a real-time decision, not a menu.
- Any Légendaire (4% per spawn) shows up roughly every 2 minutes on average, so the *category* of jackpot stays visible while the *specific* one stays rare.

This gating does three jobs: it spreads the roster over the session (a full base is a matter of *waiting for the right parade*), it creates shared excitement (everyone sees the gold ring walk by), and it caps pure grinding — income, not shopping speed, is the real progression lever.

### 5.2 Session targets

| Milestone | Target time | Math |
| --- | --- | --- |
| First creature bought | < 0:30 | 50 starting cash = exactly one Pomodoro Sprinto |
| All three Commun bought | ≈2 min | 250 cash at 2→10/s income |
| Full build (10 best slots, 1,865/s) | ≈15–20 min | 60,720 cash spent, spawn-gated |
| First rebirth (750,000) | ≈20–25 min | 750,000 ÷ 1,865/s ≈ 6.7 min at peak income + rebuild time |
| Second rebirth (1,425,000) | ≈10–12 min | ×2 income on the same street |

**Each rebirth roughly halves the next loop.** The rebuild cost is *fixed* (60,850 cash of creatures + 36,317 of locks ≈ 97,167) while income doubles and the threshold only grows ×1.9 — so the fixed rebuild shrinks from ~13% of the first threshold to pocket change, and the grind to threshold compresses ~2×. Session 2 and beyond are where steal-driven fun replaces build-driven fun.

### 5.3 Idle vs active income

A full base (1,865/s) earns 111,900/min — the game keeps paying while you shop, chase, or rob. Design intent: income never requires attention, attention is spent on *what to do with income* (buy, lock, shield, sell, steal).

### 5.4 The first-session arc

| Time | Milestone | Driver |
| --- | --- | --- |
| 0:00–0:30 | Base claimed, first Pomodoro Sprinto bought (2/s) | 50 starting cash, Commun spawns are 58% of the parade |
| ≈2 min | All three Commun slots filled (10/s base income) | 250 cash spent; a lucky Or on Gnome Turbo lifts it to 25/s |
| ≈5–8 min | Rares land (Panda Fritto → Flamingo Disco), income 55/s tier | 1,600 cash tier; any Rare walks past every ~19 s |
| ≈8–12 min | First Épique (55–120/s), locks appear on the top slots | 8,000 cash tier; any Épique walks past every ~42 s |
| ≈15–20 min | **Full build: 10 best slots, 1,865/s** | 60,720 spent, Légendaire spawn gating is the brake |
| ≈20–25 min | **First rebirth (750,000)** — wipe, ×2 income | 6.7 min of peak income + rebuild |
| +10–12 min | Second rebirth (1,425,000 at ×2 income) | The loop compresses ~2× |

The curve is deliberately front-loaded with decisions and back-loaded with waiting — which is exactly where the steal loop fills the gaps: while you wait for the Légendaire that walks by every ~6 minutes, the interesting thing to do is *take someone else's*.

## 6. Base defense economy

### 6.1 Locks (permanent, per-slot)

| Slot | Cost | Running total |
| ---: | ---: | ---: |
| 1 | 200 | 200 |
| 2 | 320 | 520 |
| 3 | 512 | 1,032 |
| 4 | 819 | 1,851 |
| 5 | 1,311 | 3,162 |
| 6 | 2,097 | 5,259 |
| 7 | 3,355 | 8,614 |
| 8 | 5,369 | 13,983 |
| 9 | 8,590 | 22,573 |
| 10 | 13,744 | **36,317** |

Cost formula: `LockBaseCost × LockGrowth^slotIndex` = 200 × 1.6^slot (rounded). Locks never expire; a locked slot still accepts the **owner's** placement and selling — it only blocks thieves.

**Value math:**

- The three Légendaires alone cost 51,000 — *more than locking all ten slots* (36,317). Locking a full base costs about the same as its resale value (10 best species at 60% = 36,432).
- Lock #10 (13,744) costs 55% of the Champignon Volant it protects — and permanently guards 750/s. It pays for itself the first time a thief bounces off the cage.
- Lock the top slots first: slot 10's cage protects the creature that generates 40% of a maxed base's income.

### 6.2 Shield (temporary, whole base)

5,000 cash → 60 s of full steal immunity, then a 300 s cooldown (max uptime 20%). Cost reference: 5,000 = 2.7 s of a maxed base's income, or 6.7 s of one Champignon Volant — trivially cheap late, meaningful early.

**When to buy:**

| Situation | Buy? |
| --- | --- |
| Just landed a Légendaire you haven't locked yet | **Yes** — the 60 s window covers the walk to the lock pad |
| Active rivalry in the server / someone just failed a steal on you | Yes — thieves retarget while the bubble holds |
| About to go AFK / shop the street far from base | Yes — 60 s covers a bathroom trip |
| Early game (income < 50/s, roster of Communs) | No — 5,000 is 100 Pomodoro Spritos; buy locks instead |

### 6.3 Recovery (the soft landing)

If a thief is caught, dies, or leaves, the creature returns to the victim's first empty slot — and if the base is full, it is **auto-sold to the victim at sell value**. Loss is never a dead end: the worst case still pays 60% × mutation.

## 7. Steal psychology

Stealing is the engine of social tension, and it is deliberately **asymmetric in the victim's favor**:

| Factor | Thief | Victim |
| --- | --- | --- |
| Walk speed | **10** (carrying) | **16** (fresh) |
| Visibility | Creature floats over the thief's head — the whole server sees the crime | Named alarm toast + sound the instant a slot is emptied |
| Counter-play | Deposit on any own empty slot pad | Touch the floating creature → recover it **and stun the thief 1.5 s** |
| Failure | Caught: lose creature + stun · Death/leave: creature returns to victim | Worst case: auto-sell refund |

The math of the chase: carrying at 10 vs 16 means the owner closes ground **60% faster** — across the roughly 80–150 studs between bases, the victim can realistically intercept. The reward justifies the exposure: a stolen Champignon Volant transfers 750/s of income, and a mutation rides along with it.

Emotional design, in order:

1. **Thief: thrill + status.** The carried banner over your head is public; depositing a Légendaire at home is a server-wide flex.
2. **Victim: injustice → revenge.** The alarm is loud on purpose. Revenge stealing is a loop that needs no developer content.
3. **Server: drama as content.** Every chase on the street is a spectator event that markets the mechanic to new players.

Theft throttles at 0.5 s per thief; buys throttle at 0.3 s — remotes can't be spammed into a dupe.

## 8. Rebirth math

| Rebirth | Threshold | Income after |
| ---: | ---: | ---: |
| 1 | 750,000 | ×2 |
| 2 | 1,425,000 | ×4 |
| 3 | 2,707,500 | ×8 |
| 4 | 5,144,250 | ×16 |

Threshold formula: `750,000 × 1.9^rebirths` (rounded). Income: `× 2^rebirths`, permanent — **2× income per rebirth vs ×1.9 threshold growth** is the engine that makes every loop faster than the last.

| Resets | Persists |
| --- | --- |
| Cash → 0 | **Rebirths count** (leaderstats + TOP REBIRTHS board) |
| All 10 slots emptied (creatures destroyed) | **Gamepass ownership** (DoubleCash, VIP, SpeedBoost) |
| All locks removed (re-buy: 36,317) | TotalCollected lifetime stat |
| Shield state | Leaderboard standings |

Rebirth is the prestige beat: the player consciously trades a 1,865/s base for a ×2 multiplier and an empty plot — then rebuilds in roughly half the time while watching the same street with richer eyes.

## 9. Monetization

| Offer | Type | Effect | Price |
| --- | --- | --- | --- |
| DoubleCash | Gamepass | All income ×2 | Robux (set in dashboard) |
| VIP | Gamepass | Income ×1.5 + gold name sign on the base | Robux |
| SpeedBoost | Gamepass | +25% walk speed — normal **and** while carrying | Robux |
| Cash Pack 1 | Dev product | +5,000 cash × `2^Rebirths` | Robux |
| Cash Pack 2 | Dev product | +25,000 cash × `2^Rebirths` | Robux |

All five hooks live in `Config.Gamepasses` / `Config.DevProducts` (IDs `0` = disabled) — see [`docs/MONETIZATION.md`](MONETIZATION.md) for creation and wiring.

### Non-P2W rationale

- **Nothing is gated behind Robux**: all 12 species, every lock, the shield, every rebirth are purchasable with earned cash. No Robux-only creatures, no Robux mutation rerolls — mutations are luck you *earn by playing*.
- Passes compress time, never power: DoubleCash + VIP together multiply income but cannot buy a Légendaire that isn't walking the street (spawn gating equalizes spenders and grinders on the acquisition side).
- SpeedBoost is symmetric — it makes you a faster thief *and* a faster defender; it buys convenience, not wins.
- Cash packs are catch-up tools that scale by `2^Rebirths`, so they stay proportionally small next to real progression.
- The 60% sell ratio is the cash sink that keeps earned cash meaningful no matter what multipliers stack.

## 10. Retention

| Lever | Detail |
| --- | --- |
| **Global leaderboards** | TOP CASH and TOP REBIRTHS boards flank the street (OrderedDataStores, upload every 120 s, refresh every 60 s, 10 rows each) — visible status goals |
| **Mutation chase** | Arc-en-ciel is 1 in 500 acquisitions; Or/Diamant tier the roster constantly. Every acquisition is a lottery ticket the player already wanted |
| **Steal rivalry loops** | Named alarm toasts + public carries manufacture personal drama: revenge stealing, guarding the biggest base on the server, alliance betrayal |
| **Rebirth ladder** | ×2 income per rebirth with ×1.9 thresholds — the "one more loop" curve never flattens |
| **Collection completeness** | 12 species × 4 mutations; the roster is a checklist, and mutations are visible on your base |
| **Persistence** | Full Slots/Locks persistence + 60 s autosave + BindToClose — progress never evaporates |

## 11. KPI targets

| Metric | v1.0 target | Context |
| --- | --- | --- |
| D1 retention | **≥ 25%** | Genre leaders retain via rivalry; the steal loop needs a second day to hook |
| Average session | **≥ 15 min** | One full build is 15–20 min; steal drama extends sessions past the build |
| ARPDAU | **≥ $0.03** | 5 monetization hooks, all non-gating; conversion target 2–3% |
| D7 retention | ≥ 8% (supporting) | Rebirth ladder + mutation chase carry the week |
| CCU | Sustained growth on the steal-a wave | The genre leader holds 117k+ CCU; the category is proven, execution decides share |

Measurement: Roblox Creator Dashboard analytics + DataStore leaderstats (`TotalCollected`, `Rebirths`) for internal funnel checks.

## 12. v1.1 roadmap

| Feature | Why it earns its slot |
| --- | --- |
| **Trade system** | The #1 community request in the genre; turns the mutation chase into a player economy and deepens rivalry alliances |
| **More species** | Content cadence keeps the street fresh — append a row to `Config.Species` + `Config.SpeciesByRarity`, zero code changes |
| **Live events** | Scheduled windows with boosted spawn weights / mutation odds to spike CCU and give lapsed players a reason to return |
| **Portable mini-games** | The ~6-minute wait for a specific Légendaire is dead time for veteran players; small side games convert waiting into play |

## 13. Risks & mitigations

| Risk | Severity | Mitigation |
| --- | --- | --- |
| **Genre crowding** — dozens of clones chasing the same meta | High | Execution quality + studio branding: shipped-complete economy (verified numbers), instant `Config` live-tuning, and a distinct neon-industrial identity; original creatures make us the clone that can't be IP-flagged |
| Copycats cloning *us* | Medium | Speed: roster + events ship as Config rows; our pipeline (Rojo + CI) outpaces copy-paste studios |
| Meme-IP takedowns hitting the genre | Medium | We are immune by construction — 100% original creature names/looks, all procedural |
| Theft fatigue / grief-driven churn | Medium | Defense is layered and active: locks (permanent), shield (60 s), chase + 1.5 s stun counter-play, auto-sell recovery, 60% refund |
| Economy inflation (mutation × rebirth × pass multipliers stacking) | Medium | 60% sell ratio is a hard sink; thresholds grow ×1.9; all values tunable in one file |
| Data loss eroding trust | Medium | 3-retry loads/saves, 60 s autosave, `BindToClose` flush |
| Exploiters (remote spoofing, speed hacks) | Medium | Server-authoritative everything; remotes throttled (buy 0.3 s / steal 0.5 s); external calls pcall-wrapped |

## 14. Appendix — technical foundations

- **100% procedural**: creatures, bases, street, HUD, toasts and sounds are built with `Instance.new` / `Util.Make` at runtime — no meshes, no uploaded assets, no third-party libraries.
- **Server-authoritative**: buys, steals, sells, locks, shields, rebirths and income all run on the server; clients only render stats and fire requests.
- **Fixed multiplier order**: `speciesIncome × mutationMult × 2^Rebirths × passMult` — one formula, no ambiguity.
- **Anchored everything**: street and carried creatures are server-animated via CFrame on `RunService.Heartbeat`; no physics to exploit or desync.
- **Single source of truth**: every number in this document lives in `src/ReplicatedStorage/Shared/Config.lua`; toolchain pinned at Rojo 7.4.4 via aftman.
