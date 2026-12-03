local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("StudioCustomLibrary.lua",function(...)
local Desktop
local _, E = ...

local function positionNativeCanvas(canvas)
    local artwork = canvas.artwork
    local offset = 0
    if artwork then
        local phase = E.GetArtworkPhase(artwork)
        if phase then
            local rising = phase < 3
            local leg = artwork.legs[rising and 1 or 2]
            local progress = not (artwork.canvasHover or artwork.testHover) and leg.GetSmoothProgress and leg:GetSmoothProgress()
            if not progress then
                local t = (phase % 3) / 3
                progress = t*t*(3-2*t)
            end
            offset = artwork.host:GetHeight() * .012 * (rising and (2*progress-1) or (1-2*progress))
        end
    end
    local y = canvas.restY + offset
    if canvas.lastY ~= y then
        canvas:SetPoint("CENTER", canvas.anchor, "CENTER", 0, y)
        canvas.lastY = y
    end
end

local function useNativeCanvas(entry, canvas, artwork, width, height)
    local host = artwork and artwork.host
    if canvas.artwork ~= artwork then
        canvas.artwork = artwork
        if host and not canvas.watchedHosts[host] then
            canvas.watchedHosts[host] = true
            host:HookScript("OnHide", function()
                if canvas.artwork == artwork then canvas:Hide() end
            end)
            host:HookScript("OnShow", function()
                if canvas.artwork == artwork then canvas:Show() end
            end)
        end
    end
    if canvas.widthAtAnchor ~= width or canvas.heightAtAnchor ~= height then
        canvas:SetSize(width, height)
        canvas.widthAtAnchor, canvas.heightAtAnchor = width, height
    end
    canvas.restY = 30 * entry.art:GetWidth() / 225
    -- This stores geometry. Changing its level with the artwork would also
    -- move the levels of already attached effect frames in FrameXML.
    local level = entry.frame:GetFrameLevel()+1
    if canvas:GetFrameLevel() ~= level then canvas:SetFrameLevel(level) end
    local alpha,shown = host and host:GetAlpha() or entry.alpha, not host or host:IsShown()
    if canvas:GetAlpha() ~= alpha then canvas:SetAlpha(alpha) end
    if canvas:IsShown() ~= shown then canvas:SetShown(shown) end
    positionNativeCanvas(canvas)
end

-- Keep native sprites outside the translated artwork subtree. Anchor once
-- per rendered frame using the existing hover phase. Desktop already
-- evaluates the artwork transform once for its entire render tree.
function E.GetCustomEffectCanvas(entry, width, height)
    entry = entry.customEffectOwner or entry
    local artwork = entry.mageReboot and entry.mageReboot.enabled and entry.mageReboot or entry.druidSister
    local host = artwork and artwork.enabled and artwork.host
    if not Desktop then
        local canvas = entry.customEffectCanvas
        if not canvas then
            canvas = CreateFrame("Frame", nil, entry.frame)
            canvas:EnableMouse(false)
            canvas.anchor = entry.art
            canvas.watchedHosts = {}
            canvas:SetScript("OnUpdate", positionNativeCanvas)
            entry.customEffectCanvas = canvas
        end
        useNativeCanvas(entry, canvas, host and artwork, width, height)
        return canvas
    end

    local parent = host or entry.frame
    local anchor = host or entry.art
    local bottom = (anchor:GetHeight()-height)/2
    if not host then bottom = bottom + 30*entry.art:GetWidth()/225 end

    local canvas = entry.customEffectCanvas
    if not canvas then
        canvas = CreateFrame("Frame", nil, parent)
        canvas:EnableMouse(false)
        entry.customEffectCanvas = canvas
    elseif canvas:GetParent() ~= parent then
        canvas:SetParent(parent)
    end
    if canvas.anchor ~= anchor or canvas.widthAtAnchor ~= width or canvas.heightAtAnchor ~= height
        or canvas.bottomAtAnchor ~= bottom then
        canvas:ClearAllPoints()
        canvas:SetSize(width, height)
        canvas:SetPoint("BOTTOM", anchor, "BOTTOM", 0, bottom)
        canvas.anchor,canvas.widthAtAnchor,canvas.heightAtAnchor,canvas.bottomAtAnchor = anchor,width,height,bottom
    end
    -- The segmented hosts already carry the crest's opacity.
    canvas:SetAlpha(host and 1 or entry.alpha)
    return canvas
end

function E.AnchorCustomEffect(entry, effect, width, height, x, y)
    local canvas = E.GetCustomEffectCanvas(entry, width, height)
    if effect:GetParent() ~= canvas then
        local level = effect:GetFrameLevel()
        effect:SetParent(canvas)
        effect:SetFrameLevel(level)
        effect:ClearAllPoints()
    elseif effect.epicastBaselineX == x and effect.epicastBaselineY == y then
        return
    end
    effect:SetPoint("CENTER", canvas, "TOPLEFT", x, y)
    effect.epicastBaselineX,effect.epicastBaselineY = x,y
end

local _, E = ...
do
local function loadModule(...)
local _, E=...
local legacyNames={
    rejuvenationPrecast="RejuvPrecast",
    arcaneSeal="ArcaneOrbitSeal",
}
-- Older Restoration deliveries omitted timing metadata. These are the
-- exact cel counts of their native 48 FPS clips.
local impactStages={
    rejuvImpact1={playStart=24/48,hold=54/48,playEnd=66/48},
    rejuvImpact2={playStart=42/48,hold=40/48,playEnd=62/48},
    restorationImpact={playStart=24/48,hold=28/48,playEnd=92/48},
}
local limits={
    size={100,5,500},opacity={100,0,100},x={0,-1268,1268},y={0,-1268,1268},
    angle={0,-360,360},period={32,1,180},depth={0,-32,32},
}

local persistentTracks={channel=true,impact=true}

local function bindingTracks(effect,supported,allowOverlays)
    local source=effect.bindingTracks
    if type(source)~="table" then return end
    local tracks,names,overlays={},{},{}
    local first
    for _,track in ipairs(source) do
        if type(track)=="table" and type(track.id)=="string" and track.id:match("^[%a][%w_-]*$")
            and type(track.name)=="string" and track.name:find("%S") and not names[track.id] then
            local overlay=allowOverlays and track.overlay==true and not persistentTracks[track.id]
            if overlay or not supported or supported[track.id] then
                tracks[#tracks+1]={id=track.id,name=track.name,overlay=overlay or nil}
                names[track.id]=track.name
                if overlay then overlays[track.id]=true else first=first or track.id end
            end
        end
    end
    if not first then return end
    local id=effect.defaultBindingTrack
    local default=names[id] and not overlays[id] and id or first
    return tracks,names,default,next(overlays) and overlays or nil
end

function E.CustomEffectName(id,name,mode)
    name=name:match("^%s*(.-)%s*$")
    if name:sub(1,4):upper()=="ECX-" then return "ECX-"..name:sub(5) end
    local prefix=(mode=="universal" or mode=="persistent") and "ECX-" or "EC-"
    if name:sub(1,3):upper()=="EC-" then return prefix..name:sub(4) end
    return prefix..(legacyNames[id] or name)
end

function E.ReadCustomEffectDefinitions()
    local result={}
    for crest,definitions in pairs(E.DesktopCustomEffects or {}) do
        local entries={}
        for _,effect in ipairs(definitions) do
            if type(effect)=="table" and type(effect.id)=="string" and effect.id~=""
                and type(effect.name)=="string" and effect.name:find("%S") then
                local source=type(effect.defaults)=="table" and effect.defaults or {}
                local defaults={enabled=source.enabled~=false,rotate=source.rotate~=false,
                    reverse=source.reverse==true,mirror=source.mirror==true}
                for key,spec in pairs(limits) do defaults[key]=E.Number(source[key],unpack(spec)) end
                for _,key in ipairs({"playStart","hold","playEnd"}) do
                    if type(source[key])=="boolean" then defaults[key]=source[key] end
                end
                local anchor=type(effect.anchor)=="string" and effect.anchor or nil
                if not anchor and crest=="MAGE:arcane" and effect.id=="arcaneSeal" then anchor="scroll" end
                local previewSeconds=E.Number(effect.previewSeconds,nil,.1,60)
                local stages=not previewSeconds and crest=="DRUID:restoration" and impactStages[effect.id] or nil
                if stages then previewSeconds=stages.playStart+stages.hold+stages.playEnd end
                local mode=effect.bindingMode
                if mode~="universal" and mode~="persistent" then mode=nil end
                local manual=mode=="universal" and effect.allowManualTracks==true
                local tracks,names,default,overlays
                if mode~="universal" or manual then
                    tracks,names,default,overlays=bindingTracks(effect,
                        (mode=="persistent" or manual) and persistentTracks,mode=="persistent")
                end
                entries[effect.id]={name=E.CustomEffectName(effect.id,effect.name,mode),bindingMode=mode,
                    defaults=defaults,anchor=anchor,
                    allowManualTracks=manual and tracks~=nil,
                    bindingTracks=tracks,bindingTrackNames=names,defaultBindingTrack=default,
                    overlayTracks=overlays,
                    libraryOnly=effect.libraryOnly==true,previewSeconds=previewSeconds,previewStages=stages}
            end
        end
        if next(entries) then result[crest]=entries end
    end
    return result
end

end
loadModule(...)
end
do
local function loadModule(...)
local _, E = ...

E.ArcaneBlastPreviewAura=400573
E.ArcaneBlastPreviewDuration=18
local blastCasts={[400574]=true,[1239696]=true,[1239697]=true,[1239699]=true,[1239700]=true}
function E.SimulateArcaneBlast(aura,id,now)
    if not blastCasts[id] then return aura end
    if not aura or aura.expires<=now then return {stacks=1,expires=now+E.ArcaneBlastPreviewDuration} end
    if aura.stacks<4 then return {stacks=aura.stacks+1,expires=aura.expires} end
    return aura
end

-- Each matched signal owns a clock and a render slot. The common spell router
-- still matches game events for both effects and artwork; only effects fan out.
function E.CreateCustomEffectVoices(D, api)
    local voices={}
    local serial=0
    local castEvent
    local serialStart,knownStarts,startOrder=0,{},{}

    function E.StudioCastSequence()
        return castEvent and castEvent.sequence
    end

    function E.StudioChannelStart(kind)
        return castEvent and castEvent.activation==kind and castEvent.sequence
    end

    function E.StudioCastTerminal(sequence)
        if sequence and castEvent and sequence==castEvent.sequence and castEvent.kind~="start" then
            return castEvent.kind
        end
    end

    function E.StudioEarlierCastSuccess(sequence)
        return sequence and castEvent and castEvent.kind=="success"
            and castEvent.sequence and castEvent.sequence<sequence
    end
    local universalKinds={"cast","channel","buff","proc","success","pulse"}
    local function schedule(entry)
        local state=entry.desktopCustom
        if not state or state.queued or state.drawing then return end
        state.queued=true
        C_Timer.After(0,function()
            state.queued=nil
            if entry.desktopCustom==state and entry.config and entry.frame:IsVisible() then
                if entry.customEffectRenderers and next(entry.customEffectRenderers) then
                    voices.draw(entry,entry.config,function()
                        for id,renderer in pairs(entry.customEffectRenderers) do
                            E.RenderCustomEffectInstances(entry,state.crest,id,renderer)
                        end
                    end)
                elseif entry.preview then E.ScheduleStudioPreview()
                else voices.draw(entry,entry.config,E.ApplyStudioArtwork) end
            end
        end)
    end

    local function retire(driver,voice,cancelled)
        if not voice then return end
        voice.active=false
        voice.cancelled=cancelled
        driver.voices[voice]=nil
        if driver.test==voice then driver.test=nil end
        schedule(driver.entry)
    end

    local function start(driver,duration,binding)
        serial=serial+1
        local voice={driver=driver,active=true,generation=driver.generation,serial=serial,
            track=binding and E.ResolveStudioBindingTrack(driver.layer,binding)}
        driver.voices[voice]=true
        if duration then C_Timer.After(duration,function()
            if voice.active then retire(driver,voice) end
        end) end
        schedule(driver.entry)
        return voice
    end

    local function cancel(driver,keepIdle)
        driver.generation=driver.generation+1
        local idle=keepIdle and driver.idle
        for voice in pairs(driver.voices) do
            if voice~=idle then retire(driver,voice,true) end
        end
        if idle then idle.generation=driver.generation end
        driver.sustain,driver.bursts,driver.latestSustain={},{},{}
        driver.idle,driver.test=idle or nil,nil
        driver.loopTimer=nil
        driver.returnCast=nil
        if driver.mappedTimers then
            driver.mappedTimers,driver.mappedTest={},nil
            if driver.mappedChannel or driver.mappedOverlays then
                driver.mappedChannel,driver.mappedOverlays=false,nil
                schedule(driver.entry)
            end
        end
    end

    local function clear(entry)
        local state=entry.desktopCustom
        if not state then return end
        entry.desktopCustom=nil
        entry.customEffectRenderers=nil
        entry.preparableCustomEffects=nil
        E.SetArtworkSignalController(state,nil)
        for _,driver in pairs(state.drivers) do cancel(driver) end
        for _,pool in pairs(entry.customEffectPools or {}) do
            for _,slot in ipairs(pool) do
                if slot.frame then slot.frame:Hide() end
                slot.voice=nil
            end
        end
    end

    local function newSuccess(state,key,spell,now)
        if not key then
            local previous=state.lastUntagged
            state.lastUntagged={spell=spell,time=now}
            return not previous or previous.spell~=spell or now-previous.time>.05
        end
        local seen=state.seenSuccess or {}
        if seen[key] then return false end
        local recent=state.recentSuccess or {}
        recent[#recent+1]=key
        seen[key]=true
        if #recent>128 then seen[table.remove(recent,1)]=nil end
        state.seenSuccess,state.recentSuccess=seen,recent
        return true
    end

    local function updateMappedSignals(driver)
        local testTrack=driver.mappedTest and driver.mappedTest.track
        local active=testTrack=="channel" or next(driver.mappedTimers)~=nil
        if not active then
            for _,signal in pairs(driver.sustain) do
                if signal.channel then active=true;break end
            end
        end
        local changed=active~=(driver.mappedChannel==true)
        driver.mappedChannel=active
        local overlays=driver.layer.overlayTracks
        if overlays then
            local mapped=driver.mappedOverlays or {}
            driver.mappedOverlays=mapped
            for track in pairs(overlays) do
                local visible=testTrack==track
                if not visible then
                    for _,signal in pairs(driver.sustain) do
                        if signal.track==track then visible=true;break end
                    end
                end
                if visible~=(mapped[track]==true) then
                    mapped[track]=visible or nil
                    changed=true
                end
            end
        end
        if changed then schedule(driver.entry) end
    end

    local function channelStart(driver,sequence)
        if sequence and driver.startSequence~=sequence then
            driver.startSequence=sequence
            driver.mappedChannelStart=(driver.mappedChannelStart or 0)+1
            driver.mappedLastCue="channel"
            schedule(driver.entry)
        end
    end

    local function mappedImpact(driver)
        driver.mappedLastCue="impact"
        driver.mappedImpact=(driver.mappedImpact or 0)+1
        schedule(driver.entry)
    end

    local function startMappedTimer(driver,index,duration)
        local token={}
        driver.mappedTimers[index]=token
        C_Timer.After(duration,function()
            if driver.mappedTimers[index]~=token then return end
            driver.mappedTimers[index]=nil
            updateMappedSignals(driver)
        end)
    end

    local function matchesMappedBurst(isBurst,binding)
        if not isBurst then return false end
        if D.universalEvent then return D.universalEvent==binding.kind and isBurst(binding) end
        return isBurst(binding,binding.kind)
    end

    local function syncPersistent(driver,isActive,isBurst,key,now,initializing)
        local impact=false
        local event=not initializing and castEvent
        local previousCast=driver.returnCast
        if event and event.kind=="start" then driver.returnCast=nil end
        for index,binding in ipairs(driver.bindings) do
            local track,kind=E.ResolveStudioBindingTrack(driver.layer,binding),binding.kind
            if kind=="success" or kind=="pulse" then
                local matched,reusedKey=matchesMappedBurst(isBurst,binding)
                if matched and not E.StudioEarlierCastSuccess(driver.startSequence) then
                    local stream=driver.bursts[index] or {}
                    driver.bursts[index]=stream
                    if newSuccess(stream,not reusedKey and key or nil,binding.spell,now) then
                        if track=="channel" then startMappedTimer(driver,index,binding.duration)
                        elseif track=="impact" then impact=true end
                    end
                end
            else
                local previous=driver.sustain[index]
                local activation=D.customActivationKind==kind and D.customActivationKey
                if not isActive(binding) then
                    driver.sustain[index]=nil
                else
                    if event and track=="channel" then channelStart(driver,E.StudioChannelStart(kind)) end
                    if event and event.activation=="cast" and kind=="cast" and track=="channel" then
                        driver.returnCast=event
                    end
                    if not previous or (activation and activation~=previous.key) then
                        driver.sustain[index]={key=activation,channel=track=="channel",track=track}
                        if track=="impact" and not initializing then impact=true end
                    end
                end
            end
        end
        updateMappedSignals(driver)
        -- STOP can precede SUCCEEDED. Keep the matched cast identity until its
        -- terminal event, a newer start, or a route reset. Never replay it.
        if event and previousCast and event.kind~="start" then
            local sameCast=previousCast.guid and previousCast.guid==event.guid
                or not previousCast.guid and not event.guid and previousCast.id and previousCast.id==event.id
            if sameCast then
                driver.returnCast=nil
                if event.kind=="success" and not driver.mappedChannel and not impact then
                    driver.mappedCastReturn=(driver.mappedCastReturn or 0)+1
                    schedule(driver.entry)
                end
            end
        end
        if impact then mappedImpact(driver) end
    end

    local function syncUniversal(state,isActive,isBurst,key,reset,now)
        local members=state.universalMembers
        if not members then return end
        if reset then
            state.universalChannel=false
            state.seenSuccess,state.recentSuccess,state.lastUntagged=nil,nil,nil
            return
        end
        local demand=false
        for _,member in ipairs(members) do
            if isActive(member.cast) or isActive(member.channel) then
                demand=true
                if castEvent and castEvent.activation and not state.loadingRoutes then
                    state.startSequence=castEvent.sequence
                    for _,driver in pairs(state.drivers) do
                        if driver.enabled and driver.mode=="universal" then channelStart(driver,castEvent.sequence) end
                    end
                end
                break
            end
        end
        if not demand then
            for _,member in ipairs(members) do
                if isActive(member.proc) or isActive(member.buff) then demand=true;break end
            end
        end
        if demand~=state.universalChannel then
            state.universalChannel=demand
            schedule(state.entry)
        end
        if not isBurst or D.universalEvent=="pulse" or E.StudioEarlierCastSuccess(state.startSequence) then return end
        local success
        for _,member in ipairs(members) do
            if D.universalEvent~="success" and isBurst(member.pulse) then return end
            if not success and isBurst(member.success) then success=member.success.spell end
        end
        if not success or not newSuccess(state,key,success,now) then return end
        state.universalImpact=(state.universalImpact or 0)+1
        for _,driver in pairs(state.drivers) do
            if driver.enabled and driver.mode=="universal" then driver.mappedLastCue="impact" end
        end
        schedule(state.entry)
    end

    local function syncSignals(state,isActive,isBurst,key,reset,scope)
        local selected=not reset and scope=="aura" and state.auraOrdered or state.ordered
        if #selected==0 and not state.universalMembers then return end
        local now=GetTime()
        syncUniversal(state,isActive,isBurst,key,reset,now)
        for _,keyID in ipairs(selected) do
            local driver=state.drivers[keyID]
            local persistent=driver.mode=="persistent"
            if reset then cancel(driver,(persistent or driver.layer.allowManualTracks) and driver.enabled)
            elseif driver.enabled and persistent then
                syncPersistent(driver,isActive,isBurst,key,now,state.loadingRoutes)
            elseif driver.enabled then
                for i,binding in ipairs(driver.bindings) do
                    local kind=binding.kind
                    if kind=="success" or kind=="pulse" then
                        if isBurst and isBurst(binding) then
                            local past=driver.bursts[i]
                            local fresh=not past or (kind=="success" and key and key~=past.key)
                                or (now-past.time>.05 and (not key or kind=="pulse"))
                            if fresh then
                                driver.bursts[i]={key=key,time=now}
                                start(driver,binding.duration,binding)
                            end
                        end
                    else
                        local signal=driver.sustain[i]
                        local on=isActive(binding)
                        local event=D.customActivationKind==kind and D.customActivationKey
                        if signal and (not on or (event and signal.key~=event)) then
                            retire(driver,signal)
                            driver.sustain[i]=nil
                        end
                        if on and not driver.sustain[i] then
                            -- Only this binding's previous sustained voice yields its Outro.
                            -- Timed impacts and voices from other bindings keep their clocks.
                            local older=driver.latestSustain[i]
                            if older and E.StudioChannelStart(kind) then older.cancelled=true end
                            signal=start(driver,nil,binding)
                            driver.latestSustain[i]=signal
                            signal.key=event
                            driver.sustain[i]=signal
                        end
                    end
                end
            end
        end
    end

    local function enableBridge()
        if voices.bridge then return end
        voices.bridge=true
        local artwork=E.SyncRestorationSignals
        function E.SyncRestorationSignals(controller,...)
            if controller.customEffects then return syncSignals(controller,...) end
            return artwork(controller,...)
        end
    end

    local function sync(entry,config)
        local previous=D.customContext
        D.customContext=entry
        local crest=E.GetCrestBakeKey(config)
        local layers=api.layers(crest)
        local state=entry.desktopCustom
        if state and (state.crest~=crest or not layers) then clear(entry);state=nil end
        if not layers then D.customContext=previous;return end
        entry.config=config
        if not state then
            state={customEffects=true,host=entry.frame,animate=true,crest=crest,entry=entry,drivers={},ordered={}}
            entry.desktopCustom=state
        end
        local combined,changed,hasUniversal={},false,false
        for key,driver in pairs(state.drivers) do
            if not layers[key] or not api.added(layers[key]) then
                cancel(driver)
                state.drivers[key]=nil
                changed=true
            end
        end
        for key,layer in pairs(layers) do
            if api.added(layer) then
                local driver=state.drivers[key]
                local bindings=api.bindings(layer)
                local enabled=config.effects~=false and api.enabled(layer)
                local mode=api.mode(layer)
                local signature={tostring(enabled),mode or ""}
                for _,binding in ipairs(bindings) do
                    local track=E.ResolveStudioBindingTrack(layer,binding) or ""
                    signature[#signature+1]=table.concat({binding.kind,#binding.spell,binding.spell,binding.duration,track,
                        binding.minStacks or "",binding.maxStacks or ""},"|")
                end
                signature=table.concat(signature,";")
                if not driver then
                    driver={layer=layer,entry=entry,voices={},sustain={},bursts={},generation=0}
                    state.drivers[key]=driver
                end
                if driver.signature~=signature then
                    if mode=="persistent" and not driver.mappedTimers then driver.mappedTimers={} end
                    cancel(driver,(mode=="persistent" or layer.allowManualTracks) and driver.enabled and enabled)
                    if not enabled then driver.mappedImpact=nil end
                    if driver.mode~=mode or driver.enabled~=enabled then
                        driver.observedUniversal=state.universalImpact or 0
                        driver.observedMapped=driver.mappedImpact or 0
                    end
                    driver.enabled,driver.bindings,driver.signature,driver.mode=enabled,bindings,signature,mode
                    changed=true
                end
                if enabled then
                    hasUniversal=hasUniversal or driver.mode=="universal"
                    for _,binding in ipairs(driver.bindings) do combined[#combined+1]=binding end
                end
            end
        end
        local spells={}
        if hasUniversal then
            for _,item in ipairs(E.GetStudioState(config).spells) do spells[#spells+1]=item.spell end
        end
        local memberKey=table.concat(spells,"\n")
        if state.universalKey~=memberKey then
            state.universalKey=memberKey
            state.universalMembers=#spells>0 and {} or nil
            if not state.universalMembers then
                state.universalChannel=false
            else
                for _,spell in ipairs(spells) do
                    local member={}
                    for _,kind in ipairs(universalKinds) do member[kind]={spell=spell,kind=kind} end
                    state.universalMembers[#state.universalMembers+1]=member
                end
            end
            changed=true
        end
        if changed then
            for _,member in ipairs(state.universalMembers or {}) do
                for _,kind in ipairs(universalKinds) do combined[#combined+1]=member[kind] end
            end
            state.ordered,state.auraOrdered={},{}
            for key in pairs(state.drivers) do state.ordered[#state.ordered+1]=key end
            table.sort(state.ordered)
            for _,key in ipairs(state.ordered) do
                local driver=state.drivers[key]
                if driver.enabled then
                    for _,binding in ipairs(driver.bindings) do
                        if binding.kind=="buff" or binding.kind=="proc" then
                            state.auraOrdered[#state.auraOrdered+1]=key
                            break
                        end
                    end
                end
            end
            enableBridge()
            state.loadingRoutes=true
            E.SetArtworkSignalController(state,combined)
            state.loadingRoutes=nil
        end
        D.customContext=previous
        return state
    end

    voices.schedule=schedule

    local function syncIdle(entry,state)
        for _,key in ipairs(state.ordered) do
            local driver=state.drivers[key]
            local hasSignal=false
            for voice in pairs(driver.voices) do
                if voice~=driver.idle then hasSignal=true;break end
            end
            local layer,mode=driver.layer,driver.mode
            local persistent=mode=="persistent"
            local loop=not persistent and mode~="universal" and driver.enabled and not hasSignal and api.loop(entry,layer)
            local period=loop and api.period(layer)
            local idle=driver.enabled and not hasSignal and
                (persistent or #driver.bindings==0 or api.held(entry,layer) or loop)
            if idle then
                if not driver.idle then driver.idle=start(driver) end
            elseif driver.idle then
                retire(driver,driver.idle,true)
                driver.idle=nil
            end
            if driver.loopPeriod~=period then driver.loopPeriod=period;driver.loopTimer=nil end
            if period and not driver.loopTimer then
                local token={}
                driver.loopTimer=token
                C_Timer.After(period,function()
                    if driver.loopTimer~=token then return end
                    driver.loopTimer=nil
                    retire(driver,driver.idle,true);driver.idle=nil
                    schedule(entry)
                end)
            end
        end
    end

    function voices.draw(entry,config,draw)
        local state=entry.desktopCustom
        local old=D.customContext
        D.customContext=entry
        if state then state.drawing=true;syncIdle(entry,state) end
        draw(entry,config)
        if state then state.drawing=nil end
        api.native(entry)
        D.customContext=old
    end

    local function targetFor(entry,id,pool)
        if #pool==0 then return entry end
        return setmetatable({customEffectOwner=entry},{
            __index=function(_,key)
                if key~=id then return entry[key] end
            end,
        })
    end

    function E.PrepareCustomEffect(entry,driver)
        if not driver.enabled or #driver.bindings==0 then return end
        local state=entry.desktopCustom
        local id=driver.layer.effectID
        local apply=entry.preparableCustomEffects and entry.preparableCustomEffects[id]
        if not apply then return end
        local settings=api.settings(driver.layer,false)
        if not settings then return end
        entry.customEffectPools=entry.customEffectPools or {}
        local pool=entry.customEffectPools[id] or {}
        entry.customEffectPools[id]=pool
        local function simultaneous(d)
            if d.mode=="persistent" or d.mode=="universal" then return 1 end
            -- A cast or channel tail may still be painting when this same
            -- spell succeeds or pulses. Different aliases do not add voices.
            local sustained,burst={},{}
            local pulses=false
            for _,link in ipairs(d.bindings) do
                local key=link.spell:lower()
                if link.kind=="cast" or link.kind=="channel" or link.kind=="buff" or link.kind=="proc" then sustained[key]=true
                elseif link.kind=="success" or link.kind=="pulse" then
                    burst[key]=true
                    pulses=pulses or link.kind=="pulse"
                end
            end
            if state.crest=="MAGE:arcane" and next(burst) then
                -- One Blast impact can overlap the next cast. Missile Barrage
                -- pulses can leave two Ritual impacts active when the next starts.
                local effect=d.layer.effectID
                if effect=="nightborneStar" or effect=="arcaneRitual" and pulses then return 3 end
                if effect=="arcaneImpact1" then return 2 end
            end
            for key in pairs(sustained) do if burst[key] then return 2 end end
            -- Ashwing plays consecutive successes over the previous impact tail.
            if entry.studioFire and entry.studioFire.active and next(burst) then return 2 end
            return 1
        end
        local required=0
        for _,candidate in pairs(state.drivers) do
            if candidate.enabled and #candidate.bindings>0 and candidate.layer.effectID==id then
                required=required+simultaneous(candidate)
            end
        end
        for i=1,simultaneous(driver) do
            local slot
            for _,candidate in ipairs(pool) do
                if not candidate.frame and not candidate.voice then slot=candidate;break end
            end
            if not slot then
                if #pool>=required then return end
                slot={target=targetFor(entry,id,pool)}
                pool[#pool+1]=slot
            end
            local previous=D.customVoice
            D.customVoice={crest=state.crest,id=id,settings=settings}
            slot.target.preparingEffect=true
            slot.frame=apply(slot.target)
            slot.target.preparingEffect=nil
            slot.prepared=slot.frame~=nil
            D.customVoice=previous
        end
    end

    function E.RenderPreparableCustomEffectInstances(entry,crest,id,apply)
        if not entry.preview and not entry.libraryPreview then
            entry.preparableCustomEffects=entry.preparableCustomEffects or {}
            entry.preparableCustomEffects[id]=apply
        end
        return E.RenderCustomEffectInstances(entry,crest,id,apply)
    end

    function E.IsCustomEffectTriggered(crest,id)
        local context=D.customVoice
        return context~=nil and context.crest==crest and context.id==id and context.triggered==true
    end

    function E.GetCustomEffectBindingTrack(crest,id)
        local context=D.customVoice
        if context and context.crest==crest and context.id==id then return context.track end
    end

    local function resolveHybridBinding(driver,state,settings)
        local field,signal
        if driver.mode=="persistent" then
            settings.universalChannel=driver.mappedChannel==true
            field,signal="observedMapped",driver.mappedImpact or 0
        else
            settings.universalChannel=state.universalChannel==true
            field,signal="observedUniversal",state.universalImpact or 0
        end
        driver.resolvedImpact=(driver.resolvedImpact or 0)+math.max(0,signal-(driver[field] or signal))
        driver[field]=signal
        settings.universalImpact=driver.resolvedImpact
    end

    function E.RenderCustomEffectInstances(entry,crest,id,apply)
        local state=entry.desktopCustom
        if state and state.crest==crest then
            entry.customEffectRenderers=entry.customEffectRenderers or {}
            entry.customEffectRenderers[id]=apply
        end
        local wanted={}
        if state and state.crest==crest then
            for _,driver in pairs(state.drivers) do
                if driver.layer.effectID==id then
                    for voice in pairs(driver.voices) do wanted[voice]=true end
                end
            end
        end
        entry.customEffectPools=entry.customEffectPools or {}
        local pool=entry.customEffectPools[id] or {}
        entry.customEffectPools[id]=pool
        local function render(slot,voice,active)
            local previous=D.customVoice
            D.customVoice={crest=crest,id=id,triggered=voice~=nil and voice~=voice.driver.idle,track=voice and voice.track,
                settings=voice and api.settings(voice.driver.layer,not active,
                    voice==voice.driver.idle and api.held(entry,voice.driver.layer) and entry.pendingPlacement) or nil}
            local settings=D.customVoice.settings
            if settings then
                local driver=voice.driver
                if driver.mode=="persistent" or driver.mode=="universal" then
                    settings.mappedChannelStart=driver.mappedChannelStart or 0
                    settings.mappedLastCue=driver.mappedLastCue
                end
                if driver.mode=="persistent" then settings.mappedCastReturn=driver.mappedCastReturn or 0 end
                if driver.layer.allowManualTracks then
                    resolveHybridBinding(driver,state,settings)
                elseif driver.mode=="universal" then
                    settings.universalChannel=state.universalChannel==true
                    settings.universalImpact=state.universalImpact or 0
                elseif driver.mode=="persistent" then
                    settings.mappedChannel=driver.mappedChannel==true
                    settings.mappedImpact=driver.mappedImpact or 0
                    settings.mappedOverlays=driver.mappedOverlays
                end
            end
            local frame=apply(slot.target)
            if type(frame)=="table" or type(frame)=="userdata" then slot.frame=frame end
            api.native(slot.target,id)
            D.customVoice=previous
        end
        for _,slot in ipairs(pool) do
            local voice=slot.voice
            if voice and wanted[voice] then
                render(slot,voice,true)
                wanted[voice]=nil
            elseif voice then
                local driver=voice.driver
                local retained=state and state.drivers[driver.layer.instanceID]==driver and driver.enabled
                    and driver.generation==voice.generation and not voice.cancelled
                if retained and slot.frame and slot.frame:IsShown() then render(slot,voice,false) end
                if not retained or not slot.frame or not slot.frame:IsShown() then
                    render(slot,nil)
                    slot.voice=nil
                end
            end
        end
        local pending={}
        for voice in pairs(wanted) do pending[#pending+1]=voice end
        table.sort(pending,function(a,b)return a.serial<b.serial end)
        for _,voice in ipairs(pending) do
            local slot
            for _,candidate in ipairs(pool) do
                if not candidate.voice then slot=candidate;break end
            end
            if not slot then
                slot={target=targetFor(entry,id,pool)}
                pool[#pool+1]=slot
            elseif slot.frame and not slot.prepared then
                render(slot,nil)
            end
            slot.prepared=nil
            slot.voice=voice
            render(slot,voice,true)
        end
    end

    local update,play,stop=E.UpdateEffects,E.PlayEffects,E.StopEffects
    function E.UpdateEffects(entry,config)
        if sync(entry,config) then voices.draw(entry,config,update)
        else update(entry,config) end
    end
    function E.PlayEffects(entry)
        local config=entry.config
        if config and not entry.preview and not entry.desktopCustom and sync(entry,config) then
            voices.draw(entry,config,function(entry,c)
                local hasSegments=entry.restorationSegments~=nil
                play(entry)
                if not hasSegments then E.ApplyStudioArtwork(entry,c) end
            end)
        else
            local previous=D.customContext
            D.customContext=entry
            play(entry)
            D.customContext=previous
        end
    end
    function E.StopEffects(entry)
        clear(entry)
        stop(entry)
    end
    local castEvents={
        UNIT_SPELLCAST_START="start", UNIT_SPELLCAST_CHANNEL_START="start",
        UNIT_SPELLCAST_SUCCEEDED="success", UNIT_SPELLCAST_INTERRUPTED="cancel",
        UNIT_SPELLCAST_FAILED="cancel", UNIT_SPELLCAST_FAILED_QUIET="cancel",
    }
    local handle=E.HandleBoundEvent
    local function route(dispatch,event,unit,guid,id,desktopEvent)
        local player=(not issecretvalue or not issecretvalue(unit)) and unit=="player"
        local cast=event=="UNIT_SPELLCAST_START"
        local channel=event=="UNIT_SPELLCAST_CHANNEL_START"
        local publicGuid=(not issecretvalue or not issecretvalue(guid)) and guid or nil
        local activation=player and (cast and "cast" or channel and "channel")
        local known=publicGuid and knownStarts[publicGuid]
        if activation then
            if known and known.kind==activation then return end
            serialStart=serialStart+1
            if publicGuid then
                if not known then startOrder[#startOrder+1]=publicGuid end
                knownStarts[publicGuid]={kind=activation,sequence=serialStart}
                if #startOrder>128 then knownStarts[table.remove(startOrder,1)]=nil end
            end
        elseif event=="PLAYER_ENTERING_WORLD" then knownStarts,startOrder={},{} end
        if player and (cast or channel or event=="UNIT_SPELLCAST_SUCCEEDED")
            or event=="SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
            if E.SuspendCustomPlacementPreview then E.SuspendCustomPlacementPreview(true) end
        end
        if player and (cast or channel) then
            D.customActivationKind=cast and "cast" or "channel"
            D.customActivationKey=(not issecretvalue or not issecretvalue(guid)) and guid or nil
        end
        D.universalEvent=desktopEvent
        local previous=castEvent
        local kind=player and castEvents[event]
        castEvent=kind and desktopEvent~="pulse" and {kind=kind,
            guid=publicGuid,activation=activation or nil,
            sequence=activation and serialStart or known and known.sequence,
            id=(not issecretvalue or not issecretvalue(id)) and id or nil} or nil
        dispatch(event,unit,guid,id)
        castEvent=previous
        D.universalEvent,D.customActivationKind,D.customActivationKey=nil,nil,nil
    end

    function E.HandleBoundEvent(...) return route(handle,...) end
    E.RouteCrestTestEvent=route

    return voices
end

end
loadModule(...)
end
do
local function loadModule(...)
-- Pack-owned effects use the same layer, controls and spell driver in both Studios.
local _, E=...
if E.SetupCustomEffects then return end
local D=Desktop or {}
local placement={trailSize="size",trailAngle="angle",trailX="x",trailY="y",trailOpacity="opacity"}
local boxRanges={trailSize={5,500},trailAngle={-360,360},trailX={-1268,1268},trailY={-1268,1268}}
local makeLayers, instanceLayers
local voiceRuntime

local function settings(crest,id)
    local state=D.customDraft
    if D.customContext and not D.customContext.preview then state=E.CustomEffectBakes end
    local entries=state and state[crest]
    return entries and entries[id]
end

local function library(crest)
    if not D.customDraft then return end
    if not D.customLayers then D.customLayers=makeLayers(E.ReadCustomEffectDefinitions()) end
    return D.customLayers[crest]
end

local function field(layer,key)
    local overrides=settings(layer.crest,layer.instanceID)
    if overrides and overrides[key]~=nil then return overrides[key] end
    return layer.defaults[key]
end

function E.GetCustomEffectBindingMode(layer)
    if not layer then return end
    if layer.allowManualTracks and field(layer,"manualBindings")==true then return "persistent" end
    return layer.bindingMode
end

local function bindings(layer)
    if E.GetCustomEffectBindingMode(layer)=="universal" then return {} end
    local overrides=settings(layer.crest,layer.instanceID)
    local source=overrides and overrides.bindings or {}
    if not layer.bindingTracks then return source end
    local selected,seen={},{}
    for _,binding in ipairs(source) do
        local track=E.ResolveStudioBindingTrack(layer,binding)
        if track and (binding.kind=="buff" or not (layer.overlayTracks and layer.overlayTracks[track])) then
            local key=binding.spell:lower().."|"..track.."|"..binding.kind
            if not seen[key] then selected[#selected+1]=binding;seen[key]=true end
        end
    end
    return selected
end

local function placementPreview(entry,layer)
    return entry.preview and entry.placementLayerID==layer.id and not D.customPlacementSuspended
end

local function loopIsEnabled(layer)
    local crest=D.customPreviewLoops[layer.crest]
    return crest and crest[layer.instanceID] or false
end

local function loopPreview(entry,layer)
    return E.GetCustomEffectBindingMode(layer)~="persistent" and entry.preview and not D.previewGameView and loopIsEnabled(layer)
end

local function loopPeriod(layer)
    if layer.previewStages then
        local seconds=0
        for key,length in pairs(layer.previewStages) do
            if field(layer,key)~=false then seconds=seconds+length end
        end
        return seconds>0 and seconds or nil
    end
    if layer.previewSeconds then return layer.previewSeconds end
    local phases=E.RejuvenationPrecastLengths
    if phases and layer.effectID=="rejuvenationPrecast" and not field(layer,"hold") then
        local frames=(field(layer,"playStart") and phases.intro or 0)+(field(layer,"playEnd") and phases.ending or 0)
        if frames>0 then return frames/48 end
    end
end

local function defaultEffectSettings(layer)
    local result=E.Copy(layer.defaults)
    if E.GetCustomEffectBindingMode(layer)=="persistent" then
        result.mappedChannel,result.mappedImpact=false,0
    end
    return result
end

local function effectSettings(layer,hidden,pending)
    local overrides=settings(layer.crest,layer.instanceID)
    if not overrides or overrides.added~=true then return end
    local result=defaultEffectSettings(layer)
    for key,value in pairs(overrides) do
        if layer.defaults[key]~=nil then result[key]=value end
    end
    for key,value in pairs(pending or {}) do
        if placement[key] then result[placement[key]]=value end
    end
    if hidden then result.enabled=false end
    return result
end

function E.GetCustomEffectSettings(crest,id)
    local voice=D.customVoice
    if voice and voice.crest==crest and voice.id==id then return voice.settings end
    local layers=library(crest)
    local layer=layers and layers[id]
    if not layer then return end
    local preview=D.customContext
    if preview and preview.libraryPreview then
        if preview.libraryEffect~=layer or preview.libraryReset then return end
        return defaultEffectSettings(layer)
    end
    local state=preview and preview.desktopCustom
    local driver=state and state.crest==crest and state.drivers[id]
    local held=driver and placementPreview(preview,layer)
    local hidden=preview and ((preview.config and preview.config.effects==false)
        or E.GetCustomEffectBindingMode(layer)~="persistent" and #bindings(layer)>0 and not (driver and next(driver.voices)))
    return effectSettings(layer,hidden,held and preview.pendingPlacement)
end

-- Facing is local to the sprite. The crest still owns placement and spin.
function E.GetCustomEffectFlip(crestFlip)
    local voice=D.customVoice
    local settings=voice and voice.settings
    return (crestFlip==true)~=(settings and settings.mirror==true or false)
end

function E.GetLegacyCustomEffectSettings(crest,id)
    local selected=E.GetCustomEffectSettings(crest,id)
    if selected then return selected end
    local layers=library(crest)
    local layer=layers and layers[id]
    if not layer then return end
    local inactive=defaultEffectSettings(layer)
    inactive.enabled=false
    return inactive
end
if Desktop then D.GetCustomEffectSettings=E.GetLegacyCustomEffectSettings end

local function makeLayer(crest,id,data,number)
    local instanceID=number and (id.."#"..number) or id
    local layer={id="custom:"..instanceID,kind="effect",custom=true,effectID=id,instanceID=instanceID,
        crest=crest,name=(data.assetName or data.name)..(number and (" Â· "..number) or ""),
        assetName=data.assetName or data.name,index="custom:"..instanceID,
        defaults=data.defaults,anchor=data.anchor,previewSeconds=data.previewSeconds,previewStages=data.previewStages,
        bindingMode=data.bindingMode,allowManualTracks=data.allowManualTracks==true,
        bindingTracks=data.bindingTracks,bindingTrackNames=data.bindingTrackNames,overlayTracks=data.overlayTracks,
        defaultBindingTrack=data.defaultBindingTrack}
    layer.row=setmetatable({customLayer=layer,fileID="Custom effect",animation=0},{
        __index=function(_,key)
            if key=="behavior" then return #bindings(layer)>0 and "bound" or "static" end
            if key=="binding" then local list=bindings(layer);return #list==1 and list[1] or nil end
            if key=="bindings" then local list=bindings(layer);return #list>1 and list or nil end
            if layer.defaults[key]~=nil or placement[key] then return field(layer,placement[key] or key) end
        end,
    })
    return layer
end

makeLayers=function(descriptors)
    local result={}
    for crest,effects in pairs(descriptors) do
        local layers={}
        for id,data in pairs(effects) do layers[id]=makeLayer(crest,id,data) end
        result[crest]=layers
    end
    return result
end

-- A delivered renderer can register its descriptors after another crest has
-- populated the library. Preserve the layer objects used by other active HUDs.
function E.RefreshCustomEffectDefinitions(crest)
    if not D.customLayers then return end
    local descriptors=E.ReadCustomEffectDefinitions()[crest] or {}
    D.customLayers[crest]=makeLayers({[crest]=descriptors})[crest]
    D.customCopies[crest]=nil
end

instanceLayers=function(crest)
    local assets=library(crest)
    if not assets then return end
    local layers={}
    for id,layer in pairs(assets) do layers[id]=layer end
    local state=D.customDraft
    if D.customContext and not D.customContext.preview then state=E.CustomEffectBakes end
    local copies=D.customCopies[crest] or {}
    D.customCopies[crest]=copies
    for key,override in pairs(state and state[crest] or {}) do
        local id,number
        if type(key)=="string" then id,number=key:match("^([^#]+)#(%d+)$") end
        if id and assets[id] and override.added==true and tonumber(number)>=2 then
            local copy=copies[key] or makeLayer(crest,id,assets[id],number)
            copies[key],layers[key]=copy,copy
        end
    end
    return layers
end

local function layerByID(layers,id)
    if layers and type(id)=="string" then return layers[id:match("^custom:(.+)$")] end
end

function E.CustomEffectIsAdded(layer)
    local selected=settings(layer.crest,layer.instanceID)
    return selected and selected.added==true or false
end
local function adaptModel(E)
    local getLayers,editEffects=E.GetStudioLayers,E.EditAddedEffects
    local setBindings,moveLayer=E.SetEffectBindings,E.MoveStudioLayer
    local canBind,bindingKinds=E.CanBindStudioLayer,E.GetStudioBindingKinds
    function E.GetStudioLayers(c)
        local layers=getLayers(c)
        for i=#layers,1,-1 do
            if layers[i].installedCustom then table.remove(layers,i) end
        end
        local custom=instanceLayers(E.GetCrestBakeKey(c))
        if not custom then return layers end
        local ranks={}
        local topArtwork
        for _,layer in ipairs(layers) do
            ranks[layer.id]=layer.rank
            if layer.kind=="artwork" then topArtwork=layer.rank end
        end
        local fallback=topArtwork or #layers
        for _,layer in pairs(custom) do
            if E.CustomEffectIsAdded(layer) then
                layer.rank=(ranks[layer.anchor] or fallback)+.5+field(layer,"depth")
                layers[#layers+1]=layer
            end
        end
        table.sort(layers,function(a,b)
            if a.rank==b.rank then return a.id<b.id end
            return a.rank<b.rank
        end)
        return layers
    end
end

local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
local function rotateNativeTexture(texture,pivot,degrees)
    if not texture.SetVertexOffset then return end
    local w,h=texture:GetSize()
    local angle=-math.rad(degrees%360)
    local state=texture.epicastNativeAngle
    if state and state[1]==angle and state[2]==w and state[3]==h and state[4]==pivot[1] and state[5]==pivot[2] then
        return
    end
    local c,s=math.cos(angle),math.sin(angle)
    local offsetX,offsetY=(.5-pivot[1])*w,(pivot[2]-.5)*h
    for i,corner in ipairs(corners) do
        local x,y=corner[1]*w/2+offsetX,corner[2]*h/2+offsetY
        texture:SetVertexOffset(i,c*x-s*y-x,s*x+c*y-y)
    end
    texture.epicastNativeAngle={angle,w,h,pivot[1],pivot[2]}
end

local function nativeTransforms(entry,id)
    if Desktop then return end
    local seal=entry.arcaneSeal or entry.arcaneFloat and entry.arcaneFloat.seal
    if (not id or id=="arcaneSeal") and seal and seal.settings and seal.clock.pivot then
        -- Arcane's own animation group supplies the continuous spin.
        rotateNativeTexture(seal.texture,seal.clock.pivot,seal.settings.angle)
    end
    local precast=entry.rejuvenationPrecast
    if (id and id~="rejuvenationPrecast") or not precast or not precast.rotation then return end
    local function update(frame)
        local clock=frame.rotation
        local age=clock.elapsed or 0
        if clock.startedAt then age=age+math.max(0,GetTime()-clock.startedAt) end
        local angle=clock.angle+age*360*clock.direction/clock.period
        for _,voice in pairs(frame.voices) do
            if voice.texture:IsShown() then rotateNativeTexture(voice.texture,clock.pivot,angle) end
        end
    end
    if not precast.epicastNativeSpin then
        precast:HookScript("OnUpdate",update)
        precast.epicastNativeSpin=true
    end
    update(precast)
end

function E.SetupCustomEffects(descriptors,draft)
    D.customPreviewLoops={}
    D.customCopies={}
    D.customLayers=descriptors and makeLayers(descriptors) or nil
    D.customDraft=draft or E.Copy(E.CustomEffectBakes or {})
    adaptModel(E)
    voiceRuntime=E.CreateCustomEffectVoices(D,{layers=instanceLayers,added=E.CustomEffectIsAdded,
        bindings=bindings,enabled=function(layer)return field(layer,"enabled")~=false end,
        mode=E.GetCustomEffectBindingMode,
        held=placementPreview,loop=loopPreview,period=loopPeriod,settings=effectSettings,native=nativeTransforms})
end

end
loadModule(...)
end
do
local function loadModule(...)
local _, E = ...
if E.ChannelPlusStableReplacement then return end
local alreadyRegistered = E.InstallArtworkChannelPlus ~= nil
E.ChannelPlusStableReplacement = true
local response = "channelPlus"
local restoration = "DRUID:restoration"
local declarations, idleContacts = {}, {}
local function banksFor(crest)
    local banks = E.ArtworkChannelPlusBanks and E.ArtworkChannelPlusBanks[crest]
    return banks or (crest==restoration and E.RestorationChannelPlusBanks or nil)
end
local function supports(crest,id)
    local layers = declarations[crest]
    return layers and layers[id]
end
local controllers = setmetatable({}, {__mode="k"})
local assetRoot = "Interface\\AddOns\\Epicast_Druid\\Media\\"
local joinSeconds = .10

if not alreadyRegistered then
    table.insert(E.ArtworkBindingKinds,2,{response,"Channel+"})
end
local function validateBanks(crest,banks)
    local layersFound={}
    declarations[crest]=layersFound
    for size,layers in pairs(banks) do
        assert(type(size)=="number" and size>0 and size==math.floor(size),"Invalid Channel+ crest size")
        for id,track in pairs(layers) do
            assert(type(id)=="string" and id:match("^[A-Za-z][A-Za-z0-9_-]*$")
                and type(track.fps)=="number" and track.fps==math.floor(track.fps)
                and track.fps>=1 and track.fps<=120,"Invalid Channel+ layer or frame rate")
            assert(type(track.pages)=="table" and type(track.intro)=="table"
                and type(track.hold)=="table" and type(track.ending)=="table",
                "Channel+ needs atlas pages and three playback stages")
            layersFound[id]=true
            for _,page in ipairs(track.pages) do
                assert(type(page)=="string" and page:match("^[A-Za-z][A-Za-z0-9_]*%.png$"),
                    "Invalid Channel+ atlas name")
            end
            assert(#track.intro>0 and #track.hold==track.fps and #track.ending>0,
                "Channel+ needs Intro, exactly one second of Hold, and End")
            assert(track.mode==nil or track.mode=="add" or track.mode=="replace","Invalid Channel+ mode")
            if track.mode=="replace" then
                local rect=track.rect
                assert(crest==restoration and type(rect)=="table" and #rect==4,
                    "Channel+ replacement requires a Restoration canvas rectangle")
                local x,y,w,h=unpack(rect)
                assert(type(x)=="number" and type(y)=="number" and type(w)=="number" and type(h)=="number"
                    and x>=0 and y>=0 and w>0 and h>0 and x+w<=1+1e-8 and y+h<=1+1e-8,
                    "Invalid Channel+ replacement rectangle")
            end
            local stages={track.intro,track.hold,track.ending}
            if track.matched~=nil then
                local matched=track.matched
                local peer=type(matched)=="table" and layers[matched.layer]
                assert(track.mode=="replace" and peer and peer~=track and peer.mode=="replace"
                    and peer.fps==track.fps,"Channel+ contact needs a different replacement layer at the same frame rate")
                local idle=matched.idle
                if idle~=nil then
                    assert(type(idle)=="table","Invalid Channel+ idle contact")
                    idleContacts[id]=true
                end
                for _,stage in ipairs({"intro","hold","ending"}) do
                    assert(type(matched[stage])=="table" and type(peer[stage])=="table"
                        and #matched[stage]==#track[stage] and #peer[stage]==#track[stage],
                        "Channel+ contact stages must match both replacement tracks")
                    stages[#stages+1]=matched[stage]
                    if idle then
                        assert(type(idle[stage])=="table" and #idle[stage]==#peer[stage],
                            "Channel+ idle contact stages must match the casting layer")
                        stages[#stages+1]=idle[stage]
                    end
                end
            end
            for _,stage in ipairs(stages) do
                for _,tile in ipairs(stage) do
                    local page,u,v,r,b=unpack(tile)
                    assert(#tile==5 and track.pages[page] and type(u)=="number" and type(v)=="number"
                        and type(r)=="number" and type(b)=="number" and u>=0 and v>=0 and r<=1 and b<=1 and u<r and v<b,
                        "Invalid Channel+ atlas coordinates")
                end
            end
        end
    end
end

local function restoreArtwork(state,nativeDrawn)
    if state.replacement and state.replacement:IsShown() then state.replacement:Hide() end
    if state.basePaint then
        for _,art in ipairs(state.basePaint) do E.SuppressRestorationPaint(art,false) end
        state.basePaint=nil
    end
    if state.suppressed and not nativeDrawn then
        for art in pairs(state.suppressed) do art:Show() end
    end
    state.suppressed=nil
end

local function hide(state,nativeDrawn)
    if state.primary then state.primary:Hide();state.outgoing:Hide() end
    restoreArtwork(state,nativeDrawn)
    state.phase,state.posePhase,state.fromPhase,state.at = nil,nil,nil,nil
end

local function suppressArtwork(layer,state,nativeDrawn)
    -- The native renderer keeps evaluating its own responses and contacts.
    -- Suppress only the textures it selected for this layer on this draw.
    if nativeDrawn or not state.suppressed then state.suppressed={} end
    local function conceal(art)
        if art and art:IsShown() then
            state.suppressed[art]=true
            art:Hide()
        end
    end
    conceal(layer.idle)
    conceal(layer.action)
    conceal(layer.fabricIdle)
    conceal(layer.fabricAction)
    for _,part in ipairs(layer.parts or {}) do conceal(part) end
    for _,part in ipairs(layer.treantParts or {}) do conceal(part) end
end

local function suppressRestoration(layer,state)
    if state.basePaint then return end
    local textures={}
    local function suppress(art)
        if art then
            textures[#textures+1]=art
            E.SuppressRestorationPaint(art,true)
        end
    end
    suppress(layer.idle)
    suppress(layer.action)
    suppress(layer.fabricIdle)
    suppress(layer.fabricAction)
    for _,art in ipairs(layer.parts or {}) do suppress(art) end
    for _,art in ipairs(layer.treantParts or {}) do suppress(art) end
    state.basePaint=textures
end

local function getTrack(controller,id)
    local banks = banksFor(controller.crest or restoration)
    local layer = controller.layers[id]
    local bank = banks and banks[layer and layer.size or controller.size]
    return bank and bank[id]
end

local function cue(state,phase,now)
    state.fromPhase,state.fromIndex,state.fromAlpha = state.posePhase,state.poseIndex,state.poseAlpha
    state.phase,state.at = phase,now
end

local function texture(layer,rank,replace,parent)
    local art = (parent or layer.frame):CreateTexture(nil,"ARTWORK",nil,rank)
    if replace then
        art:SetBlendMode("BLEND")
        if art.SetDesaturation then art:SetDesaturation(E.DruidArtworkDesaturation or 0) end
    else
        art:SetAllPoints(layer.frame)
        art:SetBlendMode("ADD")
    end
    if art.SetBlockingLoadsRequested then art:SetBlockingLoadsRequested(true) end
    if art.SetSnapToPixelGrid then art:SetSnapToPixelGrid(false) end
    if art.SetTexelSnappingBias then art:SetTexelSnappingBias(0) end
    return art
end

local function paint(art,track,tile,alpha,flip,crest)
    if not tile or alpha<=0 then
        if art:IsShown() then art:Hide() end
        return
    end
    local media=E.ArtworkChannelPlusMedia
    local root=media and media[crest or restoration] or assetRoot
    local page=track.pages[tile[1]]
    if art.plusRoot~=root or art.plusPage~=page then
        art:SetTexture(root..page)
        art.plusRoot,art.plusPage=root,page
    end
    if art.plusTile~=tile or art.plusFlip~=flip then
        local _,u,v,r,b = unpack(tile)
        art:SetTexCoord(E.UV({u,v,u,b,r,v,r,b},flip))
        art.plusTile,art.plusFlip = tile,flip
    end
    if art.plusAlpha~=alpha then art:SetAlpha(alpha);art.plusAlpha=alpha end
    if not art:IsShown() then art:Show() end
end

local function replacementPose(state,track,now,wanted)
    local fps = track.fps
    if not state.phase then
        if not wanted then return end
        state.phase,state.at="playing",now
    elseif not wanted and state.phase=="playing" then
        state.phase,state.at="release",now
        state.releaseStage,state.releaseIndex=state.posePhase,state.poseIndex
        if state.releaseStage=="hold" then
            local backward=state.releaseIndex-1
            local forward=(fps-backward)%fps
            state.releaseSteps,state.releaseDirection=math.min(backward,forward),backward<=forward and -1 or 1
        end
    end
    local ticks=math.floor(math.max(0,now-state.at)*fps+1e-7)
    if state.phase=="playing" then
        if ticks<#track.intro then return "intro",1+ticks end
        return "hold",1+(ticks-#track.intro)%fps
    end
    if state.releaseStage=="intro" then
        -- Replay the already visible Intro poses back to its exact-rest cel.
        local index=state.releaseIndex-ticks
        if index>=1 then return "intro",index end
        return
    end
    if ticks<state.releaseSteps then
        return "hold",1+(state.releaseIndex-1+state.releaseDirection*ticks)%fps
    end
    local index=ticks-state.releaseSteps+1
    if index<=#track.ending then return "ending",index end
end

local function placeReplacement(controller,layer,art,rect)
    local width,height=controller.host:GetSize()
    local l,t,w,h=unpack(rect)
    if controller.flip then l=1-l-w end
    local x,y=l*width-layer.x,-t*height-layer.y
    w,h=w*width,h*height
    if art.plusX~=x or art.plusY~=y or art.plusW~=w or art.plusH~=h then
        art:ClearAllPoints()
        art:SetPoint("TOPLEFT",layer.frame,"TOPLEFT",x,y)
        art:SetSize(w,h)
        art.plusX,art.plusY,art.plusW,art.plusH=x,y,w,h
    end
end

local function replacementTexture(controller,layer,state,rect,prepareOnly)
    if Desktop then
        if not state.replacement then state.replacement=texture(layer,5,true) end
        placeReplacement(controller,layer,state.replacement,rect)
        return state.replacement
    end

    -- Keep replacement quads outside the animated artwork subtree. The
    -- shared canvas already contributes the crest hover exactly once.
    local width,height=controller.host:GetSize()
    local canvas=E.GetCustomEffectCanvas(controller.entry,width,height)
    local receiver=state.nativeReceiver
    if not receiver then
        receiver=CreateFrame("Frame",nil,canvas)
        receiver:EnableMouse(false)
        state.nativeReceiver=receiver
        state.replacement=texture(layer,5,true,receiver)
        state.replacement:SetAllPoints(receiver)
        if prepareOnly then state.replacement:Hide() end
    end
    if prepareOnly then return end
    local l,t,w,h=unpack(rect)
    if controller.flip then l=1-l-w end
    local x,y=l*width+(layer.offset or 0), -t*height+(layer.lift or 0)
    w,h=w*width,h*height
    if receiver.plusW~=w or receiver.plusH~=h then
        receiver:SetSize(w,h)
        receiver.plusW,receiver.plusH=w,h
    end
    if receiver.plusX~=x or receiver.plusY~=y then
        receiver:SetPoint("TOPLEFT",canvas,"TOPLEFT",x,y)
        receiver.plusX,receiver.plusY=x,y
    end
    local level=layer.frame:GetFrameLevel()
    if receiver:GetFrameLevel()~=level then receiver:SetFrameLevel(level) end
    local alpha=layer.frame:GetAlpha()
    if receiver:GetAlpha()~=alpha then receiver:SetAlpha(alpha) end
    return state.replacement
end

local function artworkVisible(controller,layer)
    return controller.animate and layer and layer.enabled and layer.frame:IsVisible()
end

local function draw(controller,id,state,now,nativeDrawn)
    local layer = controller.layers[id]
    local track = getTrack(controller,id)
    if not track or not artworkVisible(controller,layer) then
        hide(state,nativeDrawn)
        return
    end
    if (layer.response and layer.response.kind=="impact") or (layer.isImpact and layer.isImpact()) then
        state.burst,state.testUntil = nil,nil
        hide(state,nativeDrawn)
        return
    end
    local wanted = state.sustained or (state.testUntil or 0)>now or (state.burst or 0)>now
    if track.mode=="replace" then
        state.posePhase,state.poseIndex=replacementPose(state,track,now,wanted)
        if not state.posePhase then state.phase,state.at=nil,nil end
        return
    end
    if wanted then
        if not state.phase or state.phase=="ending" then cue(state,"intro",now) end
    elseif state.phase and state.phase~="ending" then
        cue(state,"ending",now)
    end
    if not state.phase then return end

    local age = math.max(0,now-state.at)
    local fps = track.fps
    local introSeconds = #track.intro/fps
    local endSeconds = #track.ending/fps
    local phase = state.phase
    local index
    if phase=="ending" then
        if age>=endSeconds then hide(state);return end
        index = math.min(#track.ending,1+math.floor(age*fps+1e-7))
    elseif age<introSeconds then
        phase = "intro"
        index = math.min(#track.intro,1+math.floor(age*fps+1e-7))
    else
        phase = "hold"
        index = 1+math.floor((age-introSeconds)*fps+1e-7)%fps
    end
    if not state.primary then
        state.primary = texture(layer,5)
        state.outgoing = texture(layer,4)
    elseif state.primary:GetParent()~=layer.frame then
        for _,art in ipairs({state.primary,state.outgoing}) do
            art:SetParent(layer.frame)
            art:ClearAllPoints()
            art:SetAllPoints(layer.frame)
        end
    end
    local fade = phase=="ending" and math.min(joinSeconds,endSeconds/2) or joinSeconds
    local from = state.fromPhase and track[state.fromPhase][state.fromIndex]
    local weight = from and math.min(1,age/fade) or 1
    local alpha = phase=="ending" and math.min(1,(endSeconds-age)/fade) or 1
    paint(state.primary,track,track[phase][index],alpha*weight,controller.flip,controller.crest)
    paint(state.outgoing,track,from,(state.fromAlpha or 0)*(1-weight),controller.flip,controller.crest)
    if alpha*weight >= (state.fromAlpha or 0)*(1-weight) then
        state.posePhase,state.poseIndex,state.poseAlpha = phase,index,alpha*weight
    end
    if weight>=1 then state.fromPhase=nil end
end

local function render(controller,nativeDrawn)
    local layers = controllers[controller]
    if not layers then return end
    local now = GetTime()
    for id,state in pairs(layers) do draw(controller,id,state,now,nativeDrawn) end
    -- Use only the peer's own pose. A contact on an idle receiver never casts a shadow.
    for id,state in pairs(layers) do
        local track=getTrack(controller,id)
        if track and track.mode=="replace" then
            local layer=controller.layers[id]
            local phase,index=state.posePhase,state.poseIndex
            local matched=track.matched
            local peer=matched and layers[matched.layer]
            local peerLayer=peer and controller.layers[matched.layer]
            local peerPhase=peerLayer and peerLayer.opacity>0 and peer.posePhase
            local tile
            if phase then
                local source=peerPhase==phase and peer.poseIndex==index and matched or track
                tile=source[phase][index]
            elseif matched and matched.idle and peerPhase and artworkVisible(controller,layer)
                    and layer.opacity>0 and not layer.response then
                tile=matched.idle[peerPhase][peer.poseIndex]
            end
            if tile and (Desktop or controller.entry) then
                local art=replacementTexture(controller,layer,state,track.rect)
                paint(art,track,tile,1,controller.flip,controller.crest)
                if controller.signalRoutes and E.SuppressRestorationPaint then
                    suppressRestoration(layer,state)
                else
                    suppressArtwork(layer,state,nativeDrawn)
                end
                layer.channelPlusCovered=true
            else
                layer.channelPlusCovered=nil
                if state.suppressed or state.basePaint then restoreArtwork(state,nativeDrawn) end
            end
        end
    end
end

local function getState(controller,id)
    local layers = controllers[controller]
    if not layers then layers={};controllers[controller]=layers end
    if not layers[id] then layers[id]={bursts={}} end
    return layers[id]
end

local function stop(controller)
    for id,state in pairs(controllers[controller] or {}) do
        state.sustained,state.burst,state.testUntil,state.signature,state.bursts = nil,nil,nil,nil,{}
        hide(state)
        if controller.layers[id] then controller.layers[id].channelPlusCovered=nil end
    end
end

local function signals(controller,id,bindings,isActive,isBurst,key)
    local track = getTrack(controller,id)
    local state = controllers[controller] and controllers[controller][id]
    if not track or not controller.layers[id] or not controller.layers[id].enabled or not controller.animate then
        if state then state.sustained,state.burst,state.testUntil = nil,nil,nil;hide(state) end
        return
    end
    if not state and #bindings==0 then return end
    state = state or getState(controller,id)
    local sustained,burst=state.sustained,state.burst
    if state.bindings~=bindings then
        local keys={}
        for i,b in ipairs(bindings) do
            keys[i]=table.concat({b.kind,b.spell,b.minStacks or "",b.maxStacks or ""},"|")
        end
        local signature=table.concat(keys,"\n")
        if state.signature~=signature then
            state.signature,state.bursts,state.burst=signature,{},nil
        end
        state.bindings=bindings
    end
    state.sustained = false
    local now = GetTime()
    for i,b in ipairs(bindings) do
        if b.kind=="success" or b.kind=="pulse" then
            if isBurst and isBurst(b) then
                local old=state.bursts[i]
                if not old or now-old.time>.05 and (not key or key~=old.key or b.kind=="pulse") then
                    state.bursts[i]={time=now,key=key}
                    state.burst=now+#track.intro/track.fps+1
                end
            end
        elseif isActive and isActive(b) then state.sustained=true end
    end
    return (sustained==true)~=state.sustained or burst~=state.burst
end

-- A pack can register a frame for multipart or otherwise custom artwork.
-- The frame already carries the receiver's geometry, motion, opacity and rank.
function E.SetArtworkChannelPlusReceiver(entry,id,frame,size,isImpact)
    entry.channelPlusReceivers=entry.channelPlusReceivers or {}
    entry.channelPlusReceivers[id]={frame=frame,size=size,isImpact=isImpact}
end

local function receiver(entry,id)
    local custom=entry.channelPlusReceivers and entry.channelPlusReceivers[id]
    if custom then return custom end
    local artwork=entry.artworkLayers and entry.artworkLayers[id]
    local frost=entry.frostHalo
    if frost and frost.active and frost.layers[id] then
        return {frame=frost.layers[id].host,size=frost.root.textureSize}
    end
    if not artwork then return end
    local root=artwork.root or artwork
    local frame=artwork.segment and artwork.segment.frame or artwork.host
    if frame then return {frame=frame,size=root.textureSize} end
end

local function stopEntry(entry,keep)
    local controller=entry.channelPlusController
    if not controller then return end
    E.SetArtworkSignalController(controller,nil)
    controller.driver:Hide()
    stop(controller)
    if not keep then entry.channelPlusController=nil end
end

local function configure(entry,config)
    local crest=E.GetCrestBakeKey(config)
    -- Restoration's original renderer has native Channel and Impact. It is
    -- routed separately so the additive response sees the actual Impact state.
    local declared=crest~=restoration and declarations[crest]
    if not declared or not next(declared) or entry.libraryPreview then stopEntry(entry);return end
    local controller=entry.channelPlusController
    if controller and crest~=controller.crest then stopEntry(entry);controller=nil end
    if not controller then
        local driver=entry.channelPlusDriver or CreateFrame("Frame",nil,entry.frame)
        entry.channelPlusDriver=driver
        controller={plusOnly=true,crest=crest,host=entry.frame,driver=driver,layers={},preview=entry.preview}
        entry.channelPlusController=controller
        driver:SetScript("OnUpdate",function()render(controller)end)
    end
    controller.animate,controller.flip=config.effects~=false,config.flip
    local layers,bindings={},{}
    for _,layer in ipairs(E.GetStudioLayers(config)) do
        if layer.kind=="artwork" and declared[layer.id] then
            local target=receiver(entry,layer.id)
            if target then
                target.enabled=layer.settings.enabled~=false
                target.bindings={}
                if target.enabled then
                    for _,link in ipairs(layer.bindings or {}) do
                        for _,mapping in ipairs(link.mappings) do
                            if mapping.state==response then
                                local binding={spell=link.spell,kind=mapping.kind,state=response,
                                    minStacks=mapping.minStacks,maxStacks=mapping.maxStacks}
                                target.bindings[#target.bindings+1]=binding
                                bindings[#bindings+1]=binding
                            end
                        end
                    end
                end
                layers[layer.id]=target
            end
        end
    end
    controller.layers=layers
    if not controller.animate then stop(controller) end
    for id,target in pairs(layers) do
        if #target.bindings==0 then signals(controller,id,{},nil,nil,nil) end
    end
    E.SetArtworkSignalController(controller,controller.animate and bindings or nil)
    controller.driver:SetShown(controller.animate and next(layers)~=nil)
    render(controller)
end

function E.HasArtworkChannelPlusReceiver(entry,crest,id)
    if crest==restoration then
        local controller=entry.restorationSegments
        return controller and controller.layers[id]~=nil
    end
    return receiver(entry,id)~=nil
end

-- The ordinary and Channel+ players share spell bindings but keep separate
-- animation clocks. Deliver start edges before either player samples demand.
local function artworkCastEdge(controller,isActive,isBurst)
    if not (E.StudioCastSequence and E.StudioCastSequence()) then return isBurst end
    local blocked,finished
    for id,layer in pairs(controller.layers) do
        if layer.enabled then
            local terminal=E.StudioCastTerminal(layer.artworkReturnCast)
            if terminal then
                if terminal=="success" then
                    finished=finished or {}
                    finished[layer]={id=id,base=layer.returnBase,plus=layer.returnPlus}
                end
                layer.artworkReturnCast=nil
            end
            local blockedHere=E.StudioEarlierCastSuccess(layer.artworkStartSequence)
            for _,binding in ipairs(layer.bindings or {}) do
                if blockedHere then
                    blocked=blocked or {}
                    blocked[binding]=true
                else
                    local start=E.StudioChannelStart(binding.kind)
                    if start and (binding.state=="channel" or binding.state==response)
                        and isActive(binding) then
                        if layer.artworkStartSequence~=start then
                            layer.returnBase,layer.returnPlus=nil,nil
                            layer.artworkReturnCast=binding.kind=="cast" and start or nil
                            -- Clear the previous cast's per-binding burst debounce.
                            layer.burstSignals={}
                        end
                        layer.artworkStartSequence=start
                        if binding.state==response then layer.returnPlus=true else layer.returnBase=true end
                        layer.response=nil
                        if binding.state==response then
                            local state=controllers[controller] and controllers[controller][id]
                            if state then
                                state.phase,state.fromPhase,state.posePhase=nil,nil,nil
                            end
                        end
                    end
                end
            end
        end
    end
    if blocked and isBurst then
        return function(binding,...)
            if not blocked[binding] then return isBurst(binding,...) end
        end,finished
    end
    return isBurst,finished
end

local function finishArtworkCasts(controller,finished)
    if not finished then return end
    local now=GetTime()
    for layer,cues in pairs(finished) do
        if cues.base and not layer.sustained and (layer.burstUntil or 0)<=now and layer.response
            and layer.response.kind=="channel" and not layer.response.test then
            layer.response=nil
        end
        local state=cues.plus and controllers[controller] and controllers[controller][cues.id]
        if state and not state.sustained and (state.burst or 0)<=now and (state.testUntil or 0)<=now then
            hide(state)
        end
    end
end

local installed
function E.InstallArtworkChannelPlus()
    if installed then return end
    installed=true
    for crest,banks in pairs(E.ArtworkChannelPlusBanks or {}) do validateBanks(crest,banks) end
    if not declarations[restoration] and E.RestorationChannelPlusBanks then
        validateBanks(restoration,E.RestorationChannelPlusBanks)
    end
    local getLayers,getStateOfCrest=E.GetArtworkLayers,E.GetStudioState
    function E.GetArtworkLayers(config)
        local source=getLayers(config)
        local available=declarations[E.GetCrestBakeKey(config)]
        local changed
        for i,layer in ipairs(source) do
            local enabled=available and available[layer.id]==true
            local index
            for j,state in ipairs(layer.states or {}) do if state==response then index=j;break end end
            if (enabled and not index) or (not enabled and index) then
                changed=changed or {unpack(source)}
                local copy=E.Copy(layer)
                copy.states=copy.states or {}
                if enabled then table.insert(copy.states,response) else table.remove(copy.states,index) end
                changed[i]=copy
            end
        end
        return changed or source
    end
    function E.GetStudioState(config)
        local state=getStateOfCrest(config)
        if declarations[E.GetCrestBakeKey(config)] and not state.artworkBindings then
            state=E.Copy(state);state.artworkBindings={}
        end
        return state
    end
    local applyArt,stopEffects,playEffects=E.ApplyStudioArtwork,E.StopEffects,E.PlayEffects
    function E.ApplyStudioArtwork(entry,config)
        local crest=E.GetCrestBakeKey(config)
        if entry.channelPlusReceiverCrest~=crest then
            entry.channelPlusReceiverCrest,entry.channelPlusReceivers=crest,nil
        end
        applyArt(entry,config)
        configure(entry,config)
    end
    function E.StopEffects(entry) stopEntry(entry,true);return stopEffects(entry) end
    function E.PlayEffects(entry)
        playEffects(entry)
        if entry.config then configure(entry,entry.config) end
    end

    local apply,sync,hideSegments = E.ApplyRestorationSegments,E.SyncRestorationSignals,E.HideRestorationSegments
    local test,stopTests = E.TestRestorationSegment,E.StopArtworkTests
    function E.SyncRestorationSignals(controller,isActive,isBurst,key,reset,scope)
        if controller.customEffects then return sync(controller,isActive,isBurst,key,reset,scope) end
        local finished
        if not reset and isActive then isBurst,finished=artworkCastEdge(controller,isActive,isBurst) end
        if controller.plusOnly then
            if reset then stop(controller);return end
            for id,layer in pairs(controller.layers) do signals(controller,id,layer.bindings,isActive,isBurst,key) end
            finishArtworkCasts(controller,finished)
            render(controller)
            return
        end
        if controller.signalRoutes then
            local changed=sync(controller,isActive,isBurst,key,reset,scope)
            if reset then stop(controller);return end
            for id,layer in pairs(controller.signalRoutes[scope or "spell"]) do
                if #layer.plusBindings>0 and signals(controller,id,layer.plusBindings,isActive,isBurst,key) then
                    changed=true
                end
            end
            finishArtworkCasts(controller,finished)
            if not scope or changed then render(controller) end
            return
        end
        local split = {}
        for id,layer in pairs(controller.layers) do
            local base,plus = {},{}
            for _,binding in ipairs(layer.bindings or {}) do
                local target = binding.state==response and plus or base
                target[#target+1]=binding
            end
            if #plus>0 then split[id]={original=layer.bindings,plus=plus};layer.bindings=base end
        end
        sync(controller,isActive,isBurst,key,reset)
        for id,entry in pairs(split) do controller.layers[id].bindings=entry.original end
        if reset then stop(controller);return end
        for id in pairs(declarations[restoration] or {}) do
            if controller.layers[id] then signals(controller,id,split[id] and split[id].plus or {},isActive,isBurst,key) end
        end
        finishArtworkCasts(controller,finished)
        render(controller)
    end
    function E.ApplyRestorationSegments(entry,config,artwork)
        local active=apply(entry,config,artwork)
        local controller=active and entry.restorationSegments
        if controller and declarations[restoration] then
            controller.entry=entry
            if controller.signalRoutes then
                controller.renderChannelPlus=render
            elseif not controller.plusHook then
                controller.driver:HookScript("OnUpdate",function()render(controller,true)end)
                controller.plusHook=true
            end
            if not controller.animate then stop(controller)
            else
                for id in pairs(controllers[controller] or {}) do
                    local layer=controller.layers[id]
                    local bound=false
                    for _,binding in ipairs(layer and layer.bindings or {}) do
                        if binding.state==response then bound=true;break end
                    end
                    if not bound then signals(controller,id,{},nil,nil,nil) end
                end
            end
            for id in pairs(idleContacts) do
                if controller.layers[id] then getState(controller,id) end
            end
            render(controller,true)
        end
        return active
    end
    function E.HideRestorationSegments(entry)
        if entry.restorationSegments then stop(entry.restorationSegments) end
        return hideSegments(entry)
    end
    function E.PrepareRestorationReceiver(entry,index)
        local controller=entry.restorationSegments
        local states=controller and controllers[controller]
        if not states then return false end
        if not controller.warmupOrder then
            local order={}
            for id in pairs(declarations[restoration] or {}) do order[#order+1]=id end
            table.sort(order)
            controller.warmupOrder=order
        end
        local order=controller.warmupOrder
        local id=order[index]
        local layer=id and controller.layers[id]
        local track=layer and getTrack(controller,id)
        if layer and layer.enabled and track and track.mode=="replace" then
            local peer=track.matched and controller.layers[track.matched.layer]
            if #(layer.plusBindings or {})>0 or
                    (track.matched and track.matched.idle and peer and #(peer.plusBindings or {})>0) then
                replacementTexture(controller,layer,getState(controller,id),track.rect,true)
            end
        end
        return index<#order
    end
    function E.TestRestorationSegment(entry,id,binding)
        if not binding or binding.kind~=response then return test(entry,id,binding) end
        local controller=entry.channelPlusController or entry.restorationSegments
        local layer=controller and controller.layers[id]
        local track=layer and getTrack(controller,id)
        if InCombatLockdown() or not entry.preview or not track or not controller.animate or not layer.enabled then
            return false
        end
        E.StopBoundTests()
        local state=getState(controller,id)
        local now=GetTime()
        state.testUntil=now+#track.intro/track.fps+1
        render(controller)
        return true
    end
    function E.StopArtworkTests()
        if stopTests then stopTests() end
        for controller,layers in pairs(controllers) do
            if controller.preview then
                local stopped=false
                for _,state in pairs(layers) do
                    if state.testUntil then
                        state.testUntil=nil
                        stopped=true
                    end
                end
                if stopped then render(controller) end
            end
        end
    end
end

-- The in-game library loads before delivered crest modules. Core's first
-- update installs the hooks after all renderers have declared their tracks.
if not Desktop and not alreadyRegistered then
    local update=E.UpdateEffects
    function E.UpdateEffects(...)
        E.InstallArtworkChannelPlus()
        return update(...)
    end
end

end
loadModule(...)
end
do
local function loadModule(...)
local _, E = ...
local getState = E.GetStudioState

-- Bootstrapping a pending or previously delivered Fire slot may leave a
-- waiting room plus an artwork order that predates the installed Fire pack.
function E.GetStudioState(config)
    local state=getState(config)
    if config.art~="mageFire" or not E.StudioMageFireData then return state end
    local art=E.GetArtworkLayers(config)
    local valid, stale={},{}
    for _,layer in ipairs(art) do valid[layer.id]=true end
    for id in pairs(state.artwork) do if not valid[id] then stale[id]=true end end
    local copy
    if not state.artworkBindings or next(stale) then
        copy=E.Copy(state)
        copy.artworkBindings=copy.artworkBindings or {}
        for id in pairs(stale) do
            copy.artwork[id],copy.artworkBindings[id]=nil,nil
        end
        for i=#copy.order,1,-1 do
            if stale[copy.order[i]] then table.remove(copy.order,i) end
        end
    end
    for _,layer in ipairs(art) do
        if not state.artwork[layer.id] then
            copy=copy or E.Copy(state)
            copy.artwork[layer.id]={enabled=layer.enabled~=false,opacity=100}
            copy.order[#copy.order+1]=layer.id
        end
    end
    return copy or state
end

end
loadModule(...)
end
E.AddedEffectDefaults={arcaneScroll={{}}}
E.installedCustomEffects=true
E.SetupCustomEffects()

end,"",0)
end
