local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("CrestTest.lua",function(...)
local Desktop
local _, E = ...
E.CrestTestDefaults={
DRUID={
["regrowth"]={8936,"cast",2},
["healing touch"]={5185,"cast",3},
["rejuvenation"]={774,"instant",0},
["swiftmend"]={18562,"instant",0},
["clearcasting"]={16870,"buff",5},
["tranquility"]={740,"channel",8},
},
MAGE={
["arcane blast"]={400574,"cast",1.5},
["arcane missiles"]={5143,"channel",5},
["arcane explosion"]={1449,"instant",0},
["missile barrage"]={400589,"buff",5},
["fireball"]={133,"cast",1.5},
["frostbolt"]={116,"cast",3},
["scorch"]={2948,"cast",1.5},
["fire blast"]={2136,"instant",0},
["frostfire bolt"]={401502,"cast",3},
["pyroblast"]={11366,"cast",6},
["heating up"]={400625,"buff",20},
["combustion"]={28682,"buff",0},
},
HUNTER={
["aimed shot"]={19434,"cast",3},
["arcane shot"]={3044,"instant",0},
["volley"]={1510,"channel",6},
},
PALADIN={
["holy light"]={635,"cast",2.5},
["flash of light"]={19750,"cast",1.5},
["holy shock"]={20473,"instant",0},
},
PRIEST={
["flash heal"]={2061,"cast",1.5},
["mind flay"]={15407,"channel",3},
["renew"]={139,"instant",0},
},
ROGUE={
["sinister strike"]={1752,"instant",0},
["eviscerate"]={2098,"instant",0},
["backstab"]={53,"instant",0},
},
SHAMAN={
["lightning bolt"]={403,"cast",2.5},
["healing wave"]={331,"cast",3},
["chain heal"]={1064,"cast",2.5},
},
WARLOCK={
["shadow bolt"]={686,"cast",3},
["drain life"]={689,"channel",5},
["corruption"]={172,"instant",0},
},
WARRIOR={
["heroic strike"]={78,"instant",0},
["shield slam"]={23922,"instant",0},
["mortal strike"]={12294,"instant",0},
},
}
local _, E = ...
local panel, session, returnToSettings
local muted = {}
local sequence = 0
local controllers, entries = {}, {}
local testFrames = setmetatable({}, {__mode="k"})
local register = E.SetArtworkSignalController
local artworkPhase = E.GetArtworkPhase

function E.GetArtworkPhase(artwork, now)
    if artwork and artwork.testHover then
        if artwork.animate and artwork.startedAt then
            local elapsed = math.max(0, (now or GetTime()) - artwork.startedAt)
            return (artwork.elapsed + elapsed) % 6
        end
        return
    end
    return artworkPhase(artwork, now)
end

-- Rotate texture vertices around the registered pivot in local UI units.
-- The crest hover moves the parent once. Rotation never moves that parent.
local vertices = {{0,1},{0,0},{1,1},{1,0}}
function E.RotateCrestTestTexture(texture, width, height, pivot, angle)
    local cosine, sine = math.cos(angle), math.sin(angle)
    for index, vertex in ipairs(vertices) do
        local x = (vertex[1] - pivot[1]) * width
        local y = (vertex[2] - (1 - pivot[2])) * height
        texture:SetVertexOffset(index, cosine*x - sine*y - x, sine*x + cosine*y - y)
    end
end

-- A test frame uses the shipped renderers, but never subscribes its controllers
-- to player casts or auras. The login class and the live HUD keep their routes.
function E.SetArtworkSignalController(controller, bindings)
    if not panel then return register(controller,bindings) end
    local frame = controller.host
    while frame and not testFrames[frame] do frame = frame:GetParent() end
    if not frame then return register(controller, bindings) end
    controllers[controller] = bindings and #bindings > 0 and bindings or nil
end

local function matches(binding, spell)
    return spell and (binding.spell:lower() == spell.key or binding.spell:lower() == spell.name:lower()
        or (spell.id and tonumber(binding.spell) == spell.id))
end

local blastAura={id=E.ArcaneBlastPreviewAura,key=tostring(E.ArcaneBlastPreviewAura),name="Arcane Blast"}
local function inRange(binding,count)
    return (not binding.minStacks or count>=binding.minStacks)
        and (not binding.maxStacks or count<=binding.maxStacks)
end

local function dispatch(s, spell, event, guid, burst)
    local function active(b)
        if b.kind=="buff" or b.kind=="proc" then
            if b.kind=="buff" and s.blast and s.blast.expires>GetTime() and matches(b,blastAura) then
                return inRange(b,s.blast.stacks)
            end
            for activeSpell in pairs(s.auras[b.kind]) do
                if matches(b,activeSpell) and inRange(b,1) then return true end
            end
            return false
        end
        return matches(b, s.held[b.kind])
    end
    local function fired(b, kind)
        return (kind or b.kind) == burst and b.kind == burst and matches(b, spell)
    end
    E.RouteCrestTestEvent(function()
        for ctl in pairs(controllers) do
            if ctl.host:IsVisible() then E.SyncRestorationSignals(ctl,active,burst and fired,guid) end
        end
    end, event, "player", guid, spell.id, burst)
end

local function setBlastAura(s,aura,guid)
    if aura==s.blast then return end
    local expiry=aura and aura.expires
    if expiry and (not s.blast or expiry~=s.blast.expires) then
        C_Timer.After(math.max(0,expiry-GetTime()),function()
            if session==s and s.blast and s.blast.expires==expiry then
                s.blast=nil
                dispatch(s,blastAura,"UNIT_AURA",guid)
            end
        end)
    end
    s.blast=aura
    dispatch(s,blastAura,"UNIT_AURA",guid)
end

local function succeed(s,spell,guid)
    dispatch(s,spell,"UNIT_SPELLCAST_SUCCEEDED",guid,"success")
    if s.entry.class=="MAGE" then
        setBlastAura(s,E.SimulateArcaneBlast(s.blast,spell.id,GetTime()),guid)
    end
end

local function interrupt()
    local s = session
    if not s then return end
    if s.pendingSpell then
        s.pendingSpell = nil
        panel.status:SetText("Test cast canceled")
    end
    if not s.cast then return end
    local cast = s.cast
    s.cast, s.held[cast.mode] = nil, nil
    dispatch(s,cast.spell,"UNIT_SPELLCAST_INTERRUPTED",cast.guid)
    panel.status:SetText("Interrupted")
end

local function pulse(s, cast)
    sequence=sequence+1
    dispatch(s,cast.spell,"UNIT_SPELLCAST_SUCCEEDED","EpicastPulse-"..sequence,"pulse")
end

local function play(spell, mode)
    local s = session
    if not s or InCombatLockdown() then return end
    mode = mode or spell.mode
    s.pendingSpell = nil
    if not E.IsCrestTestWarmupReady(s.entry.frame) then
        local pending = {}
        s.pendingSpell = pending
        panel.status:SetText("Preparing crest effects for "..spell.name)
        local expires = GetTime()+30
        local function check()
            if session ~= s or s.pendingSpell ~= pending then return end
            if E.IsCrestTestWarmupReady(s.entry.frame) then
                play(spell, mode)
            elseif GetTime() < expires then
                C_Timer.After(.05,check)
            else
                s.pendingSpell = nil
                panel.status:SetText("Crest textures are still loading. Click the spell to retry.")
            end
        end
        C_Timer.After(.05,check)
        return
    end
    sequence = sequence + 1
    local guid = "EpicastTest-"..sequence
    if mode == "buff" or mode == "proc" then
        local holding
        if mode=="buff" and spell.id==blastAura.id then
            holding=not s.blast or s.blast.expires<=GetTime()
            setBlastAura(s,holding and {stacks=1,expires=GetTime()+E.ArcaneBlastPreviewDuration} or nil,guid)
        else
            holding=not s.auras[mode][spell]
            s.auras[mode][spell] = holding or nil
            dispatch(s,spell,"UNIT_AURA",guid)
        end
        panel.status:SetText(spell.name..(holding and " active" or " released"))
        return
    end
    interrupt()
    if mode == "instant" then
        succeed(s,spell,guid)
        panel.status:SetText(spell.name.." succeeded")
        return
    end
    local channel = mode == "channel"
    local cast = {spell=spell,mode=mode,guid=guid}
    s.cast, s.held[mode] = cast, spell
    dispatch(s,spell,channel and "UNIT_SPELLCAST_CHANNEL_START" or "UNIT_SPELLCAST_START",guid)
    panel.status:SetText((channel and "Channeling " or "Casting ")..spell.name)
    -- Use absolute deadlines so frame delays do not accumulate across ticks.
    -- One callback owns both the final pulse and completion, in that order.
    local started=GetTime()
    local due=channel and math.min(1,spell.seconds) or spell.seconds
    local function advance()
        if session~=s or s.cast~=cast then return end
        if channel and due>0 and due==math.floor(due) then pulse(s,cast) end
        if due<spell.seconds then
            due=math.min(due+1,spell.seconds)
            C_Timer.After(math.max(0,started+due-GetTime()),advance)
            return
        end
        s.held[mode], s.cast = nil, nil
        succeed(s,spell,guid)
        dispatch(s,spell,channel and "UNIT_SPELLCAST_CHANNEL_STOP" or "UNIT_SPELLCAST_STOP",guid)
        panel.status:SetText(spell.name.." succeeded")
    end
    C_Timer.After(due,advance)
end

local function resolve(text, class, spec)
    local key = text:lower()
    local defaults = E.CrestTestDefaults[class] or {}
    local preset = defaults[key]
    local id = tonumber(text) or (preset and preset[1])
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id or text)
    id = id or (info and info.spellID)
    local name = info and info.name or text
    if id==blastAura.id then
        preset={id,"buff",E.ArcaneBlastPreviewDuration}
        name="Arcane Blast buff"
    else
        preset = preset or defaults[name:lower()]
    end
    if id and not preset then
        -- Numeric bindings also resolve on clients with localized spell names.
        for _,row in pairs(defaults) do
            if row[1]==id then preset=row;break end
        end
    end
    local seconds = info and (info.castTime or 0)/1000 or 0
    local mode = preset and preset[2] or (seconds > 0 and "cast" or "instant")
    local channelSeconds = id==5143 and spec=="fire" and 3
        or (preset and preset[3] or 3)
    if not preset then
        local kinds = {}
        for _,bindings in pairs(controllers) do
            for _,b in ipairs(bindings) do
                if b.spell and b.spell:lower()==key then kinds[b.kind]=true end
            end
        end
        if kinds.channel or kinds.pulse then mode="channel"
        elseif kinds.cast then mode="cast"
        elseif kinds.buff then mode="buff"
        elseif kinds.proc then mode="proc" end
    end
    return {key=key,id=id,name=name,mode=mode,
        seconds=mode=="channel" and channelSeconds
            or seconds>0 and seconds or (preset and preset[3]>0 and preset[3] or 1.5),
        icon=info and info.iconID or 134400}
end

local function renderBar()
    local s=session
    for i,button in ipairs(panel.slots) do
        local spell=s.spells[s.offset+i]
        button.spell=spell
        if spell then button.icon:SetTexture(spell.icon) end
        button:SetShown(spell~=nil)
    end
    panel.prev:SetEnabled(s.offset>0)
    panel.next:SetEnabled(s.offset+8<#s.spells)
end

-- Live controllers keep receiving player events while the test owns this HUD space.
local function updateOverlap()
    local test=session and session.entry
    for _,group in pairs(E.instances) do
        for _,live in pairs(group) do
            local f,c=live.frame,live.config
            local overlaps=test and c and f:IsShown()
                and math.abs(c.x-test.config.x)*2 < f:GetWidth()+test.frame:GetWidth()
                and c.y < test.config.y+test.frame:GetHeight() and test.config.y < c.y+f:GetHeight()
            if overlaps and muted[f]==nil then
                muted[f]=f:GetAlpha()
                f:SetAlpha(0)
            elseif not overlaps and muted[f]~=nil then
                f:SetAlpha(muted[f])
                muted[f]=nil
            end
        end
    end
end

local function dockBar()
    local entry=session.entry
    local scale=math.min(1,UIParent:GetWidth()/panel:GetWidth(),UIParent:GetHeight()/panel:GetHeight())
    panel:SetScale(scale)
    panel:ClearAllPoints()
    if entry.config.y >= (panel:GetHeight()+4)*scale then
        panel:SetPoint("TOP",entry.frame,"BOTTOM",0,-4)
    else
        -- At the screen floor use the side with the most space. Only the bar clamps.
        local right=entry.config.x<=0
        panel:SetPoint(right and "BOTTOMLEFT" or "BOTTOMRIGHT",entry.frame,
            right and "BOTTOMRIGHT" or "BOTTOMLEFT",right and 4 or -4,0)
    end
end

local function release()
    if not session then return end
    local entry=session.entry
    session=nil
    updateOverlap()
    entry.frame:Hide()
    -- Clear preview timers and pool ownership even when the parent hid first.
    E.StopEffects(entry)
    entry.config=nil
    controllers={}
end

local function button(p,name,x,y,w,fn)
    local b=CreateFrame("Button",nil,p,"UIPanelButtonTemplate")
    b:SetSize(w,25);b:SetPoint("BOTTOMLEFT",p,"BOTTOMLEFT",x,y);b:SetText(name)
    b:SetScript("OnClick",fn)
    return b
end

local function init()
    local p=CreateFrame("Frame","EpicastCrestTest",UIParent,"BackdropTemplate")
    p:SetSize(416,91);p:SetFrameStrata("DIALOG")
    p:SetClampedToScreen(true);p:EnableMouse(true)
    p:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    p:SetBackdropColor(.035,.035,.055,.97);p:SetBackdropBorderColor(.35,.32,.47,1)
    p:Hide()
    p.select=button(p,"Choose crest",5,61,185,function(owner)
        MenuUtil.CreateContextMenu(owner,function(_,root)
            for _,class in ipairs(E.ClassOrder) do
                if not E.HasClassPack or E.HasClassPack(class) then
                    local menu=root:CreateButton(E.ClassSpecs[class].name)
                    for _,choice in ipairs(E.CrestChoices("spells",class)) do
                        local key=choice[1]
                        menu:CreateButton(choice[2],function() E.OpenCrestTest(class,key) end)
                    end
                end
            end
            local menu=root:CreateButton("Resources")
            for _,choice in ipairs(E.CrestChoices("resources")) do
                local key=choice[1]
                menu:CreateButton(choice[2],function() E.OpenCrestTest("RESOURCE",key) end)
            end
        end)
    end)
    button(p,"Close",358,61,53,function() p:Hide() end)
    p.status=p:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");p.status:SetPoint("BOTTOM",0,4)
    p.prev=button(p,"<",5,25,24,function()session.offset=math.max(0,session.offset-8);renderBar()end)
    p.next=button(p,">",387,25,24,function()session.offset=session.offset+8;renderBar()end)
    p.slots={}
    for i=1,8 do
        local b=CreateFrame("Button",nil,p)
        b:SetSize(36,36);b:SetPoint("BOTTOMLEFT",p,"BOTTOMLEFT",36+(i-1)*44,20)
        b.icon=b:CreateTexture(nil,"ARTWORK");b.icon:SetAllPoints()
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b:SetScript("OnClick",function(self,mouse)
            if not self.spell then return end
            if mouse=="RightButton" then
                local spell=self.spell
                MenuUtil.CreateContextMenu(self,function(_,root)
                    for _,kind in ipairs({"cast","channel","instant","buff","proc"}) do
                        root:CreateButton(kind,function()play(spell,kind)end)
                    end
                end)
            else play(self.spell) end
        end)
        b:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:AddLine(self.spell.name)
            GameTooltip:AddLine("Click to simulate Ã‚Â· Right-click for signal",1,1,1);GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        p.slots[i]=b
    end
    button(p,"Interrupt",192,61,70,interrupt)
    button(p,"Channel pulse",264,61,92,function()
        local c=session and session.cast
        if c and c.mode=="channel" then
            pulse(session,c)
        end
    end)
    p:SetScript("OnHide",function(self)
        release()
        if self:IsShown() then self:Hide() end
        if returnToSettings then
            C_Timer.After(0,function()
                if returnToSettings and not session and not InCombatLockdown() then
                    returnToSettings=nil
                    E.OpenOptions()
                end
            end)
        end
    end)
    p:RegisterEvent("PLAYER_REGEN_ENABLED")
    p:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_REGEN_ENABLED" then
            if returnToSettings and not session then returnToSettings=nil;E.OpenOptions() end
        else p:Hide() end
    end)
    for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_DEAD","PLAYER_LEAVING_WORLD"})do p:RegisterEvent(event)end
    tinsert(UISpecialFrames,"EpicastCrestTest")
    return p
end

function E.OpenCrestTest(class,key)
    if not E.ready or InCombatLockdown() then return end
    if not class and E.HasClassPack and not E.HasClassPack(E.PlayerClass()) then
        class="RESOURCE"
    end
    class=(class or E.PlayerClass()):upper()
    if class~="RESOURCE" and E.HasClassPack and not E.HasClassPack(class) then
        return E.Message("Install and enable the "..class.." class addon to test this crest.")
    end
    local resources=class=="RESOURCE"
    local db=E.Config()
    local bank=resources and db.content.resources or E.ClassBank(db,class)
    if not bank then return E.Message("Unknown crest class.") end
    local choices=E.CrestChoices(resources and "resources" or "spells",class)
    local selected
    for _,choice in ipairs(choices) do
        if not key or choice[1]:lower()==key:lower() then selected=choice;break end
    end
    if not selected then return E.Message("Unknown crest for "..class..".") end
    key=selected[1]
    if E.panel and E.panel:IsShown() then
        if not E.FlushPlacementInputs() then return end
        returnToSettings=true
        E.panel.enteringCrestTest=true
        E.panel:Hide()
        E.panel.enteringCrestTest=nil
        E.Apply()
    end
    local config=E.Copy(resources and bank[key] or bank.slots[key])
    config.effects=true
    panel=panel or init()
    release()
    local id=class..":"..key
    local entry=entries[id]
    if not entry then
        local frame=CreateFrame("Frame",nil,UIParent)
        frame:SetFrameStrata("HIGH");frame:SetFrameLevel(10)
        frame:Hide();frame:EnableMouse(false);testFrames[frame]=true
        frame.crestTestWarmups={}
        entry={frame=frame,art=frame:CreateTexture(nil,"ARTWORK"),alpha=1,crestTest=true,
            class=class,side=key,setKey=resources and "resources" or "spells"}
        entries[id]=entry
    end
    session={entry=entry,held={},auras={buff={},proc={}},spells={},offset=0}
    entry.config=config
    local w,h,cx,cy=E.GetCapGeometry(config,config.flip)
    entry.frame:SetSize(w,h)
    entry.art:SetSize(225*E.CrestScale(config.size),225*E.CrestScale(config.size))
    entry.art:ClearAllPoints()
    entry.art:SetPoint("CENTER",entry.frame,"CENTER",-cx,-cy);entry.art:SetAlpha(0)
    E.Place(entry,config)
    updateOverlap()
    dockBar()
    entry.frame:Show()
    panel:Show()
    E.UpdateEffects(entry,config);E.UpdateResource(entry,config)
    for _,row in ipairs(E.GetStudioState(config).spells) do
        if not resources then session.spells[#session.spells+1]=resolve(row.spell,class,key) end
    end
    panel.select:SetText("Test Ã‚Â· "..(resources and "Resources" or E.ClassSpecs[class].name).." Ã‚Â· "..selected[2].."  v")
    panel.status:SetText(resources and "Resource preview" or (#session.spells==0 and "No spells added in Desktop Studio" or "Click a spell to simulate"))
    renderBar()
    return entry,panel
end

local apply=E.Apply
function E.Apply()
    apply()
    if session then updateOverlap();dockBar() end
end

local openOptions=E.OpenOptions
function E.OpenOptions()
    if InCombatLockdown() then return end
    returnToSettings=nil
    if session then panel:Hide() end
    return openOptions()
end

local refreshResources=E.RefreshResources
function E.RefreshResources()
    refreshResources()
    if session and session.entry.setKey=="resources" then
        E.UpdateResource(session.entry,session.entry.config)
    end
end

local previous=SlashCmdList.EPICAST
SlashCmdList.EPICAST=function(text,...)
    local command=(text or ""):lower():match("^%s*(.-)%s*$")
    if command=="test off" then if panel then panel:Hide() end;return end
    if command=="test" then return E.OpenCrestTest() end
    local class,key=command:match("^test%s+([%a]+)[:%s]+([%w]+)$")
    if class then return E.OpenCrestTest(class,key) end
    return previous(text,...)
end

end,"",0)
end
