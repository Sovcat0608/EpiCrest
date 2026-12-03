local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("BoundEffects.lua",function(...)
local Desktop
local _,E=...
-- Player-only declarative triggers. No user Lua, protected actions or model reloads.
local layers=setmetatable({}, {__mode="k"})
local artwork=setmetatable({}, {__mode="k"})
local layerRoutes, artworkRoutes = setmetatable({}, {__mode="k"}), setmetatable({}, {__mode="k"})
local frame,cast,channel
local overlay={}
local lastEvent="initialization"
local auraEvents=0
local spellEvents=0
local triggerRevision="0.1.0-beta.13"
local bridgeError
local buffPollPending,dead=false,false
local buffBatch,buffSnapshot,buffResults=false,nil,nil
local buffAuras
local function public(v)return not (issecretvalue and issecretvalue(v))end
local function readable(v)return public(v) and not(type(v)=="table" and issecrettable and issecrettable(v))end
local function call(fn,...)
    if not fn then return nil,"unavailable" end
    local ok,v=pcall(fn,...)
    if not ok then return nil,"error" end
    if not readable(v) then return nil,"restricted" end
    return v,"readable"
end
local function name(id)return C_Spell and call(C_Spell.GetSpellName,id)end
local function rememberBridgeError(value)
    bridgeError=public(value) and type(value)=="string" and value:sub(1,180) or "unreadable error"
end
-- The native buff bridge is optional. A missing file or reader error must not
-- interrupt configuration/event dispatch for cast, channel or burst effects.
local function cooldownBinding(b)
    if not b or b.kind~="buff" then return false end
    if type(E.IsCooldownBuffBinding)~="function" then return false,"module missing" end
    local ok,value,key=pcall(E.IsCooldownBuffBinding,b)
    if not ok then rememberBridgeError(value);return false,"binding error" end
    if not public(value) then return false,"restricted" end
    if value~=true then return false end
    if not public(key) then return false,"restricted" end
    return true,type(key)=="string" and key or "barrage"
end
local function readCooldownBuff(key)
    if type(E.ReadCooldownBuff)~="function" then return nil,"module missing" end
    local ok,value,status=pcall(E.ReadCooldownBuff,false,key)
    if not ok then rememberBridgeError(value);return nil,"reader error" end
    if not readable(value) or not readable(status) then return nil,"restricted" end
    if value~=nil and type(value)~="boolean" then return nil,"invalid state" end
    return value,type(status)=="string" and status or "unknown"
end
local spellKeys=setmetatable({}, {__mode="k"})
local function match(b,id,text)
    if b.spell=="" then return false end
    local key=spellKeys[b]
    local number=key and key.id or tonumber(b.spell)
    local lower=key and key.lower or b.spell:lower()
    if number then return public(id) and id==number end
    if public(text) and type(text)=="string" and text:lower()==lower then return true end
    if public(id) and type(id)=="number" then local n=name(id);return type(n)=="string" and n:lower()==lower end
    return false
end
local function info(isChannel,id,guid)
    local fn=isChannel and UnitChannelInfo or UnitCastingInfo
    local v={id=public(id) and id or nil,key=public(guid) and guid or nil}
    if isChannel then v.started=GetTime()end
    if fn then
        local r={pcall(fn,"player")}
        if r[1] then
            if public(r[2]) then v.name=r[2] end
            local spell=r[isChannel and 9 or 10]
            if public(spell) and type(spell)=="number" then v.id=spell end
        end
    end
    return v
end
local function usable(e)return e.effectsEnabled and e.nativeWanted and e.frame:IsVisible()end
function E.StopBoundEffect(e)
    if e.boundPlaying or e.castVisible then
        e.boundStops=(e.boundStops or 0)+1
        e.boundLastStop=lastEvent
    end
    e.boundToken=(e.boundToken or 0)+1;e.boundPlaying=false;e.castVisible=false;e.boundTest=nil
    e.boundDriver=nil;e.boundBurst=nil;e.boundSustain=nil
    E.StopNativeSmoke(e)
end
local function animate(e,animation)
    local s=e.nativeSmoke
    if not usable(e) or not s or s.status~="ready" or s.loadDirty then e.boundPlayback="not ready";return false end
    local ok=pcall(function()
        for _,slot in ipairs(s.slots) do
            if not slot.actor:IsLoaded() then error("not ready") end
            -- Avoid blending a new Stand/intro into the previous Hold pose.
            -- This is a sequence restart, not a reset of model-global particles.
            if slot.actor.SetAnimationBlendOperation then pcall(slot.actor.SetAnimationBlendOperation,slot.actor,0) end
            slot.actor:SetAnimation(animation,0,1,0);slot.actor:Show()
        end
        e.castVisible=true;E.PlayNativeSmoke(e)
    end)
    if not ok then e.boundPlayback="animation error";E.StopBoundEffect(e);return false end
    e.boundPlayback="started"
    e.boundSegment=animation
    return true
end
local function later(e,seconds,fn)
    local token=e.boundToken
    C_Timer.After(seconds,function()if layers[e] and e.boundToken==token then fn() end end)
end
local function resumeSustain(e)
    if not e.boundSustain or e.boundTest then return false end
    e.boundDriver=e.boundSustain;e.boundBurst=nil
    e.boundToken=e.boundToken+1
    if e.boundSegment~=e.libraryProfile.animation then animate(e,e.libraryProfile.animation) end
    return true
end
local function finish(e)
    local b=e.boundDriver
    if not b then return end
    if e.boundBurst and resumeSustain(e) then return end
    e.boundPlaying=false;e.boundToken=(e.boundToken or 0)+1
    if b.outro and animate(e,159) then later(e,b.outroDuration,function()E.StopBoundEffect(e);E.SyncBoundEffect(e)end)
    else E.StopBoundEffect(e);E.SyncBoundEffect(e) end
end
local function play(e,b,burst,test)
    e.boundToken=(e.boundToken or 0)+1
    if not animate(e,b.intro and 0 or e.libraryProfile.animation) then E.StopBoundEffect(e);return false end
    e.boundPlaying=true;e.boundTest=test;e.boundDriver=b;e.boundBurst=burst~=nil
    e.boundStarts=(e.boundStarts or 0)+1
    if b.intro then later(e,b.introDuration,function()animate(e,e.libraryProfile.animation)end) end
    if burst then later(e,burst+(b.intro and b.introDuration or 0),function()finish(e)end) end
    return true
end
-- Forever's Arcane Blast uses a harmful self-aura. In combat the client may
-- hide its applications. Follow public player cast successes only from a
-- known baseline, across the fixed 18s window started by the first cast.
local blastAuraID,blastPeriod=400573,18
local blastCasts={[400574]=true,[1239696]=true,[1239697]=true,[1239699]=true,[1239700]=true}
local blastOwners=setmetatable({}, {__mode="k"})
local blast={}
local blastAura={spell="400573"}
local function resetBlast(count)
    blast={count=count,unknownUntil=GetTime()+blastPeriod,guids={}}
end
resetBlast(nil)
local function watchBlast(owner,route)
    if route and route.blast then
        if not next(blastOwners) then resetBlast(nil) end
        blastOwners[owner]=true
    elseif blastOwners[owner] then
        blastOwners[owner]=nil
        if not next(blastOwners) then resetBlast(nil) end
    end
end
local function blastWindow(expires)
    if blast.expires==expires then return end
    blast.expires=expires
    if not expires then return end
    local window=blast
    C_Timer.After(math.max(0,expires-GetTime()),function()
        if blast~=window or blast.expires~=expires or not next(blastOwners) then return end
        resetBlast(0)
        E.HandleBoundEvent("EPICAST_BLAST_EXPIRED")
    end)
end
local function baseline(now)
    if blast.expires and now>=blast.expires then resetBlast(0) end
    if blast.count==0 or blast.expires then return blast.count end
    if now>=blast.unknownUntil then resetBlast(0);return 0 end
end
local function blastCast(event,guid,id)
    if dead or not next(blastOwners) then return end
    if not public(id) then
        if event=="UNIT_SPELLCAST_SUCCEEDED" then resetBlast(nil) end
        return
    end
    if not blastCasts[id] then return end
    if not public(guid) or type(guid)~="string" or guid=="" then
        if event=="UNIT_SPELLCAST_SUCCEEDED" then resetBlast(nil) end
        return
    end
    local now=GetTime()
    local count=baseline(now)
    if event=="UNIT_SPELLCAST_START" then
        blast.started=guid
        blast.beforeCast=count
        return
    end
    if blast.guids[guid] then return end
    blast.guids[guid]=true
    if blast.started==guid and blast.beforeCast~=nil then count=blast.beforeCast
    elseif blast.observedGainAt and now-blast.observedGainAt<.2 then
        -- With no matching start, an adjacent public aura gain may already
        -- include this cast. Keep the direct observation for this event.
        blast.observedGainAt=nil
        return
    end
    blast.started,blast.beforeCast,blast.observedGainAt=nil,nil,nil
    if count==nil then
        -- An unobserved first stack could expire between these casts.
        blast.unknownUntil=now+blastPeriod
        blast.guids={}  -- no prediction to deduplicate until the baseline is known
        return
    end
    blast.count=math.max(blast.count or 0,math.min(count+1,4))
    if not blast.expires then blastWindow(now+blastPeriod) end
    -- SUCCEEDED may precede both the aura update and the combat transition.
    blast.awaitAuraUntil=now+.25
end
local function containsRemoval(update,id)
    if not readable(update) or type(update)~="table" then return false end
    local removed=update.removedAuraInstanceIDs
    if not readable(removed) or type(removed)~="table" then return false end
    for _,entry in ipairs(removed) do
        if public(entry) and entry==id then return true end
    end
    return false
end
local function isBlastBinding(b)
    return b==blastAura or spellKeys[b] and spellKeys[b].blast
end
local function lookupAura(b)
    local api=C_UnitAuras;if not api then return false,"unavailable" end
    local id=tonumber(b.spell)
    local filter=isBlastBinding(b) and "HARMFUL" or "HELPFUL"
    local a,status
    if id then a,status=call(api.GetPlayerAuraBySpellID,id)
    else a,status=call(api.GetAuraDataBySpellName,"player",b.spell,filter) end
    if type(a)=="table" and match(b,a.spellId,a.name) then return true,"matched",a end
    local unknown=status~="readable" and status or nil
    if type(a)=="table" and (not public(a.spellId) or not public(a.name)) then unknown="restricted" end
    if filter=="HARMFUL" and api.GetAuraDataBySpellName then
        local localized=name(blastAuraID)
        a,status=call(api.GetAuraDataBySpellName,"player",localized or "Arcane Blast",filter)
        if type(a)=="table" and match(b,a.spellId,a.name) then return true,"matched",a end
        -- A restricted spell-ID lookup and an unreadable/empty name lookup
        -- in combat give the predictor enough information. Avoid scanning a
        -- restricted list on each cast just to reconfirm the same result.
        if unknown=="restricted" and InCombatLockdown() then return false,unknown end
        if status~="readable" then unknown=status end
    end
    if api.GetAuraDataByIndex then
        for i=1,255 do
            a,status=call(api.GetAuraDataByIndex,"player",i,filter)
            -- Only a readable nil ends the list. Skip inaccessible entries
            -- without inspecting them so later public auras can still match.
            if status=="readable" and a==nil then break end
            if type(a)=="table" and match(b,a.spellId,a.name) then return true,"matched",a end
            if status~="readable" then unknown=status
            elseif type(a)=="table" and (not public(a.spellId) or not public(a.name)) then unknown="restricted" end
            if status=="error" then break end
        end
    end
    return false,unknown or "absent"
end
-- Share raw aura data across thresholds and layers in the same signal batch.
local function aura(b)
    if not buffBatch then return lookupAura(b) end
    buffAuras=buffAuras or {}
    local result=buffAuras[b.spell]
    if not result then
        result={lookupAura(b)}
        buffAuras[b.spell]=result
    end
    return result[1],result[2],result[3]
end
local function applications(data) return data.applications end
local function expiresAt(data) return data.expirationTime end
local function instanceID(data) return data.auraInstanceID end
local function blastSignal()
    local present,status,data=aura(blastAura)
    local now=GetTime()
    local pending=blast.awaitAuraUntil and now<blast.awaitAuraUntil
    if present then
        local expiry=call(expiresAt,data)
        if type(expiry)=="number" and expiry>0 and expiry<math.huge and expiry<=now then
            resetBlast(0)
            return false,"absent"
        end
        local instance=call(instanceID,data)
        if type(instance)=="number" then blast.instanceID=instance end
        local count=call(applications,data)
        if type(count)=="number" and count>=0 and count<=4 and count%1==0 then
            count=math.max(1,count)
            if pending and count<blast.count then return true,"observed casts",blast.count end
            if blast.count and count>blast.count then blast.observedGainAt=now end
            blast.count=count
            if type(expiry)=="number" and expiry>now and expiry<math.huge then blastWindow(expiry) end
            if not blast.expires then blast.unknownUntil=now+blastPeriod end
            return true,"matched",count
        end
        if blast.count==0 then resetBlast(nil) end
    elseif pending then
        return true,"observed casts",blast.count
    elseif status=="absent" and not InCombatLockdown() then
        if blast.count~=0 then resetBlast(0) end
        return false,status
    end
    if InCombatLockdown() and blast.count and blast.count>0 and blast.expires and now<blast.expires then
        return true,"observed casts",blast.count
    end
    return present,present and "unknown stacks" or status
end
local function blastActive(b)
    buffAuras=buffBatch and (buffAuras or {}) or nil
    local signal=buffAuras and buffAuras[blastAura]
    if not signal then
        signal={blastSignal()}
        if buffAuras then buffAuras[blastAura]=signal end
    end
    local present,status,count=signal[1],signal[2],signal[3]
    if not present or not (b.minStacks or b.maxStacks) then return present,status end
    if not count then return false,status end
    if (b.minStacks and count<b.minStacks) or (b.maxStacks and count>b.maxStacks) then return false,"outside stack range" end
    return true,status
end
-- End of Arcane Blast fallback.
local function stackActive(b)
    local present,status,data=aura(b)
    if not present then return false,status end
    local count,access=call(applications,data)
    if access~="readable" then return false,access end
    if type(count)~="number" or count<0 or count%1~=0 then return false,"unknown stacks" end
    -- WoW reports zero applications for a present, non-stacking aura.
    if count==0 then count=1 end
    if (b.minStacks and count<b.minStacks) or (b.maxStacks and count>b.maxStacks) then
        return false,"outside stack range"
    end
    return true,"matched"
end
local function proc(b)
    for id,active in pairs(overlay) do if active and match(b,id) then return true end end
    local id=tonumber(b.spell)
    if not id and C_Spell then local s=call(C_Spell.GetSpellInfo,b.spell);if type(s)=="table" and public(s.spellID) then id=s.spellID end end
    return id and C_SpellActivationOverlay and call(C_SpellActivationOverlay.IsSpellOverlayed,id)==true or false
end
local function readActive(b)
    if b.kind=="cast" then return cast and match(b,cast.id,cast.name)
    elseif b.kind=="channel" then return channel and match(b,channel.id,channel.name)
    elseif b.kind=="buff" then
        local supported,cooldownStatus=cooldownBinding(b)
        if supported then
            local snapshot=buffSnapshot and buffSnapshot[cooldownStatus] or {readCooldownBuff(cooldownStatus)}
            if buffBatch then buffSnapshot[cooldownStatus]=snapshot end
            if type(snapshot[1])=="boolean" then return snapshot[1],"cooldown-"..snapshot[2],snapshot[2] end
            local value,status=aura(b)
            return value,status,snapshot[2]
        end
        local value,status=aura(b)
        return value,status,cooldownStatus
    elseif b.kind=="proc" then return proc(b) end
    return false
end
local function active(binding)
    if isBlastBinding(binding) then return blastActive(binding) end
    if binding.kind=="buff" and (binding.minStacks or binding.maxStacks) then return stackActive(binding) end
    if not buffResults or binding.kind~="buff" then return readActive(binding) end
    local result=buffResults[binding.spell]
    if not result then
        result={readActive(binding)}
        buffResults[binding.spell]=result
    end
    return result[1],result[2],result[3]
end
-- Compile the event families and preserve authored order within native effects.
local function routeHasCooldown(route)
    local detector=E.IsCooldownBuffBinding
    if route.cooldownDetector==detector and not route.retryCooldown then return route.cooldown end
    route.cooldownDetector,route.cooldown,route.retryCooldown=detector,false,nil
    for _,binding in ipairs(route.buffs) do
        local supported,status=cooldownBinding(binding)
        if supported then route.cooldown=true;break end
        if status=="binding error" or status=="restricted" then route.retryCooldown=true end
    end
    return route.cooldown
end
local function compileBindings(bindings)
    local route={sustain={},burst={},buffs={}}
    for _,binding in ipairs(bindings) do
        local kind=binding.kind
        local id=tonumber(binding.spell)
        spellKeys[binding]={id=id,lower=not id and binding.spell:lower() or nil}
        if kind=="buff" and (id==blastAuraID or not id and (binding.spell:lower()=="arcane blast" or match(binding,blastAuraID))) then
            route.blast=true
            spellKeys[binding].blast=true
        end
        local bucket=(kind=="success" or kind=="pulse") and route.burst or route.sustain
        bucket[#bucket+1]=binding
        if kind=="buff" or kind=="proc" then route.aura=true end
        -- A cooldown-viewer presence flag cannot satisfy a numeric stack condition.
        if kind=="buff" and not (binding.minStacks or binding.maxStacks) then route.buffs[#route.buffs+1]=binding end
    end
    routeHasCooldown(route)
    return route
end

local function usesEvent(route,scope)
    return not scope or route[scope]
end


local function burstMatches(b,id,now)
    if b.kind=="success" then return match(b,id) end
    if b.kind~="pulse" or not channel or not match(b,channel.id,channel.name) or now-(channel.started or now)<=.05 then return false end
    if match(b,id) then return true end
    if not public(id) or type(id)~="number" then return false end
    local pulseName=name(id)
    local channelName=channel.name or (channel.id and name(channel.id))
    return type(pulseName)=="string" and type(channelName)=="string" and pulseName==channelName
end
local function mappedBurstKind(id,key,now)
    local current=channel
    if not current or now-(current.started or now)<=.05 or not public(id) or type(id)~="number" then
        return "success"
    end
    if id==current.id then
        return key and current.key and key==current.key and "success" or "pulse"
    end
    local pulseName=name(id)
    local channelName=current.name or (current.id and name(current.id))
    return type(pulseName)=="string" and type(channelName)=="string" and pulseName==channelName
        and "pulse" or "success"
end
local function artworkActive(b)
    if b.kind=="cast" and cast and cast.completed then return false end
    return active(b)
end
local function artworkVisible(controller)
    return controller.animate and controller.host:IsVisible()
end
local function pollBuffs()
    if buffPollPending or dead then return end
    buffPollPending=true
    C_Timer.After(.1,function()
        buffPollPending=false
        if dead then return end
        buffBatch=true;buffSnapshot={};buffResults={}
        for e in pairs(layers) do
            if usable(e) and routeHasCooldown(layerRoutes[e]) then
                lastEvent="COOLDOWN_MANAGER_POLL"
                E.SyncBoundEffect(e)
            end
        end
        for controller,route in pairs(artworkRoutes) do
            if routeHasCooldown(route) and artworkVisible(controller) then
                E.SyncRestorationSignals(controller,artworkActive,nil,nil,nil,"aura")
                pollBuffs()
            end
        end
        buffBatch=false;buffSnapshot=nil;buffResults=nil;buffAuras=nil
    end)
end
function E.SyncBoundEffect(e)
    if not e.boundConfig then return end
    if not usable(e) then e.boundInput="disabled";E.StopBoundEffect(e);return end
    if dead then E.StopBoundEffect(e);return end
    if routeHasCooldown(layerRoutes[e]) then pollBuffs() end
    if e.boundTest then return end
    local sustain,firstStatus,firstCooldown,activeStatus,activeCooldown
    for _,b in ipairs(layerRoutes[e].sustain) do
        local matched,status,cooldown=active(b)
        firstStatus=firstStatus or status or "inactive"
        firstCooldown=firstCooldown or cooldown
        if matched and (not sustain or e.boundDriver==b) then
            sustain=b;activeStatus=status or "active";activeCooldown=cooldown
        end
    end
    if firstStatus then e.boundInput=activeStatus or firstStatus;e.boundCooldown=activeCooldown or firstCooldown end
    e.boundSustain=sustain
    if e.boundPlaying and e.boundBurst then return end
    if sustain then
        if not e.boundPlaying then play(e,sustain)
        else e.boundDriver=sustain end
    elseif e.boundPlaying then finish(e) end
end
local function same(current,guid)
    return current and (not public(guid) or not guid or not current.key or current.key==guid)
end
function E.HandleBoundEvent(event,unit,guid,id)
    local interruptedChannel,burstKind
    if event=="PLAYER_REGEN_DISABLED" then lastEvent=event;E.StopBoundTests();return end
    if event=="EPICAST_BLAST_EXPIRED" or event=="PLAYER_REGEN_ENABLED" then
        if not next(blastOwners) then return end
        lastEvent=event
    elseif event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_DEAD" or event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" then
        lastEvent=event
        dead=event=="PLAYER_DEAD"
        resetBlast(dead and 0 or nil)
        cast=nil;channel=nil;overlay={}
        for e in pairs(layers) do E.StopBoundEffect(e) end
        for controller in pairs(artwork) do E.SyncRestorationSignals(controller,nil,nil,nil,true) end
        if dead then return end
        cast=info(false);channel=info(true)
    elseif event=="SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event=="SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        lastEvent=event
        if public(unit) and type(unit)=="number" then overlay[unit]=event=="SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" end
    else
        if not public(unit) or unit~="player" then return end
        lastEvent=event
        if event=="UNIT_AURA" then auraEvents=auraEvents+1 else spellEvents=spellEvents+1 end
        if event=="UNIT_AURA" then
            blast.awaitAuraUntil=nil
            if blast.instanceID and call(containsRemoval,guid,blast.instanceID) then resetBlast(0) end
        end
        if event=="UNIT_SPELLCAST_START" or event=="UNIT_SPELLCAST_SUCCEEDED" then blastCast(event,guid,id) end
        if event=="UNIT_SPELLCAST_START" then cast=info(false,id,guid);channel=nil
        elseif event=="UNIT_SPELLCAST_CHANNEL_START" then channel=info(true,id,guid);channel.started=GetTime();cast=nil
        elseif event=="UNIT_SPELLCAST_STOP" then if same(cast,guid) then cast=nil end
        elseif event=="UNIT_SPELLCAST_CHANNEL_STOP" then if same(channel,guid) then channel=nil end
        elseif event=="UNIT_SPELLCAST_INTERRUPTED" or event=="UNIT_SPELLCAST_FAILED" or event=="UNIT_SPELLCAST_FAILED_QUIET" then
            if same(cast,guid) then cast=nil end
            if same(channel,guid) then
                channel=nil
                interruptedChannel=true
            end
        elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
            local now=GetTime()
            local key=public(guid) and guid or nil
            burstKind=mappedBurstKind(id,key,now)
            if cast and ((public(guid) and guid and cast.key==guid) or
                (not cast.key and public(id) and id and cast.id==id)) then cast.completed=true end
            for e,route in pairs(layerRoutes) do
                for _,b in ipairs(route.burst) do
                    if b.kind==burstKind and burstMatches(b,id,now) then
                        local previous=e.boundSignals[b]
                        if not previous or (now-previous.time>.05 and (not key or key~=previous.key or b.kind=="pulse")) then
                            e.boundInput="matched";e.boundSignals[b]={time=now,key=key};play(e,b,b.duration)
                        end
                        break
                    end
                end
            end
        end
    end
    buffBatch=true;buffSnapshot={};buffResults={}
    local scope
    if event=="EPICAST_BLAST_EXPIRED" or event=="PLAYER_REGEN_ENABLED" then scope="blast"
    elseif event=="UNIT_AURA" then scope="aura"
    elseif event=="SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event=="SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then scope="aura" end
    for e,route in pairs(layerRoutes) do
        if usesEvent(route,scope) then E.SyncBoundEffect(e) end
        if interruptedChannel and e.boundDriver and e.boundDriver.kind=="pulse" and not resumeSustain(e) then
            E.StopBoundEffect(e)
        end
    end
    if not dead then
        local success=event=="UNIT_SPELLCAST_SUCCEEDED"
        local now=success and GetTime()
        local key=success and public(guid) and guid or nil
        local burst=success and function(b,mappedKind)
            if (mappedKind or b.kind)~=burstKind then return false end
            return burstMatches(b,id,now),burstKind=="pulse" and channel and key==channel.key
        end
        for controller,route in pairs(artworkRoutes) do
            if usesEvent(route,scope) and artworkVisible(controller) then
                E.SyncRestorationSignals(controller,artworkActive,burst,key,nil,scope=="blast" and "aura" or scope)
                if routeHasCooldown(route) then pollBuffs() end
            end
        end
    end
    buffBatch=false;buffSnapshot=nil;buffResults=nil;buffAuras=nil
end

function E.PrintBoundStatus()
    E.Message(string.format("Triggers %s: combat=%s, spell events=%d, aura events=%d, last=%s, bridge error=%s",
        triggerRevision,tostring(InCombatLockdown()),spellEvents,auraEvents,lastEvent,bridgeError or "none"))
    if type(E.PrintCooldownBuffStatus)=="function" then
        local keys={}
        for e in pairs(layers)do
            for _,b in ipairs(e.boundConfigs)do
                local supported,key=cooldownBinding(b);if supported then keys[key]=true end
            end
        end
        for _,bindings in pairs(artwork)do
            for _,b in ipairs(bindings)do
                local supported,key=cooldownBinding(b);if supported then keys[key]=true end
            end
        end
        local ok,err=pcall(E.PrintCooldownBuffStatus,keys)
        if not ok then rememberBridgeError(err);E.Message("Native report unavailable: "..bridgeError)end
    end
    for setKey,entries in pairs(E.instances) do
        for _,entry in pairs(entries) do
            local side=entry.side
            for index,e in ipairs(entry.config and entry.addedEffectSlots or {}) do
                local b=e.boundDriver or e.boundConfig
                if b then
                    local s=e.nativeSmoke
                    local scene=s and s.slots[1] and s.slots[1].scene
                    E.Message(string.format("%s/%s #%d model=%d %s (%s): input=%s, cooldown=%s, enabled=%s, artwork=%s, starts/stops=%d/%d, playing=%s, scene=%s, model=%s, dirty=%s, playback=%s, stopped at=%s, segment=%s",
                        setKey,side,index,e.libraryProfile.fileID,b.spell,b.kind,e.boundInput or "unread",e.boundCooldown or "not used",
                        tostring(e.effectsEnabled==true and e.nativeWanted==true),tostring(e.frame:IsVisible()),
                        e.boundStarts or 0,e.boundStops or 0,tostring(e.boundPlaying==true),
                        tostring(scene and scene:IsVisible() or false),s and s.status or "missing",
                        tostring(s and s.loadDirty==true or false),e.boundPlayback or "none",e.boundLastStop or "none",tostring(e.boundSegment or "none")))
                end
            end
        end
    end
end
local function initialize()
    if frame then return end
    frame=CreateFrame("Frame")
    for _,event in ipairs({"UNIT_AURA","UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_CHANNEL_START",
        "UNIT_SPELLCAST_CHANNEL_STOP","UNIT_SPELLCAST_CHANNEL_UPDATE","UNIT_SPELLCAST_INTERRUPTED","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_FAILED_QUIET"}) do frame:RegisterUnitEvent(event,"player") end
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","SPELL_ACTIVATION_OVERLAY_GLOW_SHOW","SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"}) do frame:RegisterEvent(event) end
    frame:SetScript("OnEvent",function(_,...)E.HandleBoundEvent(...)end)
    cast=info(false);channel=info(true)
end
function E.SetArtworkSignalController(controller,bindings)
    artwork[controller]=bindings and #bindings>0 and bindings or nil
    artworkRoutes[controller]=artwork[controller] and compileBindings(bindings) or nil
    watchBlast(controller,artworkRoutes[controller])
    if not artwork[controller] then return end
    initialize()
    if not dead and artworkVisible(controller) then
        E.SyncRestorationSignals(controller,artworkActive)
        if routeHasCooldown(artworkRoutes[controller]) then pollBuffs() end
    end
end
function E.ConfigureBoundEffect(e,row)
    local bindings=row and row.behavior=="bound" and (row.bindings or {row.binding}) or {}
    local first=bindings[1]
    local signature
    if first then
        local fields={row.fileID,row.animation}
        for _,b in ipairs(bindings) do
            fields[#fields+1]=table.concat({b.kind,#b.spell,b.spell,b.duration,tostring(b.intro),tostring(b.outro),b.introDuration,b.outroDuration,b.minStacks or "",b.maxStacks or ""},"|")
        end
        signature=table.concat(fields,"|")
    end
    if signature~=e.boundSignature then
        E.StopBoundEffect(e);e.boundSignals={};e.boundSignature=signature
        e.boundConfigs=bindings
        layerRoutes[e]=first and compileBindings(bindings) or nil
        watchBlast(e,layerRoutes[e])
    end
    e.boundConfig=first;layers[e]=first and true or nil
    if first then e.castBinding={kind="custom",label=first.kind..": "..first.spell};initialize() end
end
function E.StopBoundTests()
    if E.StopArtworkTests then E.StopArtworkTests()end
    for e in pairs(layers) do if e.boundTest then E.StopBoundEffect(e);E.SyncBoundEffect(e) end end
end
function E.TestBoundEffect(side,art,index)
    if not E.devMode or InCombatLockdown() then return false end
    E.StopBoundTests()
    for e in pairs(layers) do
        if not e.preview and e.setKey==E.editorSet and e.side==side and e.castArt==art and e.addedIndex==index and usable(e) then
            local b=e.boundConfig
            return play(e,b,(b.kind=="success" or b.kind=="pulse") and b.duration or 3,true)
        end
    end
    return false
end
function E.TestStudioEffect(e,bindingIndex)
    if not E.devMode or InCombatLockdown()or not e or not e.preview or not e.boundConfig or not usable(e)then return false end
    E.StopBoundTests();local b=e.boundConfigs[bindingIndex or 1]
    if not b then return false end
    return play(e,b,(b.kind=="success"or b.kind=="pulse")and b.duration or 3,true)
end

E.StopCastEffectTests=E.StopBoundTests
E.TestCastEffect=E.TestBoundEffect

end,"",0)
end
