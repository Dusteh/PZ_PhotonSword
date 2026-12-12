require "PhotonSword/PS_Core"

-- NPCs (Echoes of Humanity, Project A-Life, Bandits) light their photon sword only for a fight.
-- An NPC holding one carries it dark, showing the hilt's model; it ignites, with the ignite sound,
-- as soon as PS.npcInCombat (Style Framework's SF.npcInCombat) says the NPC is fighting or closing in, and goes out,
-- with the
-- extinguish sound, once CALM_MS passes without a fight. Only the model changes: the item stays the
-- blade, so the NPC mod's AI and damage are untouched. Each client runs this for the NPCs it draws,
-- from what it sees; PS.npcLit then gates the light, hum, and no-blood code (PS.forEachNpcWielder).

local PS = PhotonSword

local UPDATE_MS = 100
local CALM_MS = 4000
local HILT_MODEL = "PhotonSword_Hilt"

local lastFightMs = setmetatable({}, { __mode = "k" }) -- [zombie] = when it last fought
local updatedMs = 0

local function bladeModel(blade)
    return "PhotonSword_Blade_" .. PS.getBladeColor(blade)
end

-- Shows the lit blade or the hilt on the NPC's held sword. Bandits makes a fresh item whenever a
-- bandit draws, so this also catches up a new item to the NPC's state.
local function showModel(zombie, blade, lit)
    local model = lit and bladeModel(blade) or HILT_MODEL
    if blade:getWeaponSprite() ~= model then
        blade:setWeaponSprite(model)
        zombie:resetEquippedHandsModels()
    end
end

-- An NPC that died holding its sword: dark on the corpse too. The model only, no hands reset on a dying body: the
-- corpse takes its weapon's model when it's made, after the death animation. Whoever equips the blade after gets
-- the lit model back (PS.catchUpHeldModel, shared/PhotonSword/PS_BladeModel.lua).
local function darkOnDeath(zombie)
    lastFightMs[zombie] = nil
    PS.npcLit[zombie] = nil
    local blade = zombie:getPrimaryHandItem()
    if blade and PS.isIgnited(blade) and blade:getWeaponSprite() ~= HILT_MODEL then
        blade:setWeaponSprite(HILT_MODEL)
    end
end

local function updateNpc(zombie)
    local blade = zombie:getPrimaryHandItem()
    local now = getTimestampMs()
    local known = lastFightMs[zombie] ~= nil
    if PS.npcInCombat(zombie) then
        lastFightMs[zombie] = now
        if not PS.isNpcLit(zombie) then
            PS.npcLit[zombie] = true
            zombie:playSound(PS.IGNITE_SOUND)
        end
    elseif not known then
        -- First seen out of a fight: dark, without a sound.
        lastFightMs[zombie] = now - CALM_MS
        PS.npcLit[zombie] = nil
    elseif PS.isNpcLit(zombie) and now - lastFightMs[zombie] >= CALM_MS then
        PS.npcLit[zombie] = nil
        zombie:playSound(PS.EXTINGUISH_SOUND)
    end
    showModel(zombie, blade, PS.isNpcLit(zombie))
end

local function onTick()
    local now = getTimestampMs()
    if now - updatedMs < UPDATE_MS then return end
    updatedMs = now
    local seen = PS.forEachNpcHolder(updateNpc)
    -- An NPC that put its sword away, died, or left the cell starts dark next time.
    for zombie in pairs(lastFightMs) do
        if not seen[zombie] then
            if zombie:isDead() then
                darkOnDeath(zombie)
            else
                lastFightMs[zombie] = nil
                PS.npcLit[zombie] = nil
                -- Missed by one scan but still holding its sword: dark, so the model must say so too (it was left lit).
                local blade = zombie:getPrimaryHandItem()
                if blade and PS.isIgnited(blade) then showModel(zombie, blade, false) end
            end
        end
    end
end

-- At once on death (before the corpse is made), for an NPC this has been drawing; the tick above catches any missed.
local function onCharacterDeath(character)
    if character and lastFightMs[character] ~= nil then darkOnDeath(character) end
end

Events.OnTick.Add(onTick)
if Events.OnCharacterDeath then Events.OnCharacterDeath.Add(onCharacterDeath) end
