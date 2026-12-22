-- Cutting: a heavy swing of an ignited blade (Style Framework's heavy attacks, Caps Lock by default) cuts through what
-- stands in front of the player. The breaking is Style Framework's (SF.strikeEnvironment: the game's own
-- sledgehammer code, never inside a safehouse the player doesn't belong to), with this mod's Cut sandbox options as
-- its rules:
--  * map doors and windows, map walls, and map furniture/fences each have an option;
--  * anything a player built follows Destroy Player-Built Objects;
--  * trees, bushes and tall grass follow Clear Vegetation;
--  * Cut Effect picks destroyed outright, or set on fire beyond the edge (never on the player's own square).
-- The swing runs the "ps:cut" effect from the player's client; the server (or single player) checks the blade and
-- cuts. Prepared for multiplayer but untested.
require "PhotonSword/PS_Core"
local SF = require "StyleFramework/SF_Environment"
require "StyleFramework/SF_Attacks"

local PS = PhotonSword
PS.trace = PS.trace or false -- prints each cut (see PS_Shrine.lua)

PS.CUT_EFFECT = "ps:cut"

local function rules(blade)
    return { doorsAndWindows = PS.canCutDoorsAndWindows(), walls = PS.canCutWalls(),
        worldObjects = PS.canCutWorldObjects(), playerBuilt = PS.canCutPlayerBuilt(),
        vegetation = PS.canCutVegetation(), fire = PS.isCutEffectFire(), tool = blade }
end

SF.registerEffect(PS.CUT_EFFECT, {
    range = 2,
    server = function(caster, _, _, data)
        local blade = caster and PS.getHeld(caster)
        if not blade or not PS.isIgnited(blade) or caster:isDead() or not PS.canCutAnything() then
            return false
        end
        local square = caster:getCurrentSquare()
        if not square then
            return false
        end
        local struck = SF.strikeEnvironment(caster, square, tonumber(data.dx) or 0, tonumber(data.dy) or 0,
            rules(blade))
        if PS.trace then print("[PhotonSword] cut struck=" .. tostring(struck)) end
        return struck > 0
    end,
    show = function() end,
})

-- Whether a swing of weapon by character cuts: a local player's ignited blade, with heavy attacks on.
function PS.swingCuts(character, weapon)
    return character ~= nil and instanceof(character, "IsoPlayer") and character:isLocalPlayer()
        and PS.isIgnited(weapon) and PS.canCutAnything() and SF.isHeavyMode(character)
end

-- A heavy swing cuts; a shove (the shove key, or a mod shoving, as Push Vehicle does) never does. Style Framework tells
-- each swing once the game has said what it was (the client: only local players' swings are told).
function PS.onSwing(character, weapon, kind)
    if kind == "shove" or not PS.swingCuts(character, weapon) then
        return
    end
    local dir = character:getDir()
    SF.runEffect(character, PS.CUT_EFFECT, nil, { dx = dir:dx(), dy = dir:dy() })
end

if not isServer() then
    SF.registerSwing("photonsword_cut", PS.onSwing)
end

return PS
