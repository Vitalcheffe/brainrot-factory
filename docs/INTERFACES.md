# Brainrot Factory - Interfaces Contract (AUTHORITATIVE)

Layout: `src/ReplicatedStorage/Shared/*` (ModuleScripts), `src/ServerScriptService/Server/Main.server.lua` + `Server/Modules/*`, `src/StarterPlayer/StarterPlayerScripts/Client/Main.client.lua` + `Client/Modules/*`.

Formula: proven "Steal a Brainrot" loop. Creatures walk down a central street; players buy them by touching; creatures placed on a player's base slots generate cash/sec; players can STEAL creatures from other players' unlocked slots, carry them home, and deposit them; locks and shields protect bases; sell creatures; rebirth wipes cash+creatures for a permanent x2 income.

Requires:
- Server modules require each other via `script.Parent.X` (same Modules folder).
- Everyone requires shared via `game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config")` (same for `Util`).

## RemoteService (Modules/RemoteService.lua) - copied from Cash Factory Tycoon V1
- `Init()` -> builds `ReplicatedStorage.Remotes` from `Config.Remotes` (RE_* -> RemoteEvent, RF_* -> RemoteFunction).
- `Get(name)`, `SetHandler(rfName, handler)` (pcall-wrapped, errors warn + return nil), `Fire(player, reName, payload)` (pcall-safe), `Throttled(player, key, cooldown)`.

## DataManager (Modules/DataManager.lua)
- `Init()` -> PlayerAdded/PlayerRemoving, leaderstats (`Cash`, `Rebirths` IntValues), DataStore `BrainrotFactory_v1` load/save with 3 retries, autosave loop (`Config.Economy.AutosaveInterval`), BindToClose.
- Persisted data shape (defaults on first join):
```lua
{
  Cash = Config.Economy.StartingCash, Rebirths = 0, TotalCollected = 0,
  Slots = { -- 10 entries, one per base slot (1-based)
    -- nil when empty, else { speciesId = string, mutation = "Normal"|"Or"|"Diamant"|"Arc-en-ciel" }
  },
  Locks = { false, false, ..., false }, -- 10 booleans
  Gamepasses = { DoubleCash = false, VIP = false, SpeedBoost = false },
}
```
- `GetData(player)` -> table or nil while loading.
- `AddCash(player, amount, source)` -> new total (guards: typeof number, finite, > 0).
- `SpendCash(player, amount)` -> boolean.
- `ApplyRebirth(player)` -> Rebirths += 1, Cash = 0, Slots = all nil, Locks = all false; update leaderstats; fire OnCashChanged.
- `OnCashChanged(fn)` -> callbacks pcall'd. SaveNow(player), autosave, PlayerRemoving save, BindToClose flush (same as V1).

## CreatureService (Modules/CreatureService.lua)
- `Init()` -> builds the street (floor 200 x 14, neon edges, spawn arch at +X end, red despawn zone at -X end), starts the spawn loop + walk loop, wires creature touch-buy.
- Spawn loop: every `Config.Economy.SpawnInterval` seconds, if street creature count < `Config.Game.MaxStreetCreatures`: pick rarity by weights (`Config.RarityWeights`), pick a species of that rarity uniformly, build the creature model, place at spawn point; roll mutation at SPAWN time only for display? NO - mutation is rolled at ACQUISITION (buy or steal), see BuyCreature.
- Walk loop (RunService.Heartbeat): moves every street creature toward -X at `Config.Game.WalkSpeed` studs/s via pivot CFrame; despawn (destroy) when x <= street end.
- Creature model (procedural, NO meshes): Model with PrimaryPart = torso (2x2x2 `Config.Theme.Creature`-colored part), head 1.5^3 above front, two neon eye cubes, two legs 1x1x1, accessory per species (`"cone"|"antenna"|"wings"|"crown"` - 4 procedural types), rarity ring = 4 thin neon parts around feet with `Config.RarityColors[rarity]`, BillboardGui overhead showing species name, `$price` and `$income/s`. All parts Anchored.
- Touch-buy: street creature PrimaryPart Touched by a player -> `RemoteService.Throttled(player, "buy", 0.3)` -> validate: player owns a base (BaseService.GetBaseByOwner), has an empty unlocked-or-locked (locked slots still accept YOUR OWN placement - locks only block THIEVES) slot, Cash >= price -> `DataManager.SpendCash` -> roll mutation (`Config.Mutations` chances: Or 5%, Diamant 1%, Arc-en-ciel 0.2%, else Normal) -> `BaseService.PlaceCreature(player, speciesId, mutation)` (returns slot index or nil) -> destroy street model, RE_Notify success (`"[name] achete!"`, mutation adds `" - MUTATION [mutation]!"` when not Normal), fire stats.
- If base full -> RE_Notify error "Base pleine! Vends une creature." If not enough cash -> throttled error toast with the price.
- `CreatureService.GetSpeciesDef(speciesId)` -> Config.Species entry. `CreatureService.BuildCreatureModel(speciesId, forSlot)` -> model (forSlot = true: no price billboard, add income tag instead).

## BaseService (Modules/BaseService.lua)
- `Init()` -> builds 8 bases around the street (2 rows x 4: z = +-`Config.Game.BaseRowZ`, x from `Config.Game.BaseColsX`), each base: floor `Config.Game.BaseSize`^2, back walls, owner sign pole + panel (SurfaceGui "Owner: -"/DisplayName, VIP = gold text), claim pad at the street-side entrance (Neon `Config.Theme.Claim`, BillboardGui "CLAIM" + "Touche le pad"), 10 slot pads (2 rows x 5) at the street side of the base, one small lock pad (4x0.4x4, `Config.Theme.Lock`) beside EACH slot, one shield pad (6x0.4x6, `Config.Theme.Shield`) near the sign.
- Claim flow: Touched -> wait data (max 10s) -> must not already own a base -> assign base, destroy claim pad, restore persisted Slots/Locks creatures via `CreatureService.BuildCreatureModel` + place, start income loop, RE_PlotUpdated {type="claimed"}, RE_Notify success, fire stats.
- Slots: `BaseService.GetBaseByOwner(player)` -> base table or nil. Base table fields: {index, cf center, owner, slots[10] = {locked, creature = {model, speciesId, mutation, income}}, shieldUntil = 0, incomeLoop gen}.
- `BaseService.PlaceCreature(player, speciesId, mutation)` -> finds first empty slot (locked slots still fillable by owner), builds model standing on slot pad, registers slot state, returns slot index or nil if full.
- `BaseService.RemoveCreature(base, slotIndex)` -> clears slot state + destroys model (keeps lock state).
- Income loop per claimed base (task.spawn, 1s tick): income = sum over filled slots of `speciesIncome * mutationMult * 2^Rebirths * passMult`; `DataManager.AddCash(owner, income, "base")`. passMult = DoubleCash x VIP from data.Gamepasses.
- Lock purchase: owner touches a slot's lock pad -> if not locked and Cash >= lock cost `Config.Economy.LockBaseCost * Config.Economy.LockGrowth^slotIndex` -> SpendCash, locked = true, build 4 neon cage bars around the slot (height 6, `Config.Theme.Lock`), persist in data.Locks, RE_Notify success, fire stats. Already locked -> toast info. Not owner -> ignore.
- Shield purchase: owner touches shield pad -> if os.clock() > base.shieldUntil + shield cooldown... simpler: if not shielded and not on cooldown and Cash >= cost -> SpendCash, shielded for `Config.Economy.ShieldDuration`, visual = transparent neon sphere part (CanCollide false) over base for the duration then destroy, RE_Notify, fire stats. Cooldown enforced via base.lastShield time.
- Sell: each filled slot's creature billboard shows "VENDE $X" price text = floor(price * mutationMult * SellRatio); owner touching the CREATURE model of their own slot while NOT carrying anything -> sell: AddCash(sellValue), RemoveCreature, persist, toast, stats. (Touch on own creature = sell; touch on ENEMY creature in ITS base = steal - handled by StealService.)
- Data persistence on creature changes: every place/remove/sell/lock/shield updates the player's data table (Slots/Locks) so autosave captures it.
- PlayerRemoving: release base (destroy all models, clear state, free base), DataManager saves (handled by DataManager hooks).

## StealService (Modules/StealService.lua)
- `Init()` -> wires steal touches on base slot creatures.
- Steal: a NON-owner player touches a creature standing in another player's base slot -> validate: thief owns a base, thief not already carrying, that slot NOT locked, that base NOT shielded -> remove creature from slot (BaseService.RemoveCreature + persist origin base state), mutation/s species carried in server state `carried[thief] = {speciesId, mutation, victim = player}`; build carried model via `CreatureService.BuildCreatureModel` and animate it floating above the thief's head (Heartbeat loop, CFrame = head.CFrame + (0, 3.5, 0), no physics); set thief Humanoid.WalkSpeed = `Config.Economy.CarrySpeed` (+ SpeedBoost gamepass -> x `Config.SpeedBoostMultiplier`); RE_Notify to the VICTIM (`"[name] vole ton [creature]!"`, error) + alarm sound handled client-side via RE_Notify kind; RE_Notify to thief success; fire stats for both.
- Defend: the VICTIM (base owner) touching the CARRIED MODEL of the thief (the model above the head - use a hitbox: the carried model's PrimaryPart Touched connected to victim only) -> recover: carried model destroyed, creature re-placed on victim's first empty slot (or if base full: auto-sold to victim at sell value), thief WalkSpeed restored, thief briefly stunned (WalkSpeed 0 for 1.5s then restored), toast to both, stats both.
- Deposit: thief walks into own base and touches ANY of their empty slot pads while carrying -> `BaseService.PlaceCreature(thief, speciesId, mutation)`, clear carried state, restore WalkSpeed, RE_Notify success ("Depose! Revenu ajouté."), stats. If no empty slot -> toast error "Base pleine".
- Thief dies or leaves: return creature to victim (same as Defend path, no stun).
- No stealing within the spawn plaza / from unclaimed bases (creatures only exist on claimed bases anyway).
- Throttling: `RemoteService.Throttled(thief, "steal", 0.5)`.

## MonetizationService (Modules/MonetizationService.lua) - copied from V1, same 3 gamepasses + 2 dev products (Config.Gamepasses / Config.DevProducts / Config.DevProductRewards, IDs 0 = disabled). `IsOwned(player, passName)`.

## LeaderboardService (Modules/LeaderboardService.lua) - copied from V1: two boards "TOP CASH" / "TOP REBIRTHS" flanking the street center (positions in Config.Game.LeaderboardPositions), OrderedDataStores `BrainrotCashGlobal_v1` / `BrainrotRebirthGlobal_v1`, upload 120s, refresh 60s.

## Client (StarterPlayerScripts/Client)
- `Main.client.lua`: waits Shared + Remotes + all remotes from Config.Remotes; SoundController.Init, Notifications.Init, UIController.Init; polls RF_GetStats up to 15s; wires RE_StatsUpdated -> UIController.UpdateStats, RE_PlotUpdated -> toasts + sounds (claimed/rebirth), RE_Notify -> toasts.
- `UIController.Init()` -> builds HUD ScreenGui (code only): top-left panel (CASH $X big gold, $X/sec income, "x2 - Rebirths: N - Next slot info"), rebirth button bottom-center with states: green "REBIRTH NOW ($750K)" when CanRebirth; brown "REBIRTH - need $X"; dark "REBIRTH - claim a base first". Click -> pcall invoke RF_Rebirth (3s debounce), on (false, reason) -> Notifications.Show(reason, "error").
- Carried indicator: when payload.Carried ~= nil, a centered top banner "PORTE: [name] [mutation] - ramene-la a ta base!" with mutation color.
- `UIController.UpdateStats(payload)` handles: Cash (RenderStepped lerp count-up like V1), IncomePerSec, CashMult, Rebirths, RebirthCost, CanRebirth, Carried = {name, rarity, mutation} or nil, Filled/Total/Locked, Gamepasses. Guard nil/partial.
- `Notifications.Show(text, kind)` + `SoundController.Play(name)` - copied from V1; SoundController sound map: "buy" (rbxasset://sounds/electronicpingshort.wav), "steal" (rbxasset://sounds/swoosh.wav), "alarm" (rbxasset://sounds/bell.wav? use "rbxasset://sounds/flashbulb.wav"? -> use rbxasset://sounds/shortBells.wav? invalid) - SAFE list: electronicpingshort.wav, swoosh.wav, victory.wav (proven in V1) + keep it to those three: "buy"=electronicpingshort, "steal"=swoosh, "rebirth"=victory. Alarm = reuse "steal" sound + error toast.

## RE_StatsUpdated payload (exact keys)
```lua
{
  Cash, Rebirths, IncomePerSec, CashMult, RebirthCost, CanRebirth,
  Carried = { name = string, rarity = string, mutation = string } or nil,
  Filled = number, Total = number, Locked = number,
  Gamepasses = { DoubleCash = bool, VIP = bool, SpeedBoost = bool },
}
```

## Hard rules (same as V1)
1. NO Luau if-expressions. 2. game:GetService + task.* only, pcall external calls, server authoritative. 3. Everything procedural (Instance.new / Util.Make), no meshes/assets. 4. Anchored parts only; carried creature + street creatures server-animated via CFrame. 5. Income multiplier order: `speciesIncome * mutationMult * 2^Rebirths * passMult`. 6. Comments English, concise, no TODOs (0 IDs in Config are intentional). 7. Config is the single source of truth - every number comes from it.
