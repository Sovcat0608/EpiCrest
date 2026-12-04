local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("CrestWarmup.lua",function(...)
local Desktop
local _, E = ...
if E.QueueCrestWarmup then return end

local jobs = {}
local driver
local function updateDriver()
    if not driver then return end
    local shown = next(jobs) ~= nil and not InCombatLockdown()
    if driver:IsShown() ~= shown then driver:SetShown(shown) end
end

function E.ReleaseCrestWarmup(entry)
    local tester = entry.crestTester
    if tester then
        tester.crestTestWarmups[entry] = nil
        entry.crestTester = nil
    end
    jobs[entry] = nil
    if entry.crestWarmupKey then
        for _, texture in ipairs(entry.crestWarmupTextures) do texture:SetTexture(nil) end
        entry.crestWarmupKey = nil
    end
    updateDriver()
end

local function prepare(entry, job)
    local textures = entry.crestWarmupTextures
    local pending = textures[job.page - 1]
    local now = GetTime()
    if job.pages[job.page] and (not pending or not pending.IsObjectLoaded or pending:IsObjectLoaded()
        or now >= job.nextRequest) then
        local texture = textures[job.page]
        if not texture then
            texture = entry.frame:CreateTexture()
            texture:SetPoint("TOPLEFT")
            texture:SetSize(1, 1)
            texture:SetAlpha(0)
            if texture.SetBlockingLoadsRequested then texture:SetBlockingLoadsRequested(false) end
            textures[job.page] = texture
        end
        texture:SetTexture(job.pages[job.page])
        job.page = job.page + 1
        job.nextRequest = now + .05
    end
    if job.prepare then
        if not job.prepare(job.step) then job.prepare = nil end
        job.step = job.step + 1
    end
    if not job.pages[job.page] and not job.prepare then jobs[entry] = nil end
end

function E.IsCrestTestWarmupReady(frame)
    for record in pairs(frame.crestTestWarmups) do
        if jobs[record] then return false end
        for index = 1, record.crestTestPageCount do
            local texture = record.crestWarmupTextures[index]
            if texture.IsObjectLoaded and not texture:IsObjectLoaded() then return false end
        end
    end
    return true
end

-- A pack supplies resolved texture filenames ordered by first use. The key
-- must change with the pack, size tier, or any settings that change its plan.
function E.QueueCrestWarmup(entry, key, orderedPaths, prepareNext)
    if entry.preview or entry.libraryPreview or not entry.frame:IsVisible() then return end
    if entry.crestWarmupKey == key then return end
    E.ReleaseCrestWarmup(entry)

    local paths, seen = {}, {}
    for _, path in ipairs(orderedPaths) do
        if not seen[path] then
            paths[#paths + 1] = path
            seen[path] = true
        end
    end
    local tester = entry.frame
    while tester and not tester.crestTestWarmups do tester = tester:GetParent() end
    if tester then
        entry.crestTester, entry.crestTestPageCount = tester, #paths
        tester.crestTestWarmups[entry] = true
    end
    entry.crestWarmupKey = key
    entry.crestWarmupTextures = entry.crestWarmupTextures or {}
    jobs[entry] = { pages = paths, page = 1, prepare = prepareNext, step = 1 }

    if not driver then
        driver = CreateFrame("Frame")
        driver:RegisterEvent("PLAYER_REGEN_ENABLED")
        driver:SetScript("OnEvent", updateDriver)
        driver:SetScript("OnUpdate", function()
            if not InCombatLockdown() then
                local target, job = next(jobs)
                for candidate, queued in pairs(jobs) do
                    if candidate.crestTester then target, job = candidate, queued; break end
                end
                if target then
                    if target.frame:IsVisible() then prepare(target, job)
                    else E.ReleaseCrestWarmup(target) end
                end
            end
            updateDriver()
        end)
    end
    updateDriver()
end

end,"",0)
end
