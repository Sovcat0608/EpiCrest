local _, E = ...
local modules, packs = {}, {}
local rank = {
    ["ArcaneData.lua"] = 1,
    ["MageRebootData.lua"] = 2,
    ["ClassSpecs.lua"] = 3,
    ["Model.lua"] = 4,
    ["CrestBakes.lua"] = 5,
    ["CrestEffects.lua"] = 6,
    ["IndependentLayout.lua"] = 7,
    ["Effects.lua"] = 8,
    ["NativeSmoke.xml"] = 9,
    ["NativeEffects.lua"] = 10,
    ["CooldownBuffs.lua"] = 11,
    ["CooldownVisibility.lua"] = 12,
    ["BoundEffects.lua"] = 13,
    ["AddedEffects.lua"] = 14,
    ["RestorationIdleData.lua"] = 15,
    ["RestorationIdle.lua"] = 16,
    ["RestorationSegmentsData.lua"] = 17,
    ["CrestWarmup.lua"] = 18,
    ["RestorationSegments.lua"] = 19,
    ["DruidSisters.lua"] = 20,
    ["MageReboot.lua"] = 21,
    ["Resources.lua"] = 22,
    ["StudioModel.lua"] = 23,
    ["StudioRender.lua"] = 24,
    ["Options.lua"] = 25,
    ["StudioCustomLibrary.lua"] = 26,
    ["@delivery"] = 27,
    ["StudioRestorationWarmup.lua"] = 28,
    ["Core.lua"] = 29,
    ["StudioTranquilityReplay.lua"] = 30,
    ["CrestTest.lua"] = 31,
}
local function add(name, run, bank, sequence)
    local priority = assert(rank[name], "Unsupported Epicast module: " .. name)
    modules[#modules+1] = {priority, bank or "", sequence or 0, run}
end
E.QueueClassModule = add
function E.HasClassPack(class) return packs[class] == true end
function Epicast_RegisterClassPack(name, class, api, version)
    if version ~= "0.1.0-beta.21" then
        print("|cffffcc00Epicast:|r " .. name .. " needs core from the same build.")
        return nil
    end
    if api ~= 1 or not modules or name ~= "Epicast_" .. class:sub(1,1) .. class:sub(2):lower() then
        return nil
    end
    packs[class] = true
    return add
end
function E.StartClassPacks()
    if not modules then return end
    -- The shared effect dispatcher calls these even on a different class.
    local function noop() end
    E.UpdateDruidSisters, E.StopDruidSisters, E.PlayDruidSisters = noop, noop, noop
    E.UpdateMageReboot, E.StopMageReboot, E.PlayMageReboot = noop, noop, noop
    E.ApplyRestorationSegments, E.HideRestorationSegments, E.SyncRestorationSignals = noop, noop, noop
    table.sort(modules, function(a,b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    for _, module in ipairs(modules) do module[4]("Epicast", E) end
    modules = nil
    local allowed = E.SetAllowed
    E.SetAllowed = function(db,role,preview)
        if role == "spells" and not E.HasClassPack(E.ActiveClass()) then return false end
        return allowed(db,role,preview)
    end
    for _, art in ipairs(E.artworks) do
        local pack = E.DruidArtworks[art.id] and "DRUID" or E.MageSpecSlots[art.id] and "MAGE"
        if pack and not E.HasClassPack(pack) then art.path=nil; art.pending=true end
    end
end
