# GAME DESIGN & PACING — tuning brief

**Status:** actionable brief for the prototype. All numbers are **proposals**, not shipped values.
**Anchor:** player starts with **250 coins**, zero income, one empty nest, one empty estate.
**Companion doc:** `docs/REFERENCE_STUDY.md` (sources + confidence). Design targets here are **C3**
inferences; anything copied from a reference is explicitly excluded.

---

## 0. Design targets (write these on the wall)

| Target | Value | Why |
|---|---|---|
| Time to first egg in hand | **≤ 45 s** | Category norm is a steal inside the first minute (REFERENCE_STUDY §3). |
| Time to first hatch | **≤ 90 s** | The collection promise must pay before the player can get bored. |
| Time to first upgrade purchase | **≤ 2 min** | First meaningful choice with the 250 starting coins. |
| First real guardian chase | **2–4 min** | Tension arrives after the player owns something, before the loop gets stale. |
| Median session 1 length | **9–14 min** | Mobile, short-burst audience; leaves them wanting the next unlock. |
| Session-1 steal success rate | **60–70%** overall | Failure must sting, not block. |
| D1 return intent (target, unverified) | **≥ 40%** | Offline income + region gate give a reason to return. |
| Chase length | **6–12 s median, 18 s max** | Long enough to matter, short enough to retry. |
| HUD coverage on a 16:9 phone | **≤ 18%**, ≤ 12% during chase | One-thumb readability. |

**Global rule:** no purchase prompt, modal or tutorial card may appear during a chase, during a hatch
animation, or within 8 seconds of a failure.

---

## 1. First-session timeline (exact beats)

### 0–30 s — "You are already a thief"

| Time | Beat | On-screen (original copy) | Success criterion |
|---|---|---|---|
| 0:00 | Spawn on the kingdom path, camera already facing the nearest nest 60–80 studs away. No cutscene. | "That nest is yours for the taking." | Player input within 3 s. |
| 0:04 | Walk speed 16; one contextual prompt appears over the egg. | "Hold to lift" / single tap on mobile | 90% lift within 15 s. |
| 0:10 | Egg lifts; weight chip appears (e.g. "Small · −3% speed"). Movement audibly changes. | "Carry it home." | Player turns toward home without a waypoint arrow. |
| 0:18 | The guardian's eyes open behind them — **no roar yet** (telegraph). | Subtle rumble + eye glow only | Player looks back. |
| 0:24 | First sprint input (joystick push or sprint button); stamina ring drains. | "Sprint" (one-time hint, disappears) | Player sprints ≥1 s. |
| 0:30 | Cross the sanctuary threshold; egg secured. | "+30 coins · Egg secured" | Chime + coin burst; 2 s max. |

**Design rule:** the first steal is *unfailable*. The guardian wakes but is scripted to give up at the
threshold. Teach the verb before testing it.

### 30–120 s — "It hatches now"

| Time | Beat | Detail |
|---|---|---|
| 0:35 | Nest interact → **instant hatch** (tutorial only). | 1.6 s animation, skippable. |
| 0:40 | Dragon scale-in, name card, income `+1/s` floats. | Rarity: Common, guaranteed. |
| 0:50 | Dragon is physically placed in the estate; coin ticker starts. | Player sees the cause and effect. |
| 1:00 | Shop unlocks with exactly **three** options: Sprint I (150), Second Nest (200), Incubator I (250). | Badge dot, no auto-open. |
| 1:20 | Player buys one; the purchase visibly changes the world (faster run, new nest pad, warmer incubator). | First "I changed something" moment. |
| 1:45 | Objective chip updates: "Steal a second egg." | One line only. |

### 2–5 min — "The loop bites"

| Time | Beat | Detail |
|---|---|---|
| 2:00 | Second nest is live (if bought) or player returns to the same nest. | Two eggs max at this stage. |
| 2:15 | First *real* guardian: same species, now pursues for real. | 8–12 s chase, one dodge around a rock/tree. |
| 2:45 | First possible catch → egg drops, 2 s stun, guardian returns to nest. | **No coin loss, no pet loss.** |
| 3:00 | Second hatch (30 s timer for Common) → duplicate allowed. | Collection entry #2. |
| 3:30 | First income milestone: `10/s` total. | Ticker highlights briefly. |
| 4:00 | Region 1's second nest cluster visible from the road; first choice of *which* egg. | Risk/reward: fatter egg = slower carry. |
| 4:30 | First upgrade that costs more than one minute of income (Sprint II, 550). | Creates a short goal. |
| 5:00 | Objective chip: "Reach 1,000 coins earned" (Region 2 gate). | Progress bar, not a countdown. |

### 5–15 min — "Depth and identity"

| Time | Beat | Detail |
|---|---|---|
| 5–7 min | First Rare-or-better egg in a guarded nest; guardian speed +1. | First "I shouldn't try this yet" moment. |
| 7 min | First successful *risky* steal (carry penalty ≥7%). | Clip-worthy; camera pulls back 10%. |
| 8 min | Kingdom tier 1 completion visual: banner, new roof, one decor slot. | Estate visibly changes. |
| 9–11 min | Incubator choice: sell duplicate (35 coins) vs keep (+1/s). | First real economic decision. |
| 12 min | Colosseum gate visible but locked ("Opens at Kingdom Tier 2"). | Seeds session 2. |
| 13–15 min | Soft landing: offline chest preview ("Your kingdom earned 480 coins while away"). | Exit hook. |

### Session 2 — "Come back to something"

| Order | Beat |
|---|---|
| 1 | One-tap offline chest: 40% rate, cap by tier (T1 2 h, T2 4 h, T3 8 h). Breakdown shown, no ad gate. |
| 2 | Daily first steal: **+250 coins** (parity with the starting grant, deliberately generous). |
| 3 | New dragon visible in the habitat; income ticker at the new rate. |
| 4 | Region 2 unlocked at 1,000 lifetime coins → 60 s of new biome, new palette, new guardian silhouette. |
| 5 | One new upgrade tier + one new egg family. Stop adding. |

---

## 2. Steal / escape tuning levers

### 2.1 Speed table (studs/s)

| Actor / state | Early (R1) | Mid (R5–8) | Late (R12+) |
|---|---|---|---|
| Player walk (base 16) | 16 | 18 | 20 |
| Player sprint | 24 | 27 | 30 |
| Guardian pursuit | 18 | 20 | 23 |
| Guardian turn rate | 160°/s | 180°/s | 200°/s |
| Player turn rate | 240°/s | 240°/s | 240°/s |

**Core rule:** guardian is **10–15% faster than walk** and **20–27% slower than sprint**. Walking home
while carrying is therefore a mistake the player can feel; sprinting is the answer; stamina is the cost.
Never let the guardian outrun a sprinting player in a straight line — that turns skill into dice.
(Sprint is a base ability from spawn; "Sprint I" only raises its top speed.)

### 2.2 Stamina

| Value | Proposal |
|---|---|
| Pool | 100 |
| Sprint drain | 22/s (≈4.5 s of sprint) |
| Jump cost | 8 |
| Regen | 14/s after 1.2 s idle from sprinting |
| Carry multiplier | Large ×1.15, Titan ×1.35, Colossal ×1.5 drain |
| Empty pool | Sprint disabled, walk unaffected (never a hard stop) |

### 2.3 Egg weight (never blocks a steal — ledger 6.4)

| Size | Speed penalty | Extra effect |
|---|---|---|
| Tiny | 0% | — |
| Small | −3% | — |
| Medium | −7% | turn rate −5% |
| Large | −12% | turn rate −10%, aggro radius +10% |
| Titan | −18% | turn rate −15%, aggro radius +25% |
| Colossal | −24% | turn rate −20%, aggro radius +35%, cannot jump |

Floor: effective carry speed never drops below **12 studs/s**.

### 2.4 Safe-zone distance (nest → sanctuary threshold)

| Region band | Distance (studs) | Walk time @16 | Sprint time @24 |
|---|---|---|---|
| R1 | 140–180 | 9–11 s | 6–8 s |
| R2–4 | 220–300 | 14–19 s | 9–13 s |
| R5–8 | 320–420 | 18–23 s | 13–18 s |
| R9–12 | 450–600 | 23–30 s | 15–20 s |

Rule of thumb: **a full steal attempt should take 20–45 s**, of which no more than 40% is spent in the
safe run home. If travel exceeds 45 s, add a shortcut gate, mount, or updraft — not a speed buff.

### 2.5 Guardian behaviour contract

| Parameter | Value |
|---|---|
| Wake sequence | 1.4 s total: eyes 0.2 → rise 0.5 → roar 0.5 → dust 0.2 |
| Aggro radius | 22 studs (R1) → 30 (R12); +25% while player carries |
| Vision | 100° cone; ignores player behind cover for 0.8 s |
| Leash | 200 studs from nest; gives up after 18 s |
| Catch | within 4 studs for 0.4 s |
| Catch penalty | drop egg at feet, 2 s stun, guardian returns in 4 s; egg re-nests after 10 s if not re-secured |
| Soft assist | 2 catches within 4 min → guardian speed −8%, aggro −20% for 2 attempts (disclosed in patch notes) |

### 2.6 Target win rates, first attempt, by skill

| Scenario | Target | Acceptable band |
|---|---|---|
| Tutorial (scripted) | 100% | 100% |
| R1, new player, attempt 1 | 55% | 45–65% |
| R1, after 3 attempts | 75% | 65–85% |
| R2–3, first attempt | 40% | 30–50% |
| R5–8, first attempt | 25% | 18–32% |
| R9+, first attempt | 15% | 10–22% |
| Session-wide median | 65% | 58–72% |

**Kill criteria:** if R1 attempt-1 success is below 40%, reduce aggro radius before touching speed. If it
is above 75%, the chase is decorative — add a hazard, not a speed buff.

---

## 3. Reward cadence and the 250-coin economy

### 3.1 Income and value by rarity

| Rarity | Income (coins/s) | Sell value | Hatch timer |
|---|---|---|---|
| Common | 1 | 35 | 30 s |
| Uncommon | 3 | 90 | 90 s |
| Rare | 8 | 240 | 4 min |
| Epic | 20 | 600 | 10 min |
| Legendary | 50 | 1,600 | 22 min |
| Mythical | 130 | 4,000 | 40 min |
| Elemental | 350 | 10,000 | 70 min |
| Divine | 900 | 30,000 | 120 min |

First egg is always Common and hatches instantly (tutorial exception). Timers are always skippable with
coins, never *only* with Robux.

### 3.2 Upgrade ladder (early)

| Upgrade | Cost | Effect | Affordable at |
|---|---|---|---|
| Sprint I | 150 | +2 studs/s sprint | 0:00 (half the start) |
| Second nest | 200 | parallel egg slot | 0:00 |
| Incubator I | 250 | −15% hatch time | 0:00 (all of the start) |
| Feed trough | 400 | +10% income | ~2–3 min |
| Sprint II | 550 | +3 studs/s sprint | ~4–5 min |
| Nest III | 750 | third slot | ~6 min |
| Incubator II | 1,000 | −25% total | ~8 min |
| Kingdom Tier 2 | 2,000 | new build slot + Colosseum gate | ~12–15 min |

The starting 250 buys **exactly one** of the first three. That is the intended first dilemma: mobility,
capacity, or speed of collection.

### 3.3 Reward beat budget

| Window | Micro rewards | Major rewards | Purchases |
|---|---|---|---|
| 0–30 s | 3 (prompt cleared, egg lifted, threshold crossed) | 0 | 1 shown, not forced |
| 30–120 s | 4–6 coin ticks | 1 hatch + 1 placement | 1 |
| 2–5 min | 8–12 | 2 hatches, 1 chase survived | 1–2 |
| 5–15 min | 15–20 | 1 Rare+, 1 kingdom visual, 1 risky steal | 2–4 |

Rules:
- **One major reward every 2–4 minutes**, never two at once.
- Coin ticks are aggregated: max **1 visible coin number update per 0.15 s**.
- Any reward over 500 coins gets a distinct sound + card; below that, ticker only.
- Duplicate dragons are never "junk": convert to a visible stack with a use (sell / feed / display).

### 3.4 Session-2 economy

| Item | Value |
|---|---|
| Offline rate | 40% of live income |
| Offline cap | Tier 1: 2 h · Tier 2: 4 h · Tier 3: 8 h |
| Daily first steal | +250 coins |
| Region 2 gate | 1,000 lifetime coins |
| Region 3 gate | 5,000 lifetime coins |
| Region 4+ | ×3.5 each |

---

## 4. UI information hierarchy

### Always visible (4 clusters maximum)

| Corner | Contents | Size discipline |
|---|---|---|
| Top-left | Coin total + `+n/s` income | Two lines, 28–34 px, tabular digits |
| Top-right | **One** objective line, collapses to an icon after 5 s | Max 1 line, 28 px |
| Bottom-left | Joystick + stamina ring | Ring hugs joystick, no separate bar |
| Bottom-right | Context action (Grab / Place / Hatch) + Jump | 1 primary pill, 1 secondary circle |

Carry state (egg name, weight, penalty) appears as a chip near the joystick and **fades to an icon after
3 s**. It must never sit centre-screen where the guardian is.

### Never permanently on screen

Shop panels · event banners · countdown timers · "LIMITED" tags · chat · leaderboards · quest logs ·
inventory grids · damage numbers · other players' billboards beyond 60 studs · tutorial arrows after
first use · any Robux/upsell button · "2×" badges · second objective line · FPS/debug text.

### Modal and interruption budget

- Max **1 modal per 5 minutes**, never auto-opened.
- No modal during chase, hatch, or within 8 s of a catch.
- Fail screens are **never** modal: a 1.5 s toast, then straight back to play.
- The objective chip is a **progress bar**, not a timer. No fake urgency.

### Readability rules

- Contrast ≥ 4.5:1 for text over world; panels use the `#1B2445` glass at 88% from ART_DIRECTION.
- Numbers use one monospaced/tabular face so digits don't jitter.
- Rarity is communicated by **icon shape + label**, not colour alone (colour-blind safety).
- HUD scales with `UIScale` at 0.9/1.0/1.15; must be legible at 0.9 on a 5.5" phone.

---

## 5. Mobile control layout

| Element | Visual size | Hit region | Position |
|---|---|---|---|
| Joystick | 120 px | 160 px | Bottom-left, 24 px from edges |
| Sprint | joystick push + optional 88 px button | 112 px | Above joystick, right-handed mirror available |
| Jump | 96 px circle | 112 px | Bottom-right, 24 px from edges |
| Primary action (Grab/Place/Hatch) | 128 px pill | 144 px | Above jump, within thumb arc |
| Camera drag | full right half | — | Must not conflict with action pill |

Rules (grounded in the 44×44 pt platform floor, S12 — we deliberately exceed it):

- **Minimum hit region 112 px at 2× (56 pt)**; primary action 144 px.
- **16 px minimum gap** between any two hit regions.
- Keep all controls inside the lower **15–35%** thumb arcs; nothing critical in the top 64 px (Roblox
  topbar) or within 24 px of a notch/safe-area edge.
- All critical actions are **single tap**. Hold-to-charge is optional only (e.g. cradling a Colossal egg)
  and must show a radial fill.
- No gesture-only verbs (no swipe-to-steal, no double-tap-to-hatch).
- Left-handed mirror toggle in settings; persists per account.
- Reduce Motion toggle: disables shake and halves particles. Does not change timing or odds.
- Test at 20:9, 16:9 and tablet 4:3; verify the action pill never overlaps the joystick at 0.9 scale.

---

## 6. Audio and VFX cadence

| Event | Sound | Visual | Duration | Cooldown |
|---|---|---|---|---|
| Egg lift | cloth + low whoosh | 6 dust motes | 0.12 s | 0.5 s |
| Footstep (carrying) | surface thud, pitch ±6% | — | — | ≥ 0.28 s apart |
| Guardian wake | low rumble → roar | eyes 0.2 / rise 0.5 / roar 0.5 / dust 0.2 | 1.4 s | once per nest |
| Chase start | music layer in | vignette at 8% | 0.3 s fade | — |
| Chase end | layer out | vignette off | 2.0 s fade | — |
| Catch | impact + egg crack | shake 0.35 studs / 120 ms, red vignette 300 ms | 0.4 s | 3 s |
| Egg secured | chime + coin | 12–20 coin particles | 0.3 s | 0.5 s |
| Hatch | crack → beam → fanfare | shell fragments, scale-in | 2.2 s, skippable at 0.6 s | once per egg |
| Reward pop | soft "pop" | 0.92 → 1.06 → 1.0 scale | 0.26 s | 0.15 s |
| Rare+ reveal | unique 3-note sting | 1 emitter, 24 particles max | 1.2 s | 4 s |

**Fatigue budgets (hard):**

- ≤ 1 full-screen flash per 10 s; prefer vignette over white flash.
- ≤ 2 camera shakes per second; never more than 0.35 studs; disabled by Reduce Motion.
- ≤ 3 simultaneous particle bursts within 8 studs of camera.
- 80 ms minimum between same-type SFX; pitch variance ±4% so repetition reads as texture, not error.
- After 3 same-type rewards in 20 s, downgrade to the small variant (no fanfare).
- Mobile live particle cap 60; one emitter per reward; bloom never over HUD or touch targets.
- Music: 90–120 s loop, two layers only (calm / chase). No vocals, no trend audio.

---

## 7. The 10 highest-leverage changes

Ordered by impact per engineering hour. These are the difference between "prototype" and "commercial".

1. **First steal at 0:45, no menus.** Spawn facing the nest; one contextual verb; scripted guardian that
   gives up at the threshold. This single beat decides session 1.
2. **Make the wake legible.** 1.4 s eyes → rise → roar → dust, always before pursuit. Players forgive a
   loss they saw coming; they quit on a loss they didn't.
3. **Sprint stamina + carry weight as one decision.** Walking is faster than the guardian only if you
   drop nothing; sprinting is the escape; weight is the price. Display it as a ring, not a stat sheet.
4. **Instant first hatch and physical placement.** Dragon appears in the kingdom in under 20 s of the
   first secure. The collection promise must be visible, not implied.
5. **A live income ticker at the kingdom.** `+1/s` on screen and coin piles that visibly grow. Passive
   income is the genre's engine; if it is invisible, it does not exist.
6. **Three-option contextual shop, coin-priced.** Exactly three choices, one screen, no scrolling, no
   bundles. The 250-coin start must buy exactly one.
7. **Cut the HUD to four clusters and delete every banner.** No countdowns, no "limited", no upsell. This
   is both a UX and a trust decision, and it is cheap to do now.
8. **Fail forward.** Catch = drop + 2 s stun + re-nest. No coin loss, no pet loss, no "your egg was
   destroyed". This is the retention difference between us and the category.
9. **Mobile thumb-zone pass.** 112 px hit regions, 16 px gaps, left-hand mirror, Reduce Motion, 60 fps in
   Region 1. Test on a 5.5" phone before adding any content.
10. **One signature moment worth clipping.** The guardian wake + the first kingdom reveal, staged with
    camera pull-back and a single original sting. This is what thumbnails and short-form videos sell;
    everything else is retention.

---

## 8. Instrumentation to prove or kill each target

Log these from the first playtest (no personal data):

`t_spawn`, `t_first_input`, `t_first_egg_touch`, `t_first_secure`, `t_first_hatch`,
`t_first_purchase`, `purchase_choice`, `steal_attempt{region, egg_size, outcome}`,
`chase_duration`, `catch_count`, `sprint_usage`, `stamina_empty_count`, `ui_panel_open{panel}`,
`modal_shown{id}`, `session_length`, `return_24h`, `fail_toast_dismissed`, `hang_or_crash`.

Decision rules:
- `t_first_secure` median > 60 s → shorten spawn-to-nest distance before anything else.
- R1 success < 40% → reduce aggro radius 20%.
- R1 success > 75% → add one hazard on the home route, not a faster guardian.
- `stamina_empty_count` > 4 per session → regen too slow or sprint drain too high.
- Any `modal_shown` during `chase` → bug, block release.
- `return_24h` < 30% → check offline chest clarity and the region-2 gate value; not content volume.

---

## 9. Open questions (do not guess these)

1. **Does a sleeping-guardian chase actually read on a phone?** Needs a greybox playtest with 5 players
   before art.
2. **Is 250 coins the right start?** Test 250 vs 150 vs 400; measure `t_first_purchase` and
   `purchase_choice` spread. If everyone buys Sprint I, the other two options are mispriced.
3. **Does the kingdom read as a destination at Tier 1?** If a visitor can't tell two estates apart in 5 s,
   the differentiator is not yet real.
4. **How much offline income is too much?** Watch whether session 2 becomes "collect and leave".
5. **Does the Colosseum steal focus from stealing?** Cap it at 20% of session time in telemetry.

*No proprietary assets, code, layout, names or branding from any reference game are used in this
document. Mechanics are analysed; implementation must be original.*
