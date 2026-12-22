-- Constants and item helpers shared by client and server.
-- A photon sword exists as two item types: an inert hilt and an ignited blade.
-- Igniting/extinguishing swaps one for the other, carrying condition and modData across.
-- Power is stored on the item's modData (PS_charge, 0..1); nil means no battery installed.
-- A blade glows in the color of the photon crystal fitted in its hilt. Crystals are vanilla weapon
-- parts (PartType Crystal), attached through the game's Add / Remove Weapon Upgrade menu like a
-- gun's scope, so mods that extend that menu handle them too. A hilt needs a crystal to ignite.

PhotonSword = PhotonSword or {}
local PS = PhotonSword
local SF = require "StyleFramework/SF_Guard"
local AP = require "ArtifactParts/AP_API" -- the crystals and the other parts (PS_Parts.lua)
require "StyleFramework/SF_NpcMods" -- SF.npcInCombat, SF.forEachBody, SF.stableRoll, NPC weapons and reactions

PS.HILT_TYPE = "PhotonSword.PhotonSwordHilt"
PS.BLADE_TYPE = "PhotonSword.PhotonSword"
PS.BLADE_TRACK = "photonsword_blade" -- the progression track of the blade itself (PS_Tracks.lua)
PS.BATTERY_TYPE = "Base.Battery"
-- One crystal item per palette color: PhotonSword.PhotonCrystal_<Color>, a weapon part that
-- mounts on the hilt in the CRYSTAL_PART slot.
PS.CRYSTAL_PREFIX = "PhotonSword.PhotonCrystal_"
PS.CRYSTAL_PART = "Crystal"

-- Blade palette: light color as 0..1 floats (as IsoLightSource expects), from the crystals (Artifact Parts'
-- AP_Crystals.lua, which has their items). Each name has a model (PhotonSword_Blade_<Name>) from
-- tools/gen_models.py, whose PALETTE must list the same names. The first is the default, matching
-- the blade item script; a blade with no crystal (a debug-spawned one) glows in it.
-- BLADE_COLORS are the plain crystals, the ones loot and NPCs draw from; COLORS has those with an effect too.
PS.BLADE_COLORS = { "Blue", "Green", "Red", "Purple", "Yellow", "Orange", "Cyan", "White" }
PS.COLORS = {}
for _, crystal in ipairs(AP.getCrystals()) do
    PS.COLORS[crystal.id] = { r = crystal.colour[1], g = crystal.colour[2], b = crystal.colour[3] }
end

-- Balance comes from sandbox options (media/sandbox-options.txt); these mirror their defaults
-- for when SandboxVars aren't loaded. Light radius is a client mod option (PS_Options.lua).
local DEFAULT_BATTERY_LIFE_HOURS = 8
local DEFAULT_DAMAGE_MULTIPLIER = 1.0
local DEFAULT_CRYSTAL_SPAWN_CHANCE = 25

local function sandbox()
    return SandboxVars and SandboxVars.PhotonSword or {}
end

-- Charge lost per in-game minute while ignited; 0 when drain is disabled.
function PS.getDrainPerMinute()
    local hours = sandbox().BatteryLifeHours or DEFAULT_BATTERY_LIFE_HOURS
    if hours <= 0 then return 0 end
    return 1 / (hours * 60)
end

function PS.getDamageMultiplier()
    return sandbox().DamageMultiplier or DEFAULT_DAMAGE_MULTIPLIER
end

function PS.noWornItemDamage()
    return sandbox().NoWornItemDamage == true
end

--- Syncs DamageMakeHole on an ignited blade with the NoWornItemDamage sandbox option.
function PS.applyNoWornItemDamage(blade)
    if not blade or not PS.isIgnited(blade) then return end
    if not blade.setDamageMakeHole then return end
    local wantHole = not PS.noWornItemDamage()
    if not blade.isDamageMakeHole or blade:isDamageMakeHole() ~= wantHole then
        blade:setDamageMakeHole(wantHole)
    end
end

-- Percent chance a hilt found in loot already holds a crystal of a random color (PS_Distributions.lua).
function PS.getCrystalSpawnChance()
    return sandbox().CrystalSpawnChance or DEFAULT_CRYSTAL_SPAWN_CHANCE
end

-- What a heavy swing of an ignited blade cuts through (PS_Cut.lua).
function PS.canCutDoorsAndWindows()
    return sandbox().CutDoorsAndWindows ~= false
end

function PS.canCutWalls()
    return sandbox().CutWalls == true
end

function PS.canCutVegetation()
    return sandbox().CutVegetation ~= false
end

function PS.canCutWorldObjects()
    return sandbox().CutWorldObjects ~= false
end

function PS.canCutPlayerBuilt()
    return sandbox().CutPlayerBuilt == true
end

-- Cut Effect (enum): 1 destroys targets like a sledgehammer, 2 sets them on fire.
function PS.isCutEffectFire()
    return sandbox().CutEffect == 2
end

-- Whether running or sprinting puts a lit sword out until the run ends (PS_RunExtinguish.lua).
function PS.extinguishesWhileRunning()
    return sandbox().ExtinguishWhileRunning ~= false
end

function PS.extinguishesWhileSneaking()
    return sandbox().ExtinguishWhileSneaking ~= false
end

function PS.canCutAnything()
    return PS.canCutDoorsAndWindows() or PS.canCutWalls() or PS.canCutVegetation()
        or PS.canCutWorldObjects() or PS.canCutPlayerBuilt()
end


-- Sound script names (media/scripts/sounds_photonsword.txt, audio from tools/gen_sounds.py).
PS.IGNITE_SOUND = "PhotonSwordIgnite"
PS.EXTINGUISH_SOUND = "PhotonSwordExtinguish"
-- Hum, swing, and hit come in these tones, and swings and hits at these pitches (percent); both
-- lists must match TONES and PITCHES in tools/gen_sounds.py.
PS.SOUND_TONES = { "Smooth", "Classic", "Gritty" }
PS.SOUND_PITCHES = { 70, 80, 90, 100, 110, 120, 130 }

function PS.humSound(tone)
    return "PhotonSwordHum_" .. tone
end

-- Swing and hit sounds are pre-rendered per pitch, so snap to the nearest one that exists.
local function nearestPitch(pitchPercent)
    local best = PS.SOUND_PITCHES[1]
    for _, p in ipairs(PS.SOUND_PITCHES) do
        if math.abs(p - pitchPercent) < math.abs(best - pitchPercent) then best = p end
    end
    return best
end

function PS.swingSound(tone, pitchPercent)
    return "PhotonSwordSwing_" .. tone .. "_" .. nearestPitch(pitchPercent)
end

-- The spark played when the blade strikes a zombie, a door, the floor, or anything else.
function PS.hitSound(tone, pitchPercent)
    return "PhotonSwordHit_" .. tone .. "_" .. nearestPitch(pitchPercent)
end

function PS.isIgnited(item)
    return item ~= nil and item:getFullType() == PS.BLADE_TYPE
end

function PS.isPhotonSword(item)
    return item ~= nil and (item:getFullType() == PS.HILT_TYPE or PS.isIgnited(item))
end

function PS.hasBattery(item)
    return item:getModData().PS_charge ~= nil
end

function PS.getCharge(item)
    return item:getModData().PS_charge or 0
end

function PS.setCharge(item, charge)
    if charge == nil then
        item:getModData().PS_charge = nil
    else
        item:getModData().PS_charge = math.max(0, math.min(1, charge))
    end
end

function PS.chargePercent(item)
    return math.floor(PS.getCharge(item) * 100 + 0.5)
end

-- Photon crystals: a crystal item's color, or nil for any other item.
function PS.crystalColor(item)
    if not item then return nil end
    local crystal = AP.getCrystal(item)
    return crystal and PS.COLORS[crystal.id] and crystal.id or nil
end

function PS.crystalType(color)
    local crystal = AP.getCrystal(color)
    return crystal and crystal.fullType or PS.CRYSTAL_PREFIX .. color
end

-- The color of the crystal fitted in a hilt or blade, or nil when it has none.
function PS.getCrystal(item)
    return PS.crystalColor(item:getWeaponPart(PS.CRYSTAL_PART))
end

function PS.hasCrystal(item)
    return PS.getCrystal(item) ~= nil
end

-- Fits a fresh crystal of color (a palette name) into a hilt or blade, replacing any it holds.
-- Must run with authority, before the item is sent to clients (or followed by a sync).
function PS.fitCrystal(item, color)
    if not PS.COLORS[color or ""] then return end
    local old = item:getWeaponPart(PS.CRYSTAL_PART)
    if old then item:detachWeaponPart(old) end
    item:attachWeaponPart(instanceItem(PS.crystalType(color)), true)
end

-- The palette color a blade glows in: its crystal's.
function PS.getBladeColor(item)
    return PS.getCrystal(item) or PS.BLADE_COLORS[1]
end

-- Model for a blade's color; saved with the item. The icon is the hilt's for every color.
local function applyBladeColor(blade)
    blade:setWeaponSprite("PhotonSword_Blade_" .. PS.getBladeColor(blade))
end
PS.applyBladeColor = applyBladeColor

-- Returns the photon sword the character is holding, if any.
function PS.getHeld(character)
    local item = character:getPrimaryHandItem()
    if PS.isPhotonSword(item) then return item end
    item = character:getSecondaryHandItem()
    if PS.isPhotonSword(item) then return item end
    return nil
end

-- Calls fn(key, playerObj) for every player this game knows about: online players on an MP
-- client, local (split-screen) players otherwise. Returns the set of keys visited.
function PS.forEachPlayer(fn)
    local seen = {}
    local online = isClient()
    local players = online and getOnlinePlayers() or IsoPlayer.getPlayers()
    for i = 0, players:size() - 1 do
        local playerObj = players:get(i)
        if playerObj then
            local key = online and playerObj:getOnlineID() or i
            seen[key] = true
            fn(key, playerObj)
        end
    end
    return seen
end

-- Whether playerObj holds an ignited, working sword in the main hand (the off hand empty or on it too), free to
-- stand with it. It rests in its rest pose's grip (one hand by default) and Style Framework moves it to aim or guard.
function PS.holdsIgnited(playerObj)
    local item = playerObj:getPrimaryHandItem()
    local off = playerObj:getSecondaryHandItem()
    return PS.isIgnited(item) and item:getCondition() > 0 and (off == item or off == nil)
        and not playerObj:isDead() and not playerObj:getVehicle() and not playerObj:isSitOnGround()
        and not playerObj:isClimbingRope()
end

-- Whether playerObj holds the ready stance: aiming, or holding Style Framework's Guard key (SF_Guard.lua), and not
-- running, sneaking, shoving, aiming at the floor, or busy with an action.
function PS.readyStance(playerObj)
    return (playerObj:isAiming() or SF.isGuarding(playerObj)) and not playerObj:isRunning()
        and not playerObj:isSprinting()
        and not playerObj:isSneaking() and not playerObj:isDoShove() and not playerObj:isAimAtFloor()
        and not playerObj:getVariableBoolean("PerformingAction")
end

-- A function's results, kept with their count (nils too), for a wrapper that runs code after the
-- function it wraps and returns everything it did: unpack(results, 1, results.n).
function PS.pack(...)
    return { n = select("#", ...), ... }
end

-- A titled section of the Photon Sword sandbox page: Style Framework's sandbox sections (SF.addSandboxSection),
-- from client Lua.
function PS.addSandboxSection(order, title, ...)
    if isServer() then return false end
    local Sections = require "StyleFramework/SF_SandboxSections"
    return Sections.addSandboxSection(order, title, ...)
end

-- Sound at a character. The game's own emitter classes (zombie.*) are exposed to Lua, but an NPC mod may give its
-- bodies an emitter class of its own that isn't (Echoes of Humanity's EchoesOfHumanityNpcSoundEmitter: any call on
-- it fails). PS.soundEmitter(character) returns the character's emitter when Lua can drive it; otherwise it borrows
-- a free world emitter at the character (borrowed = true), which the caller moves along (emitter:setPos) and hands
-- back with PS.releaseEmitter. The class is read from the emitter's name, so nothing is called on it to find out.
function PS.soundEmitter(character)
    local own = character:getEmitter()
    if own and tostring(own):sub(1, 7) == "zombie." then return own, false end
    local world = getWorld()
    local emitter = world and world:getFreeEmitter(character:getX(), character:getY(), character:getZ())
    if not emitter then return nil, false end
    world:takeOwnershipOfEmitter(emitter)
    return emitter, true
end

function PS.releaseEmitter(emitter)
    local world = getWorld()
    if world and emitter then world:returnOwnershipOfEmitter(emitter) end
end

-- A one-shot sound at character.
function PS.playSoundAt(character, sound)
    if not character then return nil end
    local own = character.getEmitter and character:getEmitter()
    if own and (type(own) == "table" or tostring(own):sub(1, 7) == "zombie.") then
        return own:playSound(sound)
    end
    local world = getWorld and getWorld()
    local emitter = world and world:getFreeEmitter(character:getX(), character:getY(), character:getZ())
    return emitter and emitter:playSound(sound)
end

function PS.stopSoundAt(character, soundId, soundName)
    if not character then return end
    local own = character.getEmitter and character:getEmitter()
    if not own then return end
    if soundId and own.stopSound then
        pcall(own.stopSound, own, soundId)
    elseif soundName and own.stopSoundByName then
        pcall(own.stopSoundByName, own, soundName)
    end
end

-- Parries: when a character last blocked a photon sword's strike, so its parry plays while it's
-- fresh. A player's guard is noted on each client that shows the block (PS_DeflectShow.lua) and
-- read by the stance (PS_Stance.lua); an NPC's where its block is decided (PS.playNpcParry, PS_Deflect.lua).
PS.parries = PS.parries or setmetatable({}, { __mode = "k" })

function PS.noteParry(playerObj)
    PS.parries[playerObj] = getTimestampMs()
end

-- Whether playerObj blocked a photon sword's strike in the last ms milliseconds.
function PS.parrying(playerObj, ms)
    local at = PS.parries[playerObj]
    return at ~= nil and getTimestampMs() - at < ms
end

-- The stance (client/PhotonSword/PS_Stance.lua): how a character holds an ignited sword. Another
-- mod whose own animation takes the sword over (a block, a weapon art's stance) adds a yield:
-- while fn(playerObj) returns true, the stance stays out of that player's animation, the ready
-- stance doesn't guard (PS_Deflect.lua), and running doesn't put the blade out (PS_RunExtinguish.lua).
PS.stanceYields = PS.stanceYields or {}

function PS.addStanceYield(fn)
    table.insert(PS.stanceYields, fn)
end

function PS.yieldsStance(playerObj)
    for _, fn in ipairs(PS.stanceYields) do
        if fn(playerObj) then return true end
    end
    return false
end

-- Highest-charge battery in the character's inventory holding more than minCharge.
function PS.findBestBattery(character, minCharge)
    local batteries = character:getInventory():getAllTypeRecurse(PS.BATTERY_TYPE)
    local best = nil
    local bestCharge = minCharge or 0
    for i = 0, batteries:size() - 1 do
        local battery = batteries:get(i)
        if battery:getCurrentUsesFloat() > bestCharge then
            best = battery
            bestCharge = battery:getCurrentUsesFloat()
        end
    end
    return best
end

-- Replaces a hilt with its blade (or vice versa) in whatever container holds it (the main
-- inventory or a bag), keeping it in the same hands. Must run with authority: a timed action's
-- complete() or server code. The crystal and the other parts move across with the condition and modData.
function PS.swap(character, item, ignite)
    if not PS.isPhotonSword(item) then return nil end
    local inv = item:getContainer() or character:getInventory()
    local newItem = instanceItem(ignite and PS.BLADE_TYPE or PS.HILT_TYPE)
    if not newItem then return nil end

    -- Weapons save their own damage, so scale the fresh blade rather than the item script.
    if ignite then
        local mult = PS.getDamageMultiplier()
        newItem:setMinDamage(newItem:getMinDamage() * mult)
        newItem:setMaxDamage(newItem:getMaxDamage() * mult)
        PS.applyNoWornItemDamage(newItem)
    end
    newItem:setCondition(item:getCondition())
    newItem:copyModData(item:getModData())
    if item.getTooltip and newItem.setTooltip and item:getTooltip() then
        newItem:setTooltip(item:getTooltip())
    end
    AP.moveParts(item, newItem)
    AP.applyWeapon(newItem)
    newItem:setFavorite(item:isFavorite())
    if ignite then
        applyBladeColor(newItem)
    end
    -- Keep the hotbar binding. Hilt and blade share an AttachmentType so they fit the same slots.
    newItem:setAttachedSlot(item:getAttachedSlot())
    newItem:setAttachedSlotType(item:getAttachedSlotType())
    newItem:setAttachedToModel(item:getAttachedToModel())

    local wasHeld = character:getPrimaryHandItem() == item or character:getSecondaryHandItem() == item
    if wasHeld then
        character:removeFromHands(item)
    end

    inv:Remove(item)
    sendRemoveItemFromContainer(inv, item)
    inv:AddItem(newItem)
    sendAddItemToContainer(inv, newItem)
    syncItemFields(character, newItem)

    if wasHeld then
        character:setPrimaryHandItem(newItem)
        if newItem:isTwoHandWeapon() then
            character:setSecondaryHandItem(newItem)
        end
        sendEquip(character)
    end
    if ignite and PS.onFirstIgnite then
        PS.onFirstIgnite(character)
    end
    return newItem
end

-- NPCs from other mods (Echoes of Humanity, Project A-Life, Bandits) come through Style Framework's NPC layer
-- (StyleFramework/SF_Npcs.lua): it finds them, tells when they fight, arms them with the photon sword at the NPC
-- Photon Sword Chance (PS_NpcArms.lua), and plays their parries their own mod's way.

-- A stable roll in [0, 100) from a string (SF.stableRoll), the same on every machine and every time.
function PS.stableRoll(key)
    return SF.stableRoll(key)
end

-- An NPC's blade color from the NPC Blade Color sandbox option: 1 is Random (stable per NPC), 2 and up pick
-- PS.BLADE_COLORS in order.
function PS.npcBladeColor(key, choice)
    local fixed = PS.BLADE_COLORS[(tonumber(choice) or 1) - 1]
    if fixed then return fixed end
    return PS.BLADE_COLORS[math.floor(PS.stableRoll(tostring(key) .. ":color")) % #PS.BLADE_COLORS + 1]
end

-- Readies a fresh blade an NPC holds, swings, or drops, as igniting readies a player's: the
-- damage multiplier, and a crystal of its color, which stays in the hilt it leaves. No battery: one is fitted when a
-- player picks it up
-- (PS_PowerDrain.lua). Calling it again on the same blade does nothing.
function PS.issueNpcBlade(blade, color)
    if not PS.isIgnited(blade) then return blade end
    local data = blade:getModData()
    if data.PS_npcIssued then return blade end
    data.PS_npcIssued = true
    local mult = PS.getDamageMultiplier()
    blade:setMinDamage(blade:getMinDamage() * mult)
    blade:setMaxDamage(blade:getMaxDamage() * mult)
    PS.applyNoWornItemDamage(blade)
    PS.fitCrystal(blade, color)
    applyBladeColor(blade)
    return blade
end

-- NPCs hold their sword dark (the hilt's model) and light it only for a fight: client/PhotonSword/
-- PS_NpcBlades.lua lights it while PS.npcInCombat(zombie) and puts it out once the fight is over.
-- The item stays the blade throughout, so the NPC mod's own AI never sees its weapon change.
-- PS.npcLit[zombie] is true while lit, on each client (the server never lights one).
PS.npcLit = PS.npcLit or setmetatable({}, { __mode = "k" })

-- Whether an NPC is fighting, or closing in on a fight: attacking now, or its mod's own signs (SF.npcInCombat).
function PS.npcInCombat(zombie)
    return SF.npcInCombat(zombie)
end

function PS.isNpcLit(zombie)
    return PS.npcLit[zombie] == true
end

-- Whether character is an NPC's body: a zombie (Bandits, Project A-Life) or a survivor (Echoes of
-- Humanity).
function PS.isNpcBody(character)
    return character ~= nil and (instanceof(character, "IsoZombie") or instanceof(character, "IsoSurvivor"))
end

-- Calls fn(zombie, zombie) for every body in the loaded cell holding a photon sword, lit or not (SF.forEachBody:
-- zombies, survivors, and the bodies an NPC mod keeps out of the cell's lists). Rescanned at most every NPC_SCAN_MS,
-- and only while an NPC mod Style Framework knows is loaded (SF.npcModsPresent): without one, nothing arms NPCs, so
-- the zombie list isn't walked for nothing.
local NPC_SCAN_MS = 500
local npcHolders, npcScannedMs = {}, 0
local npcSeen = {}

local function consider(npc)
    if npc and not npcSeen[npc] and PS.isIgnited(npc:getPrimaryHandItem()) then
        npcSeen[npc] = true
        npcHolders[#npcHolders + 1] = npc
    end
end

local function holdsIgnited(body)
    return PS.isIgnited(body:getPrimaryHandItem())
end

local function refreshNpcHolders()
    local now = getTimestampMs()
    if now - npcScannedMs < NPC_SCAN_MS then return end
    npcScannedMs = now
    npcHolders, npcSeen = {}, {}
    if not getCell() or not SF.npcModsPresent() then return end
    SF.forEachBody(consider, holdsIgnited)
end

-- Calls fn for each held, lit-or-not NPC sword; with litOnly, only for NPCs whose sword is lit.
local function forEachNpc(fn, litOnly)
    refreshNpcHolders()
    local seen = {}
    for _, zombie in ipairs(npcHolders) do
        if not zombie:isDead() and PS.isIgnited(zombie:getPrimaryHandItem())
                and (not litOnly or PS.isNpcLit(zombie)) then
            seen[zombie] = true
            fn(zombie, zombie)
        end
    end
    return seen
end

function PS.forEachNpcHolder(fn)
    return forEachNpc(fn, false)
end

-- Calls fn(zombie, zombie) for every NPC whose sword is lit (client effects: light, hum, no blood).
function PS.forEachNpcWielder(fn)
    return forEachNpc(fn, true)
end

-- PS.forEachPlayer, then PS.forEachNpcWielder; returns every key visited.
function PS.forEachWielder(fn)
    local seen = PS.forEachPlayer(fn)
    for key in pairs(PS.forEachNpcWielder(fn)) do
        seen[key] = true
    end
    return seen
end
