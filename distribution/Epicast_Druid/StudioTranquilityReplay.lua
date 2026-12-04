local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("StudioTranquilityReplay.lua",function(...)
local Desktop
-- Developer replay on the normal Restoration HUD. Load after the slash handler.
do
    local _, E = ...
    local normal = SlashCmdList.EPICAST
    local driver, run
    local sequence = 0
    local function occupied(fn)
        if not fn then return false end
        local ok, value = pcall(fn, "player")
        return not ok or (issecretvalue and issecretvalue(value)) or (value ~= nil and value ~= false)
    end
    local function stop(interrupted)
        local test = run
        if not test then return end
        run = nil
        driver:Hide()
        driver:UnregisterAllEvents()
        if test.started then
            E.HandleBoundEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", test.guid, 740)
        end
        if interrupted then
            E.Message("Tranquility replay stopped.")
        else
            E.Message(string.format("Tranquility replay | tier %d | warmup pages requested at start %d/%d | preceding frame %.1f ms | first frame %.1f ms | worst opening frame (0.5 s) %.1f ms",
                test.tier, test.requested, test.total, test.preceding, test.first, test.worst))
        end
    end
    local function update(_, elapsed)
        local test = run
        if not test then return end
        if InCombatLockdown() or not test.entry.frame:IsVisible() then stop(true); return end
        if not test.started then
            test.tier = test.entry.restorationSegments.size
            local manifest = E.StudioRestorationWarmup
            local plan = manifest and manifest.sizes[test.tier] or {}
            local textures = test.entry.crestWarmupTextures or {}
            test.total, test.requested = #plan, 0
            for i = 1, #plan do
                if textures[i] and textures[i]:GetTexture() then test.requested = test.requested + 1 end
            end
            test.preceding = elapsed * 1000
            test.started = true
            E.HandleBoundEvent("UNIT_SPELLCAST_CHANNEL_START", "player", test.guid, 740)
            return
        end
        if test.age < .5 then
            test.first = test.first or elapsed * 1000
            test.worst = math.max(test.worst, elapsed * 1000)
        end
        test.age = test.age + elapsed
        if test.age >= 8 then stop(false) end
    end
    SlashCmdList.EPICAST = function(text, ...)
        local command = (text or ""):lower():match("^%s*(.-)%s*$")
        if command ~= "tranqtest" then return normal(text, ...) end
        if run then E.Message("Tranquility replay is already running."); return end
        local entry = E.ready and E.GetEntry("spells", "restoration", "DRUID")
        if (not E.devMode and not E.OpenCrestTest) or E.ActiveClass() ~= "DRUID" or not entry or not entry.frame:IsVisible()
            or not entry.artworkSegmentsActive or not entry.restorationSegments.animate then
            E.Message("Enable developer mode and show the animated Restoration crest to run this replay."); return
        end
        if InCombatLockdown() or occupied(UnitCastingInfo) or occupied(UnitChannelInfo) or occupied(UnitIsDeadOrGhost) then
            E.Message("Run the replay while alive, out of combat, and between casts."); return
        end
        if not driver then
            driver = CreateFrame("Frame")
            driver:SetScript("OnUpdate", update)
            driver:SetScript("OnEvent", function() stop(true) end)
        end
        sequence = sequence + 1
        run = { entry = entry, guid = "Epicast-Tranquility-Replay-"..sequence, age = 0, worst = 0 }
        driver:RegisterEvent("PLAYER_REGEN_DISABLED")
        driver:RegisterEvent("PLAYER_LEAVING_WORLD")
        driver:RegisterEvent("PLAYER_DEAD")
        for _, event in ipairs({"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_SUCCEEDED"}) do
            driver:RegisterUnitEvent(event, "player")
        end
        driver:Show()
    end
end

end,"",0)
end
