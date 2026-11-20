-- FrameXML boundary. The shipped Studio, authoring model and animation drivers
-- run unmodified. Only the client-supplied widgets, clock and spell inputs live here.
local D={ppu=1,panelPixels=1,screenHeight=1080,spells={},auras={},serial=0}
Desktop=D
local oldFrame=CreateFrame
function GetPhysicalScreenSize() return D.screenWidth or 1920,D.screenHeight end
UIParent.GetEffectiveScale=function() return D.ppu*768/D.screenHeight end
local function scale(self)
    return (self.scale or 1)*(self.parent and self.parent:GetEffectiveScale() or 1)
end
function CreateFrame(...)
    local f=oldFrame(...)
    f.GetEffectiveScale=scale
    local function clearAnchors(region)
        region.point,region.allPoints=nil,nil
    end
    f.ClearAllPoints=clearAnchors
    local texture=f.CreateTexture
    function f:CreateTexture(...)
        local t=texture(self,...)
        t.ClearAllPoints=clearAnchors
        return t
    end
    if f.kind=="ModelScene" then
        local create=f.CreateActor
        function f:CreateActor(name,template,...)
            local a=create(self,name,template,...)
            if template=="EpicastLibraryActorTemplate" then
                local load=a.SetModelByFileID
                function a:SetModelByFileID(id)
                    if not D.modelBounds(id) then return false end
                    return load(self,id)
                end
            end
            a.GetMaxBoundingBox=function(actor)
                local bounds=D.modelBounds(actor.modelID)
                if not bounds then return -1,-1,-1,1,1,1 end
                return unpack(bounds)
            end
            return a
        end
    end
    return f
end
C_Spell.GetSpellName=function(id) return D.spells[id] end
C_Spell.GetSpellInfo=function(v)
    if D.spells[v] then return {name=D.spells[v],spellID=v} end
    for id,name in pairs(D.spells) do if name:lower()==tostring(v):lower() then return {name=name,spellID=id} end end
end
C_UnitAuras.GetPlayerAuraBySpellID=function(id) if D.auras[id] then return {spellId=id,name=D.spells[id]} end end
C_UnitAuras.GetAuraDataBySpellName=function(unit,name)
    local s=C_Spell.GetSpellInfo(name);return s and C_UnitAuras.GetPlayerAuraBySpellID(s.spellID)
end
C_CooldownViewer={GetCooldownViewerCooldownInfo=function(id)return {spellID=id,cooldownID=id}end}
BuffIconCooldownViewer={
    IsVisible=function()return true end,IsShown=function()return true end,
    GetItemFrames=function()
        local items={}
        for id in pairs(D.auras) do items[#items+1]={cooldownID=id,isActive=true} end
        return items
    end
}
D.procs={}
C_SpellActivationOverlay.IsSpellOverlayed=function(id)return D.procs[id]~=nil end

-- A selected bound effect is deliberately held on screen while it is placed.
-- During a simulated cast, let that same actor follow its real spell binding.
local function releasePlacementHold(entry,config)
    local rows=D.E.GetAddedEffects(config)
    for i,fx in ipairs(entry.addedEffectSlots or {}) do
        if fx.previewBound then
            fx.previewBound=nil
            D.E.ConfigureBoundEffect(fx,rows[i])
            D.E.SyncBoundEffect(fx)
        end
    end
end
function D.start(E,saved,layout)
    D.E=E
    for key,bake in pairs(saved or {}) do E.CrestBakes[key]={effects=bake.effects,studio=bake.studio} end
    Mock.class="DRUID";Mock.event("ADDON_LOADED","Epicast");Mock.advance(0)
    local function applyLayout(c,key)
        local source=layout and layout[key]
        if source then
            for _,field in ipairs({"size","x","y","flip","effects"}) do
                if type(source[field])==type(c[field]) then c[field]=source[field] end
            end
        end
    end
    for class,bank in pairs(E.Config().content.classes) do
        for spec,c in pairs(bank.slots) do
            applyLayout(c,class..":"..spec)
        end
    end
    for slot,c in pairs(E.Config().content.resources) do applyLayout(c,"RESOURCE:"..slot) end
    E.OpenOptions();E.SetDeveloperMode(true);E.SelectCrest("spells","restoration");E.EffectLibrary.Open()
    D.p=E.EffectLibrary.window
    local update=E.UpdateAddedEffects
    function E.UpdateAddedEffects(entry,c)
        update(entry,c)
        if D.performing and entry==D.p.crestPreview then releasePlacementHold(entry,c) end
    end
    D.p.GetEffectiveScale=function()return D.panelPixels*768/D.screenHeight end
    D.p.previewActualSize=true;D.p.SelectTab("config")
    D.p.layerControls.noLayer=true;D.p.layerControls.selectedID=nil;D.p.RefreshTarget()
    D.p.notice:SetText("Save session stores your desktop edits. Copy crest bake exports the selected crest for the addon.")
    Mock.advance(0)
end
function D.calibrate(panelPixels,ppu,height,width)
    D.panelPixels,D.ppu,D.screenHeight,D.screenWidth=panelPixels,ppu,height,width
    UIParent:SetSize((width or 1920)/ppu,height/ppu)
    D.E.RefreshStudioPreview()
end
function D.key()
    local c=D.E.GetEffectLibraryTarget()
    return D.E.ActiveClass(),D.E.GetCrestBakeKey(c)
end
function D.export()return D.E.ExportCrestBake(D.E.GetEffectLibraryTarget())end
function D.waiting()return D.E.GetStudioState(D.E.GetEffectLibraryTarget()).spells end
function D.placeCrest(size,x,y,flip)
    local c,side,group=D.E.GetEffectLibraryTarget()
    local saved=D.E.GetSide(EpicastDB,group,side)
    for _,target in ipairs({c,saved}) do
        target.size,target.x,target.y,target.flip=size,x,y,flip
    end
    D.E.Apply();D.p.RefreshTarget()
end
function D.saved()
    local out={}
    for class,bank in pairs(D.E.draft.content.classes) do
        for _,c in pairs(bank.slots) do
            local key=D.E.GetCrestBakeKey(c)
            if D.E.authorSession[key] then out[key]=D.E.ExportCrestBake(c) end
        end
    end
    for _,c in pairs(D.E.draft.content.resources) do
        local key=D.E.GetCrestBakeKey(c)
        if D.E.authorSession[key] then out[key]=D.E.ExportCrestBake(c) end
    end
    return out
end
function D.cancelCast()
    if D.cast then
        D.E.HandleBoundEvent("UNIT_SPELLCAST_INTERRUPTED","player",D.cast.guid,D.cast.id);D.cast=nil
    end
end
function D.clearSignals()
    D.performing=false
    D.cancelCast()
    for id in pairs(D.procs) do
        D.procs[id]=nil
        D.E.HandleBoundEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",id)
    end
    D.auras={};D.E.HandleBoundEvent("UNIT_AURA","player")
end
function D.trigger(id,name,mode,duration,tickInterval)
    D.performing=true
    if D.p.tab=="config" then releasePlacementHold(D.p.crestPreview,D.p.crestPreview.config) end
    D.serial=D.serial+1;local guid="desktop-"..D.serial
    D.spells[id]=name
    if mode=="buff" or mode=="proc" then
        if mode=="proc" then D.procs[id]=GetTime()+duration;D.E.HandleBoundEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",id)
        else D.auras[id]=GetTime()+duration;D.E.HandleBoundEvent("UNIT_AURA","player") end
    elseif mode=="instant" then D.cancelCast();D.E.HandleBoundEvent("UNIT_SPELLCAST_SUCCEEDED","player",guid,id)
    else
        D.cancelCast()
        D.cast={id=id,name=name,guid=guid,mode=mode,start=GetTime(),finish=GetTime()+duration}
        if mode=="channel" and (tickInterval or 1)>0 then
            D.cast.interval=math.max(.1,tickInterval or 1)
            D.cast.nextPulse=GetTime()+D.cast.interval
            D.cast.pulseID=id==5143 and 7268 or id
            D.spells[D.cast.pulseID]=name
        end
        D.E.HandleBoundEvent(mode=="channel" and "UNIT_SPELLCAST_CHANNEL_START" or "UNIT_SPELLCAST_START","player",guid,id)
    end
end
local function advance(dt)
    Mock.advance(dt)
    local current=D.cast
    if current and current.nextPulse and GetTime()>=current.nextPulse and current.nextPulse<current.finish then
        D.E.HandleBoundEvent("UNIT_SPELLCAST_SUCCEEDED","player",current.guid.."-"..current.nextPulse,current.pulseID)
        current.nextPulse=GetTime()+current.interval
    end
    if D.cast and GetTime()>=D.cast.finish then
        local c=D.cast;D.cast=nil
        D.E.HandleBoundEvent("UNIT_SPELLCAST_SUCCEEDED","player",c.guid,c.id)
        D.E.HandleBoundEvent(c.mode=="channel" and "UNIT_SPELLCAST_CHANNEL_STOP" or "UNIT_SPELLCAST_STOP","player",c.guid,c.id)
    end
    for id,expires in pairs(D.procs) do
        if GetTime()>=expires then D.procs[id]=nil;D.E.HandleBoundEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",id) end
    end
    local expired=false
    for id,expires in pairs(D.auras) do
        if GetTime()>=expires then D.auras[id]=nil;expired=true end
    end
    if expired then D.E.HandleBoundEvent("UNIT_AURA","player") end
    -- Only dispatch actual registered update scripts on visible frames.
    if D.nframes~=#Mock.frames then
        D.drivers={};D.nframes=#Mock.frames
        for _,f in ipairs(Mock.frames)do if f.scripts.OnUpdate then table.insert(D.drivers,f)end end
    end
    for _,f in ipairs(D.drivers or {})do if f:IsVisible() then f:emit("OnUpdate",dt) end end
end
local function anchor(name)
    name=name or "CENTER"
    return name:find("LEFT") and 0 or name:find("RIGHT") and 1 or .5,
        name:find("TOP") and 0 or name:find("BOTTOM") and 1 or .5
end
local function geometry(gameWidth,gameHeight)
    local cache={[D.p]={0,0,D.p.width,D.p.height,1},[UIParent]={0,0,D.p.width,D.p.height,1}}
    if gameWidth and gameHeight then
        local entry=D.p.crestPreview
        local f,c=entry.frame,entry.config
        local w,h=gameWidth/D.ppu,gameHeight/D.ppu
        cache[D.p.crestStage]={0,0,w,h,1}
        -- Ask Core.Place for the exact UIParent anchor of this selected crest.
        local anchorFrame={ClearAllPoints=function()end,GetHeight=function()return f.height end}
        function anchorFrame:SetPoint(_,_,_,x,y)
            cache[f]={w/2+x-f.width/2,h-y-f.height/2,f.width,f.height,1}
        end
        D.E.Place({frame=anchorFrame,config=c},c)
    end
    local function rect(f)
        if cache[f]then return cache[f]end
        if f.allPoints then cache[f]=rect(f.allPoints);return cache[f] end
        local parent=rect(f.parent or UIParent)
        local scale=parent[5]*(f.scale or 1)
        local w,h=f.width*scale,f.height*scale
        if f.kind=="FontString" and f.height==100 then
            local lines=math.max(1,math.ceil(#tostring(f.text or "")*5.6/math.max(1,f.width)))
            h=17*math.min(lines,(f.SetMaxLinesArgs or {3})[1])*scale
        end
        local p=f.point or {"TOPLEFT"}
        local relative,from,dx,dy=f.parent,p[1],0,0
        if type(p[2])=="table" then relative,from,dx,dy=p[2],p[3] or p[1],p[4] or 0,p[5] or 0
        elseif type(p[2])=="number"then dx,dy=p[2],p[3] or 0 end
        local r=relative and rect(relative) or parent
        local ax,ay=anchor(p[1]);local bx,by=anchor(from)
        local x,y=r[1]+r[3]*bx-w*ax+dx*scale,r[2]+r[4]*by-h*ay-dy*scale
        if f.desktopHover then
            local s=f.desktopHover;local phase=D.E.GetArtworkPhase(s)
            if phase then local t=(phase%3)/3;t=t*t*(3-2*t);y=y-h*.024*(phase<3 and t or 1-t) end
        end
        cache[f]={x,y,w,h,scale};return cache[f]
    end
    return rect
end
local function inside(f,ancestor)
    while f do if f==ancestor then return true end;f=f.parent end
    return false
end
-- Same local coordinate system as Region:GetCenter()/GetLeft() in FrameXML.
function D.registration(index)
    local entry=D.p.crestPreview
    local fx=entry.addedEffectSlots and entry.addedEffectSlots[index]
    local slot=fx and fx.nativeSmoke and fx.nativeSmoke.slots[1]
    if not slot or not slot.actor.modelID then return end
    local rect=geometry()
    local a,s=rect(entry.art),rect(slot.scene)
    return slot.actor.modelID,(s[1]+s[3]/2-a[1])/a[3],(s[2]+s[4]/2-a[2])/a[3],s[3]/a[3],entry.art:GetWidth()
end
function D.ui()
    local p=D.p;local rect=geometry();local out={}
    local stage=p.tab=="config" and p.crestStage or p.catalogStage
    for id,f in ipairs(Mock.frames)do
        if f~=p and f:IsVisible() and inside(f,p) and not inside(f,stage) and
          (f.kind=="Button" or f.kind=="CheckButton" or f.kind=="EditBox" or f.kind=="FontString" or f.kind=="Slider" or f.SetBackdropArgs)then
            -- Pill labels belong to their native button. Row detail labels stay distinct.
            if f~=f.parent.fontString then
                out[#out+1]={id=id,kind=f.kind,rect=rect(f),text=tostring(f.text or ""),enabled=f.enabled,
                    checked=f.checked or false,selected=f.selected or f.tabSelected or false,relationship=f.relationship,
                    fg=f.SetTextColorArgs,bg=f.SetBackdropColorArgs,border=f.SetBackdropBorderColorArgs,
                    lo=f.minimum,hi=f.maximum,value=f.value,template=f.template,level=f.level,focus=f.focus,
                    close=f==p.close,save=f==p.saveAll,export=f==p.export,gear=f.template=="UIPanelButtonTemplate" and f.width<36 and f.text==""}
            end
        end
    end
    return out,rect(stage),p.width,p.height
end
function D.input(id,event,value)
    local f=Mock.frames[id];if not f or not f:IsVisible() or not f:IsEnabled()then return end
    if event=="edit" or event=="slider" or event=="click" then D.performing=false end
    if event=="click"then f:Click()
    elseif event=="blur"then f:ClearFocus()
    elseif event=="edit"then f:SetFocus();f.text=value;f:emit("OnTextChanged",true)
    elseif event=="commit"then f:emit("OnEnterPressed");f:ClearFocus()
    elseif event=="escape"then f:emit("OnEscapePressed");f:ClearFocus()
    elseif event=="slider"then f:SetValue(value) end
    Mock.advance(0)
end
function D.wheel(id,delta,shift)
    if not id and D.p.tab=="config" then return end
    local f=id and Mock.frames[id] or D.p.catalogStage
    while f and f~=D.p do
        if f.scripts.OnMouseWheel then
            IsShiftKeyDown=function()return shift end
            f:emit("OnMouseWheel",delta)
            IsShiftKeyDown=nil
            Mock.advance(0)
            return true
        end
        f=f.parent
    end
end
function D.menu()
    local m=Mock.menu;Mock.menu=nil;D.currentMenu=m
    local out={}
    for i,it in ipairs(m or {})do out[i]={text=it.name,checked=type(it.selected)=="function" and it.selected() or false} end
    return out
end
function D.choose(i)
    local it=D.currentMenu and D.currentMenu[i];if it then it.choose();Mock.advance(0) end
    D.currentMenu=nil
end
function D.scene(dt,gameWidth,gameHeight)
    advance(dt)
    local p=D.p
    local config=p.tab=="config";local stage=config and p.crestStage or p.catalogStage
    local entry=p.crestPreview
    local art=entry.druidSister and entry.druidSister.enabled and entry.druidSister or entry.mageReboot
    if art and art.host then art.host.desktopHover=art end
    local rect=geometry(gameWidth,gameHeight);local area=rect(stage)
    local function relative(f)
        local r=rect(f)
        return {(r[1]-area[1])/area[3],(r[2]-area[2])/area[4],r[3]/area[3],r[4]/area[4]}
    end
    if D.cachedN~=#Mock.frames or D.cachedStage~=stage then
        D.visuals={};D.cachedN=#Mock.frames;D.cachedStage=stage
        for i,f in ipairs(Mock.frames)do
            if (f.kind=="Texture" or f.kind=="ModelScene") and inside(f,stage)then
                D.visuals[#D.visuals+1]=f;f.desktopID=i
            end
        end
    end
    local rows={}
    for _,f in ipairs(D.visuals)do
        if f.kind=="Texture" and f.texture and type(f.texture)=="string" and f:IsVisible() and f.uv then
            local file=f.texture:match("Epicast\\Media\\([^\\]+%.tga)$")
            if file then
                local a=f;local alpha=1;while a and a~=stage do alpha=alpha*a.alpha;a=a.parent end
                local uv=f.uv
                rows[#rows+1]={file=file,rect=relative(f),uv={uv[1],uv[2],uv[7],uv[8]},alpha=alpha,
                    desat=f.SetDesaturationArgs and f.SetDesaturationArgs[1] or 0,rank=f.parent.level,id=f.desktopID}
            end
        elseif f.kind=="ModelScene" and f.actor and f.actor.modelID and f.SetCameraOrientationByAxisVectorsArgs then
            local a=f.actor
            rows[#rows+1]={model=a.modelID,id=f.desktopID,rank=f.level,rect=relative(f),
                pos=a.SetPositionArgs or {0,0,0},eye=f.SetCameraPositionArgs,basis=f.SetCameraOrientationByAxisVectorsArgs,
                fov=f.SetCameraFieldOfViewArgs[1],near=f.SetCameraNearClipArgs[1],far=f.SetCameraFarClipArgs[1],
                scale=a.scale or 1,seq=a.animation and a.animation[1] or 0,epoch=a.animationStarts or 0,
                alpha=f:IsVisible() and f.alpha or 0,desat=f.SetDesaturationArgs and f.SetDesaturationArgs[1] or 0}
        end
    end
    table.sort(rows,function(a,b)return a.rank<b.rank or (a.rank==b.rank and a.id<b.id)end)
    local bg=stage.SetBackdropColorArgs or {.035,.035,.055}
    local bar=config and entry.resourceBar
    local meter=bar and bar:IsVisible() and {rect=relative(bar),color=bar.SetStatusBarColorArgs,value=bar.value,text=bar.text.text} or nil
    return {rows=rows,bg={bg[1],bg[2],bg[3]},bank=select(2,D.key())..":"..tostring(art and art.textureSize),
        dt=dt,meter=meter,paused=not config and p.preview and p.preview.paused or false,
        cast=D.cast and {id=D.cast.id,name=D.cast.name,mode=D.cast.mode,
            elapsed=GetTime()-D.cast.start,duration=D.cast.finish-D.cast.start}}
end
