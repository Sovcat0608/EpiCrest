local _, pack = ...
if pack.QueueClassModule then
pack.QueueClassModule("MageReboot.lua",function(...)
local Desktop
local _,E=...
local prefix="Interface\\AddOns\\Epicast_Mage\\Media\\"
local function sampleSize(entry,width,art)
 local scale=entry.frame.GetEffectiveScale and entry.frame:GetEffectiveScale()
 local _,height;if GetPhysicalScreenSize then _,height=GetPhysicalScreenSize()end
 local chosen=art.sizes[#art.sizes]
 if scale and scale>0 and height and height>0 then
  local pixels=width*scale*height/768
  for _,size in ipairs(art.sizes)do if size>=pixels then chosen=size;break end end
 end
 local backing=1;while backing<chosen do backing=backing*2 end
 local uv=chosen/backing
 return chosen,{0,0,0,uv,uv,0,uv,uv}
end
local function motion(owner)
 local group=owner:CreateAnimationGroup();group:SetLooping("REPEAT")
 local legs={}
 for order=1,2 do
  local leg=group:CreateAnimation("Translation");leg:SetOrder(order);leg:SetDuration(3);leg:SetSmoothing("IN_OUT");legs[order]=leg
 end
 return {group=group,legs=legs}
end
local function pause(s)
 if s.startedAt then s.elapsed=(s.elapsed+math.max(0,GetTime()-s.startedAt))%6;s.startedAt=nil end
 s.hover:Stop()
end
function E.StopMageReboot(entry)
 local s=entry.mageReboot;if not s then return end
 pause(s);s.host:Hide()
end
function E.PlayMageReboot(entry)
 local s=entry.mageReboot;if not s or not s.enabled or not entry.frame:IsVisible()then return end
 s.host:Show()
 if s.animate and not s.startedAt then
  s.startedAt=GetTime()
  if not s.canvasHover then s.hover:Play(false,s.elapsed%6)end
 end
end
function E.UpdateMageReboot(entry,c)
 local art=E.MageRebootArtworks[c.art];local s=entry.mageReboot
 if not art then if s then s.enabled=false;E.StopMageReboot(entry)end;return end
 if not s then
  local host=CreateFrame("Frame",nil,entry.frame);host:EnableMouse(false);host:Hide()
  local texture=host:CreateTexture(nil,"ARTWORK")
  if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false)end
  if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0)end
  s={host=host,texture=texture,elapsed=0};entry.mageReboot=s
 else pause(s) end
 -- Native segmented art rewrites child anchors and UVs independently during the
 -- hover. Move all segmented paint and effects through one canvas; keep the
 -- native group off the paint when switching between artwork modes.
 local shared=not Desktop and E.GetCustomEffectCanvas and
  (entry.crestTest or c.art=="mageArcane" and E.ArcaneFloatData)
 if shared and not s.clockMotion then
  local clock=CreateFrame("Frame",nil,entry.frame)
  clock:SetSize(1,1);clock:SetPoint("CENTER",entry.frame,"CENTER");clock:EnableMouse(false)
  s.clockMotion=motion(clock)
 elseif not shared and not s.hostMotion then s.hostMotion=motion(s.host) end
 local selected=shared and s.clockMotion or s.hostMotion
 s.canvasHover=not not shared
 s.hover,s.legs=selected.group,selected.legs
 if entry.artworkPhase then s.elapsed=entry.artworkPhase elseif s.art~=c.art then s.elapsed=0 end
 s.art=c.art;s.enabled=true;s.animate=c.effects~=false;s.testHover=entry.crestTest
 local scale=E.CrestScale(c.size)
 local width,height=art.width*scale,art.height*scale
 local amplitude=s.animate and height*.012 or 0
 local size,uv=sampleSize(entry,width,art);s.textureSize=size
 s.host:SetSize(width,height);s.host:SetFrameLevel(entry.frame:GetFrameLevel()+4);s.host:SetAlpha(entry.alpha)
 s.host:ClearAllPoints()
 if shared then
  local canvas=E.GetCustomEffectCanvas(entry,width,height)
  s.host:SetPoint("CENTER",canvas,"CENTER",0,0)
 else s.host:SetPoint("CENTER",entry.art,"CENTER",0,30*scale-amplitude) end
 s.texture:SetTexture(prefix..art.name.."CASSize"..size..".png");s.texture:SetSize(width,height)
 s.texture:ClearAllPoints();s.texture:SetPoint("CENTER",s.host,"CENTER",0,0);s.texture:SetTexCoord(E.UV(uv,c.flip))
 s.legs[1]:SetOffset(0,amplitude*2);s.legs[2]:SetOffset(0,-amplitude*2)
 E.PlayMageReboot(entry)
end

E.MageRebootArtworks.mageArcane.sizes={384}

end,"",0)
end
