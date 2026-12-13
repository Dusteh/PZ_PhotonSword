-- The Monastic Shrine in use, on each client (Style Framework's SF.registerShrineRitual): a circle of eight blades of
-- light round the one at the shrine, igniting one after another as the action goes on and slowly turning, with calm
-- rings rising through them and a hum. When it lands the blades flare upwards and a ring rolls out; refused or
-- broken off, they go out.
local SF = require "StyleFramework/SF_Shrines"
require "StyleFramework/SF_ShrineRitual"
require "StyleFramework/SF_Glow"
require "StyleFramework/SF_Flash"
require "PhotonSword/PS_Shrine"
local PS = PhotonSword

local Show = { BLADES = 8, RADIUS = 1.15, HEIGHT = 0.62, IGNITE_MS = 260,
    ENDINGS = { done = 1300, failed = 800, cancelled = 600 } }
PS.ShrineShow = Show

local CYAN = { 0.30, 0.82, 1.0 }
local PALE = { 0.75, 0.95, 1.0 }
local RED = SF.softRed({ 1.0, 0.30, 0.24 }) -- no saturated red, nor more than three pulses a second: SF_Flash.lua
local GLOW = "media/textures/PS_Glow.png"
local HUM, IGNITE, OUT = "PhotonSwordHum_Smooth", "PhotonSwordIgnite", "PhotonSwordExtinguish"

local shows = {}

local function play(s, name)
    local emitter = s.r.character:getEmitter()
    return emitter and emitter:playSound(name) or nil
end

local function hush(s)
    local emitter = s.hum and s.r.character:getEmitter()
    if emitter then
        emitter:stopSound(s.hum)
    end
    s.hum = nil
end

function Show.start(r)
    local s = { r = r, startMs = getTimestampMs(), lit = {} }
    r.state.show = s
    shows[#shows + 1] = s
    if r.seconds > 0 then
        s.hum = play(s, HUM)
    end
end

-- Lights the blades due by now, each with the time it was lit. The last is in before the action ends.
local function ignite(s, now, upTo)
    while #s.lit < upTo do
        s.lit[#s.lit + 1] = now
        if not s.endMs then
            play(s, IGNITE)
        end
    end
end

function Show.stop(r, outcome)
    local s = r.state.show
    if not s then
        return
    end
    local now = getTimestampMs()
    s.outcome, s.endMs = outcome, now
    hush(s)
    if outcome == "done" then
        ignite(s, now, Show.BLADES)
        play(s, IGNITE)
    elseif #s.lit > 0 then
        play(s, OUT)
    end
end

function Show.tick()
    local now = getTimestampMs()
    for i = #shows, 1, -1 do
        local s = shows[i]
        if not s.endMs then
            ignite(s, now, math.min(Show.BLADES, math.floor(s.r.progress * (Show.BLADES + 0.5)) + 1))
        elseif now - s.endMs >= Show.ENDINGS[s.outcome] then
            table.remove(shows, i)
        end
    end
end

local function drawBlades(s, now, at, ended)
    local colour = s.outcome == "failed" and RED or CYAN
    local done = s.outcome == "done"
    for i, litMs in ipairs(s.lit) do
        local angle = i / Show.BLADES * 2 * math.pi + (now - s.startMs) / 3800
        local radius = Show.RADIUS * (done and 1 + 0.35 * ended or 1)
        local dx, dy = math.cos(angle) * radius, math.sin(angle) * radius
        local long = math.min(1, (now - litMs) / Show.IGNITE_MS)
        local base, alpha = 0.03, 1
        if done then
            base, long = 0.03 + 0.9 * ended, 1 + 0.9 * ended
            alpha = (1 - ended) ^ 1.3 * (SF.reducedFlashing() and 0.6 or 1)
        elseif s.endMs then
            long = long * (1 - ended)
        end
        -- One that passes behind them is hidden by them.
        if dx + dy < 0 and math.abs(dx - dy) * 0.7071 < 0.24 then
            alpha = alpha * 0.12
        end
        local x, y1 = SF.glowOffset(at, dx, dy, base)
        local _, y2 = SF.glowOffset(at, dx, dy, base + Show.HEIGHT * long)
        local flicker = 0.92 + 0.08 * math.sin(now / 160 + i * 2)
        SF.glowLine(x, y1, x, y2, 30 / at.zoom, colour, 0.6 * alpha * flicker)
        SF.glowLine(x, y1, x, y2, 11 / at.zoom, PALE, alpha)
        local glow = getTexture(GLOW)
        if glow then
            local w = 46 / at.zoom
            getRenderer():render(glow, x - w / 2, y1 - w / 4, w, w / 2, colour[1], colour[2], colour[3], 0.6 * alpha, nil)
        end
    end
end

local function draw(now)
    for _, s in ipairs(shows) do
        local c = s.r.character
        local at = SF.glowPoint(c:getX(), c:getY(), c:getZ())
        local ended = s.endMs and math.min(1, (now - s.endMs) / Show.ENDINGS[s.outcome]) or 0
        local level = math.min(1, (now - s.startMs) / 700) * (1 - ended)
        drawBlades(s, now, at, ended)
        SF.glowRing(at, Show.RADIUS, { height = 0.02, colour = CYAN, alpha = 0.7 * level, width = 22, comets = 2,
            turn = now / 700 })
        for k = 0, 2 do
            local t = ((now - s.startMs) / 2600 + k / 3) % 1
            SF.glowRing(at, 0.5 + 0.2 * math.sin(math.pi * t), { height = 0.66 * t, colour = CYAN, width = 18, body = true,
                alpha = level * 0.8 * math.sin(math.pi * t), parts = 28 })
        end
        if s.outcome == "done" then
            SF.glowRing(at, Show.RADIUS + 3.2 * (1 - (1 - ended) ^ 2), { height = 0.02, colour = CYAN, width = 34,
                alpha = 1 - ended, parts = 72 })
        end
    end
end

function Show.render()
    if #shows > 0 then
        SF.glow(draw, getTimestampMs())
    end
end

-- How many are showing, for tests.
function Show.count()
    return #shows
end

local failed = {}
local function guarded(name, fn)
    return function()
        local ok, err = pcall(fn)
        if not ok and not failed[name] then
            failed[name] = true
            print("[PhotonSword] shrine_show_failed phase=" .. name .. " err=" .. tostring(err))
        end
    end
end

SF.registerShrineRitual(PS.SHRINE_ID, { start = Show.start, stop = Show.stop })
Events.OnTick.Add(guarded("tick", Show.tick))
Events.OnPreUIDraw.Add(guarded("render", Show.render))

return Show
