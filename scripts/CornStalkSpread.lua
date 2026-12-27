-- Corn Stalk Spread
-- When the combine's chopper is on, the straw/stalks it would have left in a swath are dropped
-- as real material. For the crops listed in headerCrops (corn by default) most of it drops
-- along the header's cut width and the rest behind the combine.

CornStalkSpread = {}

CornStalkSpread.MOD_NAME = g_currentModName
CornStalkSpread.SPEC_TABLE = "spec_" .. g_currentModName .. ".cornStalkSpread"
CornStalkSpread.SETTINGS_ROOT = "cornStalkSpread"

-- Never let undropped material pile up past this (liters), e.g. when the ground is blocked.
CornStalkSpread.MAX_PENDING = 5000

-- How far (liters) the header may get ahead of the straw coming out of the combine.
CornStalkSpread.MAX_HEADER_CREDIT = 3000

CornStalkSpread.DEFAULTS = {
    headerShare = 0.7,
    headerCrops = "MAIZE",
    spreadOtherCrops = true,
    rearSegments = 8,
    rearWidth = 5.0,
    rearDepth = 2.0,
    headerSegmentsPerArea = 4,
    mulcherKeepsStraw = true,
    rakeClear = true,
    rakeCrops = "MAIZE",
    debug = false
}

---------------------------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------------------------

function CornStalkSpread.loadSettings()
    local s = {}
    for key, value in pairs(CornStalkSpread.DEFAULTS) do
        s[key] = value
    end

    local root = CornStalkSpread.SETTINGS_ROOT
    local folder = getUserProfileAppPath() .. "modSettings/"
    local path = folder .. CornStalkSpread.MOD_NAME .. ".xml"

    local xmlFile = XMLFile.loadIfExists("cornStalkSpreadSettings", path)
    if xmlFile ~= nil then
        s.headerShare = xmlFile:getFloat(root .. ".headerShare", s.headerShare)
        s.headerCrops = xmlFile:getString(root .. ".headerCrops", s.headerCrops)
        s.spreadOtherCrops = xmlFile:getBool(root .. ".spreadOtherCrops", s.spreadOtherCrops)
        s.rearSegments = xmlFile:getInt(root .. ".rearSegments", s.rearSegments)
        s.rearWidth = xmlFile:getFloat(root .. ".rearWidth", s.rearWidth)
        s.rearDepth = xmlFile:getFloat(root .. ".rearDepth", s.rearDepth)
        s.hasNewKeys = xmlFile:hasProperty(root .. ".rearWidth")
        CornStalkSpread.readLearned(xmlFile, root)
        s.headerSegmentsPerArea = xmlFile:getInt(root .. ".headerSegmentsPerArea", s.headerSegmentsPerArea)
        s.mulcherKeepsStraw = xmlFile:getBool(root .. ".mulcherKeepsStraw", s.mulcherKeepsStraw)
        s.rakeClear = xmlFile:getBool(root .. ".rakeClear", s.rakeClear)
        s.rakeCrops = xmlFile:getString(root .. ".rakeCrops", s.rakeCrops)
        s.debug = xmlFile:getBool(root .. ".debug", s.debug)
        xmlFile:delete()
    else
        s.hasNewKeys = false
    end

    s.headerShare = math.max(0, math.min(1, s.headerShare))
    s.rearSegments = math.max(1, math.min(16, s.rearSegments))
    s.rearWidth = math.max(0, math.min(15, s.rearWidth))
    s.rearDepth = math.max(0.5, math.min(6, s.rearDepth))
    s.headerSegmentsPerArea = math.max(1, math.min(16, s.headerSegmentsPerArea))

    local function parseCrops(list, key)
        local result = {}
        for name in string.gmatch(list or "", "[^%s,;]+") do
            local fruitTypeIndex = g_fruitTypeManager:getFruitTypeIndexByName(string.upper(name))
            if fruitTypeIndex ~= nil then
                result[fruitTypeIndex] = true
            else
                Logging.warning("[CornStalkSpread] Unknown crop '%s' in %s, ignored", name, key)
            end
        end
        return result
    end
    s.headerFruits = parseCrops(s.headerCrops, "headerCrops")
    s.rakeFruits = parseCrops(s.rakeCrops, "rakeCrops")

    if g_modIsLoaded ~= nil and g_modIsLoaded["FS25_0_TRChopperStraw"] then
        Logging.warning("[CornStalkSpread] [TR] Chopper Straw is also active. Disable one of them or straw will drop twice.")
    end

    Logging.info("[CornStalkSpread] headerShare=%.2f headerCrops=%s spreadOtherCrops=%s rakeClear=%s rakeCrops=%s",
        s.headerShare, tostring(s.headerCrops), tostring(s.spreadOtherCrops), tostring(s.rakeClear), tostring(s.rakeCrops))

    CornStalkSpread.settings = s
    if not s.hasNewKeys then
        CornStalkSpread.writeSettingsFile()
    end
    return s
end

function CornStalkSpread.getSettingsPath()
    return getUserProfileAppPath() .. "modSettings/" .. CornStalkSpread.MOD_NAME .. ".xml"
end

-- Learned straw rates (liters per cut area unit and combine delay), per map and crop, so the
-- header can drop from the first cut after loading a save.
CornStalkSpread.savedRates = {}

local function getMapKey()
    local info = g_currentMission ~= nil and g_currentMission.missionInfo or nil
    return tostring(info ~= nil and (info.mapId or info.mapTitle) or "map")
end

function CornStalkSpread.readLearned(xmlFile, root)
    CornStalkSpread.savedRates = {}
    local i = 0
    while true do
        local key = string.format("%s.learned.rate(%d)", root, i)
        if not xmlFile:hasProperty(key) then
            break
        end
        local map = xmlFile:getString(key .. "#map")
        local crop = xmlFile:getString(key .. "#crop")
        local rate = xmlFile:getFloat(key .. "#litersPerArea")
        local delay = xmlFile:getFloat(key .. "#delay")
        if map ~= nil and crop ~= nil and rate ~= nil and rate > 0 then
            CornStalkSpread.savedRates[map .. "|" .. crop] = { map = map, crop = crop, rate = rate, delay = delay or 0 }
        end
        i = i + 1
    end
end

function CornStalkSpread.getSavedRate(fruitTypeIndex)
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
    if fruitType == nil then
        return nil
    end
    return CornStalkSpread.savedRates[getMapKey() .. "|" .. fruitType.name]
end

function CornStalkSpread.storeRate(fruitTypeIndex, rate, delay)
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
    if fruitType == nil or rate == nil or rate <= 0 then
        return
    end
    local map = getMapKey()
    CornStalkSpread.savedRates[map .. "|" .. fruitType.name] = { map = map, crop = fruitType.name, rate = rate, delay = delay or 0 }
    CornStalkSpread.ratesChanged = true
end

-- Writes all settings and learned rates.
function CornStalkSpread.writeSettingsFile()
    local s = CornStalkSpread.settings
    if s == nil then
        return
    end
    local root = CornStalkSpread.SETTINGS_ROOT
    createFolder(getUserProfileAppPath() .. "modSettings/")
    local xmlFile = XMLFile.create("cornStalkSpreadSettings", CornStalkSpread.getSettingsPath(), root)
    if xmlFile == nil then
        return
    end
    xmlFile:setFloat(root .. ".headerShare", s.headerShare)
    xmlFile:setString(root .. ".headerCrops", s.headerCrops)
    xmlFile:setBool(root .. ".spreadOtherCrops", s.spreadOtherCrops)
    xmlFile:setFloat(root .. ".rearWidth", s.rearWidth)
    xmlFile:setFloat(root .. ".rearDepth", s.rearDepth)
    xmlFile:setInt(root .. ".rearSegments", s.rearSegments)
    xmlFile:setInt(root .. ".headerSegmentsPerArea", s.headerSegmentsPerArea)
    xmlFile:setBool(root .. ".mulcherKeepsStraw", s.mulcherKeepsStraw)
    xmlFile:setBool(root .. ".rakeClear", s.rakeClear)
    xmlFile:setString(root .. ".rakeCrops", s.rakeCrops)
    xmlFile:setBool(root .. ".debug", s.debug)
    local i = 0
    for _, entry in pairs(CornStalkSpread.savedRates) do
        local key = string.format("%s.learned.rate(%d)", root, i)
        xmlFile:setString(key .. "#map", entry.map)
        xmlFile:setString(key .. "#crop", entry.crop)
        xmlFile:setFloat(key .. "#litersPerArea", entry.rate)
        xmlFile:setFloat(key .. "#delay", entry.delay)
        i = i + 1
    end
    xmlFile:save()
    xmlFile:delete()
    CornStalkSpread.ratesChanged = false
end

function CornStalkSpread.getSettings()
    return CornStalkSpread.settings or CornStalkSpread.loadSettings()
end

---------------------------------------------------------------------------------------------
-- Fill type helpers
---------------------------------------------------------------------------------------------

CornStalkSpread.windrowCache = {}

-- Returns the windrow (swath) fill type for the combine's drop fill type, or nil.
function CornStalkSpread.getWindrowFillType(dropFillType)
    local cached = CornStalkSpread.windrowCache[dropFillType]
    if cached ~= nil then
        return cached or nil
    end

    local result = nil
    local fruitType = g_fruitTypeManager:getFruitTypeByFillTypeIndex(dropFillType)
    if fruitType ~= nil then
        result = g_fruitTypeManager:getWindrowFillTypeIndexByFruitTypeIndex(fruitType.index)
    end

    if result == nil then
        -- The drop fill type may already be the windrow fill type itself.
        for _, ft in ipairs(g_fruitTypeManager:getFruitTypes()) do
            if g_fruitTypeManager:getWindrowFillTypeIndexByFruitTypeIndex(ft.index) == dropFillType then
                result = dropFillType
                break
            end
        end
    end

    CornStalkSpread.windrowCache[dropFillType] = result or false
    return result
end

-- Which crop is being harvested right now.
function CornStalkSpread.getHarvestedFruitType(vehicle, dropFillType)
    local spec = vehicle.spec_combine
    local fruitTypeIndex = spec.lastCuttersInputFruitType
    if fruitTypeIndex ~= nil and fruitTypeIndex ~= FruitType.UNKNOWN then
        return fruitTypeIndex
    end

    local fruitType = g_fruitTypeManager:getFruitTypeByFillTypeIndex(dropFillType)
    if fruitType ~= nil then
        return fruitType.index
    end
    return nil
end

---------------------------------------------------------------------------------------------
-- Geometry helpers
---------------------------------------------------------------------------------------------

-- Work area as a parallelogram: origin plus the two edge vectors.
local function getAreaShape(workArea)
    local sx, sy, sz = getWorldTranslation(workArea.start)
    local wx, wy, wz = getWorldTranslation(workArea.width)
    local hx, hy, hz = getWorldTranslation(workArea.height)
    return { sx, sy, sz, wx - sx, wy - sy, wz - sz, hx - sx, hy - sy, hz - sz }
end

-- u runs across the width, v across the depth, both 0..1.
local function pointInArea(shape, u, v)
    return shape[1] + u * shape[4] + v * shape[7],
           shape[2] + u * shape[5] + v * shape[8],
           shape[3] + u * shape[6] + v * shape[9]
end

local function finishPending(pending, dropped)
    return math.min(math.max(pending - dropped, 0), CornStalkSpread.MAX_PENDING)
end

-- The game fills a line from where the last drop on it stopped (lineOffset). Passing the
-- returned offset back on the next call keeps the material spreading along the whole line
-- instead of always starting again at the same end.
local function dropAlongLine(vehicle, liters, fillType, x1, y1, z1, x2, y2, z2, lineOffset, debug, r, g, b)
    local dropped, newOffset = DensityMapHeightUtil.tipToGroundAroundLine(vehicle, liters, fillType,
        x1, y1, z1, x2, y2, z2, 0, nil, lineOffset, false, nil, false)

    if debug then
        drawDebugLine(x1, y1 + 0.5, z1, r, g, b, x2, y2 + 0.5, z2, r, g, b)
    end

    return dropped or 0, newOffset
end

-- Drops into 'count' of the 'total' segments, continuing round-robin from where the last
-- call stopped, so small amounts still end up spread over every segment.
local function dropRoundRobin(vehicle, state, pending, fillType, total, getLine, settings, r, g, b)
    local minLiters = math.max(g_densityMapHeightManager:getMinValidLiterValue(fillType), 0.001)
    local count = math.min(total, math.floor(pending / minLiters))
    if count < 1 then
        return pending
    end

    if state.total ~= total then
        state.total = total
        state.next = 1
        state.offsets = {}
    end

    local litersEach = pending / count
    local dropped = 0
    for _ = 1, count do
        local index = state.next
        local x1, y1, z1, x2, y2, z2 = getLine(index)
        local amount, offset = dropAlongLine(vehicle, litersEach, fillType,
            x1, y1, z1, x2, y2, z2, state.offsets[index], settings.debug, r, g, b)
        state.offsets[index] = offset
        dropped = dropped + amount
        state.next = (index % total) + 1
    end

    return finishPending(pending, dropped)
end

local function getNow()
    if g_currentMission ~= nil and g_currentMission.time ~= nil then
        return g_currentMission.time
    end
    return g_time or 0
end

---------------------------------------------------------------------------------------------
-- Learning: how many liters of straw this combine makes per unit of cut area, per crop.
-- The header drops its share right when it cuts, using this rate, instead of waiting for the
-- combine's delayed straw flow. The combine's delay (cut -> straw out) is measured, and straw
-- from the last 30 s is matched against the area cut one delay earlier, so the rate is not
-- biased by the delay.
---------------------------------------------------------------------------------------------

CornStalkSpread.LEARN_WINDOW = 30000
CornStalkSpread.BUCKET_MS = 250
CornStalkSpread.PIPE_EMPTY_MS = 2000

local function getLearn(spec, fruitTypeIndex)
    spec.learn = spec.learn or {}
    local learn = spec.learn[fruitTypeIndex]
    if learn == nil then
        learn = { area = {}, liters = {}, delay = nil, areaStart = nil, lastLiters = -math.huge, lastArea = -math.huge }
        spec.learn[fruitTypeIndex] = learn
    end
    return learn
end

local function addToBucket(buckets, now, value)
    local key = math.floor(now / CornStalkSpread.BUCKET_MS)
    buckets[key] = (buckets[key] or 0) + value
end

local function sumBuckets(buckets, fromTime, toTime)
    local fromKey = math.floor(fromTime / CornStalkSpread.BUCKET_MS)
    local toKey = math.floor(toTime / CornStalkSpread.BUCKET_MS)
    local total = 0
    for key, value in pairs(buckets) do
        if key > fromKey and key <= toKey then
            total = total + value
        end
    end
    return total
end

local function pruneBuckets(buckets, beforeTime)
    local beforeKey = math.floor(beforeTime / CornStalkSpread.BUCKET_MS)
    for key in pairs(buckets) do
        if key < beforeKey then
            buckets[key] = nil
        end
    end
end

function CornStalkSpread.addLearnArea(spec, fruitTypeIndex, area)
    local learn = getLearn(spec, fruitTypeIndex)
    local now = getNow()
    -- Cutting starts while no straw is coming out: time it until the straw arrives.
    if learn.areaStart == nil and now - learn.lastLiters > CornStalkSpread.PIPE_EMPTY_MS
        and now - learn.lastArea > CornStalkSpread.PIPE_EMPTY_MS then
        learn.areaStart = now
    end
    learn.lastArea = now
    addToBucket(learn.area, now, area)
end

function CornStalkSpread.addLearnLiters(spec, fruitTypeIndex, liters)
    local learn = getLearn(spec, fruitTypeIndex)
    local now = getNow()
    if learn.areaStart ~= nil then
        local sample = now - learn.areaStart
        learn.delay = learn.delay == nil and sample or (learn.delay * 0.7 + sample * 0.3)
        learn.firstLearnTime = learn.firstLearnTime or now
        learn.areaStart = nil
    end
    learn.lastLiters = now
    addToBucket(learn.liters, now, liters)
    pruneBuckets(learn.area, now - CornStalkSpread.LEARN_WINDOW - (learn.delay or 0) - 5000)
    pruneBuckets(learn.liters, now - CornStalkSpread.LEARN_WINDOW - 5000)
end

-- Liters per cut area unit, or nil while still learning.
function CornStalkSpread.getLitersPerArea(spec, fruitTypeIndex)
    local learn = spec.learn ~= nil and spec.learn[fruitTypeIndex] or nil
    if learn == nil or learn.delay == nil then
        -- Not learned on this combine yet: use the rate saved from earlier sessions.
        local saved = CornStalkSpread.getSavedRate(fruitTypeIndex)
        return saved ~= nil and saved.rate or nil
    end
    local now = getNow()
    -- Freshly learning with only a few seconds of data: a saved rate is more reliable.
    if now - (learn.firstLearnTime or now) < 10000 then
        local saved = CornStalkSpread.getSavedRate(fruitTypeIndex)
        if saved ~= nil then
            return saved.rate
        end
    end
    local window = CornStalkSpread.LEARN_WINDOW
    local liters = sumBuckets(learn.liters, now - window, now)
    local area = sumBuckets(learn.area, now - window - learn.delay, now - learn.delay)
    if liters <= 0 or area <= 0 then
        return learn.lastRate
    end
    learn.lastRate = liters / area
    -- Remember it for next session (only from a reasonably full window).
    if now - (learn.lastStored or -math.huge) > 10000 and now - (learn.firstLearnTime or now) > 10000 then
        learn.lastStored = now
        CornStalkSpread.storeRate(fruitTypeIndex, learn.lastRate, learn.delay)
    end
    return learn.lastRate
end

---------------------------------------------------------------------------------------------
-- Stats (csStats): compare swath and chopper amounts for the same cut area.
---------------------------------------------------------------------------------------------

CornStalkSpread.stats = {}

function CornStalkSpread.addStat(fruitTypeIndex, key, value)
    if fruitTypeIndex == nil or value == nil or value == 0 then
        return
    end
    local entry = CornStalkSpread.stats[fruitTypeIndex]
    if entry == nil then
        entry = { cutAreaSwath = 0, cutAreaChopper = 0, swathLiters = 0, chopperLiters = 0, headerDropped = 0, rearDropped = 0 }
        CornStalkSpread.stats[fruitTypeIndex] = entry
    end
    entry[key] = entry[key] + value
end

---------------------------------------------------------------------------------------------
-- Dropping
---------------------------------------------------------------------------------------------

-- Even line along the middle of one header cut area, split into segments.
function CornStalkSpread.dropAtHeader(vehicle, state, pending, fillType, workArea, settings)
    local perArea = settings.headerSegmentsPerArea
    local shape = getAreaShape(workArea)

    local function getLine(index)
        local i = index - 1
        local x1, y1, z1 = pointInArea(shape, i / perArea, 0.5)
        local x2, y2, z2 = pointInArea(shape, (i + 1) / perArea, 0.5)
        return x1, y1, z1, x2, y2, z2
    end

    return dropRoundRobin(vehicle, state, pending, fillType, perArea, getLine, settings, 0, 1, 0)
end

-- Spread across the chopper's area behind the combine.
-- A strip rearWidth wide and rearDepth deep, centered on the chopper area and lined up with
-- the combine (not with the chopper area's own shape, which may be narrow).
local function getRearShape(vehicle, chopperArea, settings)
    local area = getAreaShape(chopperArea)
    if settings.rearWidth <= 0 or vehicle.rootNode == nil then
        return area
    end
    local cx, cy, cz = pointInArea(area, 0.5, 0.5)
    local lx, ly, lz = localDirectionToWorld(vehicle.rootNode, 1, 0, 0)
    local fx, fy, fz = localDirectionToWorld(vehicle.rootNode, 0, 0, 1)
    local w, d = settings.rearWidth, settings.rearDepth
    return {
        cx - lx * w / 2 - fx * d / 2, cy, cz - lz * w / 2 - fz * d / 2,
        lx * w, 0, lz * w,
        fx * d, 0, fz * d
    }
end

function CornStalkSpread.dropBehind(vehicle, spec, pending, fillType, chopperArea, settings)
    local segments = settings.rearSegments
    local shape = getRearShape(vehicle, chopperArea, settings)

    local function getLine(index)
        local v = 0.25 + 0.5 * (((index * 7) % segments) / math.max(segments - 1, 1))
        local x1, y1, z1 = pointInArea(shape, (index - 1) / segments, v)
        local x2, y2, z2 = pointInArea(shape, index / segments, v)
        return x1, y1, z1, x2, y2, z2
    end

    return dropRoundRobin(vehicle, spec.rearState, pending, fillType, segments,
        getLine, settings, 1, 0.6, 0)
end

-- Uses up header drops made at least one combine delay ago (the straw arriving now came from
-- that cut). Returns how many liters of the wanted header share were already dropped.
function CornStalkSpread.consumeHeaderCredit(spec, fruitTypeIndex, wanted)
    local learn = spec.learn ~= nil and spec.learn[fruitTypeIndex] or nil
    local delay = learn ~= nil and learn.delay or nil
    if delay == nil then
        local saved = CornStalkSpread.getSavedRate(fruitTypeIndex)
        delay = saved ~= nil and saved.delay or 0
    end
    local latest = getNow() - delay + CornStalkSpread.BUCKET_MS
    local covered = 0
    local queue = spec.creditQueue
    while wanted - covered > 0 and #queue > 0 and queue[1].time <= latest do
        local entry = queue[1]
        local take = math.min(entry.liters, wanted - covered)
        entry.liters = entry.liters - take
        covered = covered + take
        if entry.liters <= 0.0001 then
            table.remove(queue, 1)
        end
    end
    spec.headerCredit = math.max((spec.headerCredit or 0) - covered, 0)
    return covered
end

-- Is the header drop running for this crop on this combine? (A hooked header has cut it and the
-- liters-per-area rate is known.) While true, the combine only drops the rear share.
function CornStalkSpread.isHeaderDropActive(spec, fruitTypeIndex, settings)
    return fruitTypeIndex ~= nil and settings.headerFruits[fruitTypeIndex] and settings.headerShare > 0
        and spec.headerSeen and CornStalkSpread.getLitersPerArea(spec, fruitTypeIndex) ~= nil
end

-- Combine side: the straw coming out of the chopper (delayed by the threshing system).
function CornStalkSpread.handleChoppedStraw(vehicle, spec, chopperArea, liters, dropFillType)
    local settings = CornStalkSpread.getSettings()

    local windrowFillType = CornStalkSpread.getWindrowFillType(dropFillType)
    if windrowFillType == nil then
        return
    end

    if spec.fillType ~= windrowFillType then
        -- Only a real crop change resets the header balance, not the first straw of a session.
        if spec.fillType ~= nil then
            spec.headerCredit = 0
            spec.creditQueue = {}
        end
        spec.fillType = windrowFillType
        spec.rearPending = 0
        spec.rearState = {}
    end

    local fruitTypeIndex = CornStalkSpread.getHarvestedFruitType(vehicle, dropFillType)
    if fruitTypeIndex == nil then
        return
    end
    spec.lastFruitTypeIndex = fruitTypeIndex
    CornStalkSpread.addLearnLiters(spec, fruitTypeIndex, liters)
    CornStalkSpread.addStat(fruitTypeIndex, "chopperLiters", liters)

    local isHeaderCrop = settings.headerFruits[fruitTypeIndex] == true
    if isHeaderCrop and (spec.headerCredit or 0) > 0 then
        -- The header already dropped its share of this straw when it cut the crop (one combine
        -- delay ago). Whatever the header did not cover goes out the back.
        local covered = CornStalkSpread.consumeHeaderCredit(spec, fruitTypeIndex, liters * settings.headerShare)
        spec.rearPending = spec.rearPending + liters - covered
    elseif settings.spreadOtherCrops or isHeaderCrop then
        spec.rearPending = spec.rearPending + liters
    else
        return
    end

    if spec.rearPending > 0 then
        local before = spec.rearPending
        spec.rearPending = CornStalkSpread.dropBehind(vehicle, spec, spec.rearPending, windrowFillType, chopperArea, settings)
        CornStalkSpread.addStat(fruitTypeIndex, "rearDropped", math.max(before - spec.rearPending, 0))
    end
end

-- Header side: called right when the header cuts crop (see CornStalkHeader.lua).
function CornStalkSpread.handleHeaderCut(combine, cutter, cutterState, workArea, area)
    local combineSpec = combine.spec_combine
    local spec = combine[CornStalkSpread.SPEC_TABLE]
    if combineSpec == nil or spec == nil then
        return
    end

    local fruitTypeIndex = nil
    if cutter.spec_cutter ~= nil then
        fruitTypeIndex = cutter.spec_cutter.currentInputFruitType
    end
    if fruitTypeIndex == nil or fruitTypeIndex == FruitType.UNKNOWN then
        fruitTypeIndex = combineSpec.lastCuttersInputFruitType
    end
    if fruitTypeIndex == nil or fruitTypeIndex == FruitType.UNKNOWN then
        fruitTypeIndex = spec.lastFruitTypeIndex
    end
    if fruitTypeIndex == nil or fruitTypeIndex == FruitType.UNKNOWN then
        return
    end

    if combineSpec.isSwathActive == true then
        CornStalkSpread.addStat(fruitTypeIndex, "cutAreaSwath", area)
        return
    end

    CornStalkSpread.addStat(fruitTypeIndex, "cutAreaChopper", area)
    CornStalkSpread.addLearnArea(spec, fruitTypeIndex, area)
    spec.headerSeen = true

    local settings = CornStalkSpread.getSettings()
    if not CornStalkSpread.isHeaderDropActive(spec, fruitTypeIndex, settings) then
        return
    end

    local windrowFillType = g_fruitTypeManager:getWindrowFillTypeIndexByFruitTypeIndex(fruitTypeIndex)
    if windrowFillType == nil then
        return
    end

    local state = cutterState.areas[workArea]
    if state == nil or state.fillType ~= windrowFillType then
        state = { fillType = windrowFillType, pending = 0, drop = {} }
        cutterState.areas[workArea] = state
    end

    -- Don't run far ahead of the straw actually coming through (estimate too high): the
    -- header pauses until the combine's output has caught up.
    local credit = spec.headerCredit or 0
    if credit > CornStalkSpread.MAX_HEADER_CREDIT then
        return
    end

    local liters = area * CornStalkSpread.getLitersPerArea(spec, fruitTypeIndex) * settings.headerShare
    local before = state.pending + liters
    state.pending = CornStalkSpread.dropAtHeader(cutter, state.drop, before, windrowFillType, workArea, settings)
    local dropped = math.max(before - state.pending, 0)
    if dropped > 0 then
        spec.headerCredit = credit + dropped
        table.insert(spec.creditQueue, { time = getNow(), liters = dropped })
    end
    CornStalkSpread.addStat(fruitTypeIndex, "headerDropped", dropped)
end

---------------------------------------------------------------------------------------------
-- Specialization
---------------------------------------------------------------------------------------------

function CornStalkSpread.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Combine, specializations)
end

function CornStalkSpread.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", CornStalkSpread)
end

function CornStalkSpread.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "processCombineChopperArea", CornStalkSpread.processCombineChopperArea)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "processCombineSwathArea", CornStalkSpread.processCombineSwathArea)
end

function CornStalkSpread:onLoad(savegame)
    local spec = self[CornStalkSpread.SPEC_TABLE]
    spec.rearPending = 0
    spec.fillType = nil
    spec.lastUpdate = nil
    spec.rearState = {}
    spec.learn = {}
    spec.headerSeen = false
    spec.headerCredit = 0
    spec.creditQueue = {}
end

function CornStalkSpread:processCombineChopperArea(superFunc, workArea, ...)
    local combineSpec = self.spec_combine
    local params = combineSpec.workAreaParameters
    local liters = params.litersToDrop or 0
    local dropFillType = params.dropFillType
    local swathActive = combineSpec.isSwathActive == true

    local result1, result2, result3 = superFunc(self, workArea, ...)

    -- The game's own chopper handling returns 0 when it did not chop anything (e.g. swath on).
    local chopped = result1 == nil or type(result1) ~= "number" or result1 > 0

    if self.isServer and liters > 0 and dropFillType ~= nil and dropFillType ~= FillType.UNKNOWN then
        local spec = self[CornStalkSpread.SPEC_TABLE]
        -- Combines with more than one chopper area: only count the liters once per update.
        local updateId = g_updateLoopIndex or g_time
        if spec ~= nil and spec.lastUpdate ~= updateId then
            spec.lastUpdate = updateId
            if swathActive or not chopped then
                -- Swath is on: leave it to the game (counted for csStats in processCombineSwathArea).
            else
                local ok, err = pcall(CornStalkSpread.handleChoppedStraw, self, spec, workArea, liters, dropFillType)
                if not ok then
                    Logging.error("[CornStalkSpread] %s", tostring(err))
                end
            end
        end
    end

    return result1, result2, result3
end

-- Only for csStats: how much straw the game puts in the swath.
function CornStalkSpread:processCombineSwathArea(superFunc, workArea, ...)
    local combineSpec = self.spec_combine
    local params = combineSpec.workAreaParameters
    local liters = params.litersToDrop or 0
    local dropFillType = params.dropFillType

    local result1, result2, result3 = superFunc(self, workArea, ...)

    if self.isServer and combineSpec.isSwathActive == true and liters > 0 and dropFillType ~= nil then
        local spec = self[CornStalkSpread.SPEC_TABLE]
        local updateId = g_updateLoopIndex or g_time
        if spec ~= nil and spec.lastSwathUpdate ~= updateId then
            spec.lastSwathUpdate = updateId
            pcall(function()
                CornStalkSpread.addStat(CornStalkSpread.getHarvestedFruitType(self, dropFillType), "swathLiters", liters)
            end)
        end
    end

    return result1, result2, result3
end
