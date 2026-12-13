require "PhotonSword/PS_Core"

-- Crystal migration, server half (client half: client/PhotonSword/PS_Migration.lua). Before
-- crystals, each player picked their blade color in the mod options. A character from then gets
-- one crystal of that color, once, marked in player modData (PS_crystalGiven) so it isn't given
-- twice. Runs on the server, or in the single-player game.
--
-- The client only asks: the server decides who is old enough. On the first load of this version it
-- keeps the world's age in global modData (PS_crystalEraHours); a character qualifies only when it has
-- survived longer than the world has run since then, which no character made after crystals can.

local PS = PhotonSword
local ERA_MODDATA_KEY = "PhotonSword.CrystalEra"

-- "[PhotonSword] <event> key=value ...", keys sorted, for log_mute and grep.
local function log(event, fields)
    local keys, parts = {}, { "[PhotonSword]", event }
    for k in pairs(fields) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. tostring(fields[k]) end
    print(table.concat(parts, " "))
end

local function worldHours()
    local gt = getGameTime and getGameTime()
    return gt and tonumber(gt:getWorldAgeHours()) or 0
end

-- The world age (hours) when crystals first loaded here; set once, kept with the save. nil without global modData.
function PS.crystalEraHours()
    local store = ModData and ModData.getOrCreate and ModData.getOrCreate(ERA_MODDATA_KEY)
    if type(store) ~= "table" then return nil end
    if type(store.PS_crystalEraHours) ~= "number" then
        store.PS_crystalEraHours = worldHours()
        log("crystal_era_set", { hours = store.PS_crystalEraHours })
    end
    return store.PS_crystalEraHours
end

-- Whether a character was made before crystals: it has survived longer than crystals have existed here.
function PS.existedBeforeCrystals(playerObj)
    local era = PS.crystalEraHours()
    if not era then return false end
    return (tonumber(playerObj:getHoursSurvived()) or 0) > worldHours() - era
end

function PS.giveMigrationCrystal(playerObj, color)
    local data = playerObj:getModData()
    if data.PS_crystalGiven then return false end
    data.PS_crystalGiven = true
    if not PS.existedBeforeCrystals(playerObj) then
        log("crystal_migration_refused", { player = playerObj:getUsername(), reason = "made_after_crystals",
            survived = playerObj:getHoursSurvived(), era = PS.crystalEraHours(), world = worldHours() })
        return false
    end
    if not PS.COLORS[color or ""] then color = PS.BLADE_COLORS[1] end
    local inv = playerObj:getInventory()
    local crystal = instanceItem(PS.crystalType(color))
    inv:AddItem(crystal)
    sendAddItemToContainer(inv, crystal)
    log("crystal_migration_given", { player = playerObj:getUsername(), color = color })
    return true
end

-- Characters made after crystals arrived never had the option, so they're marked at once.
function PS.markCrystalGiven(playerObj)
    playerObj:getModData().PS_crystalGiven = true
end

local function onClientCommand(module, command, playerObj, args)
    if module ~= "PhotonSword" or not playerObj then return end
    if command == "migrateCrystal" then
        PS.giveMigrationCrystal(playerObj, type(args) == "table" and args.color or nil)
    elseif command == "crystalNotNeeded" then
        PS.markCrystalGiven(playerObj)
    end
end
PS.onMigrationCommand = onClientCommand

Events.OnClientCommand.Add(onClientCommand)
-- The era starts at the first load of this version, before any character can ask.
if Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(function() PS.crystalEraHours() end)
end
