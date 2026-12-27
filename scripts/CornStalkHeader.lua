-- Corn Stalk Spread: header part.
-- Lets the header drop its share of the stalks right when it cuts, instead of waiting for the
-- combine's delayed straw flow. The amount and the drop itself are handled in CornStalkSpread.lua.

CornStalkHeader = {}

CornStalkHeader.SPEC_TABLE = "spec_" .. g_currentModName .. ".cornStalkHeader"

function CornStalkHeader.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Cutter, specializations)
end

function CornStalkHeader.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", CornStalkHeader)
end

function CornStalkHeader.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "processCutterArea", CornStalkHeader.processCutterArea)
end

function CornStalkHeader:onLoad(savegame)
    local spec = self[CornStalkHeader.SPEC_TABLE]
    spec.areas = {}
    spec.failed = false
end

-- The combine this header feeds: itself (built-in header) or the vehicle it is attached to.
local function getCombine(cutter)
    if cutter.spec_combine ~= nil then
        return cutter
    end
    local attacher = cutter.getAttacherVehicle ~= nil and cutter:getAttacherVehicle() or nil
    if attacher ~= nil and attacher.spec_combine ~= nil then
        return attacher
    end
    return nil
end

function CornStalkHeader:processCutterArea(superFunc, workArea, ...)
    local realArea, area, extra = superFunc(self, workArea, ...)

    local spec = self[CornStalkHeader.SPEC_TABLE]
    if self.isServer and spec ~= nil and not spec.failed and CornStalkSpread ~= nil
        and type(realArea) == "number" and realArea > 0 then
        local combine = getCombine(self)
        if combine ~= nil then
            local ok, err = pcall(CornStalkSpread.handleHeaderCut, combine, self, spec, workArea, realArea)
            if not ok then
                spec.failed = true
                Logging.error("[CornStalkSpread] Header drop failed: %s", tostring(err))
            end
        end
    end

    return realArea, area, extra
end
