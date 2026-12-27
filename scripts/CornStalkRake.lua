-- Corn Stalk Spread: rake part.
-- Where a working rake passes over harvested corn, the corn's harvested state is cleared,
-- removing the corn-head residue look (same as 'csClearTest crop', limited to the rake's area).

CornStalkRake = {}

CornStalkRake.SPEC_TABLE = "spec_" .. g_currentModName .. ".cornStalkRake"

function CornStalkRake.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Windrower, specializations)
end

function CornStalkRake.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", CornStalkRake)
end

function CornStalkRake.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "processWindrowerArea", CornStalkRake.processWindrowerArea)
end

function CornStalkRake:onLoad(savegame)
    local spec = self[CornStalkRake.SPEC_TABLE]
    spec.failed = false
end

-- Is this point harvested corn (or another crop listed in rakeCrops)? Returns the fruit type.
local function getRakeFruitAt(x, z, settings)
    local state = FieldState.new()
    state:update(x, z)
    if not state.isValid or state.fruitTypeIndex == nil or not settings.rakeFruits[state.fruitTypeIndex] then
        return nil
    end
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(state.fruitTypeIndex)
    if fruitType == nil or fruitType.cutState == nil or state.growthState ~= fruitType.cutState then
        return nil
    end
    return fruitType
end

local function createFilter(mapId, first, num, terrain)
    local ok, filter = pcall(DensityMapFilter.new, mapId, first, num, terrain)
    if not ok or filter == nil then
        filter = DensityMapFilter.new(mapId, first, num)
    end
    return filter
end

function CornStalkRake.clearArea(vehicle, spec, workArea, settings)
    local sx, _, sz = getWorldTranslation(workArea.start)
    local wx, _, wz = getWorldTranslation(workArea.width)
    local hx, _, hz = getWorldTranslation(workArea.height)

    -- Check the middle of the rake area and both ends; clear if any of them is harvested corn.
    local mx = (wx + hx) / 2
    local mz = (wz + hz) / 2
    local fruitType = getRakeFruitAt(mx, mz, settings) or getRakeFruitAt(sx, sz, settings)
        or getRakeFruitAt(wx + hx - sx, wz + hz - sz, settings)
    if fruitType == nil then
        return
    end

    local terrain = g_terrainNode or g_currentMission.terrainRootNode
    local mapId = fruitType.terrainDataPlaneId
    local first, num = fruitType.startStateChannel, fruitType.numStateChannels

    local modifier = DensityMapModifier.new(mapId, first, num, terrain)
    local filter = createFilter(mapId, first, num, terrain)
    -- Only pixels that are still in the harvested state are changed.
    filter:setValueCompareParams(DensityValueCompareType.EQUAL, fruitType.cutState)

    modifier:setParallelogramWorldCoords(sx, sz, wx, wz, hx, hz, DensityCoordType.POINT_POINT_POINT)
    modifier:executeSet(0, filter)

    if settings.debug then
        local _, sy, _ = getWorldTranslation(workArea.start)
        drawDebugLine(sx, sy + 0.5, sz, 0, 0.6, 1, wx, sy + 0.5, wz, 0, 0.6, 1)
        drawDebugLine(sx, sy + 0.5, sz, 0, 0.6, 1, hx, sy + 0.5, hz, 0, 0.6, 1)
    end
end

function CornStalkRake:processWindrowerArea(superFunc, workArea, ...)
    local r1, r2, r3 = superFunc(self, workArea, ...)

    local spec = self[CornStalkRake.SPEC_TABLE]
    if self.isServer and spec ~= nil and not spec.failed and CornStalkSpread ~= nil then
        local settings = CornStalkSpread.getSettings()
        if settings.rakeClear and next(settings.rakeFruits) ~= nil then
            local ok, err = pcall(CornStalkRake.clearArea, self, spec, workArea, settings)
            if not ok then
                -- Log once per rake instead of every frame.
                spec.failed = true
                Logging.error("[CornStalkSpread] Rake clearing failed: %s", tostring(err))
            end
        end
    end

    return r1, r2, r3
end
