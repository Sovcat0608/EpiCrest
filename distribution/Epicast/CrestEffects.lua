local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("CrestEffects.lua",function(...)
local Desktop
local _,E=...
-- Crest definitions belong to the addon. Neither old saves nor player profiles
-- may override them. Developer edits live only in RAM while the editor is open.
local baked={}
function E.GetCrestBakeKey(c)return E.CrestOwners[c]end
local function upgradeArtwork(studio)
 for id,bindings in pairs(studio.artworkBindings or {})do
  if bindings[1] and bindings[1].kind then
   local grouped,bySpell={},{}
   for _,binding in ipairs(bindings)do
    local key=binding.spell:lower()
    local link=bySpell[key]
    if not link then
     link={spell=binding.spell,mappings={}};bySpell[key]=link;grouped[#grouped+1]=link
    end
    local kinds=binding.kind=="channel" and {"cast","channel"} or {"success"}
    for _,kind in ipairs(kinds)do link.mappings[#link.mappings+1]={state=binding.kind,kind=kind}end
   end
   studio.artworkBindings[id]=grouped
  end
 end
end
function E.RemoveRetiredFireArtwork(c,rows)
 if c.art~="mageFire" or not E.artworkByID[c.art].pending or #E.GetArtworkLayers(c)>0 then return rows end
 -- Old Fire bakes can contain native effects positioned against the retired texture.
 for _,row in ipairs(rows)do if row.followArtwork=="artwork" then row.followArtwork=nil end end
 local studio=rows.studio
 if studio then
  if studio.artwork then studio.artwork.artwork=nil end
  for i=#(studio.order or {}),1,-1 do
   if studio.order[i]=="artwork" then table.remove(studio.order,i)end
  end
 end
 return rows
end
local function definition(c)
 local key=E.GetCrestBakeKey(c);if not key then return{}end
 if not baked[key]then
  local data=E.CrestBakes[key];local rows=data and(data.effects or data)
  if not rows then
   if c.role=="resources"then local glow=E.Copy(E.AddedEffectDefaults.arcaneScroll[1]);glow.trailOpacity=35;rows={glow}
   else rows=E.AddedEffectDefaults[c.art]or{}end
  end
  local result={}
  for i=1,math.min(#rows,E.AddedEffectLimit)do
   local r=E.NormalizeAddedEffect(rows[i])
   if r then
    if c.role=="resources"then r.behavior="static";r.binding=nil;r.bindings=nil end
    if key=="MAGE:arcane"then
     for _,b in ipairs(r.bindings or {r.binding})do
      local id=tonumber(b.spell)
      if(b.kind=="proc"or b.kind=="buff")and(id==400588 or id==400589 or b.spell:lower()=="missile barrage")then b.kind="buff";if id then b.spell="400589"end end
     end
    end
    result[#result+1]=r
   end
  end
  if data and data.studio then result.studio=E.Copy(data.studio);upgradeArtwork(result.studio)end
  E.RemoveRetiredFireArtwork(c,result)
  baked[key]=result
 end
 return baked[key]
end
local function authoring()return E.devMode and E.draft and E.authorDraft and E.panel and E.panel:IsShown()end
function E.GetAddedEffects(c)
 local key=E.GetCrestBakeKey(c)
 return authoring()and E.authorDraft[key]or definition(c)
end
function E.AuthorHasChanges(equal)
 local draft,session=E.authorDraft or{},E.authorSession or{}
 for key,rows in pairs(draft)do if not equal(rows,session[key]or baked[key])then return true end end
 for key,rows in pairs(session)do if not equal(draft[key]or baked[key],rows)then return true end end
 return false
end


end,"",0)
end
