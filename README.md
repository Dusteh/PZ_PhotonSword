# Project Zomboid Photon Sword Mod

A Build 42 mod for [Project Zomboid](https://projectzomboid.com/) that adds photon swords to the game.
Each one is a two-handed energy blade you can find, ignite, and fight with.

This repo ([github.com/Dusteh/PZ_PhotonSword](https://github.com/Dusteh/PZ_PhotonSword)) holds the mod:

| Mod | ID | What it does |
|---|---|---|
| Photon Sword | `PhotonSword` | The sword: hilt, battery, blade, stance, deflecting gunfire, blocking photon swords, cutting. Requires [Style Framework](../style_framework) |
NPCs from Echoes of Humanity, Project A-Life and Bandits carry, light and block with photon swords, and the guard
deflects their gunfire, through Style Framework's NPC support, with no patch mod: see [Photon Sword and
NPCs](docs/NPCS.md). (The three patch mods, Photon Sword - Project A-Life, - Bandits and - Echoes of Humanity, were
folded in on 2026-11-26.)

## Goal

Add a photon sword weapon that feels distinct from vanilla melee weapons while still fitting
Zomboid's survival balance:

- **New weapon items.** A photon sword hilt and its ignited blade, defined as item scripts and
  modeled on the vanilla `Katana` (`base:longblade`, two-handed, slashing). A photon crystal
  fitted in the hilt sets the blade's color.
- **Ignite and extinguish.** A Lua-driven toggle between an inert hilt (light, harmless,
  stashable) and an ignited blade (high damage, emits light, hum and swing sounds).
- **Power source.** The blade drains a power cell or battery while ignited, so it's a
  resource to manage rather than a free win.
- **Light emission.** An ignited blade casts colored light around the player.
- **Durability.** The blade itself doesn't dull. Wear lands on the hilt or the power cell.
- **Spawning and loot.** Rare spawns added to loot distributions.
- **Assets.** 3D hilt and blade models, inventory icons, and sound effects.
- **Multiplayer safe.** Logic is split correctly across `client/`, `server/`, and `shared/`.

## Target

| | |
|---|---|
| Game version | Build 42.22 or later (`versionMin=42.22.0` in every `mod.info`) |
| Language | Lua 5.1 (Kahlua) plus PZ item/model script `.txt` files |
| Mod ID | `PhotonSword` (must match `id=` in its `mod.info`) |

## Layout

The Build 42 mod layout, using Workshop packaging. Every mod folder follows the same shape:

```
PhotonSword/
├── workshop.txt                  # Workshop page (no id= until the first upload writes one)
├── preview.png                   # Workshop thumbnail, 256x256 (tools/gen_art.py)
└── Contents/mods/PhotonSword/
    ├── common/media/anims_X/PS/  # Stance clips (the game only loads clips from common/)
    └── 42/
        ├── mod.info              # name, id, author, description, url, poster, icon
        ├── poster.png            # 256x256, and icon.png 32x32 (tools/gen_art.py)
        ├── icon.png
        └── media/
            ├── AnimSets/player/  # Stance AnimSets (tools/gen_animsets.py)
            ├── scripts/          # item_photonsword.txt, recipes_photonsword.txt, models_photonsword.txt, sounds
            ├── lua/
            │   ├── client/       # UI, context menu (ignite/extinguish), light effects
            │   ├── server/       # loot distributions, power drain authority
            │   └── shared/       # constants, item helpers used by both sides
            ├── models_X/         # 3D models (.fbx / .X)
            ├── textures/         # Item_*.png icons, model textures
            └── sound/            # hum, ignite, swing, clash
dev/PS_DevKit.lua                 # Dev kits, deployed for testing only
dev/PSA_DevKit.lua                # A-Life photon sword duel (PSDevKit.duel); inert without A-Life
dev/PSE_DevKit.lua                # Echoes of Humanity checks (PSEDevKit.spawn, duel, status, arm, strike, parryDemo)
dev/*_DevKitTest.lua              # In-game test suites (PSTest.run)
docs/NPCS.md                      # What NPCs do with photon swords, and where Style Framework does it
tools/                            # Model, sound, animation, AnimSet, and manual generators;
                                  # deprecate_old_items.sh stages the original items' final update
deploy.sh                         # Copies every mod into ~/Zomboid/mods for testing
release.sh                        # Checks every mod and builds it into releases/ for the Workshop
releases/                         # Built Workshop folders (gitignored)
```

Only each mod's `workshop.txt`, `preview.png`, and `Contents/` reach Steam (see
[Releasing](#releasing-to-the-steam-workshop)). `tools/`, `dev/`, and `docs/` stay in the repo.

For local testing, run `./deploy.sh` to copy the mod
into `~/Zomboid/mods/`.
Don't symlink it: the game breaks script paths for symlinked mods (`FileNotFoundException` on
`/home/<user>/Zomboid/mods/home/<user>/zomboid/mods/...`). Re-run the script after every change.
The game also loads mods from upload copies in `~/Zomboid/Workshop/` and from Steam
subscriptions, and with two copies of one mod id it can load the stale one. So `deploy.sh` first
deletes each mod's upload copy in `~/Zomboid/Workshop/` (refusing if its `workshop.txt` holds an item
id the repo lacks; record it with `./release.sh --sync-ids` first) and Steam's download of its
Workshop item (by the `id=` in its `workshop.txt`). Steam downloads a subscribed item again when it
updates, so unsubscribe while developing. It also warns if the game is running, since the game
reads mods only at startup.

## Current status

Status (2026-12-17): the sword, its NPC support and the twelve photon powers are built, and the in-game suites
passed on 2026-11-27 (`SFDevKit.testAll()`: 55 passed, 0 failed; see In-game tests). Since then: Force Mastery (the
mod's own skill) and Heavy Grip's gravity well (2026-12-13/14), dismemberment through Style Framework's bisection
(2026-12-13), powers aimed across floors (2026-12-15), and kill credit and shove-proof cutting (2026-12-16); each
below. Still open: Echoes of Humanity's survivor
parry is off (`PS.SURVIVOR_PARRY`), the A-Life duel test is left out of `testAll` (A-Life's NPCs don't hold their
swords in a duel, an A-Life issue), and the new Workshop items and the originals' deprecation uploads are still to
do. Prepared for multiplayer but untested.

- **Items** (`scripts/item_photonsword.txt`): `PhotonSword.PhotonSwordHilt` (inert) and
  `PhotonSword.PhotonSword` (ignited). Ignite and extinguish swap one type for the other, keeping
  condition, modData, the fitted crystal, hotbar binding, and which hands hold it. Eight
  `PhotonSword.PhotonCrystal_<Color>` items, one per palette color, are vanilla weapon parts.
- **Power**: a hilt holds a battery's charge in modData (`PS_charge`). Insert Battery and Remove
  Battery work on inert hilts only. The server drains every ignited blade a player carries (held,
  on the hotbar, or in a bag) every in-game minute and extinguishes it when empty.
- **Light**: the client places a colored `IsoLightSource` on each player holding an ignited blade.
- **Crafting** (`scripts/recipes_photonsword.txt`): Make Photon Sword Hilt (Electrical,
  Electricity 4, 25 XP) builds an empty hilt from any flashlight (`tags[base:flashlight]`, which
  also takes modded ones; vanilla's Make Improvised Flashlight makes one) with its battery
  removed (`IsEmpty`, so no charge is lost), a metal pipe, an amplifier, 2 electronics scrap, 2
  electric wire, screws, and 2 duct tape, using a screwdriver, pliers, and snips or a metal saw.
- **Loot** (`server/PhotonSword/PS_Distributions.lua`): hilts (without a battery) are ultra-rare in pawn shops
  and high-tech places: laboratories, university science storage, army electronics storage, the radio factory and
  electronics stores (`PS.HILT_LOOT`; in game: `PSTest.run("hilt loot")`). A hilt found in a freshly filled container (`OnFillContainer`, on the
  server or in single player) holds a plain crystal of a random color at the Hilt Crystal Chance
  sandbox option (25%); the rest come empty.
- **Loose crystals**, in loot and by foraging, are Artifact Parts' (its README, "Finding them").
- **Mod options** (Options > Mods > Photon Sword, `client/PhotonSword/PS_Options.lua`),
  per-player client settings:
  - Hotkeys: Ignite / Extinguish (default `Z`, the sword in your hands; it steps aside while aiming, where
    Style Framework's dodge takes Z, since 2026-11-27), Swap
    Battery (default `R`, ignored while R would reload, sharpen, or rotate a placement), Toggle
    Cutting (default `X`), and Extinguish When Holstered.
  - Visuals: blade light on/off and radius, and the ready stance's Beckon Chance (10%).
  - Sound: hum volume, and tone and pitch for the hum, swing, and hit.
  - Deflect: Show Deflect Text and Deflect Spark Sound.
  - Notifications: the low-power warning threshold.

- **Sandbox options** (`media/sandbox-options.txt`, Photon Sword page): one page in titled
  sections (Photon Sword, Cutting, Deflecting Gunfire, Blocking Photon Swords, NPCs, Photon Powers).
  Each mod puts its options on `page = PhotonSword` and registers its section with
  `PS.addSandboxSection(order, title, patterns...)`; `client/PhotonSword/PS_SandboxPage.lua`
  sorts the page and adds the titles (`Sandbox_Title_<title>`), which the new-game sandbox screen
  draws (the in-game admin window keeps the order but draws no titles). The options: battery life in in-game hours
  (default 8, 0 disables drain), a blade damage multiplier (default 1.0), Extinguish While
  Running (default on), and Hilt Crystal Chance (25%). The multiplier is
  applied to each blade as it ignites, so debug-spawned blades keep base damage. Five toggles
  control what a swing cuts through: Destroy Doors and Windows (default on), Destroy Non-Player
  Walls (default off), Destroy World Objects (default on), Destroy Player-Built Objects (default
  off), and Instant Chop / Clear Vegetation (default on), plus a Cut Effect choice (Destroy or Set
  on Fire). Deflecting gunfire has its own: Deflect Bullets (on), Deflect Chance at No Skill / Full
  Skill (10 / 80%), Deflected Bullets Hit the Shooter (on), Soak Shotgun Blasts (on), Blast Soaked at
  No Skill / Full Skill (10 / 50%), and Whole Blast Blocked at Full Skill (60%). Parrying melee
  strikes has Guard Parries Melee Strikes (on; the key is still `BlockPhotonSwords`), Block Chance at No Skill / Full Skill (30 / 90%), NPC
  Block Chance (35%), and NPC vs NPC Block Chance (20%).
- **Fighting style** (`shared/PhotonSword/PS_Style.lua`): the sword's style on Style Framework, `photonsword`
  (moved here from the old `StyleFrameworkPhotonSword` patch on 2026-11-25). An ignited sword in both hands swings
  through a chain of three cuts; with heavy attacks on (Caps Lock), each click fires the next of three heavies
  (slam, cleave, thrust) for 0.10 endurance and 0.005 fatigue. The moves are our own AnimSet nodes
  (`42/media/AnimSets/player/melee/2handed/PSStyle*.xml`, written by `tools/gen_style_animsets.py`: re-run it after
  changing its `MOVES`) naming the game's katana clips as stand-ins. Our own heavy clips
  (`tools/anim/make_style_heavy.py`) are set aside until their grip holds steady. `PhotonSword.styleTrace = true` prints each swing.
- **Cutting**: a heavy swing of an ignited blade (Style Framework's heavy attacks: Caps Lock turns them on and off)
  cuts through what stands in front (`shared/PhotonSword/PS_Cut.lua`). The swing runs the `ps:cut` effect from the
  player's client; the server (or single player) checks the blade is held and lit, and calls Style Framework's
  `SF.strikeEnvironment` with the Cut options as its rules: one door, window, wall or fence on each edge faced, then
  one object and the vegetation in the square in front. Removal is vanilla's sledgehammer code with its break
  sounds, objects it refuses are skipped, map objects follow their category's option, and anything player-built
  (`IsoThumpable`) follows Destroy Player-Built Objects. Cut Effect: Set on Fire lights the far side of an edge or
  the square in front, never the player's own. Other players' safehouses are never cut, and Style Framework's
  effects allow at most 8 per 250 ms per player. (Until 2026-11-25 cutting had its own Toggle Cutting hotkey and
  `cut` command; both are gone.) A shove never cuts (2026-12-16): the cut listens through Style Framework's
  `SF.registerSwing`, which tells shoves (Space, Push Vehicle's push) from swings; in game `PSTest` "a shove cuts
  nothing".
- **Dismemberment** (`shared/PhotonSword/PS_Style.lua`, on Style Framework's bisection, `SF.registerBisection`;
  2026-12-13): a hit of the ignited blade (at least 0.25 damage) may sever, cauterized, with an ember glow: a 55% base
  chance, scaled per move (`moveCuts`): the diagonal cuts favour an arm (x1.4), the horizontal sweep the waist (x1.5),
  the heavy cleave the waist (x2), the heavy slam the head (x1.6), and the thrust never cuts. A zombie halved at the
  waist leaves its legs to topple and may crawl on (65%); a severed head may live on, snapping, until finished. The
  chances, survival, living heads and lethal cuts on NPCs are Style Framework's sandbox options (Bisection Chance
  Multiplier, Bisected Crawler Survival Chance, Living Severed Head Chance, Allow Lethal Bisection on NPCs).
- **No blood**: `shared/PhotonSword/PS_NoBlood.lua` resets a held ignited blade's blood level to 0
  on each player update, since vanilla bloodies any weapon that hits and has no script switch.
- **Sound** (`media/scripts/sounds_photonsword.txt`): ignite, extinguish, three swing variants, two
  spark hit variants (used for zombie, door, floor, and other impacts), and a looping hum that
  plays while a blade is lit and fades out during swings (`client/PhotonSword/PS_Hum.lua`). Mod
  options set hum volume, plus tone (Smooth, Classic, Gritty) and pitch for the hum, the swing, and
  the hit. The hum is re-pitched live; swings and hits are pre-rendered at 70-130% in steps of 10,
  since the game plays them by name. The audio and the
  sound script are both generated by `tools/gen_sounds.py` (numpy + ffmpeg); edit and re-run it
  instead of editing the script by hand.
- **Models and icons** (`models_X/weapons/`, `textures/`, `scripts/models_photonsword.txt`): a hilt
  model and a hilt-plus-blade model, a blade texture per palette color, one 32x32 hilt icon
  shared by both items (so the icon doesn't change on ignite), all
  generated by `tools/gen_models.py` (numpy + Pillow; `--preview DIR` also writes OBJs for
  Blender). The meshes copy vanilla Katana's orientation and attachment points.
- **Blade color**: comes from the photon crystal fitted in the hilt (eight plain colors, and Artifact Parts' seven
  crystals with effects, which also work through the blade's hits). A
  crystal is a vanilla weapon part (`ItemType = base:weaponpart`) in its own `PartType = Crystal`
  slot, `MountOn` the hilt, so the game's own Add / Remove Weapon Upgrade menu fits and removes
  it, as it does a gun's scope, and mods that extend that menu (attachment UIs) handle crystals
  too. `PS.getCrystal` reads it with `getWeaponPart("Crystal")`; `PS.swap` moves the part between
  hilt and blade, and it sets the blade's model and light. A hilt with no crystal won't ignite
  (the Ignite option is greyed out, and the hotkey says "No crystal"), and the crystal's
  `CanDetach` (Artifact Parts' `AP.canDetach`) keeps it in a lit blade. The plain crystals carry no stat modifiers.
  NPC blades get a crystal of their color from `PS.issueNpcBlade` (`PS.fitCrystal`), which stays
  in the hilt a player takes from them; a debug-spawned blade with none glows in the default Blue.
  **Migration**: blade color used to be a per-player Blade Color mod option. Vanilla keeps the
  old option's line (`combobox|PhotonSword|bladeColor|<n>`) in `ModOptions.ini`, so
  `client/PhotonSword/PS_Migration.lua` reads it when a local character that has already lived
  (`getHoursSurvived() > 0`) loads without the `PS_crystalGiven` mark, and asks the server
  (`migrateCrystal`; directly in single player) to give one crystal of that color
  (`server/PhotonSword/PS_Migration.lua`), once per character. New characters are just marked.
  The crystal items are Artifact Parts' (`../artifact_parts`, required), under their old names
  (`PhotonSword.PhotonCrystal_<Color>`), so saves keep theirs. Adding a color means adding it there
  (`PALETTE` or `EFFECTS` in its `tools/gen_items.py`, and `AP_Crystals.lua`), then to the same in
  `gen_models.py` and to `PS.BLADE_COLORS` here.
- **Parts** (`shared/PhotonSword/PS_Parts.lua`): the hilt also takes Artifact Parts' Claw Mount,
  Quick Wrap and Weighted Cap, through the same menu, drawn with the models `tools/gen_parts.py`
  makes. They move between hilt and blade on igniting, and none goes on or comes off a lit blade.
- **Stances** (`shared/PhotonSword/PS_Style.lua`, `media/AnimSets/player/*/PS*.xml`, `common/media/anims_X/PS/`): how
  an ignited sword is held is the player's pick in Style Framework's Styles tab, per section: Resting
  (`photonsword.rest`), Sneak (`photonsword.sneak`), Walking (`photonsword.walk`), Sneak walking
  (`photonsword.sneakwalk`), Aiming (`photonsword.aim`) and Guard (`photonsword.block`). None is a default: until one
  is picked, the game's own two-handed animations play (**Stock**). Deflecting and parrying don't depend on the pose.
  `client/PhotonSword/PS_Stance.lua` adds the parry and the beckon to the ready stance while it's the aim pose shown
  (`SFAimPose`, relayed), through the mod's variables (`PSBeckon`, `PSParry`, `PSHiltBeckon`, `PSWalking`), set for
  local players every update and for remote ones every few ticks. Another mod whose own animation takes the sword
  over adds a yield (`PS.addStanceYield(fn)` in `PS_Core.lua`): while `fn(playerObj)` is true every picked pose stays
  out (`SF.addPoseBlocker`), the guard doesn't work against gunfire, and running doesn't put the blade out.
  In game: `PSTest.run("poses")`.
- **Guard** (Style Framework's Guard key, Tab by default, held): the guard is Photon Sword's block ability on Style
  Framework, **Photon Guard** (`photonsword_guard`, class `"block"`, `PS_Deflect.lua`): never in a slot or the
  Abilities lists, taken by the framework's guard for an ignited sword over its own block (`auto` 10) unless the
  player picked another block ability for the guard (Awakened's Ward, the framework's Block; `SFDevKit.guardAbility`
  for now, the Styles page next), in which case the sword neither deflects nor parries while that guard is up
  (`PS.guardPickedElse`). With Photon Guard the sword deflects as in the ready stance, and the
  character holds the guard pose picked for the sword standing or walking (the walk nodes play the block
  baked over the game's walk), without aiming. Photon Sword's
  style offers a center block (`photonsword.block`: `PSF_Block`, both hands on the hilt in front of the
  body and the blade straight up, `tools/anim/make_block.py`; nodes
  `AnimSets/player/idle/PSGuardPose.xml` and `PSGuardPoseWalk.xml` in the walk-speed folders, the walk clip
  `PS_GuardWalk` by `tools/anim/make_guard_walk.py`).
- **Ready stance** (`photonsword.aim`): aiming with it picked (standing or strafing) plays `PS_Ready`, a relaxed two-handed ready guard: a wide
  stance on bent knees, left foot forward, shoulders square; both fists on the hilt low, the pommel a few inches in front of the sword hip (the sword,
  back hand at the bottom toward the pommel, its elbow out to the side, the off, fore hand above it,
  its forearm across the stomach), the arms untwisted and clear of the body, and the blade pointing
  straight ahead, its tip toward the cursor (which the character faces while aiming), rising 45
  degrees. It breathes (the chest rises, the shoulders lift, the body settles). Now and then, standing still in it, the off hand lets go of
  the hilt, lifts ahead palm up, beckons twice, and returns (`PS_ReadyBeckon`): every 3 seconds
  in the stance, a Beckon Chance roll (10% by default; `PS_Stance.lua` sets `PSBeckon` for the clip's length; each client
  rolls for the players it animates, so in multiplayer others may see it at a different moment).
  Aiming an extinguished hilt (vanilla's one-handed aim) gets the same beckon with the free off hand
  (`PS_AimBeckon`, `PSHiltBeckon`).
  When the ready stance's guard blocks a melee strike (any melee weapon's), it parries (`PS_Parry`, 0.9 s): both
  hands sweep the sword up into a high cross-guard in front of the face, the blade across the body
  with its edge out; the blow drives the guard back toward the face and the body rocks back and sinks
  into the knees, feet planted; then the guard pushes back out and settles into the ready stance.
  Each client that shows the block (the "Blocked" text and spark) notes it (`PS.noteParry`), and
  `PS_Stance.lua` sets `PSParry` while the clip plays. An NPC whose photon sword blocks a strike
  plays the same parry, a Style Framework NPC reaction (`PS.playNpcParry`, `PS.PARRY_REACTION`): on a
  zombie body its BumpType becomes `PSParry` (the `zombie/bumped/PS_parry.xml` AnimSet), as Bandits
  plays its own NPCs' actions; Project A-Life plays it as one of its animation presets; a survivor body
  (Echoes of Humanity) would play hit reaction `PSParry` (`player/hitreaction/PS_SurvivorParry.xml`),
  which is off (`PS.SURVIVOR_PARRY`).
  Walking in it plays `PS_ReadyWalk`: vanilla's aiming walk tips the pelvis forward, which pitched
  the stance's upper body to about 20 degrees, so the walking copy leans it back by a quarter.
- **High guard** (`PS_Guard`, not played or shipped; the aim stance before `PS_Ready`, kept in `tools/anim/make_guard.py` to switch back
  to in `tools/gen_animsets.py`): a one-handed high guard: side-on, the off shoulder
  leading; the sword arm's upper arm level with the shoulders, reaching forward and out, the
  forearm carrying on forward and up from an elbow bent about 30 degrees to a fist at eye height
  ahead of the face, the palm turned out and down, and the blade held level above the shoulders,
  pointing ahead (toward the cursor, which the character faces while aiming) and across toward the
  off side. The off arm reaches ahead toward the target,
  elbow relaxed, palm up, beckoning (the fingers curl in twice, then rest open, over each
  2.6-second breath).
- **Rest stance**: not aiming, with these picked, the player holds the ignited sword in the sword
  hand only, the blade angled low (down, forward, and out from the leg) and the off hand free.
  Standing and sneaking idles (`PS_Rest`, `PS_RestSneak`) breathe like the guard, with the off
  hand relaxed at the side. Walking and sneak walking (`PS_Walk*`, `PS_WalkSneak*`) are vanilla's
  one-handed walks, the off arm swinging, with the sword wrist holding the blade low
  (`movement/PS_walk.xml`, `PS_walkSneak.xml`, `tools/gen_animsets.py`); they keep vanilla's speed
  and limp blending and footsteps. Turning in place plays vanilla's turn on the legs under the
  rest. The low crouch beside a wall or low furniture has its own clips (`PS_RestSneakLow`,
  `PS_WalkSneakLow*`), so the pose stays as you move about a room. Walking in trees keeps vanilla's.
- **Running and sprinting** (`client/PhotonSword/PS_RunExtinguish.lua`): starting to run or
  sprint with a lit photon sword extinguishes it through the toggle action, so the run plays
  vanilla's one-handed run with the hilt; when the run ends the blade relights in its color. A
  sword lit again by hand mid-run stays lit, one put away mid-run isn't relit, and an empty battery
  doesn't relight. The Extinguish While Running sandbox option (on) turns it off.
- **Sneaking** (the same file): sneaking without aiming with a lit sword puts it out the same way,
  so its glow and hum don't give the player away, and it relights when they aim or stop sneaking.
  The Extinguish While Sneaking sandbox option (on) turns it off; with it off, the lit blade sneaks
  in its sneak pose (`photonsword.sneak`). `PS.toggleTrace = true` logs each automatic toggle.
- **The Monastic Shrine in use** (`client/PhotonSword/PS_ShrineShow.lua`): blades of light ignite one by one in a circle
  round whoever is at it, with rings rising through them, and flare up when the action lands. Everyone near sees it.
- **Rituals** (`shared/PhotonSword/PS_Rituals.lua`, `scripts/entity_ps_cairn.txt`, on Style Framework's ritual core):
  - **The Meditation Cairn** is a one-tile buildable (Build menu, Miscellaneous: 5 stones and a candle; tile
    `ps_cairn_01_0` from `tools/make_cairn_pack.py`). Press E beside it, or right-click it, to pick a rite. Everyday
    rites use it up: Stillness of Mind (Force Mastery 1, a candle: stress and panic clear, and Meditate, Sense and
    Suggestion come back 20% sooner for 6 h), Breath of Endurance (1, a candle: 1% endurance a minute for 4 h), Cell
    Attunement (1, a battery: the blade drains 40% slower for 8 h), Blade Communion (2, a Photon crystal kept and a
    candle: the guard deflects 10% more for 6 h), Heightened Sense (2, a candle: Sense reaches 50% further for 6 h),
    and Inner Storm (4, a Photon crystal kept and a candle: Storm leaps to 2 more targets, 15% harder, for 4 h).
  - **The Monastic Shrine** keeps everything it did. Its window adds **Rare rites**, which never use it up: Resonant
    Focus (Force Mastery 3, a Photon crystal spent: double Force Mastery XP for 4 h), Calm of Ages (5, 3 candles: no
    stress or panic for a day, and every power comes back 15% sooner), Sanctuary of Stillness (4, 2 candles and 4
    stones: the dead keep 25 tiles off the shrine for 2 days), and Far Sense (4, a Photon crystal kept and 2 candles:
    the map within 250 tiles is known). Each rite has its own cooldown (12 h everyday, 72 h rare).
  - Sandbox options (section Rituals): RitualEnduranceRegen, RitualSanctuaryRadius, RitualSanctuaryHours,
    RitualFarSenseRadius. Prepared for multiplayer but untested.
- **Photon powers** (`shared/PhotonSword/PS_Powers.lua`, `shared/PhotonSword/PS_PowersMore.lua`,
  `shared/PhotonSword/PS_PowerMoves.lua`, `client/PhotonSword/PS_PowerShow.lua`): Style Framework abilities in their
  own group ("Photon Sword: Powers" in the Abilities picker), slotted and cast like any other, costing endurance only.
  A sword in hand isn't needed (except Blade Throw). No light or dark side. Their sandbox section is Photon Powers.
  Includes 11 Blender-authored `.x` animations (`PS_ForcePush`, `PS_ForcePull`, `PS_ForceThrow`, `PS_ForceGrip`,
  `PS_ForceMeditate`, `PS_ForceStorm`, `PS_ForceMind`, `PS_ForceSurge`, `PS_ForceLeap`, `PS_ForceChoked`,
  `PS_ForceCower`) wired via `tools/gen_power_animsets.py`. (Reflect was removed as redundant with Photon Guard.)
  - **Holos** (`scripts/item_photonsword_holos.txt`, icons from `tools/gen_art.py`): each teaches one power, read
    with the game's Read action like a recipe magazine (`LearnedRecipes = PS_Power_<Name>`, saved and synced by the
    game). Rare among Japanese weapons, antiques, electronics and junk crates, thinned by Holo Spawn Chance. Photon
    Powers: Known by Everyone (off by default) skips them.
  - **Push**: a 90 degree cone of force the way you face, 4 tiles, drawn as concentric ground-plane water ripples.
    Every zombie and NPC in it and in sight (never through a wall, never a player) is thrown 3 tiles past the reach
    and staggered (`SF.charactersInArea`, `SF.push`). Heavy: a quarter farther, a third wider, half as far again,
    everyone knocked down (`SF.knockDown`, each NPC mod's way), and closed windows smashed and closed doors battered
    in the cone. 12% endurance, 8 s.
  - **Pull**: the item under the cursor (8 tiles, in sight) flies to you as a native B42 3D item (`Render3DItem`) and
    is equipped on arrival (auto-igniting unlit charged crystal-fitted Photon Sword hilts): one on the floor (10 weight
    at most), or what a zombie or NPC holds. Against a grip it may fail: 30% plus 7% a Nimble level (heavy +20%, 95%
    at most). Taking it is Style Framework's `SF.disarm`, shared by every NPC mod (Bandits' brain forgets the weapon
    so it isn't made again). Never from a player. 8% endurance, 4 s.
  - **Blade Throw**: requires an ignited Photon Sword; unequips the sword during flight, spins the real 3D ignited
    blade out and back (`Render3DItem`), strikes the first zombie or NPC in its way for its own damage (`SF.hitNpc`),
    and re-equips on return; walls stop it. Heavy: half as hard again, through up to three. It wears as a hit would.
    10% endurance, 6 s.
  - **Grip** (channelled: Style Framework's `SF_Channels.lua`): locks onto the zombie or NPC under the cursor (with
    near-point and 65° forward-cone fallback via `PS.findGripTarget`, 12 tiles (`GripRange`), in sight), lifts and chokes them
    (`PSGripped = true` → `PS_ForceChoked` at priority 300 / condition priority 280 across player and all zombie/A-Life
    shell states) and holds them in place (`frozen`) for as long as you keep it up: 5% endurance to take hold, 6% a
    second after, 8 s at most. An NPC is choked too (4% of its health a second, `SF.damageNpc`, each mod's way, shown
    on every client); a zombie, which doesn't breathe, is only held. It ends when you use it again, move, run out of
    endurance, or it leaves your reach or sight. 15 s.
    **Heavy Grip** (since 2026-12-14) is an area: aimed at a point (no target needed), it takes every zombie and NPC
    within `GripHeavyRadius` (2 tiles, plus `GripHeavyRadiusPerLevel` 0.35 a Force Mastery level) of it, up to
    `GripHeavyMaxTargets` (6, one more every two levels), and pulls in any that wander in while it lasts (`PS.gripTargetsInArea`).
    They float, drawn inward like a black hole (smoky grey and black wisps), NPCs choked twice as hard, at 1.5 times the
    endurance a second. Let go and they slam together at the centre: knocked down, hurt by the collision (more with
    more bodies and with Force Mastery), with an implosion. A single body is thrown 3 tiles and knocked down instead.
    Zombies the slam kills count as the caster's kills, and its hits towards the sword as favourite weapon
    (`SF.killCharacter`, `SF.creditHit`, 2026-12-16).
  - **Meditate** (channelled): standing still, holds the meditation pose until the channel ends, easing stress, panic
    and unhappiness (2% of each a second) and restoring endurance (1% a second), up to 60 s. Free. A zombie or a
    fighting NPC within 5 tiles in sight won't let it begin and breaks it. 30 s.
  - **Further powers** (`shared/PhotonSword/PS_PowersMore.lua`), each from its holo, each with its sandbox options.
    Powers of the mind never touch zombies (nothing left in them), and none touch a real player.
    - **Leap**: 140 ms takeoff crouch followed by an airborne vertical jump arc (`PS_ForceLeap`) to the aim, up to 5
      tiles, over fences and low walls, never through a wall (`SF.reachPoint`). Heavy: 7.5 tiles, and whoever is
      beside you when you land is knocked down.
    - **Rush** (channelled): 0.5 s focus cast (broken by movement) with an overhead cast bar transitioning into a
      remaining-time bar and speed trails; while you move, 3 tiles a second more, never into anything; 8% endurance a
      second, 6 s at most, 0 s cooldown. Use it again to stop.
    - **Suggestion** (mind): the NPC at the cursor (with near-point and 65° forward-cone fallback via
      `PS.findTargetNpc`) is calm for 30 s (its blows do nothing; Bandits not hostile). Heavy: every NPC within 6
      tiles.
    - **Sense**: zombies and NPCs within 20 tiles outlined through walls (solid, non-blinking) for 300 s default,
      scaled by Tracking skill (matching Awakened Sense).
    - **Storm**: lightning to the zombie or NPC at the cursor, arcing to up to 4 in all (3 tiles a leap): each hurt
      (0.5, or 10% of an NPC's health), zombies staggered, NPCs stunned a second. Drawn as flickering lightning
      (`PS_Spark.png`). Heavy: harder, two more.
    - **Drain** (never a zombie): the NPC at the cursor (with `PS.findTargetNpc` fallback) loses 15% health, giving
      you 15 health (heavy 25 and 25).
    - **Fear** (mind): every NPC within 6 tiles in sight flees you for 8 s (Style Framework's `fleeing`: A-Life NPCs
      play their native `surrender` animation; EoH NPCs play `PS_ForceCower`).
  - **Growing** (`shared/PhotonSword/PS_Tracks.lua`, on Style Framework's
    [progression](../style_framework/docs/abilities.md#progression-and-enhancements)): four tracks, named as Artifact Parts' crystals are. Force (Push,
    Pull, Grip, Leap, Rush), Umbral (Meditate, Sense, Suggestion) and Storm (Storm, Drain, Fear) grow 1 to 3
    points a use; The Blade grows with each swing of an ignited sword that hits, and 2 with a Blade Throw that does.
    Only a use that affects someone or something counts (Meditate after 5 seconds of it, Rush once its casting is done).
    Points never teach a power (its holo does); they open enhancement slots at 25, 75 and 150 (The Blade at 100, 300 and 700): Steady Breath, Quick Focus and Deep Focus (a quarter less endurance, a quarter
    sooner, a quarter more) for the powers, Forked Storm (two more targets), and for the blade Through Throw (one more
    body), Steady Guard (10 points likelier to deflect a bullet) and Thrifty Cell (a quarter less battery drain). The
    player sees and equips them in the Styles tab, under Progress. Prepared for multiplayer but untested.
  - **Force Mastery** (`shared/PhotonSword/PS_Mastery.lua`, 2026-12-13): the mod's own skill, 0 to 10, in the
    Skills panel (perk `PhotonMastery`), on Style Framework's `SF.registerMastery`, as Awakened's Magick. It grows with
    each power that affects something (as much as the power gives its track) and each strike of an ignited blade
    (`MasteryXpRate`, 100%). Each level makes the powers 10% stronger (`MasteryPower`) and reach 4% farther
    (`MasteryReach`), multiplied with tracks and enhancements, and widens Heavy Grip. The level also counts as the
    blade's skill (`SF.addItemSkill`). The player can dial their own level down with Style Framework's Power Level slider
    in the ability picker. NPCs have none. `PS.masteryLevel`, `PS.mastery(character, "power"|"reach")`.
  - **Across floors** (2026-12-15, Style Framework's multi-floor aiming, `SF.MAX_FLOOR_REACH` = 3): Push, Pull and
    Grip take targets up to three floors above or below, Blade Throw flies to them, and a heavy Leap lands up to three
    floors up or down (`SF.crossFloorAim`, checked again on the server). Leap crosses roof and floor gaps and stays aloft
    over open air on its way (`SF.reachPoint`'s `gap`).
  - In game: `PSTest.run("powers")`; `PSDevKit.holos()` gives a holo of each, `PSDevKit.learnPowers()` learns them
    all, `PSDevKit.spawnNpc()` brings a friendly A-Life NPC, `PSDevKit.setup()` learns them all and lowers your
    health (for Drain), spawning an NPC if none is near. `SFDevKit.testAll()` (Style Framework's dev kit) runs these
    tests and Awakened's, then the setups. The power tests want open ground ahead, and the NPC ones the nearest
    NPC in sight (they skip, saying so, otherwise). Offline: `lua5.1 tests/offline.lua`, `tests/test_parts.lua` and `tests/test_shrine_show.lua`.
- **Deflecting bullets** (`shared/PhotonSword/PS_Deflect.lua`, `client/PhotonSword/PS_DeflectShow.lua`):
  with the guard up (the ready stance: aiming the ignited sword in both hands) and the shooter in
  front of it (within about 75 degrees either side), a bullet has a chance to be turned back on
  whoever fired it. Both bullets and shotgun blasts go by guard skill (`PS.guardSkill`): the Long
  Blade level / 10. A bullet's chance slides from 10% to 80% with it (the sandbox's Deflect Chance
  options). Nothing drains. The defender hears the blade's hit spark and sees "Deflected" (the
  Deflect Spark Sound and Show Deflect Text mod options).
  - **Guard hooks**: another mod can change what the guard is by replacing `PS.guardUp`,
    `PS.guardFacing`, `PS.guardSkill`, `PS.guardDrain`, `PS.drainGuard`, and `PS.guardPays`. A guard with a
    meter to drain (`PS.guardPays`) breaks when the meter can't pay, and the shot lands.
  - **Shotguns** (Soak options): a spread is too wide to send back, so the guard soaks part of the blast
    instead: 10% of its damage with no skill, sliding up to 50% at full skill, and at full skill
    there's also a 60% chance it takes the whole blast ("Blocked"; otherwise "Absorbed N%"). With a
    guard meter (the hooks above), it pays that share of the drain, or the guard breaks and the
    blast lands in full. Nothing goes back to
    the shooter. Vanilla's pellets each hit separately, so each is stopped with the soaked share's
    chance (the blast's damage drops by that share on average); Bandits lands a blast as one hit, so
    the hit lands and the soaked share of what each body part lost is given back.
  - **How hits arrive**: every hit comes through Style Framework's combat (`SF.addHitGuard`, its README's Combat
    section), which catches the game's own hits (players, Echoes of Humanity, Knoxbound Survivors) and the NPC mods'
    that wound players their own way (Project A-Life, Bandits). Photon Sword registers one guard, `PS.guardHit`
    (`PS_Deflect.lua`): settled with authority it calls `PS.judgeShot` or `PS.judgeBlow`; on a client's own view of
    an NPC's hit at its player, `PS.judgeLocalShot` or `PS.judgeLocalBlow`, which ask the server to settle the guard
    with a `deflect` command. A deflected bullet gives a shooting player a bullet wound (synced with `sendDamage`),
    and hits an NPC its own mod's way (`SF.hitNpc`: A-Life's own damage, Bandits' health sync). Every client is told
    to play the spark.
  - **Parrying melee strikes** (Block options): the raised guard also stops a melee weapon's strike (any melee
    weapon, a photon sword's or not, since 2026-11-27) from in front, another player's or an NPC's, by `PS.blockChance` (30% to 90% by guard skill), and
    pays `PS.guardDrain` like a deflection. It shows "Blocked" and the spark. Players' strikes on
    players are settled on the server (or in single player) from `OnWeaponHitCharacter`; NPCs'
    strikes come in through Style Framework's combat, as above. Another mod can settle
    player-on-player strikes with its own block (`PS.meleeGuardHandled`). An NPC holding a lit photon sword, on its
    feet and facing the player, blocks a player's melee strike at NPC Block Chance
    (`PS.npcBlocks`, one roll per strike, with the spark at the NPC), through the same guard: a vanilla hit
    is avoided on the attacker's client, and Project A-Life's own hit weighing asks it too. NPCs' sword
    strikes at each other are blocked the same way at NPC vs NPC Block Chance (20%), through the same guard
    (Style Framework catches them: A-Life's `HumanDamage.shielded`, Bandits' `Smack.onWorking`, EoH's `Hit`); a
    block the server settles is sent to clients as an `npcBlock` command for the spark.
  - **NPC mods**: everything particular to an NPC mod is Style Framework's (its README's Combat and NPCs sections;
    `SF_NpcEchoes.lua`, `SF_NpcALife.lua`, `SF_NpcBandits.lua`): catching hits for the guard, finding and
    identifying NPCs (EoH's bodies, which sit outside the cell's survivor list, included), telling when they fight,
    arming them, and playing their reactions. Photon Sword registers only its own rules, in
    `shared/PhotonSword/PS_NpcArms.lua`. See [Photon Sword and NPCs](docs/NPCS.md) for each NPC mod.
    Echoes of Humanity's NPCs show a block with spark and sound only: their parry, a survivor's hit reaction
    (`PS_SurvivorParry`), never showed reliably in game, so it's off (`PS.SURVIVOR_PARRY = false`). EoH's NPCs have
    a sound emitter class Lua can't call, so Photon Sword plays their block sound and hum from a world emitter at
    the NPC (`PS.soundEmitter`, `PS.playSoundAt`).
  Players usually run one NPC mod at a time. With both, a bandit's sword blocks an A-Life NPC's strike, but an
  A-Life NPC's strike at a bandit can't be blocked (A-Life hits bandits as plain zombies).
- **NPCs with photon swords**: an NPC from any of those mods with a melee weapon carries an ignited photon sword at
  **NPC Photon Sword Chance** (`PhotonSword.NpcSpawnChance`, default 2%), rolled once per NPC from its id, in a
  color from **NPC Blade Color** (`PhotonSword.NpcBladeColor`): one setting for every NPC mod, in the sandbox
  page's NPCs section. `PS_NpcArms.lua` registers it with Style Framework (`SF.addNpcWeapon`), which arms each mod's
  NPCs its own way (A-Life's loadout, Bandits' brain, a look over EoH's NPCs every 2 seconds) and passes every
  sword the mod makes through `PS.issueNpcBlade` (damage multiplier, color), and keeps both types out of A-Life's
  mod loot scan. `PS.forEachNpcHolder` finds every body holding a photon sword (through `SF.forEachBody`). NPCs
  carry it dark and light it only for a fight (`SF.npcInCombat`): `client/PhotonSword/PS_NpcBlades.lua` swaps the
  held blade's model between the hilt and the lit blade, with the ignite and extinguish sounds, putting it out 4
  seconds after the fight. The item stays the blade, so the NPC mod's AI and damage never change. The light, hum,
  and no-blood code covers lit NPC blades (`PS.forEachNpcWielder`). An NPC that dies holding one goes dark at once, model
  and all (`OnCharacterDeath`, before the corpse is made), and since the model is saved with the item, a real
  player who equips an ignited blade showing another model gets its lit one back (`PS.catchUpHeldModel`,
  `shared/PhotonSword/PS_BladeModel.lua`, on `OnEquipPrimary`). `PS_PowerDrain.lua` fits a 20-60% battery to a
  batteryless blade a player picks up.
- **NPC Faction Apply List** (`PhotonSword.NpcApplyFactions`): soft compatibility with loaded NPC mods (Echoes of
  Humanity, Project A-Life, Bandits, Knoxbound) through Style Framework's Sandbox Settings faction picker. Pick any
  discovered faction from the dropdown (or remove it from the selected list) so its members always carry an ignited
  photon sword and know 1–2 Photon Powers. To add Echoes of Humanity's special Force factions via the `+` button, use
  `echoes:jedi` (**The Jedi**) and `echoes:sith` (**The Sith**).
- **Dev kit**: see [Development notes](#development-notes).
- **Sounds**: equip and unequip intentionally use vanilla Katana sounds; blade ignite, hum, swing, hit, and deflect
  use Photon Sword's custom audio. Other constants live in `shared/PhotonSword/PS_Core.lua`.

## Flashing lights

Flashing can cause seizures, so the effects keep to
[MDN's advice](https://developer.mozilla.org/en-US/docs/Web/Accessibility/Guides/Seizure_disorders), through Style
Framework's `SF_Flash.lua` (`docs/api.md` there):

- At most one flash of light every half second, for all our mods together (the advice is three a second).
- Nothing flashes in saturated red, blinks or pulses faster than three times a second, or picks its brightness at random.
- At most five bright bands move at once.
- Options > Mods > Style Framework > **Reduce flashing** turns flashes off, as does the game's own Disable Lightning During
  Storms.

Every new effect keeps to these: ask `SF.mayFlash()` before lighting up the view.

## Built with

**Game and mod runtime**

- [Project Zomboid](https://projectzomboid.com/) Build 42: the mod targets its Lua API, events,
  timed actions (`ISBaseTimedAction`), `PZAPI.ModOptions`, sandbox options, and client/server
  commands.
- Lua 5.1 (the game's Kahlua VM) for all mod logic.
- PZ script files for items, models, and sounds, `sandbox-options.txt`, and JSON translations.
- DirectX `.x` (text) meshes and PNG textures/icons for the 3D models.
- FMOD, through the game's sound scripts: Ogg Vorbis one-shots and WAV loops.

**Asset generation** (`tools/`)

- Python 3.14 runs the generators.
- NumPy 2.3 handles mesh geometry in `gen_models.py`, and sound synthesis and FFT filtering in
  `gen_sounds.py`.
- Pillow 12.1 draws the textures and icons, and `gen_art.py` paints every mod's Workshop preview
  (256x256), mod list poster (256x256), and icon (32x32): a stylized ignited sword built from the
  hilt model's profile and paint. Photon Sword's is blue. The previews carry the mod's title.
- FFmpeg 8.0 with libvorbis encodes the Ogg sound effects.
- Blender 5.0 previews the generated meshes (`gen_models.py --preview` writes OBJs).
- `tools/anim/` authors the stance clips from vanilla's animations (NumPy; `xfile.py` reads and
  writes the text `.x` format, `animlib.py` holds the pose, IK, breath, and clip writer), and
  `tools/gen_animsets.py` writes their AnimSets. Blender renders poses (`tools/anim/render.py`).

**Development and testing**

- `luac5.1` (Lua 5.1.5) syntax-checks every Lua file; Python's `json.tool` validates the
  translations.
- The community [Unofficial PZ JavaDocs](https://demiurgequantified.github.io/ProjectZomboidJavaDocs/)
  (Build 42.20) are the reference for the Java API's classes and method names, and
  [PZwiki](https://pzwiki.net/) for `mod.info` and `workshop.txt`.
- The vanilla Lua and translations under `projectzomboid/media/lua/` are the reference for API
  usage and patterns, and for the Workshop uploader's rules (its error messages).
- rsync copies the mod into `~/Zomboid/mods` (`deploy.sh`).
- Git handles version control, with tags per release.
- [Claude Code](https://claude.com/claude-code) (Anthropic) helped write the code, assets,
  and tools.

## Stance animation tools

Clips must live under `common/`: the game skips a mod's `42/media/anims_X` entirely unless
`common/media/anims_X` exists (`ModelManager.loadHumanAnimations`). Each tool reads vanilla's clips
from the installed game (`--pz` to point elsewhere) and writes to `common/media/anims_X/PS/`.
`make_block.py` imports `xfile` and `animlib` too (with `--parry DIR` it also writes `PSF_BlockParry.x`, Forms'
block parry, kept for a guard parry of our own).

- `tools/anim/make_ready.py` builds `PS_Ready.x` from vanilla's two-handed aim (`Bob_IdleAimBat`,
  left foot forward), spreading the feet by `WIDEN`, sinking the body by `CROUCH`, and turning the
  shoulders by `TORSO_TURN` (0 now; the head turns back to face ahead). The sword hand
  holds the hilt with the rests' grip (`make_rest.py`) slid toward the pommel (`SWORD_AT`); the off
  hand's grip is its mirror image across the hilt, `SPACING` above it toward the emitter. (With the
  hands the other way round, the sword elbow can't be drawn back: the off hand would sit inside the
  belly.)
  `GRIP_TILT` lays the hilt diagonally across both palms and `OFF_ROLL` turns the off fist about the
  hilt. The sword fist sits at `FIST` from the head bone with the blade along `BLADE`, the sword palm
  turned to `SWORD_PALM`, and the elbows toward `SWORD_ELBOW` and `OFF_ELBOW`. Its arm solver
  (`solve_arm`) bends each elbow only on its hinge, as vanilla's do, so the arms don't twist (the
  generic `solve_limb` in `animlib.py` aims bones by the shortest turn and can roll the forearm
  90 degrees or more). The values were chosen together by an optimizer to keep each wrist close to
  its resting set on the forearm (vanilla's `Bob_Idle`), the arms clear of the torso, the blade
  straight ahead toward the cursor and no steeper than 45 degrees, and the pommel 2 to 4 inches (0.03 to 0.055 units) from the sword hip. It
  prints how far the feet slide and the hands slip, how far each arm clears the torso (an elbow
  tucked against the chest clips through it in game), and each wrist's twist and swing from rest
  (vanilla's idles stay within about 27 and 40 degrees) and elbow angle. It also writes
  `PS_ReadyBeckon.x`, the ready pose with the off hand lifted to beckon (`BECKON_*`: where it
  reaches, the palm turned mostly up with the elbow tucked in so the wrist keeps its resting twist,
  the finger curls, and the elbow swinging out on the way so the forearm clears the stomach), and
  `PS_ReadyWalk.x`, the pose with the spine leaned back so its lean over vanilla's aiming walk
  (`WALK_LEGS`) drops by `WALK_LEAN` (the game plays the stance's spine and above over the walk's legs).
- `tools/anim/make_parry.py` builds `PS_Parry.x` from `make_ready.py`'s pose, grips, arm IK, and
  breath, so it leaves and rejoins the ready loop exactly. `GUARD_*` and `EDGE_ROLL` place the
  cross-guard (where the sword fist sits from the head, the blade's direction, each elbow's pole),
  `RECOIL*`, `BODY_ROCK`, and `BODY_SINK` shape the impact, and `PATH_ARC` and `OFF_SWING_OUT` keep the
  off forearm clear on the sweep. It prints how closely it joins the loop, how far the feet slide and
  the hands slip, each arm's clearance from the torso, and how close the blade comes to the head.
- `tools/anim/make_aim_beckon.py` builds `PS_AimBeckon.x`: vanilla's one-handed aim
  (`Bob_IdleAim1Hand`) with the off hand doing the ready stance's beckon (`make_ready.py`'s
  `BECKON_*`), easing from vanilla's arm onto the solved one over `EASE` of the lift.
- `tools/anim/make_guard.py` builds `PS_Guard.x` from vanilla's one-handed aim (`Bob_IdleAim1Hand`,
  left foot forward), turning the shoulders by `TORSO_TURN` (the head turns back to face ahead). It
  holds the hilt with the rests' grip (`make_rest.py`), the fist at `FIST` from the head bone with
  the blade along `BLADE`, the palm turned to `SWORD_PALM`, and the elbow toward `SWORD_ELBOW`. The
  grip ties the palm to the blade, so the blade's angle is tuned with the palm to keep the wrist
  natural: with the upper arm level, the elbow open and the blade level, the palm faces out and
  down and the wrist bends about 20 degrees (palm in, 90 or more). It places the off hand along `REACH` at `REACH_FRACTION` of the arm's length (so the elbow
  bends), fingers along `OFF_FINGERS`, palm along `OFF_PALM`. The beckon curls the off hand's finger
  bone by up to `CURL_DEGREES` and lifts the wrist by `WRIST_DEGREES`, twice per loop (`BECKON` of
  the loop each). It prints each wrist's bend and elbow angle and how far the hilt clears the head;
  the arms are short (about 0.27 from shoulder to wrist), so targets sit close to the body.
- `tools/anim/make_rest.py` builds the rests the same way (`RESTS`), from vanilla's one-handed
  idles (`Bob_IdleNoAim1Hand`, `Bob_IdleSneak`), whose off arm already hangs at the side. It holds
  the hilt along vanilla's fist (`GRIP_TILT` can turn it in the palm, but past about 10 degrees it
  pokes out under the wrist in game) with the middle of the fist at `GRIP_AT` along the hilt
  (halfway; it measures where the hand's skin sits on the hilt), turns the
  wrist so the blade points `down` below level and `out` to the side, moves the hand by `shift`,
  and adds the guard's breath. The walks (`WALKS`) are vanilla's one-handed walks with the wrist
  turned on every keyframe to keep the rest's blade angle (following `WALK_SWING` of the arm's
  swing) and the hilt set in the hand. For each clip it prints the lowest blade tip (for a
  `BLADE_LENGTH` blade), the blade's closest pass to the sword leg's bones, and the wrist bend
  range (vanilla's resting bat bends about 27 degrees; the standing rest bends 40), and for each rest how far the hilt drifts from the
  hand over vanilla's turns.
- `blender -b --python tools/anim/render.py -- CLIP.x OUT --blade y` renders any clip's first
  frame to `OUT_front/side/three/quarter.png` with a stand-in blade, so a pose can be checked without
  the game. `--prop PhotonSword_Hilt.x --zoom` draws the real hilt instead, close up, to check
  that it sits in the fist. `pzanim` (pz_modtools' `.x` library, in `tools/common/`) reads and writes the text `.x`
  format; `tools/anim/animlib.py` builds on it. The tools need `numpy`.
- `tools/gen_animsets.py` rewrites the stance AnimSets from its `STANCES`, `WALKS`, and `STATES`
  tables. Re-run it after changing them.

Known gaps:

- The stances haven't been seen in-game yet. Tune the rests and walks in `tools/anim/make_rest.py`.
- Walking in trees still uses vanilla's two-handed carry. (Running and sprinting
  put the blade out, so they play vanilla's one-handed run with the hilt.)
- While turning in place the hilt drifts up to about 5 cm from the hand (the weapon bone hangs
  off the root, not the hand, and the turn moves the spine under the arm), as vanilla's bat does.
- The heavy left limp walk bends the sword wrist about 50 degrees (vanilla's limp holds the hand
  on the hip).

## Development notes

- **Deploy and dev kit.** `./deploy.sh` copies the mod into
  `~/Zomboid/mods`, plus the dev kit (`dev/PS_DevKit.lua`, outside the mod folder so it never ships;
  Photon Sword's also carries the NPC mods' kits and suites, `dev/PSA_*`, `PSB_*` and `PSE_*`, each inert without its NPC mod);
  `./deploy.sh --release` leaves the kits out. Each character gets the kit once on spawn: a charged,
  ignited photon sword in both hands, two spare batteries, and Long Blade 10 (the guard skill for
  deflecting gunfire). Change its `KIT` table to adjust it, bump `KIT.version` to give it again to
  existing characters, or run `PSDevKit.give(getPlayer())` in the debug Lua console. Single player
  only.
- **Echoes of Humanity** (`dev/PSE_DevKit.lua`): `PSEDevKit.spawn()` spawns a hostile EoH raider with a
  lit photon sword 3 tiles east of you, and `PSEDevKit.duel()` two from rival factions (Bone Orchard,
  Rangers) either side of you, to watch NPC-vs-NPC blocks. They're EoH definitions the kit registers
  (`photonsword.dev.*`, katana loadout) and spawns through EoH's own API; a refusal prints EoH's reason.
  `PSEDevKit.status()` says how often Photon Sword's guard has run (`PS.guardCalls`; 0 after a fight means
  Style Framework's combat isn't reaching it: look for `[StyleFramework]` lines in `console.txt`), and how many EoH NPCs
  are loaded and armed. `PSEDevKit.arm()` gives the nearest EoH NPC a photon sword,
  `PSEDevKit.strike()` hits it with your held weapon through the game's `Hit` (as a real hit, so the
  guard runs), and `PSEDevKit.alwaysBlock()` sets the NPC block chances to 100% until
  `PSEDevKit.clear()`.
  The parry: `PSEDevKit.parryDemo()` spawns a calm EoH civilian with a lit photon sword 2 tiles east
  (`PSEDevKit.calm()`, reused while it's loaded, since EoH has no despawn) and, every 6 s for four
  rounds, lands a photon sword strike of yours on it through `Hit` (`PSEDevKit.blockStrike`: the NPC
  faces you, block chance 100%), so the whole path runs and it blocks and parries; each round says how
  the parry ended. `PSEDevKit.parry()` plays the parry alone on the nearest EoH NPC. It plays the survivor parry
  directly, though Photon Sword's own is off (`PS.SURVIVOR_PARRY`). The outcome is
  Style Framework's report (`SF.onNpcReactionEnd`), timed in game ticks so a pause doesn't count: *played*
  (the node cleared the reaction at the clip's end, about 0.9 s in), *replaced* (another hit reaction
  took over first), or *stuck* (the backstop cleared it: the node didn't play), and whether the NPC
  reached the `hitreaction` state. The suite (`dev/PSE_DevKitTest.lua`, `PSTest.run("echoes")`)
  checks the same on that NPC, that EoH NPCs are found at all, and the multiplayer split with the
  network sides stubbed: a server leaves the parry to its clients, a client plays the reaction Style Framework
  relays.
- **A-Life duel** (`dev/PSA_DevKit.lua`): `PSDevKit.duel()` in the debug Lua console spawns two
  A-Life NPCs a few tiles either side of you, hostile to each other and neutral to you, each with
  only a lit photon sword (blue and red), so they fight at once. It uses A-Life's own spawner with
  group warfare on, and strips their guns as A-Life builds their loadout. Options:
  `PSDevKit.duel({ profileId = "...", distance = 4, mode = "hunt" })`. `PSDevKit.duelists()` lists
  them; `PSDevKit.endDuel()` removes them from A-Life's registry (as its admin squad delete does), so
  A-Life doesn't restore them, and `PSDevKit.duelActorCount()` says how many it still has.
- **In-game tests** (`dev/*_DevKitTest.lua`): `PSTest.run()` in the debug Lua console runs every
  suite for the mods that are loaded (Photon Sword, Photon Powers, A-Life, Bandits, Echoes of Humanity); `PSTest.run("powers")`
  runs only suites whose name contains the text, and `PSTest.list()` lists them. Results print to
  the console, show over the player, and go to `Zomboid/Lua/PhotonSwordTests.log`. Tests run one
  at a time on `OnTick`, so they can wait on the game (an NPC blade lighting up, a battery draining
  over an in-game minute, the A-Life duel); the whole run takes a few minutes. They spawn docile
  zombies next to you, set sandbox options, stub the guard up, and undo all of it afterwards,
  healing you if a test hurt you. Run them in a test save, standing in the open. A new mod's suite
  goes in `dev/` as another `*_DevKitTest.lua`, added to `deploy.sh`. `PSTest.run(filter, except)` leaves out
  suites whose name contains `except`; `SFDevKit.testAll()` runs `PSTest.run(nil, "duel:")`, every suite but the
  A-Life duels. Last run (2026-11-27): 55 passed, 0 failed; the skips are the survivor parry (off) and the NPC
  powers when no NPC is in sight.
- **Reference vanilla scripts.** Vanilla weapon definitions live in
  `~/.steam/steam/steamapps/common/ProjectZomboid/projectzomboid/media/scripts/generated/items/weapon.txt`.
  `item Katana` is the baseline for stats (`MinDamage`, `MaxDamage`, `MaxRange`,
  `CriticalChance`, `SwingAnim = Bat`, `TwoHandWeapon = true`, and so on).
- **Vanilla Lua.** Lives under `.../projectzomboid/media/lua/` and is the best reference for
  the event and API usage the game actually runs.
- **Debug mode.** Launch with `-debug` to spawn items, reload Lua, and read errors in the
  console (`~/Zomboid/console.txt`).
- **Common pitfalls.** The `id` in `mod.info` must match whatever references the mod. Build 42
  needs both `42/` and `common/` folders. Lua syntax errors fail silently in-game, so check
  `console.txt`.
- **Conventions** every mod here follows (check new code against them):
  - `mod.info`: `id` matches the folder; `require` and `loadModAfter` list every mod it depends on,
    in B42's form (`\ModId`, comma separated).
  - Globals: only the mod's namespace tables (`PhotonSword`, the options tables,
    and the `ISPhotonSword*` timed actions); everything else is `local`. Lua files live under a
    folder named for the mod (`client/PhotonSword/...`), so they can't shadow another mod's file of
    the same name.
  - Client, server, shared: code a dedicated server runs never requires a `client/` file or touches
    UI; files under `server/` also return early on a client; every client and server command
    checks its module, arguments, and rate.
  - Wrapping someone else's function (vanilla's, or another mod's): keep the original, call it with
    every argument (`...`), and return everything it returned (`PS.pack`, then
    `unpack(results, 1, results.n)`), so other mods wrapping the same function, and future versions
    of it, still work. Install wrappers of another mod's functions on `OnGameStart` /
    `OnServerStarted` when that mod's tables may not exist yet at load, and print one
    `[ModId] ... patched` line, or what wasn't found.
  - Translations: a literal `%` is written `%%` (the game formats every string, so `(%)` or `10% a`
    breaks it); arguments are `%1`, `%2`.
  - Sandbox options: named `<ModId>.<Option>` on the mod's own page, each with a label and tooltip,
    and enum value labels (`valueTranslation`).
  - Item scripts: every sound, model, and texture named exists (the game's, or the mod's own).
  - Ship only what's used: no unused clips, textures, or sounds, and no dev kit (`release.sh`
    refuses `*DevKit*` files).
  - Logging: `print("[ModId] ...")` for install results and real problems only, never per tick.

## Releasing to the Steam Workshop

Each mod is its own Workshop item, uploaded with the game's in-game uploader. `release.sh` builds
only what ships into `releases/` (gitignored), so the generators, dev kits, and docs never reach
Steam.

1. **Bump versions.** Raise `modversion=` in the `42/mod.info` of each mod that changed, and
   update its `workshop.txt` and `mod.info` descriptions to match. The Workshop pages carry no
   change log. Commit.
2. **Build.** Run `./release.sh` (or `./release.sh PhotonSword`). For each mod it checks what the uploader checks: a 256x256 `preview.png` of at most
   1000KB (the limits in the uploader's own error messages), `Contents/` holding only `mods/<ID>`, both `42/` and `common/`, no
   `id=0` (the uploader takes `0` for a real item id). It also checks that the description fits
   Steam's 8000 limit (counted strictly, as UTF-8 bytes with CRLF line breaks; it warns from
   7000), and the `mod.info` id, poster and
   icon, that no Python, Blender file, or dev kit is inside `Contents/`, and the syntax of every
   Lua (`luac5.1 -p`) and JSON file. It warns if the tree has uncommitted changes. If every check
   passes, it copies `workshop.txt`, `preview.png`, and `Contents/` (without `.gitkeep`) to
   `releases/<ID>/`, and from there to `~/Zomboid/Workshop/<ID>/`, the only folder the game's
   uploader lists. Set `WORKSHOP_DIR` to build elsewhere, and `UPLOAD_DIR` to copy somewhere
   other than `~/Zomboid/Workshop` (`UPLOAD_DIR=` skips the copy).
3. **Upload.** The next `./deploy.sh` deletes the copies in `~/Zomboid/Workshop/`, so upload and
   sync the ids (step 4) before deploying. Start the game with Steam running. From the main menu, choose Workshop > Create and update items, pick the mod,
   and upload. Each `workshop.txt` sets
   `visibility=private`, so new items stay hidden until you change their visibility on Steam.
4. **Record the item ids.** The first upload of a mod writes its new `id=` into the uploaded
   `workshop.txt` in `~/Zomboid/Workshop/<ID>/`. Run `./release.sh --sync-ids` to copy each new
   id into the repo (it reads `releases/` and `~/Zomboid/Workshop/`), then commit it, so later
   uploads update the same item. Until you sync, `release.sh` keeps an id in either folder that
   the repo lacks, so a rebuild doesn't create a duplicate item.
5. **Tag.** Tag the release commit (for example `git tag photonsword-v0.1.0`) and push it with
   the branch.

Upload Photon Sword before the mods that require it. After the first upload, each mod's Workshop
page can list the others as required items.

### The original items (deprecation decided 2026-11-26; uploads still to do)

Photon Sword now requires Style Framework, which would break every existing subscriber on update,
so the Style Framework version goes out as a **new item**: `PhotonSword/workshop.txt` has no `id=`,
and its first upload creates it. The four original items are frozen at their last releases and retired. Photon
Sword Forms gets no new item: it was discontinued on 2026-11-27 (it can't run beside the current Photon Sword, nor
with Senator's Martial Arms as it is), and its source left the repo (the tag keeps it). Its notice says so.

| Item | Id | Last release (tag) |
|---|---|---|
| Photon Sword | 3839907069 | `photonsword-v0.4.1` |
| Photon Sword Forms | 3839908379 | `photonswordforms-v0.1.2` |
| Photon Sword - Project A-Life | 3839909813 | `photonswordalife-v0.1.2` |
| Photon Sword - Bandits | 3839910332 | `photonswordbandits-v0.1.2` |

In order:

1. Release and upload the new Photon Sword (steps 1-4 above). Its id must be synced into the repo
   before step 2: the notices link to it.
2. Run `tools/deprecate_old_items.sh`. It rebuilds each original item from its tag under its old
   id, with `[DEPRECATED]` before its title, a notice in its mod list description, and a Workshop
   description cut to a notice (linking the new item), its heading, and its opening paragraph, in
   `~/Zomboid/Workshop/<ID>_Deprecated/`.
3. Upload each `<ID>_Deprecated` from the game's Workshop menu. Only the text changes: the mod is
   byte-for-byte its last release.
4. Run `tools/deprecate_old_items.sh --clean`. The game loads mods from `~/Zomboid/Workshop` too, so
   a staged old Photon Sword left there sits beside the new one.

Both generations have the mod id `PhotonSword`, so a player subscribed to an old item and the new one gets two mods
with one id: the notices say to unsubscribe from the old (Forms' too, as it needs the old Photon Sword).

## Resources

- [gotmayonase/pz-modding-guide](https://github.com/gotmayonase/pz-modding-guide): current
  Build 42.15+ guide covering mod structure, item scripting, Lua, multiplayer, and testing
- [FWolfe/Zomboid-Modding-Guide](https://github.com/FWolfe/Zomboid-Modding-Guide): the classic
  comprehensive guide with Lua API, events, and models (some parts predate Build 42)
- [PZwiki: Mod](https://pzwiki.net/wiki/Mod): community wiki modding pages
- [Supercraft: Build a Project Zomboid mod](https://supercraft.host/wiki/project-zomboid/build_a_project_zomboid_mod/):
  walkthrough of `mod.info`, Lua, and a sample layout
- [PZfans: Build 42 modding, what works and what's broken](https://pzfans.com/build_42_modding_what_works_what_s_broken_and_what_s_worth_it)
- [Clothing mod tutorial](https://www.gamenguides.com/how-to-create-a-clothing-mod-in-project-zomboid):
  a good worked example of wiring a 3D model (`WorldStaticModel` and model scripts)
- The Indie Stone Discord, `#mod_development` channel

## Third-party content

Thanks to The Indie Stone for creating [Project Zomboid](https://projectzomboid.com/), which made
this possible. This is an unofficial fan production for non-commercial purposes made under the
[Indie Stone Terms](https://projectzomboid.com/blog/support/terms-conditions/).

What the mods take from elsewhere, and on what terms:

| Content | Where it comes from | Terms |
|---|---|---|
| The stance, guard, parry, and block clips (`anims_X/PS/*.x`) | Authored by `tools/anim/` from vanilla's animations; each file carries vanilla's character skeleton and mesh, as the game's own clips do | The Indie Stone's Terms (2.1, 2.2): non-commercial, with the credit above |
| AnimSets, scripts, and Lua patterned on vanilla's | Project Zomboid's `media/` | The Indie Stone's Terms (2.1) |
| Sounds, models, textures, icons, and Workshop art | Generated from scratch by `tools/` | This repo's MIT License |

The tools are run, not shipped: Python, NumPy (BSD), Pillow (MIT-CMU), FFmpeg with libvorbis
(LGPL/GPL and BSD; the encoded sounds carry no license terms), and Blender (GPL; the Blender
scripts here are MIT, which is GPL-compatible, and renders are unrestricted). No mod sells
anything or asks for donations, as the Terms require.

## Tooling

`./deploy.sh`, `./release.sh` and `tools/common/check_mods.py` (checks every mod against the uploader's and loader's
rules) run on the shared tooling from [pz_modtools](../../pz_modtools), which `tools/common/` links to: edit it there,
never here.

## License

The mod in this repo and its tools are
released under the [MIT License](LICENSE). Copyright (c) 2026 Dustin Hittenmiller. The exceptions,
which aren't this repo's to license, are listed under [Third-party content](#third-party-content):
The Indie Stone's content in the animation clips (vanilla's skeleton, mesh, and the motion the
clips are built from). The discontinued Photon Sword Forms (tag `photonswordforms-v0.1.2`) adapted parts of
Senator's Martial Arms' Lua, credited in its own docs there.


## Mod Links/IDS:
- Photon Sword (3839907069): https://steamcommunity.com/sharedfiles/filedetails/?id=3839907069
- Photon Sword Forms (3839908379, discontinued): https://steamcommunity.com/sharedfiles/filedetails/?id=3839908379
- Photon Sword - Project A-Life (3839909813): https://steamcommunity.com/sharedfiles/filedetails/?id=3839909813
- Photon Sword - Bandits (3839910332): https://steamcommunity.com/sharedfiles/filedetails/?id=3839910332
