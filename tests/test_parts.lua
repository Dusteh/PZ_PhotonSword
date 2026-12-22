-- Offline tests of the sword's parts (PS_Parts.lua) with the real PS_Core and Artifact Parts: what the hilt takes, and
-- that everything fitted survives igniting. Run by itself, as offline.lua stubs PS_Core.
--
--   lua5.1 tests/test_parts.lua
local here = arg[0]:match("^(.*)/tests/[^/]+$") or "."
local media = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/"
package.path = media .. "lua/shared/?.lua;" .. here .. "/../artifact_parts/ArtifactParts/Contents/mods/ArtifactParts/42/media/lua/shared/?.lua;"
    .. package.path
next = nil

local fails, checks = 0, 0
local function check(ok, msg)
    checks = checks + 1
    if not ok then fails = fails + 1 print("FAIL " .. msg) end
end
Events = setmetatable({}, { __index = function(t, name)
    local event = { Add = function() end }
    rawset(t, name, event)
    return event
end })
local any = setmetatable({}, { __index = function() return function() end end })
package.preload["StyleFramework/SF_Guard"] = function() return any end
package.preload["StyleFramework/SF_Flash"] = function() return any end
package.preload["StyleFramework/SF_NpcMods"] = function() return any end
for _, name in ipairs({ "SF_Layers", "SF_Effects", "SF_Powers", "SF_Npcs" }) do
    package.preload["StyleFramework/" .. name] = function() return any end
end
sendRemoveItemFromContainer, sendAddItemToContainer, syncItemFields, sendEquip = function() end, function() end, function() end, function() end

local AP
local container = { Remove = function() end, AddItem = function() end }
function instanceItem(fullType)
    local item = { parts = {}, md = {}, speed = 1.0, push = 0.5, door = 10 }
    local part = AP and AP.getPart(fullType)
    item.slot = part and AP.SLOTS[part.slot]
    function item:getFullType() return fullType end
    function item:getModData() return self.md end
    function item:copyModData(md) self.md = md end
    function item:getContainer() return container end
    function item:getWeaponPart(slot) return self.parts[slot] end
    function item:attachWeaponPart(p) self.parts[p.slot] = p end
    function item:detachWeaponPart(p) self.parts[p.slot] = nil end
    function item:getBaseSpeed() return self.speed end
    function item:setBaseSpeed(v) self.speed = v end
    function item:getPushBackMod() return self.push end
    function item:setPushBackMod(v) self.push = v end
    function item:getDoorDamage() return self.door end
    function item:setDoorDamage(v) self.door = v end
    function item:setWeaponSprite(s) self.sprite = s end
    return setmetatable(item, { __index = function(_, key)
        return key:find("^[gs]et") and key ~= "getTooltip" and function() return 1 end or key:find("^is") and function() return false end or nil
    end })
end

AP = require "ArtifactParts/AP_API"
require "PhotonSword/PS_Parts"
local PS = PhotonSword
local hilt = instanceItem(PS.HILT_TYPE)
for _, fullType in ipairs({ AP.CLAW, AP.QUICK_WRAP, AP.WEIGHTED, PS.crystalType("Green") }) do
    local part = instanceItem(fullType)
    check(AP.canAttach(nil, hilt, part), fullType .. " fits the hilt")
    hilt:attachWeaponPart(part)
end
check(PS.getCrystal(hilt) == "Green" and PS.COLORS.Green.g == 1.0, "the crystal's color is the sword's")

local player = { getPrimaryHandItem = function() end, getSecondaryHandItem = function() end }
local blade = PS.swap(player, hilt, true)
check(blade and blade.sprite == "PhotonSword_Blade_Green", "ignites in the crystal's color")
do -- An effect crystal: its own blade, and its effect on a lit one
    local other = instanceItem(PS.HILT_TYPE)
    PS.fitCrystal(other, "Umbral")
    local lit = PS.swap(player, other, true)
    check(lit.sprite == "PhotonSword_Blade_Umbral" and AP.crystalEffect(lit).id == "umbral", "an effect crystal has its own blade, and works through it")
end
check(AP.fitted(blade, "top") and AP.fitted(blade, "body") and AP.fitted(blade, "bottom") and AP.fitted(blade, "crystal")
    and not AP.fitted(hilt, "top"), "every part moves to the blade")
check(math.abs(blade.speed - 1.08) < 1e-6 and blade.door == 15, "and counts on it")
check(not AP.canDetach(nil, blade, AP.fitted(blade, "top")) and not AP.canAttach(nil, blade, instanceItem(AP.CLAW)), "a lit blade is closed")
local dark = PS.swap(player, blade, false)
check(AP.fitted(dark, "top") and PS.getCrystal(dark) == "Green" and AP.canDetach(nil, dark, AP.fitted(dark, "top")),
    "extinguished, they're on the hilt and come off again")

local function read(path)
    local f = io.open(media .. path)
    local s = f and f:read("*a") or ""
    if f then f:close() end
    return s
end
local models = read("scripts/models_photonsword_parts.txt")
for part, model in pairs(PS.PART_MODELS) do
    local name = model:match("%.(.+)$")
    check(models:find("model " .. name .. "\n", 1, true) and #read("models_X/weapons/" .. name .. ".x") > 0
        and #read("textures/weapons/" .. name .. ".png") > 0, part .. ": its model is there")
end
local _, attached = read("scripts/models_photonsword.txt"):gsub("attachment artifact_parts", "")
check(attached == 1 + #AP.getCrystals(), "the hilt and every blade have the parts' attachment")

-- NoWornItemDamage sandbox option (default false): toggles DamageMakeHole on ignited blades.
do
    local prevVars = SandboxVars
    SandboxVars = { PhotonSword = {} }
    local mockBlade = {
        getFullType = function() return PS.BLADE_TYPE end,
        hole = true,
        isDamageMakeHole = function(self) return self.hole end,
        setDamageMakeHole = function(self, v) self.hole = v end,
    }
    check(PS.noWornItemDamage() == false, "noWornItemDamage: off by default")
    PS.applyNoWornItemDamage(mockBlade)
    check(mockBlade.hole == true, "noWornItemDamage: keeps DamageMakeHole when off")
    SandboxVars.PhotonSword.NoWornItemDamage = true
    check(PS.noWornItemDamage() == true, "noWornItemDamage: reads true from SandboxVars")
    PS.applyNoWornItemDamage(mockBlade)
    check(mockBlade.hole == false, "noWornItemDamage: disables DamageMakeHole when on")
    SandboxVars.PhotonSword.NoWornItemDamage = false
    PS.applyNoWornItemDamage(mockBlade)
    check(mockBlade.hole == true, "noWornItemDamage: re-enables DamageMakeHole when turned off")
    SandboxVars = prevVars
end

-- An ignited photon sword is a plasma blade, not steel: it must not declare Sharpness in its item script.
check(not read("scripts/item_photonsword.txt"):find("Sharpness%s*="),
    "item_photonsword.txt does not declare Sharpness")

print(checks .. " checks, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
