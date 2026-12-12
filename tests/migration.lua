-- Offline tests of the crystal migration's server half (server/PhotonSword/PS_Migration.lua), with the game stubbed.
-- Run from tests/offline.lua: dofile(...)(check, here). Covers: a character older than crystals gets one crystal of
-- its old color, once; a character made after crystals is refused and marked, from either path; the era is kept
-- once; unknown colors fall back to the first.

return function(check, here)
    local was = { Events = Events, ModData = ModData, getGameTime = getGameTime, instanceItem = instanceItem,
        sendAddItemToContainer = sendAddItemToContainer, print = print }
    local world, store, handlers, lines, sent = 100, {}, {}, {}, {}
    local function event(name)
        return { Add = function(fn) handlers[name] = fn end }
    end
    Events = { OnClientCommand = event("OnClientCommand"), OnInitGlobalModData = event("OnInitGlobalModData") }
    ModData = { getOrCreate = function(key) store[key] = store[key] or {} return store[key] end }
    getGameTime = function() return { getWorldAgeHours = function() return world end } end
    instanceItem = function(fullType) return { fullType = fullType } end
    sendAddItemToContainer = function(_, item) sent[#sent + 1] = item.fullType end
    print = function(s) lines[#lines + 1] = tostring(s) end

    package.path = here .. "/PhotonSword/Contents/mods/PhotonSwordSF/42/media/lua/server/?.lua;" .. package.path
    package.loaded["PhotonSword/PS_Migration"] = nil
    require "PhotonSword/PS_Migration"
    local PS = PhotonSword
    -- PS_Core is a stub in the offline suite: its colors, as far as the migration uses them.
    local core = { COLORS = PS.COLORS, BLADE_COLORS = PS.BLADE_COLORS, crystalType = PS.crystalType }
    PS.BLADE_COLORS = { "Blue", "Green", "Red", "Orange" }
    PS.COLORS = { Blue = true, Green = true, Red = true, Orange = true }
    PS.crystalType = function(color) return "PhotonSword.Crystal" .. color end

    local function character(name, hours)
        local md, inv = {}, {}
        return { md = md, inv = inv, getModData = function() return md end, getUsername = function() return name end,
            getHoursSurvived = function() return hours end,
            getInventory = function() return { AddItem = function(_, it) inv[#inv + 1] = it end } end }
    end

    check(handlers.OnInitGlobalModData ~= nil, "migration: the era starts on OnInitGlobalModData")
    handlers.OnInitGlobalModData()
    check(PS.crystalEraHours() == 100, "migration: the era is the world age at first load")
    world = 400
    check(PS.crystalEraHours() == 100, "migration: and is kept once set")
    check(lines[1] and lines[1]:find("^%[PhotonSword%] crystal_era_set hours=100"), "migration: era logged")

    local old = character("Old", 350)
    check(PS.giveMigrationCrystal(old, "Orange") == true, "migration: a character older than crystals gets one")
    check(#old.inv == 1 and old.inv[1].fullType == PS.crystalType("Orange"), "migration: of its old color")
    check(sent[1] == PS.crystalType("Orange"), "migration: sent to the client")
    check(PS.giveMigrationCrystal(old, "Orange") == false and #old.inv == 1, "migration: only once")

    local new = character("New", 250)
    handlers.OnClientCommand("PhotonSword", "migrateCrystal", new, { color = "Red" })
    check(#new.inv == 0, "migration: a character made after crystals gets none, however it asks")
    check(new.md.PS_crystalGiven == true, "migration: and is marked, so it isn't asked again")
    local refused = lines[#lines]
    check(refused:find("crystal_migration_refused") and refused:find("player=New")
        and refused:find("reason=made_after_crystals"), "migration: the refusal is a structured line: " .. refused)

    local edge = character("Edge", 300)
    check(PS.giveMigrationCrystal(edge, "Blue") == false, "migration: survived exactly as long as crystals: refused")

    local odd = character("Odd", 1000)
    check(PS.giveMigrationCrystal(odd, "Plaid") == true and odd.inv[1].fullType == PS.crystalType(PS.BLADE_COLORS[1]),
        "migration: an unknown color falls back to the first")

    local fresh = character("Fresh", 0)
    handlers.OnClientCommand("PhotonSword", "crystalNotNeeded", fresh, {})
    check(fresh.md.PS_crystalGiven == true and #fresh.inv == 0, "migration: crystalNotNeeded only marks")
    handlers.OnClientCommand("Other", "migrateCrystal", character("X", 9999), {})
    check(#sent == 2, "migration: other modules' commands are ignored")

    ModData = nil
    check(PS.existedBeforeCrystals(character("NoStore", 9999)) == false, "migration: without global modData, refuse")

    Events, ModData, getGameTime, instanceItem = was.Events, was.ModData, was.getGameTime, was.instanceItem
    sendAddItemToContainer, print = was.sendAddItemToContainer, was.print
    PS.COLORS, PS.BLADE_COLORS, PS.crystalType = core.COLORS, core.BLADE_COLORS, core.crystalType
end
