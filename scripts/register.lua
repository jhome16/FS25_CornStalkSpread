-- Corn Stalk Spread: adds the cornStalkSpread specialization to every vehicle type that has a combine.

local modName = g_currentModName
local specName = modName .. ".cornStalkSpread"
local rakeSpecName = modName .. ".cornStalkRake"
local headerSpecName = modName .. ".cornStalkHeader"
local mulcherSpecName = modName .. ".cornStalkMulcher"

local function addSpecToCombines(typeManager)
    if typeManager.typeName ~= "vehicle" then
        return
    end

    local function has(typeEntry, name)
        return typeEntry.specializationsByName ~= nil and typeEntry.specializationsByName[name] ~= nil
    end

    local combines, rakes, headers, mulchers = 0, 0, 0, 0
    for typeName, typeEntry in pairs(typeManager:getTypes()) do
        if not has(typeEntry, specName) and SpecializationUtil.hasSpecialization(Combine, typeEntry.specializations) then
            typeManager:addSpecialization(typeName, specName)
            combines = combines + 1
        end
        if Windrower ~= nil and not has(typeEntry, rakeSpecName)
            and SpecializationUtil.hasSpecialization(Windrower, typeEntry.specializations) then
            typeManager:addSpecialization(typeName, rakeSpecName)
            rakes = rakes + 1
        end
        if Cutter ~= nil and not has(typeEntry, headerSpecName)
            and SpecializationUtil.hasSpecialization(Cutter, typeEntry.specializations) then
            typeManager:addSpecialization(typeName, headerSpecName)
            headers = headers + 1
        end
        if Mulcher ~= nil and not has(typeEntry, mulcherSpecName)
            and SpecializationUtil.hasSpecialization(Mulcher, typeEntry.specializations) then
            typeManager:addSpecialization(typeName, mulcherSpecName)
            mulchers = mulchers + 1
        end
    end

    Logging.info("[CornStalkSpread] Added to %d combine, %d header, %d rake and %d mulcher vehicle types", combines, headers, rakes, mulchers)
end

TypeManager.finalizeTypes = Utils.prependedFunction(TypeManager.finalizeTypes, addSpecToCombines)

---------------------------------------------------------------------------------------------
-- Console commands (open the console with the ~ key)
---------------------------------------------------------------------------------------------

CornStalkSpreadConsole = {}

function CornStalkSpreadConsole:loadMap()
    addConsoleCommand("csDebug", "Corn Stalk Spread: toggle drop lines (csDebug [true|false])", "consoleDebug", self)
    addConsoleCommand("csHeaderShare", "Corn Stalk Spread: set header share 0-1 (csHeaderShare 0.7)", "consoleHeaderShare", self)
    addConsoleCommand("csReload", "Corn Stalk Spread: reload settings file", "consoleReload", self)
    addConsoleCommand("csClearTest", "Corn Stalk Spread: clear one layer in a 4 m square under the camera (csClearTest spray|crop)", "consoleClearTest", self)
    addConsoleCommand("csStats", "Corn Stalk Spread: straw per cut area, swath vs chopper (csStats reset to clear)", "consoleStats", self)
    addConsoleCommand("csProbe", "Corn Stalk Spread: print all field layer values under the camera", "consoleProbe", self)
end

-- Reads one density map value at a world position, limited to its channels.
local function readChannels(mapId, firstChannel, numChannels, x, z)
    local raw = getDensityAtWorldPos(mapId, x, 0, z)
    if raw == nil then
        return nil
    end
    if firstChannel ~= nil and numChannels ~= nil then
        return math.floor(raw / (2 ^ firstChannel)) % (2 ^ numChannels)
    end
    return raw
end

function CornStalkSpreadConsole:consoleProbe()
    local x, _, z = getWorldTranslation(getCamera())
    local lines = { string.format("[CornStalkSpread] Probe at x=%.1f z=%.1f", x, z) }
    local function add(text) table.insert(lines, "  " .. text) end

    -- 1) The game's own field state helper (what the field info box uses), if present.
    local ok, err = pcall(function()
        if FieldState == nil then
            add("FieldState: not available")
            return
        end
        local state = FieldState.new()
        state:update(x, z)
        CornStalkSpreadConsole.lastFruitIndex = state.fruitTypeIndex
        local keys = {}
        for key, value in pairs(state) do
            if type(value) ~= "table" and type(value) ~= "function" then
                table.insert(keys, key)
            end
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            add(string.format("FieldState.%s = %s", key, tostring(state[key])))
        end
    end)
    if not ok then add("FieldState error: " .. tostring(err)) end

    -- 2) Ground type and spray type layers, with the names behind the raw values.
    ok, err = pcall(function()
        local groundSystem = g_currentMission.fieldGroundSystem
        if groundSystem == nil or FieldDensityMap == nil then
            add("fieldGroundSystem: not available")
            return
        end

        local function readLayer(layerName)
            local layerId = FieldDensityMap[layerName]
            if layerId == nil then
                return nil
            end
            local mapId, first, num = groundSystem:getDensityMapData(layerId)
            if mapId == nil or mapId == 0 then
                return nil
            end
            return readChannels(mapId, first, num, x, z)
        end

        -- Finds which enum entry the game stores as this raw value.
        local function nameForValue(enum, getter, value)
            if enum == nil or groundSystem[getter] == nil or value == nil then
                return "?"
            end
            local matches = {}
            for name, id in pairs(enum) do
                if type(id) == "number" then
                    local okValue, raw = pcall(groundSystem[getter], groundSystem, id)
                    if okValue and raw == value then
                        table.insert(matches, name)
                    end
                end
            end
            table.sort(matches)
            return #matches > 0 and table.concat(matches, "/") or "?"
        end

        local groundValue = readLayer("GROUND_TYPE")
        local sprayValue = readLayer("SPRAY_TYPE")
        add(string.format("GROUND_TYPE raw = %s -> %s", tostring(groundValue),
            nameForValue(FieldGroundType, "getFieldGroundValue", groundValue)))
        add(string.format("SPRAY_TYPE raw = %s -> %s", tostring(sprayValue),
            nameForValue(FieldSprayType, "getFieldSprayValue", sprayValue)))
    end)
    if not ok then add("ground layers error: " .. tostring(err)) end

    -- 3) Any crop whose layer has a value here (growth / harvested state).
    ok, err = pcall(function()
        for _, fruitType in ipairs(g_fruitTypeManager:getFruitTypes()) do
            local mapId = fruitType.terrainDataPlaneId
            if mapId ~= nil and mapId ~= 0 then
                local value = readChannels(mapId, fruitType.startStateChannel, fruitType.numStateChannels, x, z)
                if value ~= nil and value > 0 and fruitType.index == (FieldState ~= nil and CornStalkSpreadConsole.lastFruitIndex or fruitType.index) then
                    add(string.format("crop %s state = %s (cut state %s)", tostring(fruitType.name),
                        tostring(value), tostring(fruitType.cutState)))
                end
            end
        end
    end)
    if not ok then add("crop layers error: " .. tostring(err)) end

    local text = table.concat(lines, "\n")
    print(text)
    return "Probe written to the console and log.txt"
end

function CornStalkSpreadConsole:deleteMap()
    -- Keep the learned straw rates for next time.
    if CornStalkSpread ~= nil and CornStalkSpread.ratesChanged then
        pcall(CornStalkSpread.writeSettingsFile)
    end
    removeConsoleCommand("csDebug")
    removeConsoleCommand("csHeaderShare")
    removeConsoleCommand("csReload")
    removeConsoleCommand("csProbe")
    removeConsoleCommand("csStats")
    removeConsoleCommand("csClearTest")
end

local function getSettings()
    if CornStalkSpread == nil then
        return nil
    end
    return CornStalkSpread.getSettings()
end

function CornStalkSpreadConsole:consoleDebug(value)
    local s = getSettings()
    if s == nil then
        return "Corn Stalk Spread is not loaded"
    end
    if value == nil or value == "" then
        s.debug = not s.debug
    else
        s.debug = string.lower(tostring(value)) == "true" or value == "1" or string.lower(tostring(value)) == "on"
    end
    return "Corn Stalk Spread debug: " .. tostring(s.debug)
end

function CornStalkSpreadConsole:consoleHeaderShare(value)
    local s = getSettings()
    if s == nil then
        return "Corn Stalk Spread is not loaded"
    end
    local number = tonumber(value)
    if number == nil then
        return string.format("Header share is %.2f. Use: csHeaderShare 0.7", s.headerShare)
    end
    s.headerShare = math.max(0, math.min(1, number))
    return string.format("Corn Stalk Spread header share: %.2f (not saved to the settings file)", s.headerShare)
end

function CornStalkSpreadConsole:consoleReload()
    if CornStalkSpread == nil then
        return "Corn Stalk Spread is not loaded"
    end
    CornStalkSpread.windrowCache = {}
    local learnedBefore = CornStalkSpread.savedRates or {}
    local s = CornStalkSpread.loadSettings()
    for key, entry in pairs(learnedBefore) do
        if CornStalkSpread.savedRates[key] == nil then
            CornStalkSpread.savedRates[key] = entry
        end
    end
    return string.format("Corn Stalk Spread settings reloaded: headerShare=%.2f headerCrops=%s debug=%s",
        s.headerShare, tostring(s.headerCrops), tostring(s.debug))
end

-- Test only: sets one layer to 0 in a square around the camera so you can see which layer
-- holds the corn-head texture.
function CornStalkSpreadConsole:consoleClearTest(which, size)
    which = string.lower(tostring(which or ""))
    if which ~= "spray" and which ~= "crop" then
        return "Use: csClearTest spray   or   csClearTest crop   (optional size in meters, default 4)"
    end
    if g_currentMission == nil or not g_currentMission:getIsServer() then
        return "Run this in single player or as the host"
    end

    local half = (tonumber(size) or 4) / 2
    local x, _, z = getWorldTranslation(getCamera())
    local terrain = g_terrainNode or g_currentMission.terrainRootNode

    local mapId, first, num
    if which == "spray" then
        mapId, first, num = g_currentMission.fieldGroundSystem:getDensityMapData(FieldDensityMap.SPRAY_TYPE)
    else
        local state = FieldState.new()
        state:update(x, z)
        local fruitType = g_fruitTypeManager:getFruitTypeByIndex(state.fruitTypeIndex)
        if fruitType == nil then
            return "No crop on this spot"
        end
        mapId, first, num = fruitType.terrainDataPlaneId, fruitType.startStateChannel, fruitType.numStateChannels
    end

    if mapId == nil or mapId == 0 then
        return "Layer not found"
    end

    local ok, err = pcall(function()
        local modifier = DensityMapModifier.new(mapId, first, num, terrain)
        modifier:setParallelogramWorldCoords(x - half, z - half, x + half, z - half, x - half, z + half,
            DensityCoordType.POINT_POINT_POINT)
        modifier:executeSet(0)
    end)
    if not ok then
        return "Clear failed: " .. tostring(err)
    end
    return string.format("Cleared %s layer in a %.0f m square at x=%.1f z=%.1f", which, half * 2, x, z)
end

function CornStalkSpreadConsole:consoleStats(arg)
    if CornStalkSpread == nil then
        return "Corn Stalk Spread is not loaded"
    end
    if string.lower(tostring(arg or "")) == "reset" then
        CornStalkSpread.stats = {}
        return "Corn Stalk Spread stats cleared"
    end

    local lines = { "[CornStalkSpread] Straw per 1000 cut area units (pixels):" }
    for fruitTypeIndex, e in pairs(CornStalkSpread.stats) do
        local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
        local name = fruitType ~= nil and fruitType.name or tostring(fruitTypeIndex)
        local function per(liters, area)
            if area <= 0 then
                return "-"
            end
            return string.format("%.1f L", liters / area * 1000)
        end
        table.insert(lines, string.format("  %s swath:   %s  (%.0f L total)", name,
            per(e.swathLiters, e.cutAreaSwath), e.swathLiters))
        table.insert(lines, string.format("  %s chopper: %s from combine, %s dropped (header %.0f L + rear %.0f L)", name,
            per(e.chopperLiters, e.cutAreaChopper), per(e.headerDropped + e.rearDropped, e.cutAreaChopper),
            e.headerDropped, e.rearDropped))
    end
    local text = table.concat(lines, "\n")
    print(text)
    return text
end

addModEventListener(CornStalkSpreadConsole)
