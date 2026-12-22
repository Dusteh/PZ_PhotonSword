-- Offline tests of the Monastic Shrine in use (PS_ShrineShow.lua), with Style Framework's real ritual and glow code: the
-- blades of light, their sounds, and that it's all gone after. Run by itself, as offline.lua stubs PS_Core.
--
--   lua5.1 tests/test_shrine_show.lua
local here = arg[0]:match("^(.*)/tests/[^/]+$") or "."
local SFLUA = here .. "/../style_framework/StyleFramework/Contents/mods/StyleFramework/42/media/lua/"
next = nil

local fails, checks = 0, 0
local function check(ok, msg)
    checks = checks + 1
    if not ok then fails = fails + 1 print("FAIL " .. msg) end
end
local handlers, clock = {}, 1000
Events = setmetatable({}, { __index = function(t, name)
    handlers[name] = {}
    local event = { Add = function(fn) table.insert(handlers[name], fn) end }
    rawset(t, name, event)
    return event
end })
local function fire(name) for _, fn in ipairs(handlers[name] or {}) do fn() end end
function getTimestampMs() return clock end
function isClient() return false end
function isServer() return false end
function getCore() return { getZoom = function() return 1 end } end
function getCameraOffX() return 0 end
getCameraOffY = getCameraOffX
IsoUtils = { XToScreen = function(x, y) return (x - y) * 64 end, YToScreen = function(x, y, z) return (x + y) * 32 - z * 192 end }
function getTexture(path) return path end
local drawn, bad, additive = 0, 0, false
local function note(_, ...)
    drawn = drawn + 1
    for _, v in ipairs({ ... }) do if type(v) == "number" and v ~= v then bad = bad + 1 end end
    if not additive then bad = bad + 1 end
end
function getRenderer()
    return { render = note, renderPoly = note, glBlendFunc = function(_, _, to) additive = to == 1 end }
end
local SF = { _Abilities = { log = function(_, f) if f.err then check(false, tostring(f.err)) end end },
    registerEffect = function() end, getShrineForObject = function() end }
for _, name in ipairs({ "SF_Effects", "SF_Shrines" }) do package.loaded["StyleFramework/" .. name] = SF end
PhotonSword = { SHRINE_ID = "photonsword_shrine" }
package.loaded["PhotonSword/PS_Shrine"] = PhotonSword
package.loaded["StyleFramework/SF_API"] = SF
package.loaded["StyleFramework/SF_Flash"] = dofile(SFLUA .. "shared/StyleFramework/SF_Flash.lua")
package.loaded["StyleFramework/SF_ShrineRitual"] = dofile(SFLUA .. "shared/StyleFramework/SF_ShrineRitual.lua")
package.loaded["StyleFramework/SF_Glow"] = dofile(SFLUA .. "client/StyleFramework/SF_Glow.lua")
local realPrint = print
print = function(text)
    if tostring(text):find("failed") then check(false, text) end
    realPrint(text)
end
local Show = dofile(here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/client/PhotonSword/PS_ShrineShow.lua")

local played, stopped = {}, 0
local emitter = { playSound = function(_, name) played[name] = (played[name] or 0) + 1 return name end,
    stopSound = function() stopped = stopped + 1 end }
local p = { getX = function() return 5 end, getY = function() return 5 end, getZ = function() return 0 end,
    isDead = function() return false end, isLocalPlayer = function() return true end, getEmitter = function() return emitter end }
local Ritual = SF._ShrineRitual
local function pass(ms)
    for _ = 1, ms / 50 do
        clock = clock + 50
        fire("OnTick")
        fire("OnPreUIDraw")
    end
end

for _, outcome in ipairs({ "done", "failed", "cancelled" }) do
    played, stopped, drawn = {}, 0, 0
    Ritual.start(p, PhotonSword.SHRINE_ID, "recharge_cell", nil, 10)
    for i = 1, 100 do
        Ritual.progress(p, i / 100)
        pass(100)
        if i == 10 then check(played.PhotonSwordIgnite == 1, "shrine show: the first blade lights early on") end
    end
    check(played.PhotonSwordIgnite == 8 and played.PhotonSwordHum_Smooth == 1, "shrine show: all eight light by the end, and it hums")
    check(drawn > 1000 and bad == 0, "shrine show: it's drawn, as light")
    Ritual.stop(p, outcome)
    pass(300)
    check(Show.count() == 1 and stopped == 1, "shrine show: " .. outcome .. ": the hum stops and its ending shows")
    check((played.PhotonSwordExtinguish == 1) == (outcome ~= "done"), "shrine show: " .. outcome .. ": the blades go out, or flare")
    pass(1500)
    drawn = 0
    pass(100)
    check(Show.count() == 0 and drawn == 0 and not additive, "shrine show: " .. outcome .. ": then nothing's left")
end

realPrint(string.format("%d checks, %d failed", checks, fails))
os.exit(fails == 0 and 0 or 1)
