-- Photon Sword's Force-power animations: registered with Style Framework's move library so players can preview and
-- customize them in Style Framework's Chain Editor, and played automatically whenever a Photon Power is cast.
--
-- Channeled powers (Grip, Meditate) keep PSPowerCasting=true while the channel is active, holding the final pose
-- (the Force-choke hand or meditative stance) until the channel ends.
local SF = require "StyleFramework/SF_Moves"
require "StyleFramework/SF_Techniques"
require "StyleFramework/SF_Channels"
require "PhotonSword/PS_Core"
local PS = PhotonSword

PS.POWER_MOVE_GROUP = "UI_PS_MoveGroup_Powers"

PS.POWER_MOVES = {
    { id = "ps.force_push",     name = "UI_PS_Move_ForcePush",     clip = "PS_ForcePush",     ms = 750, release = 220 },
    { id = "ps.force_pull",     name = "UI_PS_Move_ForcePull",     clip = "PS_ForcePull",     ms = 750, release = 260 },
    { id = "ps.force_throw",    name = "UI_PS_Move_ForceThrow",    clip = "PS_ForceThrow",    ms = 750, release = 260 },
    { id = "ps.force_grip",     name = "UI_PS_Move_ForceGrip",     clip = "PS_ForceGrip",     ms = 850, release = 220 },
    { id = "ps.force_meditate", name = "UI_PS_Move_ForceMeditate", clip = "PS_ForceMeditate", ms = 900, release = 200 },
    { id = "ps.force_storm",    name = "UI_PS_Move_ForceStorm",    clip = "PS_ForceStorm",    ms = 750, release = 220 },
    { id = "ps.force_mind",     name = "UI_PS_Move_ForceMind",     clip = "PS_ForceMind",     ms = 700, release = 200 },
    { id = "ps.force_surge",    name = "UI_PS_Move_ForceSurge",    clip = "PS_ForceSurge",    ms = 700, release = 180 },
    { id = "ps.force_leap",     name = "UI_PS_Move_ForceLeap",     clip = "PS_ForceLeap",     ms = 600, release = 100 },
}

local byId = {}
for _, m in ipairs(PS.POWER_MOVES) do
    byId[m.id] = m
    if SF.registerMove and not (SF.getMove and SF.getMove(m.id)) then
        SF.registerMove{ id = m.id, name = m.name, group = PS.POWER_MOVE_GROUP, clip = m.clip, grip = nil }
    end
end

local activeAnims = {} -- character -> { untilMs, channelId }
local activeCount = 0
local chainIndex = {}  -- character -> { powerId -> index }
local lastReleaseMs = 0

function PS.powerReleaseAt()
    return lastReleaseMs
end

local function clearPowerAnim(character)
    if activeAnims[character] then
        activeAnims[character] = nil
        activeCount = activeCount - 1
    end
    if character and character.setVariable then
        character:setVariable("PSPower", "")
        character:setVariable("PSPowerCasting", false)
    end
end

function PS.playPowerAnim(character, powerId, defaultMoves, channelId)
    if not character or not character.setVariable then return nil end
    local moves = defaultMoves -- each power has its own gesture: the attack chain is for the sword's swings
    if type(moves) ~= "table" or #moves == 0 then return nil end
    local per = chainIndex[character]
    if not per then per = {} chainIndex[character] = per end
    local idx = (per[powerId] or 0) % #moves + 1
    per[powerId] = idx
    local ref = moves[idx]
    local move = byId[ref] or (SF.getMove and SF.getMove(ref))
    local clip = move and move.clip
    if not clip then return nil end
    local ms = (move and move.ms) or 750
    local rel = (move and move.release) or 200
    local now = getTimestampMs and getTimestampMs() or 0
    lastReleaseMs = now + rel
    character:setVariable("PSPower", clip)
    character:setVariable("PSPowerCasting", true)
    if not activeAnims[character] then activeCount = activeCount + 1 end
    activeAnims[character] = { untilMs = now + ms, channelId = channelId }
    return clip
end

if Events and Events.OnTick then
    Events.OnTick.Add(function()
        if activeCount <= 0 then return end
        local now = getTimestampMs()
        for c, state in pairs(activeAnims) do
            local dead = not c or (c.isDead and c:isDead())
            local holding = false
            if not dead and state.channelId and SF.isChanneling and SF.isChanneling(c, state.channelId) then
                holding = true
            end
            if dead or (not holding and now >= state.untilMs) then
                clearPowerAnim(c)
            end
        end
    end)
end

return PS
