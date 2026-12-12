-- Photon Sword Monastic Shrine (1x2 moveable shrine built on Style Framework's SF_Shrines API):
--   Passive Sanctuary Aura:
--     - Low cyan-warm light & calm presence
--     - Repels zombies within PhotonSword.ShrineRepelRadius tiles (sandbox configurable)
--     - Accelerates wound healing & clears non-zombie wound infections when sleeping/resting nearby
--   Active Monastic Actions:
--     1) Attune Monastic Resonance (10s cast, drag-and-drop hilt/blade: tier 1..ShrineMaxResonanceTier)
--     2) Recharge & Overcharge Power Cell (10s cast, drag-and-drop hilt/blade/battery: 100% charge + Overcharge)
--     3) Exchange Duplicate Holo (10s cast, drag-and-drop holo -> swaps for a different unlearned Power Holo)
--     4) Deep Meditation (10s cast: clears fatigue/stress/panic and restores endurance)
--   Note for later: #4 Sanctuary Beacon / Recall to be designed in a future pass.
require "PhotonSword/PS_Core"
require "PhotonSword/PS_Powers"
require "PhotonSword/PS_PowersMore"
local SF = require "StyleFramework/SF_Shrines"
local PS = PhotonSword
-- PS.trace = true prints each shrine use and cut (PS_Cut.lua); off, normal play keeps them out of console.txt.
PS.trace = PS.trace or false
local function trace(line)
    if PS.trace then print(line) end
end

PS.SHRINE_ID = "photonsword_shrine"
PS.RESONANCE_MODDATA = "PSResonanceTier"
PS.OVERCHARGE_MODDATA = "PSOverchargeUntilHour"

local function settings()
    return SandboxVars and SandboxVars.PhotonSword or {}
end

local function isHiltOrBlade(item)
    if not item then return false end
    local ft = item:getFullType()
    return ft == PS.HILT_TYPE or ft == PS.BLADE_TYPE
end

local function isBattery(item)
    return item ~= nil and item:getFullType() == "Base.Battery"
end

local function isHolo(item)
    if not item then return false end
    local ft = item:getFullType()
    for _, power in ipairs(PS.POWERS or {}) do
        if power.holo == ft then return true end
    end
    return false
end

function PS.getResonanceTier(item)
    if not item or not item.getModData then return 0 end
    return tonumber(item:getModData()[PS.RESONANCE_MODDATA]) or 0
end

function PS.attuneMonasticResonance(player, item)
    if not isHiltOrBlade(item) then
        return false, getText("IGUI_PS_Shrine_SelectHilt")
    end
    local maxTier = tonumber(settings().ShrineMaxResonanceTier) or 3
    local cur = PS.getResonanceTier(item)
    if cur >= maxTier then
        return false, getText("IGUI_PS_Shrine_MaxResonance", tostring(maxTier))
    end
    local nextTier = cur + 1
    item:getModData()[PS.RESONANCE_MODDATA] = nextTier
    if item.setTooltip then
        -- Never include raw '%' in setTooltip: PZ passes tooltips through Java String.format (Translator.getText),
        -- so Tooltip_PS_ResonanceTier says "pct".
        item:setTooltip(getText("Tooltip_PS_ResonanceTier", tostring(nextTier), tostring(nextTier * 15)))
    end
    trace("[PhotonSword] shrine_attune_resonance item=" .. tostring(item:getFullType()) .. " tier=" .. nextTier)
    return true, getText("IGUI_PS_Shrine_Attuned", tostring(nextTier))
end

function PS.rechargePowerCell(player, item)
    if not (isHiltOrBlade(item) or isBattery(item)) then
        return false, getText("IGUI_PS_Shrine_SelectCell")
    end
    if item.setCurrentUsesFloat then
        item:setCurrentUsesFloat(1.0)
    elseif item.setUsedDelta then
        item:setUsedDelta(1.0)
    end
    if isHiltOrBlade(item) then
        local md = item:getModData()
        md.PSBattery = 1.0
        local hours = tonumber(settings().ShrineOverchargeHours) or 24
        if hours > 0 and getGameTime and getGameTime() then
            md[PS.OVERCHARGE_MODDATA] = getGameTime():getWorldAgeHours() + hours
        end
        trace("[PhotonSword] shrine_overcharge item=" .. tostring(item:getFullType()) .. " hours=" .. hours)
        return true, hours > 0
            and getText("IGUI_PS_Shrine_Overcharged", tostring(hours))
            or getText("IGUI_PS_Shrine_CellRecharged")
    end
    trace("[PhotonSword] shrine_recharge_battery")
    return true, getText("IGUI_PS_Shrine_Recharged")
end

function PS.exchangeHolo(player, item)
    if not isHolo(item) then
        return false, getText("IGUI_PS_Shrine_SelectHolo")
    end
    local inv = player and player:getInventory()
    if not inv then return false, getText("IGUI_PS_Shrine_NoInventory") end
    local curType = item:getFullType()
    local unlearned, others = {}, {}
    for _, power in ipairs(PS.POWERS or {}) do
        if power.holo and power.holo ~= curType then
            others[#others + 1] = power.holo
            if player.isRecipeKnown and not player:isRecipeKnown(power.learn) then
                unlearned[#unlearned + 1] = power.holo
            end
        end
    end
    local pool = #unlearned > 0 and unlearned or others
    if #pool == 0 then return false, getText("IGUI_PS_Shrine_NoHolos") end
    local pick = pool[(ZombRand and ZombRand(#pool) + 1) or math.random(1, #pool)]
    inv:Remove(item)
    local given = inv:AddItem(pick)
    local name = given and given.getDisplayName and given:getDisplayName() or pick
    trace("[PhotonSword] shrine_exchange_holo from=" .. curType .. " to=" .. pick)
    return true, getText("IGUI_PS_Shrine_Exchanged", name)
end

function PS.deepMeditation(player)
    if not player then return false, getText("IGUI_PS_Shrine_NoPlayer") end
    local stats = player.getStats and player:getStats()
    if stats then
        if CharacterStat then
            if CharacterStat.ENDURANCE then stats:set(CharacterStat.ENDURANCE, 1.0) end
            if CharacterStat.FATIGUE then stats:set(CharacterStat.FATIGUE, 0.0) end
            if CharacterStat.STRESS then stats:set(CharacterStat.STRESS, 0.0) end
            if CharacterStat.PANIC then stats:set(CharacterStat.PANIC, 0.0) end
        else
            if stats.setEndurance then stats:setEndurance(1.0) end
            if stats.setFatigue then stats:setFatigue(0.0) end
            if stats.setStress then stats:setStress(0.0) end
            if stats.setPanic then stats:setPanic(0.0) end
        end
    end
    trace("[PhotonSword] shrine_deep_meditation")
    return true, getText("IGUI_PS_Shrine_MindClears")
end

SF.registerShrine(PS.SHRINE_ID, {
    name = "Monastic Shrine",
    description = "A serene sanctuary emitting a soft hum that wards off zombies and mends wounds while resting nearby.", -- luacheck: ignore 631
    colour = { 0.35, 0.85, 1.0 },
    spritePrefix = "ps_shrine_01_",
    aura = {
        light = { r = 0.30, g = 0.75, b = 0.92, radius = 6 },
        sound = "PhotonSwordHum_Smooth",
        soundVolume = 0.22,
        soundRadius = 10,
        repelZombiesRadius = function() return tonumber(settings().ShrineRepelRadius) or 10 end,
        sleepRadius = 6,
        sleepHealBonus = 2.0,
        clearNonZombieInfection = true,
    },
    actions = {
        {
            id = "monastic_resonance",
            name = "Attune Monastic Resonance",
            description = "Drag and drop a Photon Sword to imbue or upgrade its Monastic Resonance tier (10s cast).",
            kind = "item",
            castSeconds = 10,
            buttonLabel = "Attune (10s)",
            accepts = function(item)
                local maxTier = tonumber(settings().ShrineMaxResonanceTier) or 3
                return isHiltOrBlade(item) and PS.getResonanceTier(item) < maxTier
            end,
            execute = function(player, _, item) return PS.attuneMonasticResonance(player, item) end,
        },
        {
            id = "recharge_cell",
            name = "Recharge & Overcharge Cell",
            description = "Drag and drop a Photon Sword or Battery to restore 100% charge and overcharge a sword (10s cast).", -- luacheck: ignore 631
            kind = "item",
            castSeconds = 10,
            buttonLabel = "Recharge (10s)",
            accepts = function(item) return isHiltOrBlade(item) or isBattery(item) end,
            execute = function(player, _, item) return PS.rechargePowerCell(player, item) end,
        },
        {
            id = "exchange_holo",
            name = "Exchange Duplicate Holo",
            description = "Drag and drop a Power Holo to exchange it for a different unlearned Power Holo (10s cast).",
            kind = "item",
            castSeconds = 10,
            buttonLabel = "Exchange (10s)",
            accepts = function(item) return isHolo(item) end,
            execute = function(player, _, item) return PS.exchangeHolo(player, item) end,
        },
        {
            id = "deep_meditation",
            name = "Deep Meditation",
            description = "Enter a 10-second meditative trance to restore endurance and clear fatigue, stress, and panic.", -- luacheck: ignore 631
            kind = "instant",
            castSeconds = 10,
            buttonLabel = "Meditate (10s)",
            execute = function(player) return PS.deepMeditation(player) end,
        },
    },
})

if SF.registerConsumeOnRead then
    SF.registerConsumeOnRead("PhotonSword.Holo",
        "The holo flickers and burns out as its knowledge settles into your mind.")
end

return PS
