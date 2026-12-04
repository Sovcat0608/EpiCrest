local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("@delivery",function(...)
local Desktop
local addon,E=...
local function install(...)
-- Native FrameXML segment hosts use the same sinusoidal lift as RestorationSegments.lua.
local _, E = ...
local data = E.ArcaneFloatData
local bannerRenderer
local media = "Interface\\AddOns\\Epicast_Mage\\StudioCrests\\Arcane-v24-b6cfc78d99363d51c63241bba9020b6fec4026803f179269a9f328ed718c43af\\"
local sealDefaults = {
    enabled=true, size=100, opacity=100, x=0, y=0, angle=0,
    period=data.seal.period, rotate=true, reverse=false, depth=0,
}
do
    E.DesktopCustomEffects = E.DesktopCustomEffects or {}
    E.DesktopCustomEffects["MAGE:arcane"] = {
        {id="arcaneSeal",name="ECX-ArcaneOrbitSeal",defaults=sealDefaults,libraryOnly=true,anchor="scroll",bindingMode="persistent",bindingTracks={{id="channel",name="Channel"},{id="stack1",name="Sub-seals 1",overlay=true},{id="stack2",name="Sub-seals 2",overlay=true},{id="stack3",name="Sub-seals 3",overlay=true},{id="stack4",name="Sub-seals 4",overlay=true}},defaultBindingTrack="channel"},
    }
end
local definitions = {
    {id="artwork", name="Lectern and arches"},
    {id="bannerFloaters", name="Banner side floaters", states={"channel"}},
    {id="leftLightningBanner", name="Lightning banner", motion="Banner motion", states={"channel","impact"}},
    {id="rightSpiralBanner", name="Spiral banner", motion="Banner motion", states={"channel","impact"}},
    {id="arcaneBody", name="Book and crown", states={"channel"}},
    {id="scroll", name="Scroll assembly", states={"channel","impact"}},
    {id="kirinTor", name="Kirin Tor emblem"},
    {id="shards", name="Broken arcane shards"},
    {id="shoulderFloaters", name="Shoulder floaters", states={"channel"}},
}
for _, layer in ipairs(definitions) do
    local track = data.motion[layer.id]
    layer.motion = layer.motion or (track and ("Vertical float · "..track[1].." s") or
        (layer.id=="arcaneBody" and "Banner waves" or "Crest hover"))
end
local getLayers = E.GetArtworkLayers
function E.GetArtworkLayers(config)
    if config.art == "mageArcane" then return definitions end
    return getLayers(config)
end
-- Expand a previous single-artwork bake in memory. Its spell rows and the
-- original artwork slot's relative position survive the transition.
local getState = E.GetStudioState
function E.GetStudioState(config)
    local state = getState(config)
    if config.art ~= "mageArcane" then return state end
    local expanded = E.Copy(state)
    if state.artwork.kirinTor then
        if not state.artwork.arcaneSeal then return state end
        for i, id in ipairs(expanded.order) do
            if id == "arcaneSeal" then table.remove(expanded.order,i); break end
        end
        expanded.artwork.arcaneSeal = nil
        if expanded.artworkBindings then expanded.artworkBindings.arcaneSeal = nil end
        return expanded
    end
    local index = 0
    for i, id in ipairs(expanded.order) do if id == "artwork" then index = i; break end end
    local inherited = expanded.artwork.artwork or {enabled=true,opacity=100}
    if index==0 then
        table.insert(expanded.order,1,"artwork")
        index=1
    end
    for i=2,#definitions do
        local id = definitions[i].id
        table.insert(expanded.order, index+i-1, id)
        expanded.artwork[id] = E.Copy(inherited)
    end
    return expanded
end


local priorState = E.GetStudioState
function E.GetStudioState(config)
    local state=priorState(config)
    if config.art~="mageArcane" then return state end
    local expanded
    for _,id in ipairs(data.bannerMotion.ids) do
        if not state.artwork[id] then
            expanded=expanded or E.Copy(state)
            local index=1
            for i,layer in ipairs(expanded.order) do
                if layer=="arcaneBody" then index=i;break end
            end
            table.insert(expanded.order,index,id)
            expanded.artwork[id]=E.Copy(state.artwork.arcaneBody or {enabled=true,opacity=100})
        end
    end
    if not state.artworkBindings then
        expanded=expanded or E.Copy(state)
        expanded.artworkBindings={}
    end
    return expanded or state
end

local function pauseSeal(seal)
    if not seal or not seal.clock.startedAt then return end
    local clock = seal.clock
    clock.elapsed = (clock.elapsed + math.max(0,GetTime()-clock.startedAt)) % clock.period
    clock.startedAt = nil
    seal.spin:Stop()
    seal.channelSprite.spin:Stop()
    for _,sprite in ipairs(seal.fillSprites) do sprite.spin:Stop() end
end

local function pause(c)
    if bannerRenderer then bannerRenderer.pause(c) end
    for _,seal in ipairs(c.seals) do pauseSeal(seal) end
    if c.started then
        c.elapsed = c.elapsed + GetTime() - c.started
        c.started = nil
    end
    c.driver:Hide()
end

local function contactPose(dy)
    local offsets = data.contactOffsets
    for i=1,#offsets-1 do
        if dy < (offsets[i]+offsets[i+1])*.5 then return i end
    end
    return #offsets
end

local function scrollContacts(layer)
    local offsets = data.contactOffsets
    if not layer.visible then return #offsets+1 end
    local y = layer.dy
    if y <= offsets[1] then return 1 end
    for i = 1, #offsets-1 do
        if y < offsets[i+1] then
            local step = math.floor((y-offsets[i])/(offsets[i+1]-offsets[i])*8+.5)
            if step == 0 then return i end
            if step == 8 then return i+1 end
            return #offsets+1+(i-1)*7+step
        end
    end
    return #offsets
end

local tau=2*math.pi
local function nearest(values,sample)
    for i=1,#values-1 do
        if sample < (values[i]+values[i+1])*.5 then return i end
    end
    return #values
end

local function glowLevel(kind,i,t)
    local period,phase,base,depth=6.6,.8,.08,.27
    if kind=="scroll" then period,phase,base,depth=7.9,2.4,.04,.32
    elseif kind=="shoulder" then period,phase,base,depth=7.5,1.3,.04,.31
    elseif kind=="shard" then period,phase,base,depth=6.3+(i-1)*.6,(i-1)*.92,.07,.30 end
    return base+depth*(.5-.5*math.cos(tau*(t+phase)/period))
end

local shardPeriods={5.4,6.5,5.9,7.1}
local baseTilts={1.05,1.5,1.2,1.65}
local function shardMotion(i,t)
    local phase=i-1
    local period=shardPeriods[i]
    local dx=(1.65+phase*.4)*math.sin(tau*(t+phase*.92)/(period+.65))
    local dy=(2.4+phase*.52)*math.sin(tau*(t+phase*.69)/period)
    local tilt=baseTilts[i]*math.sin(tau*(t+phase*.81)/period)
    local age=(t-.6-phase*1.35)%5.4
    if age>=.78 then return dx,dy,tilt,false end
    local ramp=math.sin(math.pi*math.min(age/.13,1)*.5)^2*math.exp(-2.4*age)
    ramp=ramp*math.cos(math.pi*math.min(1,math.max(0,(age-.56)/.22))*.5)^2
    local phaseShake=tau*4.1*age
    local force=math.sin(phaseShake)*ramp*(i<3 and 1 or -1)
    return dx+9*force,dy+2.5*math.sin(phaseShake+.4)*ramp,tilt+5.2*force,true
end

local function sealWeight(seal,now)
    local target=seal.channel and 1 or 0
    local start=seal.startWeight or 0
    local distance=math.abs(target-start)
    if distance==0 then return target end
    local u=math.min(1,math.max(0,now-(seal.fadeAt or now))*3/distance)
    return start+(target-start)*u*u*(3-2*u)
end

local function paintSealTile(sprite,tiles,index,size,mirror)
    local tile=tiles[index]
    if sprite.tile==tile and sprite.uvMirror==mirror then return end
    local page,u,v,r,b=unpack(tile)
    if sprite.page~=page or sprite.size~=size then
        sprite.texture:SetTexture(media.."ArcaneFloatSize"..size.."Page"..page..".png")
        sprite.size,sprite.page=size,page
    end
    sprite.texture:SetTexCoord(E.UV({u,v,u,b,r,v,r,b},mirror))
    sprite.tile,sprite.uvMirror=tile,mirror
end

local function fillAlpha(sprite,target,now)
    local alpha=sprite.fillTarget
    if sprite.fadeAt then
        local portion=math.max(0,(now-sprite.fadeAt)/sprite.fadeDuration)
        if portion<1 then
            local eased=portion*portion*(3-2*portion)
            alpha=sprite.fadeFrom+(alpha-sprite.fadeFrom)*eased
        else
            sprite.fadeAt=nil
        end
    end
    if target~=sprite.fillTarget then
        -- A fresh stack lights immediately. Reacquiring a fading fill reverses
        -- from its sampled opacity and keeps both rotation clocks running.
        if alpha~=target and (target==0 or sprite.fadeAt) then
            sprite.fadeAt,sprite.fadeFrom=now,alpha
            sprite.fadeDuration=target==0 and .35 or .18
        else
            sprite.fadeAt=nil
            alpha=target
        end
        sprite.fillTarget=target
    end
    return alpha
end

local function clearSealFills(seal)
    for _,sprite in ipairs(seal.fillSprites) do
        if sprite.fillAlpha~=0 then sprite.texture:SetAlpha(0) end
        sprite.fillAlpha,sprite.fillTarget,sprite.fadeAt=0,0,nil
    end
end

local function drawSealIdle(c,seal,t)
    if seal.testRotation then
        local clock = seal.clock
        local elapsed = clock.elapsed + (clock.startedAt and GetTime()-clock.startedAt or 0)
        local angle = -math.rad(seal.settings.angle)-2*math.pi*clock.direction*elapsed/clock.period
        local width,height = seal.frame:GetWidth(),seal.frame:GetHeight()
        E.RotateCrestTestTexture(seal.texture,width,height,clock.pivot,angle)
        E.RotateCrestTestTexture(seal.channelSprite.texture,width,height,clock.pivot,angle)
    end
    local weight=sealWeight(seal,GetTime())
    local now=GetTime()
    local signals=seal.settings.mappedOverlays
    -- The host reuses this table for ordinary aura updates and replaces it on reset.
    if seal.fillSignals and seal.fillSignals~=signals then clearSealFills(seal) end
    seal.fillSignals=signals
    local count=signals and (signals.stack4 and 4 or signals.stack3 and 3 or
        signals.stack2 and 2 or signals.stack1 and 1) or 0
    local bank=data.seal.stackBanks[c.size]
    local clock=seal.clock
    local testRotation=seal.testRotation and E.RotateCrestTestTexture
    local angle
    for i,sprite in ipairs(seal.fillSprites) do
        local alpha=fillAlpha(sprite,i<=count and 1 or 0,now)
        if alpha>0 then
            local tiles=i==4 and bank.centerFrames or bank[i-1].idle
            local index=c.animate and 1+math.floor(t*24)%#tiles or 1
            paintSealTile(sprite,tiles,index,c.size,seal.mirror)
            if testRotation then
                if not angle then
                    local elapsed=clock.elapsed+(clock.startedAt and now-clock.startedAt or 0)
                    angle=-math.rad(seal.settings.angle)-2*math.pi*clock.direction*elapsed/clock.period
                end
                E.RotateCrestTestTexture(sprite.texture,sprite.w,sprite.h,sprite.pivot,angle)
            end
        end
        if sprite.fillAlpha~=alpha then
            sprite.texture:SetAlpha(alpha)
            sprite.fillAlpha=alpha
        end
    end
    local overlay=seal.channelSprite
    if weight~=seal.weight then
        seal.texture:SetAlpha(1-weight)
        overlay.texture:SetAlpha(weight)
        -- Keep both clocks running through the fade while skipping invisible draws.
        -- Keep the zero-alpha texture attached so its native rotation clock stays in phase.
        seal.weight=weight
    end
    if weight<1 then
        local index=c.animate and 1+math.floor(t*data.seal.idle.fps)%#seal.bank.tiles or 1
        paintSealTile(seal,seal.bank.tiles,index,c.size,seal.mirror)
    end
    if weight>0 then
        local tiles=data.seal.channel[c.size]
        local index=c.animate and 1+math.floor(t*data.seal.idle.fps)%#tiles or 1
        paintSealTile(overlay,tiles,index,c.size,seal.mirror)
    end
end

local function alignOverlayAngle(seal,w,h,sprite)
    sprite=sprite or seal.channelSprite
    local tex=sprite.texture
    if Desktop or not tex.SetVertexOffset then return end
    local pivot=sprite.pivot or seal.clock.pivot
    local angle=seal.settings.angle
    if sprite.angle==angle and sprite.w==w and sprite.h==h
        and sprite.px==pivot[1] and sprite.py==pivot[2] then return end
    sprite.angle,sprite.w,sprite.h,sprite.px,sprite.py=angle,w,h,pivot[1],pivot[2]
    local cos,sin=math.cos(-math.rad(angle)),math.sin(-math.rad(angle))
    for i,corner in ipairs({{-1,1},{-1,-1},{1,1},{1,-1}}) do
        local x,y=(corner[1]*.5+.5-pivot[1])*w,(corner[2]*.5+pivot[2]-.5)*h
        tex:SetVertexOffset(i,cos*x-sin*y-x,sin*x+cos*y-y)
    end
end

local function warmSeal(entry,c)
    if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
    local have=false
    for _,driver in pairs(entry.desktopCustom and entry.desktopCustom.drivers or {}) do
        if driver.enabled and driver.layer.effectID=="arcaneSeal" then
            have=true
        end
    end
    local record=entry.arcaneSealWarm
    if not have or not c then
        if record then E.ReleaseCrestWarmup(record);entry.arcaneSealWarm=nil end
        return
    end
    local key="arcaneSeal/"..c.size
    if record and record.crestWarmupKey==key then return end
    record=record or {frame=entry.frame}
    entry.arcaneSealWarm=record
    local paths,seen={},{}
    local function pin(tiles)
        for _,tile in ipairs(tiles) do
            local page=tile[1]
            if not seen[page] then
                paths[#paths+1]=media.."ArcaneFloatSize"..c.size.."Page"..page..".png"
                seen[page]=true
            end
        end
    end
    pin(data.seal.idle.banks[tostring(c.size)].tiles)
    local stackBank=data.seal.stackBanks[c.size]
    for slot=0,2 do pin(stackBank[slot].idle) end
    pin({stackBank.center})
    E.QueueCrestWarmup(record,key,paths)
end

local function draw(c)
    local t = c.elapsed + (c.started and GetTime()-c.started or 0)
    local w,h = c.root.host:GetWidth(),c.root.host:GetHeight()
    for id,track in pairs(data.motion) do
        local layer = c.groups[id]
        -- Source coordinates grow downward. Lift in FrameXML grows upward.
        layer.dy = c.animate and math.sin(2*math.pi*(t+track[3])/track[1])*track[2] or 0
        layer.lift = -layer.dy*h/1268
        if id=="scroll" or id=="kirinTor" then
            layer.contactPose = layer.visible and contactPose(layer.dy) or #data.contactOffsets+1
        end
    end
    local gaze=c.animate and 5.5*math.sin(tau*(t+.35)/8.1) or 0
    c.irisGaze=gaze
    local irisTile=nearest(data.irisGazes,gaze)
    local eye=c.groups.kirinTor
    local eyeContact=eye.visible and ((eye.contactPose-1)*#data.irisShadowGazes+
                         nearest(data.irisShadowGazes,gaze)) or #data.contactOffsets*#data.irisShadowGazes+1
    local shards=c.shardPoses
    for i=1,4 do
        local x,y,tilt,shake=0,0,0,false
        if c.animate then x,y,tilt,shake=shardMotion(i,t) end
        local pose=shards[i]
        pose.x,pose.y,pose.tilt,pose.shaking=x,y,tilt,shake
    end
    local scrollFirst,scrollNext,scrollWeight=scrollContacts(c.groups.scroll)
    c.scrollContact={scrollFirst,scrollNext,scrollWeight}
    bannerRenderer.materials(c,t,w,h)
    for i,part in ipairs(c.bank) do
        local sprite = c.sprites[i]
        local layer = c.groups[part.group]
        local index = 1
        if part.receiverFor=="iris" then
            index=eyeContact
        elseif part.receiverFor=="scroll" then
            index=scrollFirst
        elseif part.receiverFor then
            index=c.groups[part.receiverFor].contactPose
        elseif part.shard then
            index=nearest(data.angles,shards[part.shard].tilt)
        elseif part.clip=="iris" then
            index=irisTile
        elseif part.clip and c.animate then
            local clip=data.clips[part.clip]
            local offset=part.clip=="scroll" and c.scrollIdleOffset or 0
            index=1+math.floor(((t+offset+clip.phase)%clip.period)/clip.period*#part.tiles)
        end
        if sprite.tile ~= part.tiles[index] then
            local tile = part.tiles[index]
            sprite.tile = tile
            local page,u,v,r,b = unpack(tile)
            if sprite.page~=page then
                sprite.page=page
                sprite.texture:SetTexture(media.."ArcaneFloatSize"..c.size.."Page"..page..".png")
            end
            sprite.texture:SetTexCoord(E.UV({u,v,u,b,r,v,r,b},c.flip))
        end
        if part.receiverFor=="scroll" then
            if scrollNext and scrollWeight>0 then
                local page,u,v,r,b=unpack(part.tiles[scrollNext])
                if c.flip then u,r=r,u end
                sprite.texture.epicastDesktopTextureBlend={
                    file="ArcaneFloatSize"..c.size.."Page"..page..".png",
                    uv={u,v,r,b},weight=scrollWeight,
                }
            else
                sprite.texture.epicastDesktopTextureBlend=nil
            end
        end
        local dx,dy=0,layer.lift or 0
        if part.group=="bannerFloaters" then
            local left=(part.rect[1]+part.rect[3])<c.size
            dx=(left and layer.shakeLX or layer.shakeRX) or 0
            dy=dy-((left and layer.shakeLY or layer.shakeRY) or 0)*h/1268
            dx=(c.flip and -dx or dx)*w/1268
        end
        if part.shard then
            local pose=shards[part.shard]
            dx=(c.flip and -pose.x or pose.x)*w/1268
            dy=dy-pose.y*h/1268
        end
        if sprite.lift~=dy or sprite.shift~=dx then
            sprite.frame:SetPoint("TOPLEFT",c.root.host,"TOPLEFT",sprite.x+dx,sprite.y+dy)
            sprite.lift,sprite.shift=dy,dx
        end
        if part.glow then
            local opacity=c.animate and layer.opacity*glowLevel(part.glow,part.shard,t) or 0
            if sprite.glowOpacity~=opacity then
                sprite.frame:SetAlpha(opacity)
                sprite.glowOpacity=opacity
            end
        end
    end
    bannerRenderer.draw(c,t,w,h)
    for _,seal in ipairs(c.seals) do
        if seal.frame:IsVisible() then drawSealIdle(c,seal,GetTime()-(seal.idleStarted or GetTime())) end
    end
end

local function makeSprite(root)
    local frame = CreateFrame("Frame",nil,root.host)
    frame:EnableMouse(false)
    local texture = frame:CreateTexture(nil,"ARTWORK")
    texture:SetAllPoints(frame)
    if texture.SetBlockingLoadsRequested then texture:SetBlockingLoadsRequested(true) end
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    return {frame=frame,texture=texture}
end

-- Embedded by build_arcane_banners.py into the Arcane delivery.
local function createBannerRenderer(bankData)
    local renderer={}
    local controllers=setmetatable({}, {__mode="k"})
    local bindingsInstalled=false

    local function clock(c)
        return c.elapsed + (c.started and GetTime()-c.started or 0)
    end

    local function reset(state)
        if state.timing.material then
            local sprites=state.material and state.material.sprites or {}
            for _,sprite in ipairs(sprites) do sprite.frame:Hide() end
            state.material={sprites=sprites,on=false,awake=true}
        end
        if state.timing.scroll then
            state.scroll=state.scroll or {}
            local s=state.scroll
            s.key,s.route,s.pending,s.firstAt=nil,nil,nil,nil
        end
        state.releaseMotion=nil
        state.track, state.at, state.bridge, state.lastTrack, state.lastCel=nil,nil,nil,nil,nil
        state.sustained,state.burstUntil,state.testUntil,state.impact=nil,nil,nil,nil
        state.levels,state.bursts={},{}
        state.restart,state.startSequence,state.returnCast,state.returnIdle=nil,nil,nil,nil
        state.testImpact,state.testingImpact,state.cancelTestImpact,state.lastBridged=nil,nil,nil,nil
    end

    local function basePose(state, t)
        local timing=state.timing
        if not state.track then
            state.track,state.at="idle",t-timing.idlePhase
        end
        local info=timing.tracks[state.track]
        local age=t-state.at
        while info.next and age>=info.duration-1e-8 do
            local nextAt=state.at+info.duration
            if state.track=="impact" and info.next=="idle" then
                nextAt=nextAt-30/24-timing.idlePhase
            end
            state.track,state.at,state.bridge=info.next,nextAt,nil
            info=timing.tracks[state.track]
            age=math.max(0,t-state.at)
        end
        local bridge=state.bridge
        if bridge then
            local tick=math.floor(age*bankData.fps+1e-7)
            if tick==0 then return bridge.track,bridge.cel end
            local pose=bridge.route[tick]
            if pose then return pose[1],pose[2] end
            state.bridge=nil
        end
        local index=math.floor(age*info.rate+1e-7)
        if state.track=="impact" and index>=12 then
            local sample=timing.impactReturn[math.min(index-11,#timing.impactReturn)]
            return sample[1],sample[2]
        end
        return state.track,(info.next and math.min(index,info.count-1) or index%info.count)+1
    end

    local function selectPose(state,t)
        local r=state.releaseMotion
        if not r then return basePose(state,t) end
        if t<=r.trigger+1e-8 then return r.firstTrack,r.firstCel end
        if t<r.begin-1e-8 then return basePose(r.source,t) end
        local tick=math.floor((t-r.begin)*24+1e-7)
        if tick<30 then
            local pose=r.lane[tick+1]
            return pose[1],pose[2]
        end
        state.releaseMotion,state.bridge=nil,nil
        state.track,state.at="idle",r.begin-state.timing.idlePhase
        return basePose(state,t)
    end

    local function release(state,t)
        local first,cel=selectPose(state,t)
        local stage=state.track
        if stage~="channelStart" and stage~="channelHold" then return end
        local source={timing=state.timing,track=stage,at=state.at,bridge=state.bridge}
        local elapsed=math.max(0,(t-state.at)*24)
        local key,due
        if stage=="channelStart" then
            due=elapsed<=6+1e-7 and 6 or elapsed<=9+1e-7 and 9 or 12
            key=due==12 and "channelHold0" or "channelStart"..due
        else
            due=6*math.ceil((elapsed-1e-7)/6)
            key="channelHold"..(due%48)
        end
        state.releaseMotion={source=source,begin=t+math.max(0,due-elapsed)/24,
            trigger=t,firstTrack=state.lastTrack or first,firstCel=state.lastCel or cel,
            lane=state.timing.releaseLanes[key]}
        state.track,state.at,state.bridge="channelEnd",t,nil
    end

    local function command(state, name, t)
        if name=="release" then release(state,t);return end
        local previous,cel=state.lastTrack,state.lastCel
        local nominal,nominalCel=selectPose(state,t)
        if not previous then previous,cel=nominal,nominalCel end
        local visibleTrack,visibleCel=previous,cel
        local channelOrigin=state.track=="channelStart" or state.track=="channelHold" or state.releaseMotion
        local lanes=name=="impact" and channelOrigin and state.timing.billowImpact[previous]
        local billow=lanes and lanes[cel]
        local fromRelease=previous=="softReturn"
        if previous=="billowImpact" then
            previous,cel=unpack(state.timing.billowProxies[cel])
            fromRelease=true
        end
        if fromRelease then previous,cel=unpack(state.timing.releaseProxies[cel]) end
        if previous=="impactReturn" then
            previous,cel=unpack(state.timing.impactProxies[cel])
            fromRelease=true
        end
        state.releaseMotion=nil
        local routes=state.timing.routes[name]
        local frozen=(state.lastBridged or fromRelease) and state.timing.frozenRoutes[name]
        local route=frozen and frozen[previous] and frozen[previous][cel]
            or routes[previous] and routes[previous][cel] or routes[nominal] and routes[nominal][nominalCel] or {}
        state.bridge={track=visibleTrack,cel=visibleCel,route=billow or route}
        state.track,state.at=bankData.commands[name],t
    end

    local function updatePose(state,t)
        local track,cel=selectPose(state,t)
        local channel=state.track=="channelStart" or state.track=="channelHold"
        local wants=state.sustained or (state.burstUntil or 0)>t or (state.testUntil or 0)>t
        if state.impact or state.testImpact then
            state.testingImpact=not state.impact and state.testImpact
            state.impact,state.testImpact,state.cancelTestImpact=nil,nil,nil
            command(state,"impact",t)
        elseif state.restart and wants then
            state.releaseMotion=nil
            state.track,state.at,state.bridge="channelStart",t,nil
        elseif state.returnIdle and not wants and state.track~="impact" then
            if channel then release(state,t) end
        elseif state.cancelTestImpact then
            state.cancelTestImpact=nil
            if state.track=="impact" then command(state,"idle",t) end
        elseif state.track~="impact" then
            state.testingImpact=nil
            if wants and not channel then command(state,"channel",t)
            elseif channel and not wants then command(state,"release",t) end
        end
        state.restart,state.returnIdle=nil,nil
        return selectPose(state,t)
    end

    local function pageName(size,page)
        return "ArcaneFloatSize"..size.."Page"..page..".png"
    end

    local function scrollStart(s,key,t,fromTime)
        s.key,s.at,s.fromTime,s.pending,s.due,s.route=key,t,fromTime,nil,nil,nil
    end

    local function scrollSample(state,c,t)
        local s=state.scroll
        local lanes=state.timing.lanes
        local tick=s.key and math.max(0,math.floor((t-s.at)*24+1e-7)) or 0
        if s.key and s.key~="hold" and tick>=#lanes[s.key] then
            if s.key:match("^channel") then
                s.at=s.at+.5
                s.key,s.route="hold",nil
                tick=math.max(0,math.floor((t-s.at)*24+1e-7))
            else
                s.key,s.route=nil,nil
                tick=0
            end
        end
        if s.pending and t>=s.due-1e-8 then
            local at=s.due
            local phase=s.phase
            scrollStart(s,s.pending.."At"..phase,at,phase/24)
            c.scrollIdleOffset=phase/24-at
            tick=math.max(0,math.floor((t-at)*24+1e-7))
            if tick>=#lanes[s.key] then s.key=nil end
        end
        if not s.key then return nil end
        if s.firstAt and math.abs(t-s.firstAt)<1e-8 then return s.first end
        if s.route and tick>0 and tick<=#s.route then return s.route[tick] end
        local lane=lanes[s.key]
        return lane[(s.key=="hold" and tick%#lane or math.min(tick,#lane-1))+1]
    end

    local function scrollCommand(state,c,t,cmd)
        local s=state.scroll
        local current=state.lastTrack=="scrollCels" and state.lastCel or nil
        local channel=s.key=="hold" or s.key and s.key:match("^channel")
        local justReleased=cmd=="impact" and s.key and s.key:match("^releaseAt(%d+)$")
        if justReleased and math.abs(t-s.at)<1e-8 then
            scrollStart(s,"impactAt"..justReleased,s.at,s.fromTime)
        elseif channel and (cmd=="release" or cmd=="impact") then
            if cmd=="release" and s.pending then return end
            local pos=math.max(0,(t-s.at)*24)
            local due=4*math.ceil((pos-1e-7)/4)
            local phase=s.key=="hold" and 12+due%48 or math.min(12,due)
            s.pending,s.due,s.phase=cmd,s.at+due/24,phase
        else
            if cmd=="release" then return end
            local index=math.floor(((t+(c.scrollIdleOffset or 0)+1.6)%7.1)*8/7.1+.5)%8
            if current then index=0 end
            local key=cmd..index
            local localTime=index*7.1/8-1.6
            scrollStart(s,key,t,localTime)
            if cmd=="impact" then c.scrollIdleOffset=localTime-t end
            if current then s.route=state.timing.interrupts[cmd.."0"][current] end
        end
        s.firstAt,s.first=t,current
    end

    local function scrollUpdate(state,c,t)
        scrollSample(state,c,t)
        local s=state.scroll
        local wants=state.sustained or (state.burstUntil or 0)>t or (state.testUntil or 0)>t
        local channel=s.key=="hold" or s.key and s.key:match("^channel")
        if state.impact or state.testImpact then
            state.testingImpact=state.testImpact and not state.impact
            state.impact,state.testImpact,state.cancelTestImpact=nil,nil,nil
            scrollCommand(state,c,t,"impact")
        elseif state.cancelTestImpact and s.key and s.key:match("^impact") then
            s.key,s.route,s.pending,s.firstAt=nil,nil,nil,nil
            state.testingImpact=nil
        elseif state.restart and wants then
            scrollCommand(state,c,t,"channel")
        elseif wants and not channel and (not s.key or not s.key:match("^impact")) then
            scrollCommand(state,c,t,"channel")
        elseif channel and not wants then
            scrollCommand(state,c,t,"release")
        end
        state.cancelTestImpact,state.returnIdle,state.restart=nil,nil,nil
        return scrollSample(state,c,t)
    end

    local function scrollRect(sprite,c,w,h,page,l,t,r,b,u,v,x,y)
        local layer=c.groups.scroll
        if sprite.page~=page or sprite.size~=c.size then
            sprite.page,sprite.size=page,c.size
            sprite.texture:SetTexture(media..pageName(c.size,page))
        end
        if sprite.u~=u or sprite.v~=v or sprite.ur~=x or sprite.vb~=y or sprite.flip~=c.flip then
            sprite.texture:SetTexCoord(E.UV({u,v,u,y,x,v,x,y},c.flip))
            sprite.u,sprite.v,sprite.ur,sprite.vb,sprite.flip=u,v,x,y,c.flip
        end
        local left=(c.flip and c.size-r or l)*w/c.size
        local top=-t*h/c.size+(layer.lift or 0)
        if sprite.left~=left or sprite.top~=top then
            sprite.frame:SetPoint("TOPLEFT",c.root.host,"TOPLEFT",left,top)
            sprite.left,sprite.top=left,top
        end
        local width,height=(r-l)*w/c.size,(b-t)*h/c.size
        if sprite.width~=width or sprite.height~=height then
            sprite.frame:SetSize(width,height);sprite.width,sprite.height=width,height
        end
        if sprite.level~=layer.level then sprite.frame:SetFrameLevel(layer.level);sprite.level=layer.level end
        if sprite.opacity~=layer.opacity then sprite.frame:SetAlpha(layer.opacity);sprite.opacity=layer.opacity end
        sprite.frame:Show()
    end

    local function scrollDraw(state,c,t,w,h,bank)
        local s=state.scroll
        if s.bank~=c.bank then
            s.bank=c.bank
            for i,part in ipairs(c.bank) do
                if part.group=="scroll" and not part.glow then
                    if part.clip=="scroll" then s.paper=i else s.top=i end
                end
            end
            s.static=s.static or {makeSprite(c.root),makeSprite(c.root),makeSprite(c.root)}
            local top=c.bank[s.top]
            local l,y,r,b=unpack(top.rect)
            local function px(v)return math.floor(v*c.size/1268+.5) end
            s.left,s.right,s.cut=px(206+194),px(206+662),px(648+14+103)
            s.rects={{l,y,r,s.cut},{l,s.cut,s.left,b},{s.right,s.cut,r,b}}
        end
        local visible=c.groups.scroll.visible
        local index=visible and c.animate and scrollUpdate(state,c,t)
        local active=index and true or false
        c.sprites[s.top].frame:SetShown(visible and not active)
        c.sprites[s.paper].frame:SetShown(visible and not active)
        state.lastTrack,state.lastCel=active and "scrollCels" or "idle",index or 1
        if not active then
            state.sprite.frame:Hide()
            for _,sprite in ipairs(s.static) do sprite.frame:Hide() end
            return
        end
        local orig=c.bank[s.top]
        local l0,y0,r0,b0=unpack(orig.rect)
        local pg,u0,v0,u1,v1=unpack(orig.tiles[1])
        local du,dv=(u1-u0)/(r0-l0),(v1-v0)/(b0-y0)
        for i,box in ipairs(s.rects) do
            local l,y,r,b=unpack(box)
            scrollRect(s.static[i],c,w,h,pg,l,y,r,b,u0+(l-l0)*du,v0+(y-y0)*dv,u0+(r-l0)*du,v0+(b-y0)*dv)
        end
        local tile=bank.tiles.scroll.scrollCels[index]
        local pg,x,y,tw,th,l,top=unpack(tile)
        local r,b=l+tw,top+th
        local left,right=math.max(l,s.left),math.min(r,s.right)
        local ph=bank.heights[pg]
        scrollRect(state.sprite,c,w,h,pg,left,top,right,b,(x+left-l)/1024,y/ph,(x+right-l)/1024,(y+th)/ph)
    end




    local function easeChannel(x)
        x=math.min(1,math.max(0,x))
        return x*x*(3-2*x)
    end

    local function floatMaterial(m,t,wants)
        local elapsed=t-(m.fadeAt or t)
        local target=m.on and 1 or 0
        local opacity=(m.from or 0)+(target-(m.from or 0))*easeChannel(elapsed/(m.on and .333333 or .50))
        if wants~=m.on then
            if wants and opacity==0 then m.origin=t end
            m.from,m.fadeAt,m.on=opacity,t,wants
        end
        return "hold",math.floor((t-(m.origin or t))*24+1e-7)%24+1,opacity,(t-(m.origin or t))
    end

    local function bookMaterial(m,t,wants)
        local age=(t-(m.at or t))*24
        local pos=(m.pos or 0)+age*(m.dir or 1)
        if m.mode=="intro" and pos>=8 then
            m.mode,m.pos,m.at,m.dir="hold",pos,t,1
        elseif m.mode=="intro" and pos<=0 and m.dir==-1 then
            m.mode=nil
        elseif m.mode=="end" and pos>=12 and m.dir==1 then
            m.mode=nil
        elseif m.mode=="end" and pos<=0 and m.dir==-1 then
            pos=m.key-pos
            m.mode,m.pos,m.at,m.dir="hold",pos,t,1
        end
        if not m.mode then
            if not wants then return nil,1,0,0 end
            m.mode,m.pos,m.at,m.dir,m.due="intro",0,t,1,nil
            pos=0
        end
        if m.mode=="hold" then
            if wants then m.due=nil
            elseif not m.due then m.due=4*math.ceil((pos-1e-7)/4) end
            if m.due and pos>=m.due-1e-7 then
                m.key=m.due%48
                pos=math.max(0,pos-m.due)
                m.mode,m.pos,m.at,m.dir,m.due="end",pos,t,1,nil
                if pos>=12 then m.mode=nil;return nil,1,0,0 end
            else
                return "hold",math.floor(pos+1e-7)%48+1,1,pos/24
            end
        end
        local dir
        if m.mode=="intro" then dir=wants and 1 or -1 else dir=wants and -1 or 1 end
        if dir~=m.dir then m.pos,m.at,m.dir=pos,t,dir end
        if m.mode=="intro" then
            return "intro",1+math.min(7,math.max(0,math.floor(pos+1e-7))),easeChannel(pos/8),pos/24
        end
        return "end"..m.key,1+math.min(11,math.max(0,math.floor(pos+1e-7))),1-easeChannel(pos/12),(m.key+pos)/24
    end

    local function magneticShake(phase)
        local wave=2*math.pi*(phase%1)
        local gate=.27+.73*math.sin(wave*.5)^4
        return gate*(3.2*math.sin(7*wave)+1.15*math.sin(11*wave+.3)),
               gate*(1.55*math.sin(8*wave+.8)+.65*math.sin(5*wave))
    end
    local function drawMaterialTile(sprite,c,host,w,h,bank,tile,alpha,dx,dy)
        if not tile or alpha<=0 or not host.visible then
            if sprite.frame:IsShown() then sprite.frame:Hide() end
            return
        end
        local page,x,y,tw,th,l,top=unpack(tile)
        if sprite.page~=page or sprite.size~=c.size then
            sprite.texture:SetTexture(media..pageName(c.size,page))
            sprite.page,sprite.size=page,c.size
        end
        if sprite.tile~=tile or sprite.flip~=c.flip then
            local height=bank.heights[page];local u,v,r,b=x/1024,y/height,(x+tw)/1024,(y+th)/height
            sprite.texture:SetTexCoord(E.UV({u,v,u,b,r,v,r,b},c.flip))
            sprite.tile,sprite.flip=tile,c.flip
        end
        local px=((c.flip and c.size-l-tw or l)*w/c.size)+(c.flip and -dx or dx)*w/1268
        local py=-top*h/c.size+(host.lift or 0)-dy*h/1268
        if sprite.x~=px or sprite.y~=py then
            sprite.frame:SetPoint("TOPLEFT",c.root.host,"TOPLEFT",px,py)
            sprite.x,sprite.y=px,py
        end
        local sw,sh=tw*w/c.size,th*h/c.size
        if sprite.w~=sw or sprite.h~=sh then sprite.frame:SetSize(sw,sh);sprite.w,sprite.h=sw,sh end
        -- Channel materials are transparent overlays on their idle artwork.
        local level=host.level+1
        if sprite.level~=level then sprite.frame:SetFrameLevel(level);sprite.level=level end
        alpha=alpha*host.opacity
        if sprite.alpha~=alpha then sprite.frame:SetAlpha(alpha);sprite.alpha=alpha end
        if not sprite.frame:IsShown() then sprite.frame:Show() end
    end

    function renderer.materials(c,t,w,h)
        if not c.bannerSignals then return end
        local bank=bankData.tiers[c.size].materials
        for id,pieces in pairs(bankData.channelMaterials) do
            local state=c.bannerSignals.layers[id]
            local m=state.material
            local host=c.groups[id]
            local wants=c.animate and state.enabled and (state.sustained or (state.burstUntil or 0)>t or (state.testUntil or 0)>t) or false
            if wants or m.awake then
                local lane,index,gain,phase
                if id=="arcaneBody" then lane,index,gain,phase=bookMaterial(m,t,wants)
                else lane,index,gain,phase=floatMaterial(m,t,wants) end
                state.restart,state.returnIdle=nil,nil
                state.lastTrack,state.lastCel=lane or "idle",index
                for i,key in ipairs(pieces) do
                    local dx,dy=0,0
                    if id=="bannerFloaters" then
                        dx,dy=magneticShake(phase+(i==1 and 0 or .37))
                        dx,dy=dx*gain,dy*gain
                        if i==1 then host.shakeLX,host.shakeLY=dx,dy else host.shakeRX,host.shakeRY=dx,dy end
                    end
                    local sprite=m.sprites[i]
                    if lane and gain>0 and c.animate and host.visible then
                        if not sprite then sprite=makeSprite(c.root);m.sprites[i]=sprite end
                        local isArch=key=="archL" or key=="archR"
                        local owner=isArch and c.groups.artwork or host
                        local n=isArch and (math.floor(phase*24+1e-7)%48+1) or index
                        local track=isArch and "hold" or lane
                        local tile=bank.pieces[key][track][n]
                        drawMaterialTile(sprite,c,owner,w,h,bank,tile,key=="book" and 1 or (isArch and gain*host.opacity or gain),dx,dy)
                    elseif sprite and sprite.frame:IsShown() then sprite.frame:Hide() end
                end
                m.awake=wants or gain>0 or (id=="arcaneBody" and m.mode~=nil)
            end
        end
    end




    function renderer.draw(c,t,w,h)
        local controller=c.bannerSignals
        if not controller then return end
        local bank=bankData.tiers[c.size]
        for _,id in ipairs(bankData.ids) do
            local state=controller.layers[id]
            local layer=c.groups[id]
            if state.timing.material then state.sprite.frame:Hide()
            elseif state.timing.scroll then scrollDraw(state,c,t,w,h,bank)
            elseif layer.visible then
                local track,cel="idle",1
                if c.animate then track,cel=updatePose(state,t) end
                local tile=bank.tiles[id][track][cel]
                local sprite=state.sprite
                if sprite.page~=tile[1] or sprite.bank~=bank then
                    sprite.texture:SetTexture(media..pageName(c.size,tile[1]))
                    sprite.page=tile[1]
                end
                if sprite.bank~=bank or sprite.tile~=tile or sprite.flip~=c.flip then
                    local pageHeight=bank.heights[tile[1]]
                    local u,v=tile[2]/1024,tile[3]/pageHeight
                    local r,b=(tile[2]+tile[4])/1024,(tile[3]+tile[5])/pageHeight
                    sprite.texture:SetTexCoord(E.UV({u,v,u,b,r,v,r,b},c.flip))
                end
                if sprite.bank~=bank or sprite.tile~=tile or sprite.flip~=c.flip or sprite.w~=w or sprite.h~=h then
                    local x=c.flip and c.size-tile[6]-tile[4] or tile[6]
                    sprite.frame:SetPoint("TOPLEFT",c.root.host,"TOPLEFT",x*w/c.size,-tile[7]*h/c.size)
                    sprite.frame:SetSize(tile[4]*w/c.size,tile[5]*h/c.size)
                end
                sprite.bank,sprite.tile,sprite.flip,sprite.w,sprite.h=bank,tile,c.flip,w,h
                state.lastTrack,state.lastCel,state.lastBridged=track,cel,state.bridge~=nil
            end
        end
    end

    local function sync(controller,isActive,isBurst,key,clear,scope)
        local t=clock(controller.crest)
        for _,id in ipairs(bankData.ids) do
            local state=controller.layers[id]
            if clear then
                reset(state)
            elseif state.enabled and (scope~="aura" or state.listensAura) then
                local sustain=false
                for i,b in ipairs(state.bindings) do
                    local fired
                    if b.kind=="success" or b.kind=="pulse" then
                        if isBurst and isBurst(b) and not (E.StudioEarlierCastSuccess
                            and E.StudioEarlierCastSuccess(state.startSequence)) then
                            local prior=state.bursts[i]
                            fired=not prior or (b.kind=="success" and key and key~=prior.key) or (t-prior.time>.05 and (not key or key~=prior.key or b.kind=="pulse"))
                            if fired then state.bursts[i]={time=t,key=key} end
                        end
                    else
                        local on=isActive(b)
                        if b.state=="channel" then
                            sustain=sustain or on
                            local start=on and E.StudioChannelStart and E.StudioChannelStart(b.kind)
                            if start and state.startSequence~=start then
                                state.startSequence,state.restart,state.impact=start,true,nil
                                state.returnCast=b.kind=="cast" and start or nil
                                state.returnIdle=nil
                            end
                        else fired=on and not state.levels[i] end
                        state.levels[i]=on
                    end
                    if fired then
                        if b.state=="impact" then state.impact=true
                        else state.burstUntil=t+1.5 end
                    end
                end
                state.sustained=sustain
                local terminal=E.StudioCastTerminal and E.StudioCastTerminal(state.returnCast)
                if terminal then
                    state.returnCast=nil
                    state.returnIdle=terminal=="success" and not sustain and (state.burstUntil or 0)<=t
                end
            end
        end
    end

    local function updateRegistration(controller, active)
        active=active and #controller.bindings>0
        controller.animate=active
        if controller.registered~=active or controller.compiled~=controller.bindings then
            controller.registered,controller.compiled=active,controller.bindings
            E.SetArtworkSignalController(controller,active and controller.bindings or nil)
        end
    end

    local function warm(controller)
        local entry,c=controller.entry,controller.crest
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local bank=bankData.tiers[c.size]
        local paths,seen,key={},{},{tostring(c.size)}
        local prepare={}
        for _,part in ipairs(c.bank) do
            local visible=c.groups[part.group].visible and not part.bannerReplacement
            key[#key+1]=visible and "1" or "0"
            if visible then
                for _,tile in ipairs(part.tiles) do
                    local page=tile[1]
                    if not seen[page] then paths[#paths+1]=media..pageName(c.size,page);seen[page]=true end
                end
            end
        end
        for _,id in ipairs(bankData.ids) do
            local state=controller.layers[id]
            if state.timing.material then
                if state.enabled and #state.bindings>0 then
                    key[#key+1]=id..":channel"
                    for i in ipairs(bankData.channelMaterials[id]) do
                        if not state.material.sprites[i] then
                            prepare[#prepare+1]=function()
                                if not state.material.sprites[i] then
                                    local sprite=makeSprite(c.root)
                                    sprite.frame:Hide()
                                    state.material.sprites[i]=sprite
                                end
                            end
                        end
                    end
                    for _,page in ipairs(bank.materials.warm[id]) do
                        if not seen[page] then paths[#paths+1]=media..pageName(c.size,page);seen[page]=true end
                    end
                end
            elseif state.timing.scroll and state.enabled then
                local ch,hit=false,false
                for _,binding in ipairs(state.bindings) do
                    ch=ch or binding.state=="channel";hit=hit or binding.state=="impact"
                end
                local mask=(ch and 1 or 0)+(hit and 2 or 0)
                if mask>0 then
                    key[#key+1]="scroll:"..mask
                    for _,page in ipairs(bank.scrollWarm[mask]) do
                        if not seen[page] then paths[#paths+1]=media..pageName(c.size,page);seen[page]=true end
                    end
                end
            elseif state.enabled then
                local tracks={idle=true}
                for _,binding in ipairs(state.bindings) do
                    if binding.state=="channel" then
                        tracks.channelStart,tracks.channelHold,tracks.channelEnd,tracks.bridge,tracks.softReturn=true,true,true,true,true
                    else
                        tracks.impact,tracks.bridge,tracks.impactReturn=true,true,true
                    end
                end
                tracks.billowImpact=tracks.channelHold and tracks.impact
                for _,track in ipairs(bankData.trackOrder) do
                    if tracks[track] then
                        key[#key+1]=id..":"..track
                        for _,tile in ipairs(bank.tiles[id][track]) do
                            local page=tile[1]
                            if not seen[page] then
                                paths[#paths+1]=media..pageName(c.size,page)
                                seen[page]=true
                            end
                        end
                    end
                end
            end
        end
        if #paths>0 then E.QueueCrestWarmup(controller,"arcane-banners/"..table.concat(key,","),paths,function(i)
            if prepare[i] then prepare[i]() end
            return i<#prepare
        end)
        else E.ReleaseCrestWarmup(controller) end
    end

    local function installBridges()
        if bindingsInstalled then return end
        bindingsInstalled=true
        local existing=E.SyncRestorationSignals
        function E.SyncRestorationSignals(controller,...)
            if controllers[controller] then return sync(controller,...) end
            return existing(controller,...)
        end
        local previous=E.TestRestorationSegment
        function E.TestRestorationSegment(entry,id,binding)
            local c=entry.arcaneFloat
            local controller=c and c.bannerSignals
            local state=controller and controller.layers[id]
            if not state then return previous(entry,id,binding) end
            if InCombatLockdown() or not entry.preview or not c.animate or not state.enabled or not binding then return false end
            local kind=binding.kind
            if kind~="channel" and (kind~="impact" or state.timing.material) then return false end
            E.StopBoundTests()
            if kind=="impact" then state.testImpact=true
            else state.testUntil=clock(c)+2.5 end
            return true
        end
        local stop=E.StopArtworkTests
        function E.StopArtworkTests()
            if stop then stop() end
            for controller in pairs(controllers) do
                if controller.entry.preview then
                    for _,state in pairs(controller.layers) do
                        state.testUntil,state.testImpact=nil,nil
                        if state.testingImpact then
                            state.testingImpact=nil
                            state.cancelTestImpact=true
                        end
                    end
                end
            end
        end
    end

    function renderer.configure(entry,c,config)
        installBridges()
        local controller=c.bannerSignals
        if not controller then
            controller={frame=entry.frame,host=c.root.host,entry=entry,crest=c,layers={},bindings={}}
            controllers[controller]=true
            c.bannerSignals=controller
            for _,id in ipairs(bankData.ids) do
                local state={timing=bankData.layers[id],sprite=makeSprite(c.root),bindings={}}
                reset(state)
                controller.layers[id]=state
                if not state.timing.scroll and not state.timing.material then c.groups[id].frame=state.sprite.frame end
            end
        end
        local changed=false
        for _,info in ipairs(E.GetStudioLayers(config)) do
            local state=controller.layers[info.id]
            if state then
                local layer=c.groups[info.id]
                local frame=state.sprite.frame
                frame:SetFrameLevel(layer.level)
                frame:SetAlpha(layer.opacity)
                frame:SetShown(layer.visible)
                local parts={tostring(layer.visible)}
                local bindings={}
                if layer.visible then
                    for _,link in ipairs(info.bindings or {}) do
                        for _,mapping in ipairs(link.mappings) do
                            if mapping.state=="channel" or mapping.state=="impact" then
                                bindings[#bindings+1]={spell=link.spell,state=mapping.state,kind=mapping.kind,minStacks=mapping.minStacks,maxStacks=mapping.maxStacks}
                                parts[#parts+1]=mapping.state..":"..mapping.kind..":"..#link.spell..":"..link.spell..":"..(mapping.minStacks or "")..":"..(mapping.maxStacks or "")
                            end
                        end
                    end
                end
                local signature=table.concat(parts,"|")
                if state.signature~=signature then
                    reset(state)
                    state.signature,state.enabled,state.bindings=signature,layer.visible,bindings
                    state.listensAura=false
                    for _,b in ipairs(bindings) do
                        state.listensAura=state.listensAura or b.kind=="buff" or b.kind=="proc"
                    end
                    changed=true
                end
            end
        end
        if changed then
            local bindings={}
            for _,id in ipairs(bankData.ids) do
                for _,binding in ipairs(controller.layers[id].bindings) do bindings[#bindings+1]=binding end
            end
            controller.bindings=bindings
        end
    end

    function renderer.resume(c)
        local controller=c.bannerSignals
        if controller then
            updateRegistration(controller,true)
            warm(controller)
        end
    end

    function renderer.pause(c)
        local controller=c.bannerSignals
        if controller then
            updateRegistration(controller,false)
            for _,state in pairs(controller.layers) do reset(state) end
            if E.ReleaseCrestWarmup then E.ReleaseCrestWarmup(controller) end
        end
    end

    function renderer.hide(c)
        if not c.bannerSignals then return end
        for _,state in pairs(c.bannerSignals.layers) do
            state.sprite.frame:Hide()
            if state.material then for _,sprite in ipairs(state.material.sprites) do sprite.frame:Hide() end end
            if state.scroll and state.scroll.static then
                for _,sprite in ipairs(state.scroll.static) do sprite.frame:Hide() end
            end
        end
    end
    return renderer
end

bannerRenderer = createBannerRenderer(data.bannerMotion)

local function makeSeal(root)
    local seal = makeSprite(root)
    seal.texture:SetBlendMode("ADD")
    seal.spin = seal.texture:CreateAnimationGroup()
    seal.spin:SetLooping("REPEAT")
    seal.rotation = seal.spin:CreateAnimation("Rotation")
    seal.rotation:SetOrder(1)
    seal.rotation:SetDuration(data.seal.period)
    seal.rotation:SetSmoothing("NONE")
    seal.rotation:SetOrigin("CENTER",0,0)
    local overlay=seal.frame:CreateTexture(nil,"ARTWORK",nil,1)
    overlay:SetAllPoints(seal.frame)
    overlay:SetBlendMode("ADD")
    if overlay.SetBlockingLoadsRequested then overlay:SetBlockingLoadsRequested(false) end
    if overlay.SetSnapToPixelGrid then overlay:SetSnapToPixelGrid(false) end
    if overlay.SetTexelSnappingBias then overlay:SetTexelSnappingBias(0) end
    local spin=overlay:CreateAnimationGroup()
    spin:SetLooping("REPEAT")
    local rot=spin:CreateAnimation("Rotation")
    rot:SetOrder(1)
    rot:SetSmoothing("NONE")
    seal.channelSprite={texture=overlay,spin=spin,rotation=rot}
    seal.fillSprites={}
    for i=1,4 do
        local paint=seal.frame:CreateTexture(nil,"ARTWORK",nil,2)
        paint:SetBlendMode("ADD")
        paint:SetAlpha(0)
        if paint.SetBlockingLoadsRequested then paint:SetBlockingLoadsRequested(false) end
        if paint.SetSnapToPixelGrid then paint:SetSnapToPixelGrid(false) end
        if paint.SetTexelSnappingBias then paint:SetTexelSnappingBias(0) end
        local spin=paint:CreateAnimationGroup()
        spin:SetLooping("REPEAT")
        local rotation=spin:CreateAnimation("Rotation")
        rotation:SetOrder(1)
        rotation:SetSmoothing("NONE")
        seal.fillSprites[i]={texture=paint,spin=spin,rotation=rotation,fillTarget=0,fillAlpha=0}
    end
    seal.frame:HookScript("OnHide",function() clearSealFills(seal) end)
    seal.clock = {pivot={.5,.5}, period=data.seal.period, elapsed=0}
    seal.frame:Hide()
    return seal
end

local function updateSealSpin(c, seal)
    local settings, clock = seal.settings, seal.clock
    if settings.rotate and c.animate and c.started and seal.frame:IsVisible() then
        if not clock.startedAt then
            clock.startedAt = GetTime()
            if not seal.testRotation then
                seal.spin:Play(false, clock.elapsed)
                seal.channelSprite.spin:Play(false, clock.elapsed)
            end
            if not seal.testRotation then
                for _,sprite in ipairs(seal.fillSprites) do sprite.spin:Play(false,clock.elapsed) end
            end
        end
    else
        pauseSeal(seal)
    end
    if Desktop and (clock.startedAt or settings.angle~=0) then
        seal.texture.epicastDesktopRotation = {
            pivot=clock.pivot, period=clock.period, direction=clock.direction,
            startedAt=clock.startedAt,
            elapsed=(clock.startedAt and clock.elapsed or 0)+settings.angle*clock.period/(360*clock.direction),
        }
    else
        seal.texture.epicastDesktopRotation = nil
    end
    seal.channelSprite.texture.epicastDesktopRotation=seal.texture.epicastDesktopRotation
    if Desktop then
        local rotation=seal.texture.epicastDesktopRotation
        for _,sprite in ipairs(seal.fillSprites) do
            if rotation then
                local registered=sprite.desktopRotation or {}
                registered.pivot,registered.period=sprite.pivot,rotation.period
                registered.direction,registered.startedAt=rotation.direction,rotation.startedAt
                registered.elapsed=rotation.elapsed
                sprite.desktopRotation=registered
            end
            sprite.texture.epicastDesktopRotation=rotation and sprite.desktopRotation or nil
        end
    end
end



local function attachSeal(entry, c, seal, w, h, settings)
    local spec = data.seal
    local now=GetTime()
    local channel=settings.mappedChannel==true
    if seal.channel~=channel then
        seal.startWeight=sealWeight(seal,now)
        seal.fadeAt,seal.channel=now,channel
    end
    local period=settings.period/(channel and 2 or 1)
    seal.settings = settings
    local scroll = c.groups.scroll
    seal.bank = spec.idle.banks[tostring(c.size)]
    local l,t,r,b = unpack(seal.bank.rect)
    seal.mirror=E.GetCustomEffectFlip(c.flip)
    if seal.mirror then l,r=1-r,1-l end
    local x, y = unpack(spec.center)
    if c.flip then x=1268-x end
    x, y = x+settings.x, y-settings.y
    local direction = c.flip and -1 or 1
    if settings.reverse then direction=-direction end
    local clock = seal.clock
    local width = spec.width*settings.size/100
    local fullW,fullH = width*w/1268,width*h/1268
    local offsetX,offsetY = ((l+r)*.5-.5)*fullW,(.5-(t+b)*.5)*fullH
    if clock.direction ~= direction or clock.period ~= period or
        clock.offsetX ~= offsetX or clock.offsetY ~= offsetY then
        pauseSeal(seal)
        local phase = clock.elapsed/clock.period
        if clock.direction and clock.direction~=direction and seal.flip==c.flip then phase=(-phase)%1 end
        clock.direction, clock.period, clock.elapsed = direction, period, phase*period
        clock.offsetX,clock.offsetY = offsetX,offsetY
        seal.rotation:SetDuration(period)
        seal.channelSprite.rotation:SetDuration(period)
        seal.channelSprite.rotation:SetDegrees(-360*direction)
        seal.channelSprite.rotation:SetOrigin("CENTER",-offsetX,-offsetY)
        seal.rotation:SetDegrees(-360*direction)
        -- Atlas frames have a common tight crop. Spin around the original full-canvas center.
        seal.rotation:SetOrigin("CENTER",-offsetX,-offsetY)
    end
    clock.pivot = {(.5-l)/(r-l),(.5-t)/(b-t)}
    seal.flip=c.flip
    seal.frame:SetSize((r-l)*fullW, (b-t)*fullH)
    seal.testRotation = (entry.customEffectOwner or entry).crestTest and seal.texture.SetVertexOffset
    if not seal.testRotation then alignOverlayAngle(seal,(r-l)*fullW,(b-t)*fullH) end
    local bank=data.seal.stackBanks[c.size]
    for i,sprite in ipairs(seal.fillSprites) do
        local xl,yt,xr,yb=unpack(i==4 and bank.centerRect or bank[i-1].rect)
        if seal.mirror then xl,xr=1-xr,1-xl end
        local ww,hh=(xr-xl)*fullW,(yb-yt)*fullH
        local x,y=(xl-l)*fullW,-(yt-t)*fullH
        local centerX,centerY=((xl+xr)*.5-.5)*fullW,(.5-(yt+yb)*.5)*fullH
        if sprite.w~=ww or sprite.h~=hh or sprite.x~=x or sprite.y~=y then
            sprite.texture:ClearAllPoints()
            sprite.texture:SetPoint("TOPLEFT",seal.frame,"TOPLEFT",x,y)
            sprite.texture:SetSize(ww,hh)
            sprite.w,sprite.h,sprite.x,sprite.y=ww,hh,x,y
        end
        local px,py=(.5-xl)/(xr-xl),(.5-yt)/(yb-yt)
        if not sprite.pivot or sprite.pivot[1]~=px or sprite.pivot[2]~=py then
            sprite.pivot={px,py}
        end
        if sprite.period~=period or sprite.direction~=direction or
            sprite.centerX~=centerX or sprite.centerY~=centerY then
            sprite.rotation:SetDuration(period)
            sprite.rotation:SetDegrees(-360*direction)
            sprite.rotation:SetOrigin("CENTER",-centerX,-centerY)
            sprite.period,sprite.direction=period,direction
            sprite.centerX,sprite.centerY=centerX,centerY
        end
        if not seal.testRotation then alignOverlayAngle(seal,ww,hh,sprite) end
    end
    seal.frame:SetAlpha(settings.opacity/100)
    seal.wanted = settings.enabled and settings.opacity>0
    E.AnchorCustomEffect(entry,seal.frame,w,h,x*w/1268+offsetX,-y*h/1268+offsetY)
    seal.frame:SetFrameLevel(math.max(0,scroll.level+1+2*settings.depth))
end

local function resume(c)
    for _,seal in ipairs(c.seals) do
        seal.frame:SetShown(seal.wanted and c.root.host:IsVisible())
    end
    if c.animate and c.root.host:IsVisible() then
        c.started = c.started or GetTime()
        c.driver:Show()
        bannerRenderer.resume(c)
    else
        pause(c)
    end
    draw(c)
    for _,seal in ipairs(c.seals) do updateSealSpin(c,seal) end
end

local apply = E.ApplyStudioArtwork
function E.ApplyStudioArtwork(entry,config)
    local c = entry.arcaneFloat
    if c and config.art ~= "mageArcane" then
        pause(c)
        c.active = false
        bannerRenderer.hide(c)
        for _,sprite in ipairs(c.sprites) do sprite.frame:Hide() end
        for _,sprite in ipairs(c.preload) do sprite.frame:Hide() end
        for _,seal in ipairs(c.seals) do seal.frame:Hide() end
        c.root.texture:Show()
    end
    apply(entry,config)
    if config.art ~= "mageArcane" then return end
    local root = entry.mageReboot
    if not root or not root.enabled then return end
    local bank = data.banks[tostring(root.textureSize)]
    if not bank then return end
    if not c then
        c = {root=root,driver=CreateFrame("Frame",nil,root.host),elapsed=0,groups={},sprites={},
             preload={},shardPoses={{},{},{},{}}}
        entry.arcaneFloat = c
        c.driver:SetScript("OnUpdate",function() draw(c) end)
        for _,def in ipairs(definitions) do c.groups[def.id]={} end
        c.groups.foundation,c.groups.body = c.groups.artwork,c.groups.arcaneBody
        c.seals = {}
    end
    c.active,c.bank,c.size,c.flip,c.animate = true,bank,root.textureSize,config.flip,root.animate
    root.texture:Hide()
    root.host:SetAlpha(entry.alpha)
    for _,info in ipairs(E.GetStudioLayers(config)) do
        if info.kind=="artwork" then
            local layer = c.groups[info.id]
            local pending = entry.placementLayerID==info.id and entry.pendingPlacement
            layer.opacity = (pending and pending.trailOpacity or info.settings.opacity)/100
            layer.visible = info.settings.enabled~=false and layer.opacity>0
            layer.level = entry.frame:GetFrameLevel()+info.rank*2
            if info.id ~= "artwork" then
                layer.motion=layer.motion or {root=root,segment=layer}
                layer.motion.animate = c.animate
                entry.artworkLayers[info.id] = layer.motion
            end
        end
    end
    local w,h = root.host:GetWidth(),root.host:GetHeight()
    for i,part in ipairs(bank) do
        local sprite = c.sprites[i] or makeSprite(root)
        c.sprites[i] = sprite
        local l,t,r,b = unpack(part.rect)
        sprite.x = (c.flip and c.size-r or l)*w/c.size
        sprite.y = -t*h/c.size
        sprite.tile,sprite.lift,sprite.shift,sprite.page,sprite.glowOpacity=nil,nil,nil,nil,nil
        sprite.texture.epicastDesktopTextureBlend=nil
        sprite.frame:ClearAllPoints()
        sprite.frame:SetSize((r-l)*w/c.size,(b-t)*h/c.size)
        local layer=c.groups[part.group]
        sprite.frame:SetFrameLevel(layer.level)
        sprite.frame:SetAlpha(layer.opacity)
        sprite.frame:SetShown(layer.visible and not part.bannerReplacement)
    end
    bannerRenderer.configure(entry,c,config)
    E.RenderCustomEffectInstances(entry,"MAGE:arcane","arcaneSeal",function(target)
        local settings = E.GetCustomEffectSettings("MAGE:arcane","arcaneSeal")
        local seal = target.arcaneSeal
        if not settings or not settings.enabled then
            if seal then
                pauseSeal(seal)
                seal.wanted,seal.channel,seal.startWeight=false,false,0
                seal.frame:Hide()
            end
            return seal and seal.frame
        end
        if not seal then
            seal = makeSeal(root)
            target.arcaneSeal=seal
            if target==entry then c.seal=seal end
            c.seals[#c.seals+1]=seal
        end
        local wasWanted=seal.wanted
        attachSeal(target,c,seal,w,h,settings)
        if seal.wanted and not wasWanted then
            pauseSeal(seal)
            seal.clock.elapsed=0
            seal.idleStarted=GetTime()
        end
        seal.frame:SetShown(seal.wanted and c.root.host:IsVisible())
        if seal.frame:IsVisible() then drawSealIdle(c,seal,GetTime()-seal.idleStarted) end
        updateSealSpin(c,seal)
        return seal.frame
    end)
    warmSeal(entry,c)
    for i=#bank+1,#c.sprites do c.sprites[i].frame:Hide() end
    resume(c)
end

local stop,play = E.StopMageReboot,E.PlayMageReboot
function E.StopMageReboot(entry)
    if entry.arcaneFloat then
        for _,seal in ipairs(entry.arcaneFloat.seals) do seal.frame:Hide() end
        warmSeal(entry,nil)
        pause(entry.arcaneFloat)
    end
    stop(entry)
end
function E.PlayMageReboot(entry)
    play(entry)
    local c = entry.arcaneFloat
    if c and c.active and c.root.art=="mageArcane" and c.root.enabled then resume(c) end
end

-- Shared by the in-layer renderer, review movie and transition tests.
local _, E = ...
local T = {}
E.ArcaneCandleTimeline = T
local function ease(t)
    t = math.min(1, math.max(0, t))
    return t*t*(3-2*t)
end

function T.new(now, held, serial)
    return {born=now, changed=now, heat=0, velocity=0, target=held and 1 or 0,
        serial=serial or 0, channelStart=0, impacts={}}
end

-- Analytic critically damped response. Reversals carry the existing velocity.
local function temperature(state, now)
    local dt = math.max(0, now-state.changed)
    local delta = state.heat-state.target
    local rate = state.target==1 and 11 or 13
    local b = state.velocity+rate*delta
    local exp = math.exp(-rate*dt)
    return state.target+(delta+b*dt)*exp,(state.velocity-rate*b*dt)*exp
end

local function visibleHeat(state, now)
    local heat,velocity=temperature(state,now)
    if state.fromHeat then
        local t=(now-state.changed)/.125
        if t<1 then
            local mix=ease(t)
            local delta=heat-state.fromHeat
            return state.fromHeat+delta*mix, velocity*mix+delta*6*t*(1-t)/.125
        end
    end
    return heat,velocity
end

function T.update(state, now, held, serial, channelStart, lastCue)
    local target=held and 1 or 0
    channelStart=channelStart or 0
    if held and channelStart>state.channelStart then
        -- Restart the charge from the idle flame while retaining the wick's flicker phase.
        state.fromHeat=visibleHeat(state,now)
        state.heat,state.velocity,state.target,state.changed=0,0,1,now
        for i=#state.impacts,1,-1 do state.impacts[i]=nil end
        if lastCue=="channel" then state.serial=serial or state.serial end
    elseif target~=state.target then
        state.heat,state.velocity=visibleHeat(state,now)
        state.fromHeat=nil
        state.target,state.changed=target,now
    end
    state.channelStart=channelStart
    for i=#state.impacts,1,-1 do
        if now-state.impacts[i]>=1.5 then table.remove(state.impacts,i) end
    end
    if serial and serial~=state.serial then
        -- A host refresh can coalesce distinct successes into one serial increment of N.
        for _=state.serial+1,serial do state.impacts[#state.impacts+1]=now end
        state.serial=serial
    end
end

function T.sample(state, now)
    local age=math.max(0,now-state.born)
    local heat=visibleHeat(state,now)
    -- The burst departs from the exact frame on screen. Relight under the last smoke.
    -- Each live snuff has its own envelope. A second success during smoke can
    -- flare immediately without bringing back the wick for a single frame.
    local lit=ease(age/.42)
    for _,start in ipairs(state.impacts) do
        local t=now-start
        lit=lit*(1-ease(t/.18)+ease((t-.94)/.48))
    end
    return math.floor((age%2)*24+1e-7)%48, heat, lit
end

do
    local _, E = ...
    local crest,id="MAGE:arcane","arcaneCandle"
    E.DesktopCustomEffects=E.DesktopCustomEffects or {}
    local catalog=E.DesktopCustomEffects[crest] or {}
    E.DesktopCustomEffects[crest]=catalog
    table.insert(catalog,{id=id,name="ECX-ArcaneCandle",bindingMode="universal",libraryOnly=true,
        defaults={enabled=true,rotate=false,reverse=false,mirror=false,size=100,opacity=100,
            x=0,y=0,angle=0,period=32,depth=0}})
    local timeline=E.ArcaneCandleTimeline
    -- Active 768-square authored artwork. The y origin is the lit part of each wick.
    local wicks={{126.8,59.5,0},{640.8,45.5,13}}
    local corner={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function voice(parent)
        local texture=parent:CreateTexture(nil,"ARTWORK")
        texture:SetBlendMode("ADD")
        if texture.SetBlockingLoadsRequested then texture:SetBlockingLoadsRequested(true) end
        if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false);texture:SetTexelSnappingBias(0) end
        return {texture=texture}
    end
    local function paint(v,frame,track,cel,x,y,w,h,alpha,c,s)
        local tex=v.texture
        if alpha<.001 then tex:Hide();return end
        tex:Show()
        local bank=E.ArcaneCandleBanks[frame.tier]
        local path=bank[track]
        if v.path~=path then tex:SetTexture(media..path);v.path=path end
        if v.cel~=cel or v.mirror~=frame.textureFlip then
            local u,l=(cel%8)/8,math.floor(cel/8)/8
            local r=u+.125
            if frame.textureFlip then u,r=r,u end
            tex:SetTexCoord(u,r,l,l+.125)
            v.cel,v.mirror=cel,frame.textureFlip
        end
        tex:SetSize(w,h)
        tex:SetAlpha(alpha)
        local dy=.32*h
        tex:SetPoint("CENTER",frame,"CENTER",x-dy*s,y+dy*c)
        if tex.SetVertexOffset and (v.c~=c or v.s~=s or v.w~=w or v.h~=h) then
            for i,p in ipairs(corner) do
                local dx,yy=p[1]*w/2,p[2]*h/2
                tex:SetVertexOffset(i,c*dx-s*yy-dx,s*dx+c*yy-yy)
            end
            v.c,v.s,v.w,v.h=c,s,w,h
        end
    end
    local function draw(frame)
        local state=frame.candle
        if not state then return end
        local now=GetTime()
        local cel,heat,lit=timeline.sample(state,now)
        local group=frame.controller.groups.shoulderFloaters
        local lift=group.lift or 0
        local settings=frame.settings
        local a=-math.rad(settings.angle or 0)
        if settings.rotate then a=a+(now-state.born)*2*math.pi/(settings.period or 32)*(settings.reverse and 1 or -1) end
        local c,s=math.cos(a),math.sin(a)
        local base=frame.width*88/768*settings.size/100
        local width=base*(.68+.32*lit)*(1+.36*heat)
        local height=base*(.25+.75*lit)*(1+.62*heat)
        for i,wick in ipairs(wicks) do
            local v=frame.wicks[i]
            local dx=(wick[1]/768-.5)*frame.width
            local x=frame.flip and -dx or dx
            local y=(.5-wick[2]/768)*frame.height+lift
            local f=(cel+wick[3])%48
            paint(v.flame,frame,"flame",f,x,y,width,height,lit*(.78-.63*heat),c,s)
            paint(v.corona,frame,"corona",f,x,y,width,height,lit*heat,c,s)
            local used=0
            for _,start in ipairs(state.impacts) do
                local index=math.floor((now-start)*24)
                if index>=0 and index<36 then
                    used=used+1
                    if not v.bursts[used] then v.bursts[used]=voice(frame) end
                    paint(v.bursts[used],frame,"impact",index,x,y,base*1.32,base*1.32,1,c,s)
                end
            end
            for j=used+1,#v.bursts do v.bursts[j].texture:Hide() end
        end
        frame:SetAlpha(settings.opacity/100*(group.visible and group.opacity or 0))
    end
    local apply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        apply(entry,config)
        local controller=entry.arcaneFloat
        local function render(target)
            local frame=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (layer and layer.enabled and controller and controller.active and config.art=="mageArcane") then
                if frame then frame.candle=nil;frame:Hide() end
                return frame
            end
            local host=controller.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not frame then
                frame=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                target[id]=frame
                frame.wicks={}
                for i=1,#wicks do frame.wicks[i]={flame=voice(frame),corona=voice(frame),bursts={}} end
                frame:SetScript("OnUpdate",draw)
            end
            local now=GetTime()
            frame.candle=frame.candle or timeline.new(now,layer.universalChannel,layer.universalImpact)
            timeline.update(frame.candle,now,layer.universalChannel,layer.universalImpact,
                layer.mappedChannelStart,layer.mappedLastCue)
            frame.width,frame.height,frame.controller,frame.settings=w,h,controller,layer
            frame.flip=not not config.flip
            frame.textureFlip=frame.flip~=(layer.mirror==true)
            frame.tier=controller.size<=288 and "low" or "high"
            local record=frame.candleWarmup
            if not record then
                record={frame=frame}
                frame.candleWarmup=record
                frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
                entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
            end
            frame:SetSize(w,h)
            E.AnchorCustomEffect(target,frame,w,h,w*(.5+(frame.flip and -1 or 1)*layer.x/1268),h*(-.5+layer.y/1268))
            frame:SetFrameLevel(math.max(0,controller.groups.shoulderFloaters.level+2+2*layer.depth))
            frame:Show()
            local bank=E.ArcaneCandleBanks[frame.tier]
            E.QueueCrestWarmup(record,"candle/"..frame.tier,
                {media..bank.flame,media..bank.corona,media..bank.impact},function(i)
                    local wick=frame.wicks[i]
                    if not wick then return false end
                    for n=1,2 do
                        if not wick.bursts[n] then
                            wick.bursts[n]=voice(frame)
                            wick.bursts[n].texture:Hide()
                        end
                    end
                    return i<#frame.wicks
                end)
            draw(frame)
            return frame
        end
        if config.art=="mageArcane" and E.RenderCustomEffectInstances then
            E.RenderCustomEffectInstances(entry,crest,id,render)
        else
            render(entry)
            for _,slot in ipairs(entry.customEffectPools and entry.customEffectPools[id] or {}) do
                if slot.frame then slot.frame.candle=nil;slot.frame:Hide() end
            end
        end
    end
end


do
    local _, E = ...
    local crest,id="MAGE:arcane","arcaneShardEssence"
    E.DesktopCustomEffects=E.DesktopCustomEffects or {}
    local catalog=E.DesktopCustomEffects[crest] or {}
    E.DesktopCustomEffects[crest]=catalog
    table.insert(catalog,{id=id,name="ECX-ArcaneShardEssence",libraryOnly=true,bindingMode="persistent",
        bindingTracks={{id="channel",name="Channel"},{id="impact",name="Impact"}},
        defaultBindingTrack="channel",
        defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,rotate=false,
            reverse=false,mirror=false,period=32,depth=0}})

    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function sprites(frame,rank)
        local result={}
        for i=1,4 do
            local tex=frame:CreateTexture(nil,"ARTWORK",nil,rank+(i>2 and 1 or 0))
            tex:SetBlendMode(i>2 and "ADD" or "BLEND")
            if tex.SetBlockingLoadsRequested then tex:SetBlockingLoadsRequested(true) end
            if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
            if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
            result[i]={texture=tex}
        end
        return result
    end

    local function makeFrame(target,w,h)
        local frame=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
        frame:EnableMouse(false)
        frame.sprites=sprites(frame,2)
        frame.outgoing=sprites(frame,0)
        for _,part in ipairs(frame.outgoing) do part.texture:Hide() end
        return frame
    end

    local function finishBlend(frame)
        if frame.from then
            for _,part in ipairs(frame.outgoing) do part.texture:Hide() end
            frame.from=nil
        end
    end
    local function reset(frame)
        if frame then
            finishBlend(frame)
            frame.phase,frame.cel,frame.pending=nil,nil,nil
            frame:Hide()
        end
        return frame
    end

    -- Interpolate the registered centres and rotation of the two principal crystals.
    -- Brief handoffs reuse eight textures on this one instance. Ordinary playback draws four.
    local function paint(frame,parts,cel,other,mix,weight,angle)
        local bank=frame.bank
        local row=bank.rows[cel]
        local pose=E.ArcaneShardEssencePoses[cel]
        local match=other and E.ArcaneShardEssencePoses[other]
        local c,s=math.cos(angle),math.sin(angle)
        for i,sprite in ipairs(parts) do
            local page,x,y,w,h,ox,oy=unpack(row[i])
            local file=bank.pages[page]
            local tex=sprite.texture
            if sprite.path~=file[1] then
                tex:SetTexture(media..file[1])
                sprite.path=file[1]
            end
            local side=(i-1)%2
            local u,r=x/2048,(x+w)/2048
            if frame.mirror then u,r=r,u end
            tex:SetTexCoord(u,r,y/file[2],(y+h)/file[2])
            local dx=((side-1)*bank.w+ox+w*.5)*frame.pixelW
            local dy=(bank.h*.5-oy-h*.5)*frame.pixelH
            local turn=0
            if match then
                local j=side*3+1
                turn=(match[j+2]-pose[j+2])*mix
                local px,py=pose[j]*frame.masterW,pose[j+1]*frame.masterH
                local ax,ay=dx-px,dy-py
                local ct,st=math.cos(turn),math.sin(turn)
                dx=px+(match[j]-pose[j])*mix*frame.masterW+ax*ct-ay*st
                dy=py+(match[j+1]-pose[j+1])*mix*frame.masterH+ax*st+ay*ct
            end
            if frame.mirror then dx,turn=-dx,-turn end
            local width,tall=w*frame.pixelW,h*frame.pixelH
            tex:SetSize(width,tall)
            tex:SetPoint("CENTER",frame,"CENTER",dx*c-dy*s,dx*s+dy*c)
            local rotation=angle+turn
            if tex.SetVertexOffset and (rotation~=0 or sprite.tilted) then
                local ct,st=math.cos(rotation),math.sin(rotation)
                for j,p in ipairs(corners) do
                    local a,b=p[1]*width*.5,p[2]*tall*.5
                    tex:SetVertexOffset(j,ct*a-st*b-a,st*a+ct*b-b)
                end
                sprite.tilted=rotation~=0
            end
            -- Paired opaque silhouettes retain coverage while additive contributions sum to one.
            tex:SetAlpha(i>2 and weight or 1-(1-weight)^2)
            tex:Show()
        end
    end

    local bridge=.125
    local function index(frame,now)
        local elapsed=math.max(0,now-frame.started)
        local k=math.floor(elapsed*48+1e-8)
        if frame.phase=="idle" then return 1+k%288 end
        if frame.phase=="channel" then return k<48 and 289+k or 337+(k-48)%288 end
        if frame.phase=="end" then return 625+math.min(k,47) end
        return 673+math.min(k,95)
    end
    local function enter(frame,phase,now,offset,from)
        if not from then finishBlend(frame) end
        frame.phase,frame.started,frame.from,frame.blendStart=phase,now-(offset or 0),from,now
        frame.cel=nil
    end
    local function updatePhase(frame,now)
        local elapsed=now-frame.started
        if frame.phase=="impact" and elapsed>=2 then
            -- Impact frames follow the first two seconds of the idle pose, including the small chips.
            enter(frame,"idle",now,2+(elapsed-2),nil)
        elseif frame.phase=="end" and elapsed>=1 then
            enter(frame,"idle",now,elapsed-1,nil)
        end
        if frame.from and now-frame.blendStart>=bridge then finishBlend(frame) end
        if frame.from then return end
        if frame.pending then
            frame.pending=nil
            enter(frame,"impact",now,0,index(frame,now))
        elseif frame.phase~="impact" then
            if frame.demand and frame.phase~="channel" then
                local offset=frame.phase=="end" and math.max(0,1-(now-frame.started)) or 0
                enter(frame,"channel",now,offset,index(frame,now))
            elseif not frame.demand and frame.phase=="channel" then
                local offset=math.max(0,1-(now-frame.started))
                enter(frame,"end",now,offset,index(frame,now))
            end
        end
    end
    local function draw(frame)
        if not frame.phase then return end
        local now=GetTime()
        updatePhase(frame,now)
        local cel=index(frame,now)
        local layer=frame.settings
        local angle=-math.rad(layer.angle)
        if layer.rotate then angle=angle+(now-frame.born)*2*math.pi/layer.period*(layer.reverse and 1 or -1) end
        if frame.from then
            local t=math.min(1,(now-frame.blendStart)/bridge)
            local blend=t*t*(3-2*t)
            paint(frame,frame.outgoing,frame.from,cel,blend,1-blend,angle)
            paint(frame,frame.sprites,cel,frame.from,1-blend,blend,angle)
        elseif frame.cel~=cel or frame.angle~=angle or frame.blending then
            paint(frame,frame.sprites,cel,nil,0,1,angle)
        end
        frame.cel,frame.angle,frame.blending=cel,angle,frame.from~=nil
    end

    local function warm(entry,bank)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local record=entry.shardEssenceWarmup
        local enabled,channel,impact=false,false,false
        local state=entry.desktopCustom
        for _,driver in pairs(state and state.drivers or {}) do
            if driver.layer.effectID==id and driver.enabled then
                enabled=true
                for _,link in ipairs(driver.bindings) do
                    local track=link.track or "channel"
                    channel=channel or track=="channel"
                    impact=impact or track=="impact"
                end
            end
        end
        if not bank or not enabled then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.shardEssenceWarmup=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local key="shard-ecx/"..bank.w.."/"..tostring(channel).."/"..tostring(impact)
        if record.crestWarmupKey==key then return end
        local paths,seen={},{}
        local function pin(cel)
            for _,tile in ipairs(bank.rows[cel]) do
                local n=tile[1]
                if not seen[n] then paths[#paths+1]=media..bank.pages[n][1];seen[n]=true end
            end
        end
        pin(1)
        if channel then pin(289);pin(337);pin(625) end
        if impact then pin(673) end
        for i=1,288 do pin(i) end
        if channel then for i=289,672 do pin(i) end end
        if impact then for i=673,768 do pin(i) end end
        E.QueueCrestWarmup(record,key,paths)
    end

    local apply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        apply(entry,config)
        local controller=entry.arcaneFloat
        local active=config.art=="mageArcane" and controller and controller.active
        local bank=active and E.ArcaneShardEssenceBanks[controller.size]
        local function render(target)
            local frame=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (bank and layer and layer.enabled) then return reset(frame) end
            local host=controller.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not frame then
                frame=makeFrame(target,w,h)
                target[id]=frame
                frame:SetScript("OnUpdate",draw)
            end
            if target.preparingEffect then return reset(frame) end
            local now=GetTime()
            local serial=layer.mappedImpact or 0
            if not frame.phase then
                frame.phase,frame.started,frame.born="idle",now,now
                frame.serial,frame.channelStart=0,0
            end
            local channelStart=layer.mappedChannelStart or 0
            local restart=channelStart>frame.channelStart and layer.mappedChannel
            if restart and (serial<=frame.serial or layer.mappedLastCue=="channel") then
                frame.pending=nil
                enter(frame,"channel",now,0,index(frame,now))
            elseif serial>frame.serial then
                frame.pending=true
            end
            frame.channelStart=channelStart
            frame.serial,frame.demand=serial,layer.mappedChannel==true
            local mx=(config.flip and -1 or 1)
            frame.bank,frame.settings,frame.mirror=bank,layer,(mx==-1)~=(layer.mirror==true)
            frame.masterW=w/1268*layer.size/100
            frame.masterH=h/1268*layer.size/100
            frame.pixelW=frame.masterW*345/bank.w
            frame.pixelH=frame.masterH*287.5/bank.h
            frame:SetSize(w*690/1268*layer.size/100,h*287.5/1268*layer.size/100)
            E.AnchorCustomEffect(target,frame,w,h,w*(.5+mx*((624.09375+layer.x)/1268-.5)),
                h*(layer.y-161.802083333333)/1268)
            frame:SetAlpha(layer.opacity/100)
            frame:SetFrameLevel(math.max(0,controller.groups.shards.level+2+2*layer.depth))
            frame.cel=nil
            frame:Show()
            draw(frame)
            return frame
        end
        if E.RenderCustomEffectInstances then E.RenderCustomEffectInstances(entry,crest,id,render)
        else render(entry) end
        warm(entry,bank)
    end
end


-- Existing candles start Universal. Each added candle can opt into these mappings.
do
    local _,E=...
    for _,effect in ipairs(E.DesktopCustomEffects["MAGE:arcane"]) do
        if effect.id=="arcaneCandle" then
            effect.allowManualTracks=true
            effect.bindingTracks={{id="channel",name="Channel"},{id="impact",name="Impact"}}
            effect.defaultBindingTrack="channel"
            break
        end
    end
end


-- Registered underneath the Arcane runtime's existing local media path.
do
    local _, E = ...
    local crest, id = "MAGE:arcane", "kirinTorECX"
    E.DesktopCustomEffects = E.DesktopCustomEffects or {}
    local catalog = E.DesktopCustomEffects[crest] or {}
    E.DesktopCustomEffects[crest] = catalog
    table.insert(catalog, {id=id, name="ECX-KirinTor", libraryOnly=true, bindingMode="persistent",
        bindingTracks={{id="channel", name="Channel"}, {id="impact", name="Impact"}},
        defaultBindingTrack="channel",
        defaults={enabled=true, size=100, opacity=100, x=0, y=0, angle=0,
            rotate=false, reverse=false, mirror=false, period=32, depth=0}})

    local tracks = E.KirinTorECXTracks
    local irisX, irisY, master = 635, 192.45, 1268
    local tau, bridge = 2*math.pi, .125
    local corners = {{-1,1}, {-1,-1}, {1,1}, {1,-1}}

    local function sprites(frame, rank)
        local set = {}
        for i=1,2 do
            local tex = frame:CreateTexture(nil, "ARTWORK", nil, rank+i-1)
            if tex.SetBlockingLoadsRequested then tex:SetBlockingLoadsRequested(true) end
            if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
            if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
            tex:Hide()
            set[i] = {texture=tex}
        end
        return set
    end

    local function create(target,w,h)
        local frame = CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
        frame:EnableMouse(false)
        frame.current,frame.outgoing = sprites(frame,2),sprites(frame,0)
        return frame
    end

    local function hide(sprite)
        if sprite.visible then sprite.texture:Hide();sprite.visible=false end
    end

    local function reset(frame)
        if frame then
            frame.phase,frame.from,frame.serial = nil,nil,nil
            for _,s in ipairs(frame.outgoing) do hide(s) end
            for _,s in ipairs(frame.current) do hide(s) end
            frame:Hide()
        end
        return frame
    end

    -- The 389 native iris samples span exactly 8.1 s. The separate 5.9 s hover
    -- and 6.6 s emissive residual run continuously across each iris loop.
    local function pose(frame,now)
        local phase = frame.phase
        local elapsed = math.max(0,now-frame.startTime)
        if phase=="idle" then
            local row = tracks.idle
            local k = math.floor(elapsed%8.1*row[2]/8.1)
            return row[1]+k, 8.5*math.sin(tau*(elapsed+.4)/5.9),
                .5-.5*math.cos(tau*(elapsed+.8)/6.6)
        end
        local row = tracks[phase]
        local k = math.floor(elapsed*tracks.fps+1e-8)
        if phase=="hold" then k=k%row[2] else k=math.min(k,row[2]-1) end
        return row[1]+k,0,1
    end

    local function switch(frame,phase,now,offset,blend)
        if blend then
            frame.from,frame.fromHover,frame.fromGlow = pose(frame,now)
            frame.blendStart = now
        else
            frame.from = nil
        end
        frame.phase,frame.startTime = phase,now-(offset or 0)
    end

    local function advance(frame,now)
        local phase=frame.phase
        if phase=="idle" or phase=="hold" then return end
        local duration=tracks[phase][2]/tracks.fps
        local extra=now-frame.startTime-duration
        if extra>=-1e-8 then
            switch(frame,phase=="start" and "hold" or "idle",now,math.max(0,extra),false)
        end
    end

    local function steer(frame,now)
        local phase=frame.phase
        if phase=="impact" or phase=="channelImpact" then return end
        local age=math.max(0,now-frame.startTime)
        if frame.demand and (phase=="idle" or phase=="release") then
            local offset=phase=="release" and math.max(0,tracks.start[2]/tracks.fps-age) or 0
            switch(frame,"start",now,offset,true)
        elseif not frame.demand and (phase=="start" or phase=="hold") then
            local offset=phase=="start" and math.max(0,tracks.release[2]/tracks.fps-age) or 0
            switch(frame,"release",now,offset,true)
        end
    end

    local function paint(frame,set,cel,hover,glow,weight,angle)
        local row=frame.bank.rows[cel]
        local cos,sin=math.cos(angle),math.sin(angle)
        for i,sprite in ipairs(set) do
            local tile=row[i]
            if not tile or weight<=0 then
                hide(sprite)
            else
                local page,x,y,w,h,ox,oy,add=unpack(tile)
                local file=frame.bank.pages[page]
                local tex=sprite.texture
                local mode=add and "ADD" or "BLEND"
                if sprite.mode~=mode then tex:SetBlendMode(mode);sprite.mode=mode end
                if sprite.path~=file[1] then
                    tex:SetTexture(media..file[1])
                    sprite.path=file[1]
                end
                if sprite.tile~=tile or sprite.mirror~=frame.mirror then
                    local u,r=x/file[2],(x+w)/file[2]
                    if frame.mirror then u,r=r,u end
                    tex:SetTexCoord(u,r,y/file[3],(y+h)/file[3])
                    sprite.tile,sprite.mirror=tile,frame.mirror
                end
                local width,height=w*frame.pixelW,h*frame.pixelH
                local resized=sprite.w~=width or sprite.h~=height
                if resized then tex:SetSize(width,height);sprite.w,sprite.h=width,height end
                local dx=(ox+w*.5)*frame.pixelW-irisX*frame.masterW
                local dy=(irisY-hover)*frame.masterH-(oy+h*.5)*frame.pixelH
                if frame.mirror then dx=-dx end
                local px,py=dx*cos-dy*sin,dx*sin+dy*cos
                if sprite.x~=px or sprite.y~=py then
                    tex:SetPoint("CENTER",frame,"CENTER",px,py)
                    sprite.x,sprite.y=px,py
                end
                if tex.SetVertexOffset and (sprite.angle~=angle or resized) and (angle~=0 or sprite.angle and sprite.angle~=0) then
                    for j,corner in ipairs(corners) do
                        local a,b=corner[1]*width*.5,corner[2]*height*.5
                        tex:SetVertexOffset(j,cos*a-sin*b-a,sin*a+cos*b-b)
                    end
                end
                sprite.angle=angle
                local alpha=add and weight*glow or 1-(1-weight)^2
                if sprite.alpha~=alpha then tex:SetAlpha(alpha);sprite.alpha=alpha end
                if not sprite.visible then tex:Show();sprite.visible=true end
            end
        end
    end

    local function draw(frame)
        if not frame.phase then return end
        local now=GetTime()
        advance(frame,now)
        steer(frame,now)
        local angle=frame.angle
        if frame.spin~=0 then angle=angle+(now-frame.born)*frame.spin end
        local cel,hover,glow=pose(frame,now)
        local weight=1
        if frame.from then
            local t=math.min(1,(now-frame.blendStart)/bridge)
            weight=t*t*(3-2*t)
            if t>=1 then frame.from=nil end
        end
        if frame.from then
            paint(frame,frame.outgoing,frame.from,frame.fromHover,frame.fromGlow,1-weight,angle)
        else
            for _,s in ipairs(frame.outgoing) do hide(s) end
        end
        paint(frame,frame.current,cel,hover,glow,weight,angle)
    end

    local function release(entry)
        local record=entry.kirinTorECXWarmup
        if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
    end

    local function warm(entry,bank,size)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state=entry.desktopCustom
        if not bank or not state or not entry.frame:IsVisible() then release(entry);return end
        local enabled,channel,impact=0,false,false
        for _,driver in pairs(state.drivers) do
            if driver.enabled and driver.layer.effectID==id then
                enabled=enabled+1
                for _,link in ipairs(driver.bindings) do
                    local track=E.ResolveStudioBindingTrack(driver.layer,link)
                    channel=channel or track=="channel"
                    impact=impact or track=="impact"
                end
            end
        end
        if enabled==0 then release(entry);return end
        local key="kirinTorECX/"..size.."/"..enabled.."/"..tostring(channel).."/"..tostring(impact)
        local record=entry.kirinTorECXWarmup
        if not record then
            record={frame=entry.frame}
            entry.kirinTorECXWarmup=record
            entry.frame:HookScript("OnHide",function() release(entry) end)
        end
        if record.crestWarmupKey==key then return end
        local paths,seen={},{}
        local function pin(page)
            if not seen[page] then
                seen[page]=true
                paths[#paths+1]=media..bank.pages[page][1]
            end
        end
        local function opening(name)
            local first,count=unpack(tracks[name])
            for i=first,first+count-1 do for _,tile in ipairs(bank.rows[i]) do pin(tile[1]) end end
        end
        opening("idle")
        if channel then opening("start");opening("hold");opening("release") end
        if impact then opening("impact");opening("channelImpact") end
        for _,page in ipairs(bank.warm.idle) do pin(page) end
        if channel then for _,page in ipairs(bank.warm.hold) do pin(page) end end
        E.QueueCrestWarmup(record,key,paths,function(step)
            local keyID=state.ordered[step]
            local driver=keyID and state.drivers[keyID]
            if driver and driver.layer.effectID==id and E.PrepareCustomEffect then
                E.PrepareCustomEffect(entry,driver)
            end
            return step<#state.ordered
        end)
    end

    local apply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        apply(entry,config)
        local controller=entry.arcaneFloat
        local bank=config.art=="mageArcane" and controller and controller.active and E.KirinTorECXBanks[controller.size]
        local function render(target)
            local frame=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (bank and layer and layer.enabled) then return reset(frame) end
            local host=controller.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not frame then
                frame=create(target,w,h)
                target[id]=frame
                frame:SetScript("OnUpdate",draw)
            end
            if target.preparingEffect then return reset(frame) end
            local now=GetTime()
            if not frame.phase then
                frame.phase,frame.startTime,frame.born="idle",now,now
                frame.serial,frame.castReturn,frame.channelStart=0,0,0
            end
            local serial=layer.mappedImpact or 0
            local castReturn=layer.mappedCastReturn or 0
            local channelStart=layer.mappedChannelStart or 0
            local restart=channelStart>frame.channelStart and layer.mappedChannel
            if restart and (serial<=frame.serial or layer.mappedLastCue=="channel") then
                advance(frame,now)
                switch(frame,"start",now,0,true)
            elseif serial>frame.serial then
                advance(frame,now)
                local charged=frame.phase=="hold" or frame.phase=="start" or frame.phase=="release"
                switch(frame,charged and "channelImpact" or "impact",now,0,true)
            elseif castReturn>frame.castReturn and not layer.mappedChannel then
                advance(frame,now)
                if frame.phase=="start" or frame.phase=="hold" or frame.phase=="release" then
                    switch(frame,"idle",now,now-frame.born,true)
                end
            end
            frame.castReturn,frame.channelStart=castReturn,channelStart
            frame.serial,frame.demand=serial,layer.mappedChannel==true
            frame.bank,frame.mirror=bank,(config.flip==true)~=(layer.mirror==true)
            frame.masterW,frame.masterH=w/master*layer.size/100,h/master*layer.size/100
            frame.pixelW,frame.pixelH=frame.masterW*master/controller.size,frame.masterH*master/controller.size
            frame.angle=-math.rad(layer.angle)
            frame.spin=layer.rotate and (layer.reverse and 1 or -1)*tau/layer.period or 0
            local mx=config.flip and -1 or 1
            frame:SetSize(w*layer.size/100,h*layer.size/100)
            E.AnchorCustomEffect(target,frame,w,h,w*(.5+mx*((irisX+layer.x)/master-.5)),h*(layer.y-irisY)/master)
            frame:SetAlpha(layer.opacity/100)
            frame:SetFrameLevel(math.max(0,controller.groups.kirinTor.level+2+2*layer.depth))
            frame:Show()
            draw(frame)
            return frame
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,bank,controller and controller.size)
    end
end


-- Appended to ArcaneFloat.lua, which owns the installed media prefix.
do
    local crest,id="MAGE:arcane","arcanePrecastHands"
    local defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,depth=0,
        rotate=false,reverse=false,mirror=false,period=2,playStart=true,hold=true,playEnd=true}
    table.insert(E.DesktopCustomEffects[crest],{id=id,name="EC-ArcanePrecastHands",libraryOnly=true,
        defaults=defaults,previewStages={playStart=.5,hold=2,playEnd=16/48}})
    local tiers={768}
    local phases={"start","hold","ending"}
    local switches={"playStart","hold","playEnd"}
    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function tier(base,scale)
        for _,s in ipairs(tiers) do if s>=base*scale/100 then return s end end
        return tiers[#tiers]
    end
    local function stop(f)
        if f then f.playing,f.phase=nil,nil;f:Hide() end
        return f
    end
    local function draw(f)
        if not f.phase then return end
        local now=GetTime()
        local cel=math.max(0,math.floor((now-f.started)*48+1e-7))
        if f.phase=="start" and cel>=24 then
            f.started=f.started+.5
            f.phase=f.hold and "hold" or f.ending and "ending" or nil
            cel=cel-24
        end
        if not f.phase or (f.phase=="ending" and cel>=16) then
            f.phase=nil;f:Hide();return
        end
        if f.phase=="hold" then cel=24+(f.animate and cel%96 or 0)
        elseif f.phase=="ending" then cel=120+cel end
        local row=f.bank.rows[cel+1]
        local texture=f.texture
        if not row[1] then texture:Hide();return end
        local p,x,y,w,h,ox,oy=unpack(row)
        local page=f.bank.pages[p]
        if f.path~=page[1] then texture:SetTexture(media..page[1]);f.path=page[1] end
        local angle=f.angle+f.spin*(now-f.born)
        if row~=f.row or f.dirty or angle~=f.lastAngle then
            local a,b=x/page[2],(x+w)/page[2]
            if f.mirror then a,b=b,a end
            texture:SetTexCoord(a,b,y/page[3],(y+h)/page[3])
            local sw,sh=w*f.pixel,h*f.pixel
            texture:SetSize(sw,sh)
            local dx=(ox+w/2-f.tier/4)*f.pixel*(f.mirror and -1 or 1)
            local dy=(f.tier/4-oy-h/2)*f.pixel
            local c,s=math.cos(angle),math.sin(angle)
            texture:SetPoint("CENTER",f,"CENTER",dx*c-dy*s,dx*s+dy*c)
            if texture.SetVertexOffset and (angle~=0 or (f.lastAngle or 0)~=0) then
                for i,v in ipairs(corners) do
                    local xx,yy=v[1]*sw/2,v[2]*sh/2
                    texture:SetVertexOffset(i,c*xx-s*yy-xx,s*xx+c*yy-yy)
                end
            end
            f.row,f.lastAngle,f.dirty=row,angle,false
        end
        texture:Show()
    end

    local function warm(entry,base)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state,record=entry.desktopCustom,entry.arcaneHandsWarm
        if not base or not state or not entry.frame:IsVisible() then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        local baked=E.CustomEffectBakes and E.CustomEffectBakes[crest]
        local key,drivers,selected={}, {}, {}
        for _,keyID in ipairs(state.ordered) do
            local d=state.drivers[keyID]
            if d.enabled and d.layer.effectID==id then
                local cfg=baked and baked[d.layer.instanceID or keyID] or defaults
                local s=tier(base,cfg.size or defaults.size)
                local mask=0
                for i,k in ipairs(switches) do if cfg[k]~=false then mask=mask+2^(i-1) end end
                key[#key+1]=keyID.."/"..s.."/"..mask.."/"..#d.bindings
                drivers[#drivers+1]=d
                local used=selected[s] or {}
                selected[s]=used
                for i,k in ipairs(switches) do if cfg[k]~=false then used[i]=true end end
            end
        end
        if #drivers==0 then
            if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.arcaneHandsWarm=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local stamp=table.concat(key,"|")
        if record.crestWarmupKey==stamp and record.state==state then return end
        if record.state~=state and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
        record.state=state
        local paths,seen={},{}
        local function add(bank,p)
            local path=media..bank.pages[p][1]
            if not seen[path] then paths[#paths+1]=path;seen[path]=true end
        end
        for pass=1,2 do
            for _,s in ipairs(tiers) do
                local used=selected[s]
                if used then
                    local bank=E.ArcanePrecastHandsBanks[s]
                    for i,name in ipairs(phases) do
                        if used[i] then
                            local pages=bank.phases[name]
                            for j=1,(pass==1 and math.min(1,#pages) or #pages) do add(bank,pages[j]) end
                        end
                    end
                end
            end
        end
        E.QueueCrestWarmup(record,stamp,paths,function(step)
            if drivers[step] and E.PrepareCustomEffect then E.PrepareCustomEffect(entry,drivers[step]) end
            return step<#drivers
        end)
    end

    local baseApply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        baseApply(entry,config)
        local ctl=entry.arcaneFloat
        local base=config.art=="mageArcane" and ctl and ctl.active and ctl.size
        local function render(target)
            local f=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (base and layer) then return stop(f) end
            if not f and not layer.enabled and not target.preparingEffect then return end
            local host=ctl.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not f then
                f=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                f:EnableMouse(false)
                f.texture=f:CreateTexture(nil,"ARTWORK")
                f.texture:SetBlendMode("ADD")
                if f.texture.SetSnapToPixelGrid then f.texture:SetSnapToPixelGrid(false) end
                if f.texture.SetTexelSnappingBias then f.texture:SetTexelSnappingBias(0) end
                f:SetScript("OnUpdate",draw)
                target[id]=f
            end
            if target.preparingEffect then return stop(f) end
            local now=GetTime()
            local active=layer.enabled
            local opening,hold,ending=layer.playStart~=false,layer.hold~=false,layer.playEnd~=false
            if active and (not f.playing or f.opening~=opening or f.hold~=hold or f.ending~=ending) then
                f.phase=opening and "start" or hold and "hold" or ending and "ending" or nil
                f.started,f.born=now,now
            elseif not active and f.playing then
                if f.phase and f.phase~="ending" and ending then f.phase,f.started="ending",now
                elseif not ending then f.phase=nil end
            end
            f.playing,f.opening,f.hold,f.ending=active,opening,hold,ending
            if not f.phase then f:Hide();return f end
            f.tier=tier(base,layer.size)
            f.bank=E.ArcanePrecastHandsBanks[f.tier]
            f.pixel=w*layer.size/(100*f.tier)
            f.animate=config.animate~=false
            f.angle=-math.rad(layer.angle)
            f.spin=layer.rotate and f.animate and (layer.reverse and 1 or -1)*2*math.pi/layer.period or 0
            f.mirror=(config.flip==true)~=(layer.mirror==true)
            f.dirty=true
            f:SetSize(w*layer.size/200,w*layer.size/200)
            E.AnchorCustomEffect(target,f,w,h,w*(.5+(config.flip and -1 or 1)*layer.x/1268),-h*.5+w*layer.y/1268)
            f:SetFrameLevel(math.max(0,ctl.groups.kirinTor.level+3+2*layer.depth))
            f:SetAlpha(layer.opacity/100)
            f:Show();draw(f)
            return f
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,base)
    end
end

-- Appended to ArcaneFloat.lua, which owns the installed media prefix.
do
    local crest,id="MAGE:arcane","nightborneStar"
    local defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,depth=0,
        rotate=false,reverse=false,mirror=false,period=2,playStart=true,hold=true,playEnd=true}
    table.insert(E.DesktopCustomEffects[crest],{id=id,name="EC-NightborneStar",libraryOnly=true,
        bindingTracks={{id="channel",name="Channel"}},defaultBindingTrack="channel",
        defaults=defaults,previewStages={playStart=.5,hold=1,playEnd=.5}})
    local tiers={768}
    local phases={"start","hold","ending"}
    local switches={"playStart","hold","playEnd"}
    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function tier(base,scale)
        for _,s in ipairs(tiers) do if s>=base*scale/100 then return s end end
        return tiers[#tiers]
    end
    local function stop(f)
        if f then f.playing,f.phase=nil,nil;f:Hide() end
        return f
    end
    local function draw(f)
        if not f.phase then return end
        local now=GetTime()
        local cel=math.max(0,math.floor((now-f.started)*48+1e-7))
        if f.phase=="start" and cel>=24 then
            f.started=f.started+.5
            f.phase=f.hold and "hold" or f.ending and "ending" or nil
            cel=cel-24
        end
        if not f.phase or (f.phase=="ending" and cel>=24) then
            f.phase=nil;f:Hide();return
        end
        if f.phase=="hold" then cel=24+(f.animate and cel%48 or 0)
        elseif f.phase=="ending" then cel=72+cel end
        local row=f.bank.rows[cel+1]
        local texture=f.texture
        if not row[1] then texture:Hide();return end
        local p,x,y,w,h,ox,oy=unpack(row)
        local page=f.bank.pages[p]
        if f.path~=page[1] then texture:SetTexture(media..page[1]);f.path=page[1] end
        local angle=f.angle+f.spin*(now-f.born)
        if row~=f.row or f.dirty or angle~=f.lastAngle then
            local a,b=x/page[2],(x+w)/page[2]
            if f.mirror then a,b=b,a end
            texture:SetTexCoord(a,b,y/page[3],(y+h)/page[3])
            local sw,sh=w*f.pixel,h*f.pixel
            texture:SetSize(sw,sh)
            local dx=(ox+w/2-f.tier/4)*f.pixel*(f.mirror and -1 or 1)
            local dy=(f.tier/4-oy-h/2)*f.pixel
            local c,s=math.cos(angle),math.sin(angle)
            texture:SetPoint("CENTER",f,"CENTER",dx*c-dy*s,dx*s+dy*c)
            if texture.SetVertexOffset and (angle~=0 or (f.lastAngle or 0)~=0) then
                for i,v in ipairs(corners) do
                    local xx,yy=v[1]*sw/2,v[2]*sh/2
                    texture:SetVertexOffset(i,c*xx-s*yy-xx,s*xx+c*yy-yy)
                end
            end
            f.row,f.lastAngle,f.dirty=row,angle,false
        end
        texture:Show()
    end

    local function warm(entry,base)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state,record=entry.desktopCustom,entry.nightborneStarWarm
        if not base or not state or not entry.frame:IsVisible() then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        local baked=E.CustomEffectBakes and E.CustomEffectBakes[crest]
        local key,drivers,selected={}, {}, {}
        for _,keyID in ipairs(state.ordered) do
            local d=state.drivers[keyID]
            if d.enabled and d.layer.effectID==id then
                local cfg=baked and baked[d.layer.instanceID or keyID] or defaults
                local s=tier(base,cfg.size or defaults.size)
                local mask=0
                for i,k in ipairs(switches) do if cfg[k]~=false then mask=mask+2^(i-1) end end
                key[#key+1]=keyID.."/"..s.."/"..mask.."/"..#d.bindings
                drivers[#drivers+1]=d
                local used=selected[s] or {}
                selected[s]=used
                for i,k in ipairs(switches) do if cfg[k]~=false then used[i]=true end end
            end
        end
        if #drivers==0 then
            if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.nightborneStarWarm=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local stamp=table.concat(key,"|")
        if record.crestWarmupKey==stamp and record.state==state then return end
        if record.state~=state and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
        record.state=state
        local paths,seen={},{}
        local function add(bank,p)
            local path=media..bank.pages[p][1]
            if not seen[path] then paths[#paths+1]=path;seen[path]=true end
        end
        for pass=1,2 do
            for _,s in ipairs(tiers) do
                local used=selected[s]
                if used then
                    local bank=E.NightborneStarBanks[s]
                    for i,name in ipairs(phases) do
                        if used[i] then
                            local pages=bank.phases[name]
                            for j=1,(pass==1 and math.min(1,#pages) or #pages) do add(bank,pages[j]) end
                        end
                    end
                end
            end
        end
        E.QueueCrestWarmup(record,stamp,paths,function(step)
            if drivers[step] and E.PrepareCustomEffect then E.PrepareCustomEffect(entry,drivers[step]) end
            return step<#drivers
        end)
    end

    local baseApply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        baseApply(entry,config)
        local ctl=entry.arcaneFloat
        local base=config.art=="mageArcane" and ctl and ctl.active and ctl.size
        local function render(target)
            local f=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (base and layer) then return stop(f) end
            if not f and not layer.enabled and not target.preparingEffect then return end
            local host=ctl.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not f then
                f=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                f:EnableMouse(false)
                f.texture=f:CreateTexture(nil,"ARTWORK")
                f.texture:SetBlendMode("ADD")
                if f.texture.SetSnapToPixelGrid then f.texture:SetSnapToPixelGrid(false) end
                if f.texture.SetTexelSnappingBias then f.texture:SetTexelSnappingBias(0) end
                f:SetScript("OnUpdate",draw)
                target[id]=f
            end
            if target.preparingEffect then return stop(f) end
            local now=GetTime()
            local active=layer.enabled
            local opening,hold,ending=layer.playStart~=false,layer.hold~=false,layer.playEnd~=false
            if active and (not f.playing or f.opening~=opening or f.hold~=hold or f.ending~=ending) then
                f.phase=opening and "start" or hold and "hold" or ending and "ending" or nil
                f.started,f.born=now,now
            elseif not active and f.playing then
                if f.phase and f.phase~="ending" and ending then f.phase,f.started="ending",now
                elseif not ending then f.phase=nil end
            end
            f.playing,f.opening,f.hold,f.ending=active,opening,hold,ending
            if not f.phase then f:Hide();return f end
            f.tier=tier(base,layer.size)
            f.bank=E.NightborneStarBanks[f.tier]
            f.pixel=w*layer.size/(100*f.tier)
            f.animate=config.animate~=false
            f.angle=-math.rad(layer.angle)
            f.spin=layer.rotate and f.animate and (layer.reverse and 1 or -1)*2*math.pi/layer.period or 0
            f.mirror=(config.flip==true)~=(layer.mirror==true)
            f.dirty=true
            f:SetSize(w*layer.size/200,w*layer.size/200)
            E.AnchorCustomEffect(target,f,w,h,w*(.5+(config.flip and -1 or 1)*layer.x/1268),-h*.5+w*layer.y/1268)
            f:SetFrameLevel(math.max(0,ctl.groups.kirinTor.level+3+2*layer.depth))
            f:SetAlpha(layer.opacity/100)
            f:Show();draw(f)
            return f
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,base)
    end
end

-- Appended to ArcaneFloat.lua, which owns the installed media prefix.
do
    local crest,id="MAGE:arcane","arcaneImpact1"
    local seconds=64/48
    local defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,depth=0,
        rotate=false,reverse=false,mirror=false,period=seconds}
    table.insert(E.DesktopCustomEffects[crest],{id=id,name="EC-ArcaneImpact1",libraryOnly=true,
        bindingTracks={{id="impact",name="Impact"}},defaultBindingTrack="impact",
        defaults=defaults,previewSeconds=seconds})
    local tiers={768}
    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function tier(base,scale)
        for _,s in ipairs(tiers) do if s>=base*scale/100 then return s end end
        return tiers[#tiers]
    end
    local function stop(f)
        if f then f.playing,f.started=nil,nil;f:Hide() end
        return f
    end
    local function draw(f)
        if not f.started then return end
        local now=GetTime()
        local cel=math.max(0,math.floor((now-f.started)*48+1e-7))
        if cel>=64 then f.started=nil;f:Hide();return end
        local row=f.bank.rows[cel+1]
        local texture=f.texture
        if not row[1] then texture:Hide();return end
        local p,x,y,w,h,ox,oy=unpack(row)
        local page=f.bank.pages[p]
        if f.path~=page[1] then texture:SetTexture(media..page[1]);f.path=page[1] end
        local angle=f.angle+f.spin*(now-f.born)
        if row~=f.row or f.dirty or angle~=f.lastAngle then
            local a,b=x/page[2],(x+w)/page[2]
            if f.mirror then a,b=b,a end
            texture:SetTexCoord(a,b,y/page[3],(y+h)/page[3])
            local sw,sh=w*f.pixel,h*f.pixel
            texture:SetSize(sw,sh)
            local dx=(ox+w/2-f.tier/4)*f.pixel*(f.mirror and -1 or 1)
            local dy=(f.tier/4-oy-h/2)*f.pixel
            local c,s=math.cos(angle),math.sin(angle)
            texture:SetPoint("CENTER",f,"CENTER",dx*c-dy*s,dx*s+dy*c)
            if texture.SetVertexOffset and (angle~=0 or (f.lastAngle or 0)~=0) then
                for i,v in ipairs(corners) do
                    local xx,yy=v[1]*sw/2,v[2]*sh/2
                    texture:SetVertexOffset(i,c*xx-s*yy-xx,s*xx+c*yy-yy)
                end
            end
            f.row,f.lastAngle,f.dirty=row,angle,false
        end
        texture:Show()
    end

    local function warm(entry,base)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state,record=entry.desktopCustom,entry.arcaneImpact1Warm
        if not base or not state or not entry.frame:IsVisible() then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        local baked=E.CustomEffectBakes and E.CustomEffectBakes[crest]
        local key,drivers,selected={}, {}, {}
        for _,keyID in ipairs(state.ordered) do
            local d=state.drivers[keyID]
            if d.enabled and d.layer.effectID==id then
                local cfg=baked and baked[d.layer.instanceID or keyID] or defaults
                local s=tier(base,cfg.size or defaults.size)
                key[#key+1]=keyID.."/"..s.."/"..#d.bindings
                drivers[#drivers+1]=d
                selected[s]=true
            end
        end
        if #drivers==0 then
            if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.arcaneImpact1Warm=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local stamp=table.concat(key,"|")
        if record.crestWarmupKey==stamp and record.state==state then return end
        if record.state~=state and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
        record.state=state
        local paths,seen={},{}
        local function add(bank,p)
            local path=media..bank.pages[p][1]
            if not seen[path] then paths[#paths+1]=path;seen[path]=true end
        end
        for pass=1,2 do
            for _,s in ipairs(tiers) do
                if selected[s] then
                    local bank=E.ArcaneImpact1Banks[s]
                    local pages=bank.phases.impact
                    for j=1,(pass==1 and math.min(1,#pages) or #pages) do add(bank,pages[j]) end
                end
            end
        end
        E.QueueCrestWarmup(record,stamp,paths,function(step)
            if drivers[step] and E.PrepareCustomEffect then E.PrepareCustomEffect(entry,drivers[step]) end
            return step<#drivers
        end)
    end

    local baseApply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        baseApply(entry,config)
        local ctl=entry.arcaneFloat
        local base=config.art=="mageArcane" and ctl and ctl.active and ctl.size
        local function render(target)
            local f=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (base and layer) then return stop(f) end
            if not f and not layer.enabled and not target.preparingEffect then return end
            local host=ctl.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not f then
                f=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                f:EnableMouse(false)
                f.texture=f:CreateTexture(nil,"ARTWORK")
                f.texture:SetBlendMode("ADD")
                if f.texture.SetSnapToPixelGrid then f.texture:SetSnapToPixelGrid(false) end
                if f.texture.SetTexelSnappingBias then f.texture:SetTexelSnappingBias(0) end
                f:SetScript("OnUpdate",draw)
                target[id]=f
            end
            if target.preparingEffect then return stop(f) end
            local now=GetTime()
            if not layer.enabled then return stop(f) end
            if not f.playing then
                f.started,f.born=now,now
                f.playing=true
            end
            if not f.started then return f end
            f.tier=tier(base,layer.size)
            f.bank=E.ArcaneImpact1Banks[f.tier]
            f.pixel=w*layer.size/(100*f.tier)
            f.animate=config.animate~=false
            f.angle=-math.rad(layer.angle)
            f.spin=layer.rotate and f.animate and (layer.reverse and 1 or -1)*2*math.pi/layer.period or 0
            f.mirror=(config.flip==true)~=(layer.mirror==true)
            f.dirty=true
            f:SetSize(w*layer.size/200,w*layer.size/200)
            E.AnchorCustomEffect(target,f,w,h,w*(.5+(config.flip and -1 or 1)*layer.x/1268),-h*.5+w*layer.y/1268)
            f:SetFrameLevel(math.max(0,ctl.groups.kirinTor.level+3+2*layer.depth))
            f:SetAlpha(layer.opacity/100)
            f:Show();draw(f)
            return f
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,base)
    end
end

-- Appended to ArcaneFloat.lua, which owns the installed media prefix.
do
    local crest,id="MAGE:arcane","arcaneIdleAura"
    local seconds=8
    local defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,depth=0,
        rotate=false,reverse=false,mirror=false,period=seconds}
    table.insert(E.DesktopCustomEffects[crest],{id=id,name="EC-ArcaneIdleAura",libraryOnly=true,
        bindingTracks={{id="idle",name="Idle"}},defaultBindingTrack="idle",
        defaults=defaults})
    local tiers={768}
    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function tier(base,scale)
        for _,s in ipairs(tiers) do if s>=base*scale/100 then return s end end
        return tiers[#tiers]
    end
    local function stop(f)
        if f then f.started=nil;f:Hide() end
        return f
    end
    local function draw(f)
        if not f.started then return end
        local now=GetTime()
        local cel=f.animate and math.max(0,math.floor((now-f.started)*48+1e-7))%384 or 0
        local row=f.bank.rows[cel+1]
        local texture=f.texture
        if not row[1] then texture:Hide();return end
        local p,x,y,w,h,ox,oy=unpack(row)
        local page=f.bank.pages[p]
        local previous
        if f.path ~= page[1] then
            if f.spare then
                -- Keep the old cel and its UVs visible until the new page is resident.
                local spare = f.spare
                if f.pendingPage ~= page[1] then
                    if f.pendingPage and not spare:IsObjectLoaded() then return end
                    spare:SetTexture(media..page[1])
                    f.pendingPage = page[1]
                end
                if not spare:IsObjectLoaded() then return end
                previous, texture = texture, spare
                f.texture, f.spare = texture, previous
                f.pendingPage, f.dirty = nil, true
            else
                texture:SetTexture(media..page[1])
            end
            f.path = page[1]
        end
        local angle=f.angle+f.spin*(now-f.started)
        if row~=f.row or f.dirty or angle~=f.lastAngle then
            local a,b=x/page[2],(x+w)/page[2]
            if f.mirror then a,b=b,a end
            texture:SetTexCoord(a,b,y/page[3],(y+h)/page[3])
            local sw,sh=w*f.pixel,h*f.pixel
            texture:SetSize(sw,sh)
            local dx=(ox+w/2-f.tier/4)*f.pixel*(f.mirror and -1 or 1)
            local dy=(f.tier/4-oy-h/2)*f.pixel
            local c,s=math.cos(angle),math.sin(angle)
            texture:SetPoint("CENTER",f,"CENTER",dx*c-dy*s,dx*s+dy*c)
            if texture.SetVertexOffset and (angle~=0 or (f.lastAngle or 0)~=0) then
                for i,v in ipairs(corners) do
                    local xx,yy=v[1]*sw/2,v[2]*sh/2
                    texture:SetVertexOffset(i,c*xx-s*yy-xx,s*xx+c*yy-yy)
                end
            end
            f.row,f.lastAngle,f.dirty=row,angle,false
        end
        texture:Show()
        if previous then texture:SetAlpha(1);previous:SetAlpha(0) end
    end

    local function warm(entry,base)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state,record=entry.desktopCustom,entry.arcaneIdleAuraWarm
        if not base or not state or not entry.frame:IsVisible() then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        local baked=E.CustomEffectBakes and E.CustomEffectBakes[crest]
        local key,drivers,selected={}, {}, {}
        for _,keyID in ipairs(state.ordered) do
            local d=state.drivers[keyID]
            if d.enabled and d.layer.effectID==id then
                local cfg=baked and baked[d.layer.instanceID or keyID] or defaults
                local s=tier(base,cfg.size or defaults.size)
                key[#key+1]=keyID.."/"..s.."/"..#d.bindings
                drivers[#drivers+1]=d
                selected[s]=true
            end
        end
        if #drivers==0 then
            if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.arcaneIdleAuraWarm=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local stamp=table.concat(key,"|")
        if record.crestWarmupKey==stamp and record.state==state then return end
        if record.state~=state and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
        record.state=state
        local paths,seen={},{}
        local function add(bank,p)
            local path=media..bank.pages[p][1]
            if not seen[path] then paths[#paths+1]=path;seen[path]=true end
        end
        for pass=1,2 do
            for _,s in ipairs(tiers) do
                if selected[s] then
                    local bank=E.ArcaneIdleAuraBanks[s]
                    local pages=bank.phases.idle
                    for j=1,(pass==1 and math.min(1,#pages) or #pages) do add(bank,pages[j]) end
                end
            end
        end
        E.QueueCrestWarmup(record,stamp,paths,function(step)
            if drivers[step] and E.PrepareCustomEffect then E.PrepareCustomEffect(entry,drivers[step]) end
            return step<#drivers
        end)
    end

    local baseApply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        baseApply(entry,config)
        local ctl=entry.arcaneFloat
        local base=config.art=="mageArcane" and ctl and ctl.active and ctl.size
        local function render(target)
            local f=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (base and layer) then return stop(f) end
            if not f and not layer.enabled and not target.preparingEffect then return end
            local host=ctl.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not f then
                f=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                f:EnableMouse(false)
                local function createPaint()
                    local paint=f:CreateTexture(nil,"ARTWORK")
                    paint:SetBlendMode("ADD")
                    if paint.SetSnapToPixelGrid then paint:SetSnapToPixelGrid(false) end
                    if paint.SetTexelSnappingBias then paint:SetTexelSnappingBias(0) end
                    return paint
                end
                f.texture=createPaint()
                if (target.customEffectOwner or target).crestTest and f.texture.IsObjectLoaded then
                    f.spare=createPaint()
                    if f.spare.SetBlockingLoadsRequested then f.spare:SetBlockingLoadsRequested(false) end
                    if f.texture.SetBlockingLoadsRequested then f.texture:SetBlockingLoadsRequested(false) end
                    f.spare:SetAlpha(0)
                end
                f:SetScript("OnUpdate",draw)
                target[id]=f
            end
            if target.preparingEffect then return stop(f) end
            local now=GetTime()
            if not layer.enabled then return stop(f) end
            if not f.started then f.started=now end
            f.tier=tier(base,layer.size)
            f.bank=E.ArcaneIdleAuraBanks[f.tier]
            f.pixel=w*layer.size/(100*f.tier)
            f.animate=config.animate~=false
            f.angle=-math.rad(layer.angle)
            f.spin=layer.rotate and f.animate and (layer.reverse and 1 or -1)*2*math.pi/layer.period or 0
            f.mirror=(config.flip==true)~=(layer.mirror==true)
            f.dirty=true
            f:SetSize(w*layer.size/200,w*layer.size/200)
            E.AnchorCustomEffect(target,f,w,h,w*(.5+(config.flip and -1 or 1)*layer.x/1268),-h*.5+w*layer.y/1268)
            f:SetFrameLevel(math.max(0,ctl.groups.kirinTor.level+3+2*layer.depth))
            f:SetAlpha(layer.opacity/100)
            f:Show();draw(f)
            return f
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,base)
    end
end

-- Appended to ArcaneFloat.lua, which owns the installed media prefix.
do
    local crest,id="MAGE:arcane","stateArcaneHands"
    local defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,depth=0,
        rotate=false,reverse=false,mirror=false,period=1,playStart=true,hold=true,playEnd=true}
    table.insert(E.DesktopCustomEffects[crest],{id=id,name="EC-StateArcaneHands",libraryOnly=true,
        bindingTracks={{id="channel",name="Channel"}},defaultBindingTrack="channel",
        defaults=defaults,previewStages={playStart=.5,hold=1,playEnd=.5}})
    local tiers={768}
    local phases={"start","hold","ending"}
    local switches={"playStart","hold","playEnd"}
    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function tier(base,scale)
        for _,s in ipairs(tiers) do if s>=base*scale/100 then return s end end
        return tiers[#tiers]
    end
    local function stop(f)
        if f then f.playing,f.phase,f.carryCel=nil,nil,nil;f:Hide() end
        return f
    end
    local function paint(f,slot,cel,now,alpha)
        local row=f.bank.rows[cel+1]
        local texture=slot.texture
        texture:SetAlpha(alpha)
        if not row[1] then texture:Hide();return end
        local p,x,y,w,h,ox,oy=unpack(row)
        local page=f.bank.pages[p]
        if slot.path~=page[1] then texture:SetTexture(media..page[1]);slot.path=page[1] end
        local angle=f.angle+f.spin*(now-f.born)
        if row~=slot.row or slot.dirty or angle~=slot.lastAngle then
            local a,b=x/page[2],(x+w)/page[2]
            if f.mirror then a,b=b,a end
            texture:SetTexCoord(a,b,y/page[3],(y+h)/page[3])
            local sw,sh=w*f.pixel,h*f.pixel
            texture:SetSize(sw,sh)
            local dx=(ox+w/2-f.tier/4)*f.pixel*(f.mirror and -1 or 1)
            local dy=(f.tier/4-oy-h/2)*f.pixel
            local c,s=math.cos(angle),math.sin(angle)
            texture:SetPoint("CENTER",f,"CENTER",dx*c-dy*s,dx*s+dy*c)
            if texture.SetVertexOffset and (angle~=0 or (slot.lastAngle or 0)~=0) then
                for i,v in ipairs(corners) do
                    local xx,yy=v[1]*sw/2,v[2]*sh/2
                    texture:SetVertexOffset(i,c*xx-s*yy-xx,s*xx+c*yy-yy)
                end
            end
            slot.row,slot.lastAngle,slot.dirty=row,angle,false
        end
        texture:Show()
    end

    local function draw(f)
        if not f.phase then return end
        local now=GetTime()
        local age=math.max(0,now-f.started)
        local cel=math.floor(age*48+1e-7)
        if f.phase=="start" and cel>=24 then
            f.started=f.started+.5
            f.phase=f.hold and "hold" or f.ending and "ending" or nil
            age=math.max(0,now-f.started)
            cel=math.floor(age*48+1e-7)
        end
        if not f.phase or (f.phase=="ending" and cel>=24) then
            f.phase,f.carryCel=nil,nil
            f:Hide()
            return
        end
        local alpha=1
        if f.phase=="hold" then
            cel=24+(f.animate and cel%48 or 0)
        elseif f.phase=="ending" then
            if f.carryCel then
                -- Bridge an arbitrary release pose into the authored particle tail.
                local mix=math.min(1,age*8)
                mix=mix*mix*(3-2*mix)
                if mix<1 then
                    local outgoing=f.carryCel
                    if f.carryHold and f.animate then outgoing=24+(outgoing-24+cel)%48 end
                    paint(f,f.carry,outgoing,now,1-mix)
                else
                    f.carryCel=nil
                end
                alpha=mix
            end
            alpha=alpha*(f.tailGain or 1)
            cel=72+cel
        end
        if not f.carryCel then f.carry.texture:Hide() end
        f.visibleCel=cel
        paint(f,f.main,cel,now,alpha)
    end

    local function warm(entry,base)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state,record=entry.desktopCustom,entry.stateArcaneHandsWarm
        if not base or not state or not entry.frame:IsVisible() then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        local baked=E.CustomEffectBakes and E.CustomEffectBakes[crest]
        local key,drivers,selected={}, {}, {}
        for _,keyID in ipairs(state.ordered) do
            local d=state.drivers[keyID]
            if d.enabled and d.layer.effectID==id then
                local cfg=baked and baked[d.layer.instanceID or keyID] or defaults
                local s=tier(base,cfg.size or defaults.size)
                local mask=0
                for i,k in ipairs(switches) do if cfg[k]~=false then mask=mask+2^(i-1) end end
                key[#key+1]=keyID.."/"..s.."/"..mask.."/"..#d.bindings
                drivers[#drivers+1]=d
                local used=selected[s] or {}
                selected[s]=used
                for i,k in ipairs(switches) do if cfg[k]~=false then used[i]=true end end
            end
        end
        if #drivers==0 then
            if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.stateArcaneHandsWarm=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local stamp=table.concat(key,"|")
        if record.crestWarmupKey==stamp and record.state==state then return end
        if record.state~=state and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
        record.state=state
        local paths,seen={},{}
        local function add(bank,p)
            local path=media..bank.pages[p][1]
            if not seen[path] then paths[#paths+1]=path;seen[path]=true end
        end
        for pass=1,2 do
            for _,s in ipairs(tiers) do
                local used=selected[s]
                if used then
                    local bank=E.StateArcaneHandsBanks[s]
                    for i,name in ipairs(phases) do
                        if used[i] then
                            local pages=bank.phases[name]
                            for j=1,(pass==1 and math.min(1,#pages) or #pages) do add(bank,pages[j]) end
                        end
                    end
                end
            end
        end
        E.QueueCrestWarmup(record,stamp,paths,function(step)
            if drivers[step] and E.PrepareCustomEffect then E.PrepareCustomEffect(entry,drivers[step]) end
            return step<#drivers
        end)
    end

    local baseApply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        baseApply(entry,config)
        local ctl=entry.arcaneFloat
        local base=config.art=="mageArcane" and ctl and ctl.active and ctl.size
        local function render(target)
            local f=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (base and layer) then return stop(f) end
            if not f and not layer.enabled and not target.preparingEffect then return end
            local host=ctl.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not f then
                f=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                f:EnableMouse(false)
                local function surface()
                    local tex=f:CreateTexture(nil,"ARTWORK")
                    tex:SetBlendMode("ADD")
                    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
                    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
                    tex:Hide()
                    return {texture=tex}
                end
                f.main,f.carry=surface(),surface()
                f.texture=f.main.texture
                f:SetScript("OnUpdate",draw)
                target[id]=f
            end
            if target.preparingEffect then return stop(f) end
            local now=GetTime()
            local active=layer.enabled
            local opening,hold,ending=layer.playStart~=false,layer.hold~=false,layer.playEnd~=false
            if active and (not f.playing or f.opening~=opening or f.hold~=hold or f.ending~=ending) then
                f.phase=opening and "start" or hold and "hold" or ending and "ending" or nil
                f.started,f.born=now,now
                f.carryCel,f.tailGain=nil,1
            elseif not active and f.playing then
                if f.phase and f.phase~="ending" and ending then
                    draw(f)
                    if f.phase then
                        f.carryHold=f.phase=="hold"
                        f.carryCel=f.visibleCel
                        if f.carryHold and f.visibleCel==24 then f.carryCel=nil end
                        f.tailGain=f.phase=="start" and math.min(1,f.visibleCel/20) or 1
                        f.phase,f.started="ending",now
                    end
                elseif not ending then f.phase=nil end
            end
            f.playing,f.opening,f.hold,f.ending=active,opening,hold,ending
            if not f.phase then f:Hide();return f end
            f.tier=tier(base,layer.size)
            f.bank=E.StateArcaneHandsBanks[f.tier]
            f.pixel=w*layer.size/(100*f.tier)
            f.animate=config.animate~=false
            f.angle=-math.rad(layer.angle)
            f.spin=layer.rotate and f.animate and (layer.reverse and 1 or -1)*2*math.pi/layer.period or 0
            f.mirror=(config.flip==true)~=(layer.mirror==true)
            f.main.dirty,f.carry.dirty=true,true
            f:SetSize(w*layer.size/200,w*layer.size/200)
            E.AnchorCustomEffect(target,f,w,h,w*(.5+(config.flip and -1 or 1)*layer.x/1268),-h*.5+w*layer.y/1268)
            f:SetFrameLevel(math.max(0,ctl.groups.kirinTor.level+3+2*layer.depth))
            f:SetAlpha(layer.opacity/100)
            f:Show();draw(f)
            return f
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,base)
    end
end

-- Appended to ArcaneFloat.lua, which owns the installed media prefix.
do
    local crest,id="MAGE:arcane","azurebladeCleave"
    local seconds=1
    local defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,depth=0,
        rotate=false,reverse=false,mirror=false,period=seconds}
    table.insert(E.DesktopCustomEffects[crest],{id=id,name="EC-AzurebladeCleave",libraryOnly=true,
        bindingTracks={{id="impact",name="Impact"}},defaultBindingTrack="impact",
        defaults=defaults,previewSeconds=seconds})
    local tiers={768}
    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function tier(base,scale)
        for _,s in ipairs(tiers) do if s>=base*scale/100 then return s end end
        return tiers[#tiers]
    end
    local function stop(f)
        if f then f.playing,f.started=nil,nil;f:Hide() end
        return f
    end
    local function draw(f)
        if not f.started then return end
        local now=GetTime()
        local cel=math.max(0,math.floor((now-f.started)*48+1e-7))
        if cel>=48 then f.started=nil;f:Hide();return end
        local row=f.bank.rows[cel+1]
        local texture=f.texture
        if not row[1] then texture:Hide();return end
        local p,x,y,w,h,ox,oy=unpack(row)
        local page=f.bank.pages[p]
        if f.path~=page[1] then texture:SetTexture(media..page[1]);f.path=page[1] end
        local angle=f.angle+f.spin*(now-f.born)
        if row~=f.row or f.dirty or angle~=f.lastAngle then
            local a,b=x/page[2],(x+w)/page[2]
            if f.mirror then a,b=b,a end
            texture:SetTexCoord(a,b,y/page[3],(y+h)/page[3])
            local sw,sh=w*f.pixel,h*f.pixel
            texture:SetSize(sw,sh)
            local dx=(ox+w/2-f.tier/4)*f.pixel*(f.mirror and -1 or 1)
            local dy=(f.tier/4-oy-h/2)*f.pixel
            local c,s=math.cos(angle),math.sin(angle)
            texture:SetPoint("CENTER",f,"CENTER",dx*c-dy*s,dx*s+dy*c)
            if texture.SetVertexOffset and (angle~=0 or (f.lastAngle or 0)~=0) then
                for i,v in ipairs(corners) do
                    local xx,yy=v[1]*sw/2,v[2]*sh/2
                    texture:SetVertexOffset(i,c*xx-s*yy-xx,s*xx+c*yy-yy)
                end
            end
            f.row,f.lastAngle,f.dirty=row,angle,false
        end
        texture:Show()
    end

    local function warm(entry,base)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state,record=entry.desktopCustom,entry.azurebladeCleaveWarm
        if not base or not state or not entry.frame:IsVisible() then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        local baked=E.CustomEffectBakes and E.CustomEffectBakes[crest]
        local key,drivers,selected={}, {}, {}
        for _,keyID in ipairs(state.ordered) do
            local d=state.drivers[keyID]
            if d.enabled and d.layer.effectID==id then
                local cfg=baked and baked[d.layer.instanceID or keyID] or defaults
                local s=tier(base,cfg.size or defaults.size)
                key[#key+1]=keyID.."/"..s.."/"..#d.bindings
                drivers[#drivers+1]=d
                selected[s]=true
            end
        end
        if #drivers==0 then
            if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.azurebladeCleaveWarm=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local stamp=table.concat(key,"|")
        if record.crestWarmupKey==stamp and record.state==state then return end
        if record.state~=state and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
        record.state=state
        local paths,seen={},{}
        local function add(bank,p)
            local path=media..bank.pages[p][1]
            if not seen[path] then paths[#paths+1]=path;seen[path]=true end
        end
        for pass=1,2 do
            for _,s in ipairs(tiers) do
                if selected[s] then
                    local bank=E.AzurebladeCleaveBanks[s]
                    local pages=bank.phases.impact
                    for j=1,(pass==1 and math.min(1,#pages) or #pages) do add(bank,pages[j]) end
                end
            end
        end
        E.QueueCrestWarmup(record,stamp,paths,function(step)
            if drivers[step] and E.PrepareCustomEffect then E.PrepareCustomEffect(entry,drivers[step]) end
            return step<#drivers
        end)
    end

    local baseApply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        baseApply(entry,config)
        local ctl=entry.arcaneFloat
        local base=config.art=="mageArcane" and ctl and ctl.active and ctl.size
        local function render(target)
            local f=target[id]
            local layer=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (base and layer) then return stop(f) end
            if not f and not layer.enabled and not target.preparingEffect then return end
            local host=ctl.root.host
            local w,h=host:GetWidth(),host:GetHeight()
            if not f then
                f=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                f:EnableMouse(false)
                f.texture=f:CreateTexture(nil,"ARTWORK")
                f.texture:SetBlendMode("ADD")
                if f.texture.SetSnapToPixelGrid then f.texture:SetSnapToPixelGrid(false) end
                if f.texture.SetTexelSnappingBias then f.texture:SetTexelSnappingBias(0) end
                f:SetScript("OnUpdate",draw)
                target[id]=f
            end
            if target.preparingEffect then return stop(f) end
            local now=GetTime()
            if not layer.enabled then return stop(f) end
            if not f.playing then
                f.started,f.born=now,now
                f.playing=true
            end
            if not f.started then return f end
            f.tier=tier(base,layer.size)
            f.bank=E.AzurebladeCleaveBanks[f.tier]
            f.pixel=w*layer.size/(100*f.tier)
            f.animate=config.animate~=false
            f.angle=-math.rad(layer.angle)
            f.spin=layer.rotate and f.animate and (layer.reverse and 1 or -1)*2*math.pi/layer.period or 0
            f.mirror=(config.flip==true)~=(layer.mirror==true)
            f.dirty=true
            f:SetSize(w*layer.size/200,w*layer.size/200)
            E.AnchorCustomEffect(target,f,w,h,w*(.5+(config.flip and -1 or 1)*layer.x/1268),-h*.5+w*layer.y/1268)
            f:SetFrameLevel(math.max(0,ctl.groups.kirinTor.level+3+2*layer.depth))
            f:SetAlpha(layer.opacity/100)
            f:Show();draw(f)
            return f
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,base)
    end
end

-- Appended to ArcaneFloat.lua, which owns the installed media prefix.
do
    local crest,id="MAGE:arcane","arcaneRitual"
    local fps=48
    local phaseNames={"start","hold","ending","impact"}
    local phaseLength={start=72,hold=96,ending=39,impact=60}
    local phaseStart={start=0,hold=72,ending=168,impact=207}
    local defaults={enabled=true,size=100,opacity=100,x=0,y=0,angle=0,depth=0,
        rotate=false,reverse=false,mirror=false,period=2,playStart=true,hold=true,playEnd=true}
    table.insert(E.DesktopCustomEffects[crest],{id=id,name="EC-ArcaneRitual",libraryOnly=true,
        bindingTracks={{id="channel",name="Channel"},{id="impact",name="Impact"}},defaultBindingTrack="channel",
        defaults=defaults})
    local tiers={768}
    local corners={{-1,1},{-1,-1},{1,1},{1,-1}}
    local function sizeBank(size,scale)
        for _,n in ipairs(tiers) do if n>=size*scale/100 then return n end end
        return tiers[#tiers]
    end

    local function smooth(t)
        t=math.min(1,math.max(0,t))
        return t*t*(3-2*t)
    end

    local function makePainter(f)
        local function texture()
            local t=f:CreateTexture(nil,"ARTWORK")
            t:SetBlendMode("ADD")
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
            if t.SetBlockingLoadsRequested then t:SetBlockingLoadsRequested(false) end
            t:Hide()
            return t
        end
        local t=texture()
        return {texture=t,spare=t.IsObjectLoaded and texture() or nil}
    end

    local function stop(f)
        if f then
            f.phase,f.playing,f.fromPhase=nil,nil,nil
            f.main.texture:Hide()
            f.tail.texture:Hide()
            f:Hide()
        end
        return f
    end

    local function drawRow(f,slot,index,gain,angle)
        local row=f.bank.rows[index]
        local tex=slot.texture
        if gain<=0 or not row[1] then tex:Hide();return end
        if slot.alpha~=gain then tex:SetAlpha(gain);slot.alpha=gain end
        local p,x,y,w,h,ox,oy=unpack(row)
        local page=f.bank.pages[p]
        local path=page[1]
        if slot.path~=path then
            local spare=slot.spare
            if spare then
                if slot.pending~=path then
                    if slot.pending and not spare:IsObjectLoaded() then return end
                    spare:SetTexture(media..path)
                    slot.pending=path
                end
                if not spare:IsObjectLoaded() then return end
                local old=tex
                tex=spare
                tex:SetAlpha(gain)
                slot.texture,slot.spare,slot.pending,slot.row=tex,old,nil,nil
                old:Hide()
            else
                tex:SetTexture(media..path)
            end
            slot.path=path
        end
        if slot.row~=row or slot.angle~=angle or slot.pixel~=f.pixel or slot.mirror~=f.mirror then
            local l,r=x/page[2],(x+w)/page[2]
            if f.mirror then l,r=r,l end
            tex:SetTexCoord(l,r,y/page[3],(y+h)/page[3])
            local sw,sh=w*f.pixel,h*f.pixel
            tex:SetSize(sw,sh)
            local dx=(ox+w/2-f.tier/4)*f.pixel*(f.mirror and -1 or 1)
            local dy=(f.tier/4-oy-h/2)*f.pixel
            local c,s=math.cos(angle),math.sin(angle)
            tex:SetPoint("CENTER",f,"CENTER",dx*c-dy*s,dx*s+dy*c)
            if tex.SetVertexOffset and (angle~=0 or (slot.angle or 0)~=0 or slot.row==nil) then
                for i,v in ipairs(corners) do
                    local xx,yy=v[1]*sw/2,v[2]*sh/2
                    tex:SetVertexOffset(i,c*xx-s*yy-xx,s*xx+c*yy-yy)
                end
            end
            slot.row,slot.angle,slot.pixel,slot.mirror=row,angle,f.pixel,f.mirror
        end
        if not tex:IsShown() then tex:Show() end
    end

    local function cel(phase,t)
        local step=math.max(0,math.floor(t*fps+1e-7))
        local count=phaseLength[phase]
        local sampled=phase=="hold" and step%count or math.min(step,count-1)
        return phaseStart[phase]+sampled+1
    end

    local function finish(f)
        f.phase,f.fromPhase=nil,nil
        f.main.texture:Hide()
        f.tail.texture:Hide()
        f:Hide()
    end

    local function draw(f)
        if not f.phase then return end
        local now=GetTime()
        local age=math.max(0,now-f.started)
        if f.phase=="start" and age>=phaseLength.start/fps then
            f.started=f.started+phaseLength.start/fps
            age=now-f.started
            f.phase=f.hold and "hold" or f.ending and "ending" or nil
        end
        local phase=f.phase
        if not phase or (phase~="hold" and age>=phaseLength[phase]/fps) then finish(f);return end
        local angle=f.angle+f.spin*(now-f.born)
        local position=f.animate and age or 0
        if phase=="ending" and f.fromPhase=="start" then
            -- A short interrupted opening releases from the actual visible cel.
            drawRow(f,f.main,cel("start",f.fromAge),1-smooth(age/.22),angle)
            if age>=.22 then finish(f) end
            return
        end
        local gain=1
        if phase=="ending" and f.fromPhase=="hold" then
            gain=smooth(age/.14)
            if gain<1 then
                drawRow(f,f.tail,cel("hold",f.fromAge+(f.animate and age or 0)),1-gain,angle)
            else
                f.fromPhase=nil
                f.tail.texture:Hide()
            end
        end
        drawRow(f,f.main,cel(phase,position),gain,angle)
    end

    local function phasesFor(driver,cfg)
        local channel,impact=#driver.bindings==0,false
        for _,binding in ipairs(driver.bindings) do
            local track=E.ResolveStudioBindingTrack(driver.layer,binding)
            channel=channel or track=="channel"
            impact=impact or track=="impact"
        end
        return {start=channel and cfg.playStart~=false,hold=channel and cfg.hold~=false,
                ending=channel and cfg.playEnd~=false,impact=impact}
    end

    E.ArcaneRitualNeededPhases=phasesFor

    local function warm(entry,base)
        if not E.QueueCrestWarmup or entry.preview or entry.libraryPreview then return end
        local state,record=entry.desktopCustom,entry.arcaneRitualWarm
        if not base or not state or not entry.frame:IsVisible() then
            if record then E.ReleaseCrestWarmup(record) end
            return
        end
        local bakes=E.CustomEffectBakes and E.CustomEffectBakes[crest]
        local key,drivers,selected={},{},{}
        for _,keyID in ipairs(state.ordered) do
            local d=state.drivers[keyID]
            if d.enabled and d.layer.effectID==id then
                local cfg=bakes and bakes[d.layer.instanceID or keyID] or defaults
                local size=sizeBank(base,cfg.size or defaults.size)
                local use=phasesFor(d,cfg)
                local bag=selected[size] or {}
                local signature=0
                for i,phase in ipairs(phaseNames) do
                    if use[phase] then signature=signature+2^(i-1);bag[phase]=true end
                end
                selected[size]=bag
                key[#key+1]=keyID.."/"..size.."/"..signature
                drivers[#drivers+1]=d
            end
        end
        if #drivers==0 then
            if record and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
            return
        end
        if not record then
            record={frame=entry.frame}
            entry.arcaneRitualWarm=record
            entry.frame:HookScript("OnHide",function() E.ReleaseCrestWarmup(record) end)
        end
        local stamp=table.concat(key,"|")
        if record.crestWarmupKey==stamp and record.state==state then return end
        if record.state~=state and record.crestWarmupKey then E.ReleaseCrestWarmup(record) end
        record.state=state
        local paths,seen={},{}
        for pass=1,2 do
            for _,size in ipairs(tiers) do
                local use=selected[size]
                local bank=E.ArcaneRitualBanks[size]
                if use then
                    for _,phase in ipairs(phaseNames) do
                        if use[phase] then
                            local pages=bank.phases[phase]
                            for i=1,(pass==1 and math.min(1,#pages) or #pages) do
                                local path=media..bank.pages[pages[i]][1]
                                if not seen[path] then paths[#paths+1]=path;seen[path]=true end
                            end
                        end
                    end
                end
            end
        end
        E.QueueCrestWarmup(record,stamp,paths,function(step)
            if drivers[step] and E.PrepareCustomEffect then E.PrepareCustomEffect(entry,drivers[step]) end
            return step<#drivers
        end)
    end

    local priorApply=E.ApplyStudioArtwork
    function E.ApplyStudioArtwork(entry,config)
        priorApply(entry,config)
        local c=entry.arcaneFloat
        local base=config.art=="mageArcane" and c and c.active and c.size
        local function render(target)
            local f=target[id]
            local settings=E.GetCustomEffectSettings and E.GetCustomEffectSettings(crest,id)
            if not (base and settings) then return stop(f) end
            if not f and not settings.enabled and not target.preparingEffect then return end
            local w,h=c.root.host:GetWidth(),c.root.host:GetHeight()
            if not f then
                f=CreateFrame("Frame",nil,E.GetCustomEffectCanvas(target,w,h))
                f:EnableMouse(false)
                f.main,f.tail=makePainter(f),makePainter(f)
                f:SetScript("OnUpdate",draw)
                target[id]=f
            end
            if target.preparingEffect then return stop(f) end
            local now=GetTime()
            local track=E.GetCustomEffectBindingTrack(crest,id) or "channel"
            local active=settings.enabled
            local opening,hold,ending=settings.playStart~=false,settings.hold~=false,settings.playEnd~=false
            if active and (not f.playing or track~=f.track or (track=="channel" and
                (f.opening~=opening or f.hold~=hold or f.ending~=ending))) then
                f.phase=track=="impact" and "impact" or opening and "start" or
                    hold and "hold" or ending and "ending" or nil
                f.started,f.born,f.fromPhase=now,now,nil
                f.tail.texture:Hide()
            elseif not active and f.playing and track=="channel" then
                if ending and (f.phase=="start" or f.phase=="hold") then
                    f.fromPhase,f.fromAge=f.phase,now-f.started
                    f.phase,f.started="ending",now
                elseif not ending then
                    f.phase=nil
                end
            end
            f.track,f.playing,f.opening,f.hold,f.ending=track,active,opening,hold,ending
            if not f.phase then finish(f);return f end
            f.tier=sizeBank(base,settings.size)
            f.bank=E.ArcaneRitualBanks[f.tier]
            f.pixel=w*settings.size/(100*f.tier)
            f.animate=config.animate~=false
            f.angle=-math.rad(settings.angle)
            f.spin=settings.rotate and f.animate and (settings.reverse and 1 or -1)*2*math.pi/settings.period or 0
            f.mirror=E.GetCustomEffectFlip(config.flip)
            f:SetSize(w*settings.size/200,w*settings.size/200)
            E.AnchorCustomEffect(target,f,w,h,w*(.5+(config.flip and -1 or 1)*settings.x/1268),-h*.5+w*settings.y/1268)
            f:SetFrameLevel(math.max(0,c.groups.kirinTor.level+3+2*settings.depth))
            f:SetAlpha(settings.opacity/100)
            f:Show()
            draw(f)
            return f
        end
        local instances=E.RenderPreparableCustomEffectInstances or E.RenderCustomEffectInstances
        if instances then instances(entry,crest,id,render) else render(entry) end
        warm(entry,base)
    end
end


local _, E = ...
E.ArtworkChannelPlusMedia = E.ArtworkChannelPlusMedia or {}
E.ArtworkChannelPlusMedia["MAGE:arcane"] = "Interface\\AddOns\\Epicast_Mage\\StudioCrests\\Arcane-v24-b6cfc78d99363d51c63241bba9020b6fec4026803f179269a9f328ed718c43af\\"

end

function E.EnsureArcaneRuntime()
    if not install then return true end
    if InCombatLockdown() then E.pending=true;return false end
    for key,value in pairs(E.ExpandArcaneData()) do
        if key=="CustomEffectPlayback" then
            E.CustomEffectPlayback=E.CustomEffectPlayback or {}
            for crest,options in pairs(value) do E.CustomEffectPlayback[crest]=options end
        else E[key]=value end
    end
    install(addon,E)
    E.RefreshCustomEffectDefinitions("MAGE:arcane")
    E.ExpandArcaneData,install=nil,nil
    return true
end

local update=E.UpdateEffects
function E.UpdateEffects(entry,config)
    if install and config.art=="mageArcane" and not E.EnsureArcaneRuntime() then return end
    return update(entry,config)
end

end,"MAGE:Arcane",3)
end
