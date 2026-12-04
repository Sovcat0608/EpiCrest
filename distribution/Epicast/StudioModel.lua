local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("StudioModel.lua",function(...)
local Desktop
local _,E=...
E.BindingKinds={{"success","Cast succeeds"},{"cast","While casting"},{"channel","While channeling"},{"pulse","Channel pulse"},{"buff","While buff active"},{"proc","While proc glows"}}
local _,E=...
-- Authoring metadata lives beside the effect rows, exclusively in crest bakes
-- and developer RAM. It never enters the player preference schema.
function E.GetArtworkLayers(c)
 if c.art=="druidRestoration" and E.RestorationSegments then return E.RestorationSegments end
 if E.DruidArtworks[c.art]or E.MageRebootArtworks[c.art]then
  return{{id="artwork",name="Crest artwork",motion="Six-second hover"}}
 end
 return{}
end
E.ArtworkBindingKinds={{"channel","Channel"},{"impact","Impact"}}
function E.GetStudioBindingKinds(layer)
 if layer.kind=="effect"then return E.BindingKinds end
 local choices={}
 for _,v in ipairs(E.ArtworkBindingKinds)do
  for _,kind in ipairs(layer.states or{})do if kind==v[1]then choices[#choices+1]=v;break end end
 end
 return choices
end
function E.CanBindStudioLayer(layer)return layer and(layer.kind=="effect"or #(layer.states or{})>0)end
function E.GetStudioLayerBindings(layer)
 if not layer then return{}end
 return layer.kind=="artwork" and layer.bindings or E.GetEffectBindings(layer.row)
end
function E.ResolveStudioBindingTrack(layer,binding)
 local names=layer.bindingTrackNames
 if not names then return end
 local track=binding.track
 if track==nil then track=layer.defaultBindingTrack end
 if names[track]then return track end
end
function E.GetStudioTrackMapping(layer,bindings,track,kind)
 for i,binding in ipairs(bindings)do
  if binding.kind==kind and E.ResolveStudioBindingTrack(layer,binding)==track then return i end
 end
end
function E.StudioLayerHasSpell(layer,spell)
 for _,binding in ipairs(E.GetStudioLayerBindings(layer))do
  if binding.spell:lower()==spell:lower()then return true end
 end
 return false
end
function E.GetArtworkMapping(link,state,kind)
 for i,mapping in ipairs(link.mappings)do
  if mapping.state==state and mapping.kind==kind then return i end
 end
end
function E.EffectLayerID(row,index)return row.layerID or("fx"..index)end
local function spellKey(s)return s:lower()end
function E.GetStudioState(c)
 local rows=E.GetAddedEffects(c)
 local segmented=c.art=="druidRestoration"and E.RestorationSegments
 if rows.studio then
  local old=rows.studio
  if not segmented or old.artworkBindings then return old end
  local state={order={},artwork={},spells=old.spells,artworkBindings={}}
  for _,id in ipairs(old.order)do
   if id=="artwork"then
    for _,a in ipairs(segmented)do
     state.order[#state.order+1]=a.id
     local shared=old.artwork.artwork
     state.artwork[a.id]={enabled=a.enabled~=false and shared.enabled~=false,opacity=shared.opacity}
    end
   else state.order[#state.order+1]=id end
  end
  return state
 end
 local state={order={},artwork={},spells={}};local seen={}
 if segmented then state.artworkBindings={}end
 for i,r in ipairs(rows)do if r.effectLayer=="back"then state.order[#state.order+1]=E.EffectLayerID(r,i)end end
 for _,a in ipairs(E.GetArtworkLayers(c))do state.order[#state.order+1]=a.id;state.artwork[a.id]={enabled=a.enabled~=false,opacity=100}end
 for i,r in ipairs(rows)do
  if r.effectLayer~="back"then state.order[#state.order+1]=E.EffectLayerID(r,i)end
  for _,b in ipairs(E.GetEffectBindings(r))do
   if b.spell~=""and not seen[spellKey(b.spell)]then
    seen[spellKey(b.spell)]=true;state.spells[#state.spells+1]={id="spell"..(#state.spells+1),spell=b.spell}
   end
  end
 end
 return state
end
function E.GetStudioLayers(c)
 local state=E.GetStudioState(c);local byID,result={},{}
 for _,a in ipairs(E.GetArtworkLayers(c))do
  byID[a.id]={id=a.id,name=a.name,kind="artwork",settings=state.artwork[a.id]or{enabled=a.enabled~=false,opacity=100},
   motion=a.motion or "Crest hover",states=a.states,bindings=state.artworkBindings and state.artworkBindings[a.id] or {}}
 end
 for i,r in ipairs(E.GetAddedEffects(c))do
  local id=E.EffectLayerID(r,i);byID[id]={id=id,name=r.name,kind="effect",row=r,index=i}
 end
 local function take(id)local layer=byID[id];if layer then result[#result+1]=layer;layer.rank=#result;byID[id]=nil end end
 for _,id in ipairs(state.order)do take(id)end
 -- Existing v1 bakes have implicit order. Be robust to a newly added layer.
 for _,a in ipairs(E.GetArtworkLayers(c))do take(a.id)end
 for i,r in ipairs(E.GetAddedEffects(c))do take(E.EffectLayerID(r,i))end
 return result
end
function E.FindStudioLayer(c,id)
 for _,layer in ipairs(E.GetStudioLayers(c))do if layer.id==id then return layer end end
end

end,"",0)
end
