# Brainrot Factory — Monetization Guide

This guide covers everything needed to turn on real-Robux monetization for
**Brainrot Factory**: what is for sale, how to create the products on
Creator Hub, where the IDs go in the code, how to test, and how to run the
economy fairly and profitably.

- **Code implementing this:** `src/ServerScriptService/Server/Modules/MonetizationService.lua`
- **All tunables live in:** `src/ReplicatedStorage/Shared/Config.lua`

---

## 1. Overview

### 1.1 The catalog

The game ships with **3 gamepasses** (permanent, bought once) and
**2 developer products** (repeatable cash packs):

| Item | Type | Effect | Config key | Recommended price |
| --- | --- | --- | --- | --- |
| Double Cash | Gamepass | All collected cash x2, forever | `Config.Gamepasses.DoubleCash` | 199 R$ |
| VIP | Gamepass | Cash x1.5 + gold name sign on your plot | `Config.Gamepasses.VIP` | 399 R$ |
| Speed Boost | Gamepass | Droppers drop 25% faster | `Config.Gamepasses.SpeedBoost` | 149 R$ |
| Cash Pack I | Dev product | +5,000 cash x rebirth multiplier | `Config.DevProducts.CashPack1` | 49 R$ |
| Cash Pack II | Dev product | +25,000 cash x rebirth multiplier | `Config.DevProducts.CashPack2` | 249 R$ |

Cash pack rewards are multiplied by `2 ^ Rebirths` on the server
(`Config.DevProductRewards`), so a pack bought after 3 rebirths grants 8x the
base amount. Packs never become obsolete as the player progresses.

### 1.2 Why this is not pay-to-win

- **The core loop is free.** Claiming a plot, all droppers, the conveyor, the
  collector, and even the Rebirth Portal are purchasable with in-game cash.
  Gamepasses accelerate progress; they never unlock content a free player
  cannot reach.
- **Multipliers, not exclusives.** DoubleCash / VIP / SpeedBoost are global
  multipliers (x2, x1.5, x1.25). A paying player completes the *same* purchase
  chain faster — they do not play a different game.
- **Rebirths dominate long-term.** Each rebirth doubles income and raises the
  next rebirth cost by x1.9. A dedicated free player with many rebirths
  eventually out-earns a paying player with zero rebirths: spending buys time,
  not power.
- **Retention is the flywheel.** Free players form the population that makes
  the game social and fun; a healthy free base creates the social proof and
  lobbies that convert into paying players.

### 1.3 The economics

- Roblox keeps a **30% marketplace fee** on gamepasses and developer products,
  so the creator payout is roughly **70% of the Robux spent** (a 199 R$
  gamepass returns ~139 R$). Earned Robux sit in *pending* for ~30 days before
  becoming spendable/DevEx-eligible.
- DevEx rate is approximately **$0.0035 per Robux** at the time of writing —
  always confirm on the official DevEx page before making decisions.
- **Gamepasses** are lifetime items: bought once, no repeat cost, highest
  perceived value. **Dev products** are the repeatable revenue engine.
  Together they give you both one-time and recurring income.

---

## 2. Creator Hub setup (step by step)

Prerequisite: the experience must be **published** (Creator Dashboard → your
experience → Publish). Monetization tabs only appear on published
experiences. Publishing as **private** is enough for setup and testing.

### 2.1 Create the gamepasses

1. Open [create.roblox.com](https://create.roblox.com) → **Creator Dashboard**
   → select **Brainrot Factory**.
2. Left sidebar: **Monetization → Passes → Create a Pass**.
3. Fill in:
   - **Name:** `Double Cash`, `VIP`, `Speed Boost`.
   - **Description:** one clear benefit sentence (e.g. "Collect 2x cash
     forever!").
   - **Icon:** 512x512 PNG. A flat bright color with large text works well and
     can be made in any free editor.
4. After creating, open the pass → **Sales** tab → enable **Item for Sale** →
   set the price.
5. Copy the **pass ID** — the number in the pass URL
   (`create.roblox.com/.../passes/<ID>/...`).
6. Repeat for all three passes.

### 2.2 Create the developer products

1. Same experience → **Monetization → Developer Products → Create a Developer
   Product**.
2. Name them `Cash Pack I` and `Cash Pack II`. In the description, state the
   base amount (+5,000 / +25,000 cash) and that it **scales with rebirths**.
3. Set prices on the product page (**Sales** → enable **Item for Sale**).
4. Copy each **product ID** from the developer products list.

Developer products are **repeatable**: a player can buy the same pack many
times, and the server grants cash each time `ProcessReceipt` fires.

### 2.3 Recommended price points

| Item | Price | ~Payout (70%) | Role in the funnel |
| --- | --- | --- | --- |
| Cash Pack I | 49 R$ | ~34 R$ | Impulse entry product; a cheap first purchase lowers the barrier to the second |
| Speed Boost | 149 R$ | ~104 R$ | Cheapest permanent boost; the classic "first gamepass" |
| Double Cash | 199 R$ | ~139 R$ | Core multiplier; strongest perceived value per Robux |
| Cash Pack II | 249 R$ | ~174 R$ | Value anchor: 5x the cash of Pack I for ~5x the price |
| VIP | 399 R$ | ~279 R$ | Premium tier: multiplier + visible gold sign (status) |

Prices are launch recommendations — adjust them using your own analytics
(see section 5).

### 2.4 Where to paste the IDs

Open `src/ReplicatedStorage/Shared/Config.lua` and replace the `0` values with
your real numeric IDs:

```lua
Config.Gamepasses = {
        DoubleCash = 1234567890, -- your real pass ID from the pass URL
        VIP = 1234567891,
        SpeedBoost = 1234567892,
}

Config.DevProducts = {
        CashPack1 = 9876543210,  -- your real product ID
        CashPack2 = 9876543211,
}
```

Rules:

- **IDs of `0` are disabled.** The server skips zero-ID entries silently (a
  single startup warning lists how many are unset), so you can ship the game
  before finishing monetization and fill IDs in later.
- IDs are plain numbers — no quotes.
- Config changes require a **republish**; new values take effect on the next
  server start.
- Everything else is already wired: `MonetizationService` checks ownership on
  join, applies mid-session purchases instantly, and processes dev product
  receipts with the rebirth multiplier.

### 2.5 How players buy

- Players can purchase passes/products from the **experience's store page** or
  through **in-experience prompts** (`MarketplaceService:PromptGamePassPurchase`
  / `:PromptProductPurchase`).
- The current build keeps monetization server-side only (ownership sync +
  receipts); it intentionally ships without a shop menu. A future shop UI can
  simply call the two prompt functions with the configured IDs.

---

## 3. How the server handles purchases

Quick reference for what `MonetizationService.lua` does, so support questions
are easy to answer:

- **On join:** for every configured pass with id > 0, the server calls
  `MarketplaceService:UserOwnsGamePassAsync` (pcall'd) and sets
  `data.Gamepasses[name] = true`. It waits up to 10 seconds for DataStore data
  to load, then retries once after 3 seconds — slow-loading players never lose
  their passes.
- **Mid-session purchase:** `PromptGamePassPurchaseFinished` applies the flag
  immediately and fires an `RE_Notify` success toast ("Gamepass active:
  DoubleCash!").
- **Dev products:** `MarketplaceService.ProcessReceipt` matches
  `receiptInfo.ProductId` against `Config.DevProducts`, waits up to 10 seconds
  for the buyer and their data, grants
  `Config.DevProductRewards[id] * (2 ^ Rebirths)` cash via
  `DataManager.AddCash`, and returns `PurchaseGranted`. If the player or their
  data is missing, it returns `NotProcessedYet` — Roblox automatically
  re-delivers the receipt until it is granted, so **no purchase is ever
  lost**. Unknown product IDs are warned about and left for retry.
- **Where multipliers apply:** `TycoonService` multiplies collected cash by
  `CashMult` (which includes DoubleCash and VIP) and bakes SpeedBoost into
  dropper intervals. `MonetizationService` only records ownership — there is a
  single source of truth for each effect.

---

## 4. Testing

### 4.1 In Roblox Studio (simulated — no real Robux charged)

1. Paste real IDs into `Config.lua`, then publish once so the IDs exist in a
   real universe context.
2. **Gamepasses:** press Play, then in the **server** command bar run:
   ```lua
   game:GetService("MarketplaceService"):PromptGamePassPurchase(game.Players:GetPlayers()[1], YOUR_PASS_ID)
   ```
   Studio simulates the purchase and fires `PromptGamePassPurchaseFinished`
   with `wasPurchased = true`. Verify the "Gamepass active: ..." toast appears
   and the HUD shows the boosted CashMult (x2 for DoubleCash).
3. **Dev products:** same idea in the server command bar:
   ```lua
   game:GetService("MarketplaceService"):PromptProductPurchase(game.Players:GetPlayers()[1], YOUR_PRODUCT_ID)
   ```
   The simulated receipt flows through `ProcessReceipt`; verify the "+X cash
   pack!" toast and the Cash leaderstat jump.
4. **Rebirth scaling:** rebirth once, buy Cash Pack I again — the grant should
   be 10,000 (5,000 x 2^1). Repeat after 3 rebirths for 40,000.
5. **Ownership on join:** Studio's *simulated* purchase does not grant real
   ownership, and `UserOwnsGamePassAsync` hits the live API (usually
   false/error for unpublished places). Test the join path for real after
   publishing (step 4.2).

### 4.2 Live testing (real Robux)

1. Publish the place (private is fine) with the real IDs pasted in.
2. Use a **dedicated test account** and complete at least one end-to-end
   purchase per product: buy → verify toast, leaderstat, and that the effect
   persists after leaving and rejoining.
3. Notes:
   - Gamepass ownership persists forever; dev product purchases are
     repeatable and generally **non-refundable**.
   - Receipts are re-delivered by Roblox if the server restarts between
     granting and acknowledging. For extra safety, log
     `receiptInfo.PurchaseId` in production; a rare duplicate cash grant is
     acceptable for this game.
   - `NotProcessedYet` is safe by design: slow data loads simply delay the
     grant, Roblox retries automatically.

### 4.3 Verification checklist

- [ ] Join with pass owned → flag set, HUD multiplier applied, no errors.
- [ ] Buy pass mid-session → toast + effect without rejoining.
- [ ] Buy each dev product → correct base amount, scaled by current rebirths.
- [ ] Cancel a prompt → no flag, no grant, no errors.
- [ ] Rejoin after a purchase → gamepass still owned (data persisted).

---

## 5. Best practices

1. **Never paywall the core loop.** Droppers → conveyor → collector must be
   fully reachable for free. Monetization should always feel like "go faster",
   not "you shall not pass". Paywalled cores kill retention, and retention
   kills revenue.
2. **Price for volume, anchor for value.** Keep one cheap impulse product
   (Cash Pack I, 49 R$) — first-time buyers become repeat buyers. Keep one
   premium item (VIP, 399 R$) so mid-tier options feel reasonable.
3. **Run discount waves during events.** Pass and product prices are editable
   any time in Creator Hub. Roblox has no native "sale" flag, so the mechanism
   is: temporarily drop prices 25–50% during weekends, updates, or holidays,
   and announce it in-game and on your community channels. Limited-time
   pricing reliably spikes conversion.
4. **Measure the right numbers.** Creator Hub → your experience →
   **Analytics → Monetization** shows revenue, average revenue per paying
   user (**ARPPU**) and per daily active user (**ARPDAU**), plus payer
   conversion. Watch them per update: ARPDAU tells you total monetization
   health; ARPPU tells you whether buyers spend more over time.
5. **Reinvest in growth.** Route earned Robux into **Ads / Sponsored
   experiences** once retention is solid (check D1/D7 first). Keep your
   cost-per-install well below the expected lifetime revenue per install;
   scale spend gradually while ARPDAU stays stable.
6. **Ship updates on a rhythm.** New droppers, seasonal decorations, and
   rebirth milestones bring players back — and returning players are the ones
   who buy. Monetization follows engagement, not the other way around.
7. **Stay compliant and honest.** Accurately describe every item (state the
   base cash amount and that packs scale with rebirths). No RNG loot boxes in
   this design, so paid-random-item rules do not apply — keep it that way
   unless you read the current Roblox policy first.

---

## 6. Launch checklist

- [ ] Experience published (private is fine to start).
- [ ] 3 gamepasses created, priced (199 / 399 / 149 R$), icons uploaded.
- [ ] 2 developer products created, priced (49 / 249 R$).
- [ ] IDs pasted into `Config.Gamepasses` and `Config.DevProducts` — no `0`
      values left (unless intentionally disabled).
- [ ] Studio test: prompt one pass + one product, verify toasts and grants.
- [ ] Live test on a test account: ownership-on-join, mid-session purchase,
      dev product grant scaled by rebirths.
- [ ] Analytics bookmarked; review ARPPU / ARPDAU after the first 48 hours.
