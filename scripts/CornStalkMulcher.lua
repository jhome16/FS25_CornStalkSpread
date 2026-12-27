-- Corn Stalk Spread: mulcher part.
-- Keeps straw/stalk piles on the ground when a mulcher drives over them, so you can
-- combine -> mulch -> rake the straw into a windrow.
-- While a mulcher processes its work area, any pile clear/remove call (DensityMapHeightUtil
-- functions with "clear" or "remove" in their name) is skipped. The mulching itself still happens.

CornStalkMulcher = {}

CornStalkMulcher.SPEC_TABLE = "spec_" .. g_currentModName .. ".cornStalkMulcher"
CornStalkMulcher.reported = {}

function CornStalkMulcher.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Mulcher, specializations)
end

function CornStalkMulcher.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "processMulcherArea", CornStalkMulcher.processMulcherArea)
end

local function shouldBlock(name)
    local lower = string.lower(name)
    return string.find(lower, "clear", 1, true) ~= nil or string.find(lower, "remove", 1, true) ~= nil
end

function CornStalkMulcher:processMulcherArea(superFunc, workArea, ...)
    if not self.isServer or CornStalkSpread == nil or DensityMapHeightUtil == nil
        or not CornStalkSpread.getSettings().mulcherKeepsStraw then
        return superFunc(self, workArea, ...)
    end

    -- Swap the pile-removing functions for no-ops while the mulcher works, then put them back.
    local saved = {}
    for name, func in pairs(DensityMapHeightUtil) do
        if type(func) == "function" and shouldBlock(name) then
            saved[name] = func
            DensityMapHeightUtil[name] = function()
                if not CornStalkMulcher.reported[name] then
                    CornStalkMulcher.reported[name] = true
                    Logging.info("[CornStalkSpread] Mulcher tried DensityMapHeightUtil.%s, skipped (straw kept)", name)
                end
                return 0, 0
            end
        end
    end

    local results = { pcall(superFunc, self, workArea, ...) }

    for name, func in pairs(saved) do
        DensityMapHeightUtil[name] = func
    end

    if not results[1] then
        error(results[2], 0)
    end
    return unpack(results, 2)
end
