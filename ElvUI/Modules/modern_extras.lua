local E = unpack(select(2, ...))
local NP = E:GetModule('NamePlates')
local UF = E:GetModule('UnitFrames')
local CH = E:GetModule('Chat')
local AB = E:GetModule('ActionBars')
local S = E:GetModule('Skins')
local TT = E:GetModule('Tooltip')
local A = E:GetModule('Auras')
local LAB = LibStub('LibActionButton-1.0-ElvUI')
local WHITE = [[Interface\Buttons\WHITE8X8]]

-- These overlays are tied to existing fills or backdrops, never to mouseover.
local bars = setmetatable({}, { __mode = 'k' })
local panels = setmetatable({}, { __mode = 'k' })
local actions = setmetatable({}, { __mode = 'k' })
local items = setmetatable({}, { __mode = 'k' })
local auraIcons = setmetatable({}, { __mode = 'k' })
local auraDeferred, auraPending
local extras = {}
E.ModernExtras = extras
local function settings() return E.db and E.db.unitframe and E.db.unitframe.modern end
local function bounded(value, fallback, maximum)
    local n=tonumber(value)
    if not n or n~=n then n=fallback end
    return math.max(0,math.min(maximum,n))
end
local function strength(db,key) return bounded(db and db[key],1,2) end
local function isForbidden(frame) return frame.IsForbidden and frame:IsForbidden() end

local updateIconFrame
local updateBar
updateBar=function(bar, state)
    if isForbidden(bar) then return end
	local db = settings()
	local enabled = db and db[state.option]
	local fill = bar:GetStatusBarTexture()
	if enabled and fill and not state.texture then
		local t = bar:CreateTexture(nil, 'ARTWORK', nil, 2)
		t:SetTexture(WHITE)
		t:SetGradientAlpha('VERTICAL', 0, 0, 0, 0.32, 1, 1, 1, 0.15)
		state.texture = t
	end
	if state.texture then
		if enabled and fill then
			state.texture:SetAllPoints(fill)
            local amount=strength(db,state.option=='nameplateGloss' and 'nameplateDepthStrength' or 'statusDepthStrength')
            state.texture:SetGradientAlpha('VERTICAL',0,0,0,math.min(1,.32*amount),1,1,1,math.min(1,.15*amount))
			state.texture:Show()
		else
			state.texture:Hide()
		end
	end
    local borderKey=state.option=='nameplateGloss' and 'nameplateBorder' or 'statusBorder'
    updateIconFrame(bar,bar,state,db and db[borderKey] and fill,db,'statusBorder')
end
function extras:ShadeBar(bar, option)
	if not bar then return end
	local state = bars[bar]
	if not state then state = { option = option }; bars[bar] = state end
	updateBar(bar, state)
end

-- Shared, static inset geometry for bag and aura icons. No OnUpdate or hover script.
updateIconFrame=function(owner,icon,state,enabled,db,prefix)
    if enabled and not state.iconFrame then
        state.iconFrame={}
        for i=1,4 do
            local edge=owner:CreateTexture(nil,'OVERLAY',nil,2)
            edge:SetTexture(WHITE);state.iconFrame[i]=edge
        end
    end
    local edges=state.iconFrame
    if not edges then return end
    if not enabled then for _,edge in ipairs(edges) do edge:Hide() end;return end
    local color=type(db[prefix..'Color'])=='table' and db[prefix..'Color'] or nil
    local fallback=E.media and E.media.rgbvaluecolor
    local r=bounded(color and color.r,fallback and fallback[1] or 1,1)
    local g=bounded(color and color.g,fallback and fallback[2] or 1,1)
    local b=bounded(color and color.b,fallback and fallback[3] or 1,1)
    local alpha=bounded(db[prefix..'Alpha'],.8,1)
    local thickness=math.max(1,bounded(db[prefix..'Thickness'],2,4))
    local inset=bounded(db[prefix..'Inset'],1,4)
    for _,edge in ipairs(edges) do edge:SetVertexColor(r,g,b,alpha);edge:Show() end
    if state.iconFrameTarget~=icon or state.iconFrameInset~=inset then
        for _,edge in ipairs(edges) do edge:ClearAllPoints() end
        edges[1]:SetPoint('TOPLEFT',icon,'TOPLEFT',inset,-inset);edges[1]:SetPoint('TOPRIGHT',icon,'TOPRIGHT',-inset,-inset)
        edges[2]:SetPoint('BOTTOMLEFT',icon,'BOTTOMLEFT',inset,inset);edges[2]:SetPoint('BOTTOMRIGHT',icon,'BOTTOMRIGHT',-inset,inset)
        edges[3]:SetPoint('TOPLEFT',icon,'TOPLEFT',inset,-inset);edges[3]:SetPoint('BOTTOMLEFT',icon,'BOTTOMLEFT',inset,inset)
        edges[4]:SetPoint('TOPRIGHT',icon,'TOPRIGHT',-inset,-inset);edges[4]:SetPoint('BOTTOMRIGHT',icon,'BOTTOMRIGHT',-inset,inset)
        state.iconFrameTarget=icon;state.iconFrameInset=inset
    end
    if state.iconFrameThickness~=thickness then
        edges[1]:SetHeight(thickness);edges[2]:SetHeight(thickness);edges[3]:SetWidth(thickness);edges[4]:SetWidth(thickness)
        state.iconFrameThickness=thickness
    end
end

-- Normal (not mouseover) shading, scoped to ElvUI LAB buttons. Masque is left alone.
-- Defer texture/frame mutations while secure action buttons may be locked down.
local updateAction,actionDeferred,actionPending
local function queueActionRefresh()
    if actionPending then return end
    actionPending=true
    if not actionDeferred then
        actionDeferred=CreateFrame('Frame')
        actionDeferred:SetScript('OnEvent',function(self)
            self:UnregisterEvent('PLAYER_REGEN_ENABLED');actionPending=false
            for button,state in pairs(actions) do updateAction(button,state) end
        end)
    end
    actionDeferred:RegisterEvent('PLAYER_REGEN_ENABLED')
end
updateAction=function(button, state)
    if isForbidden(button) then return end
    if InCombatLockdown and InCombatLockdown() then queueActionRefresh();return end
	local db = settings()
	local icon = button.icon
	local enabled = db and db.actionbarFinish and not button.useMasque and not button.MasqueSkinned
	local visible = enabled and icon and icon:IsShown()
	if visible and not state.texture then
		local t = button:CreateTexture(nil, 'ARTWORK', nil, 1)
		t:SetTexture(WHITE)
		t:SetAllPoints(icon)
		t:SetGradientAlpha('VERTICAL', 0, 0, 0, 0.38, 1, 1, 1, 0.22)
		state.texture = t;state.textureTarget=icon
	end
	if state.texture then
		if visible then
            if state.textureTarget~=icon then state.texture:SetAllPoints(icon);state.textureTarget=icon end
            local amount=strength(db,'actionDepthStrength')
			if db.boldFinish then state.texture:SetGradientAlpha('VERTICAL', 0.02, 0.01, 0.06, math.min(1,.55*amount), 0.95, 0.83, 1, math.min(1,.24*amount))
			else state.texture:SetGradientAlpha('VERTICAL', 0, 0, 0, math.min(1,.38*amount), 1, 1, 1, math.min(1,.22*amount)) end
			state.texture:Show()
		else state.texture:Hide() end
	end
	-- A fine inset highlight, independent of icon shading and never mouse-driven.
	local trimVisible = db and db.actionbarTrim and icon and icon:IsShown() and not button.useMasque and not button.MasqueSkinned
	if trimVisible and not state.trim then
		local t = button:CreateTexture(nil, 'OVERLAY', nil, 1)
		t:SetTexture(WHITE)
		t:SetPoint('TOPLEFT', icon, 'TOPLEFT', 2, -2)
		t:SetPoint('TOPRIGHT', icon, 'TOPRIGHT', -2, -2)
		t:SetHeight(1)
		state.trim = t;state.trimTarget=icon
	end
	if state.trim then
		if trimVisible then
            if state.trimTarget~=icon then
                state.trim:ClearAllPoints();state.trim:SetPoint('TOPLEFT',icon,'TOPLEFT',2,-2);state.trim:SetPoint('TOPRIGHT',icon,'TOPRIGHT',-2,-2);state.trimTarget=icon
            end
            local custom=type(db.actionTrimColor)=='table' and db.actionTrimColor or nil
            local c=E.media and E.media.rgbvaluecolor
            local alpha=math.max(0,math.min(1,tonumber(db.actionTrimAlpha) or 0.65))
            state.trim:SetHeight(math.max(1,math.min(4,tonumber(db.actionTrimHeight) or 1)))
            state.trim:SetVertexColor(custom and custom.r or (c and c[1] or 1),custom and custom.g or (c and c[2] or 1),custom and custom.b or (c and c[3] or 1),alpha)
			state.trim:Show()
		else state.trim:Hide() end
	end
    -- Optional static four-sided inset frame. No hover scripts or timers.
    local borderVisible=db and db.actionBorder and icon and icon:IsShown() and not button.useMasque and not button.MasqueSkinned
    if borderVisible and not state.border then
        state.border={}
        for i=1,4 do
            local edge=button:CreateTexture(nil,'OVERLAY',nil,2)
            edge:SetTexture(WHITE);state.border[i]=edge
        end
    end
    if state.border then
        if borderVisible then
            local edges=state.border
            local inset=bounded(db.actionBorderInset,1,4)
            local thickness=math.max(1,bounded(db.actionBorderThickness,2,4))
            local alpha=bounded(db.actionBorderAlpha,.8,1)
            local c=type(db.actionBorderColor)=='table' and db.actionBorderColor or nil
            local fallback=E.media and E.media.rgbvaluecolor
            local r=bounded(c and c.r,fallback and fallback[1] or 1,1)
            local g=bounded(c and c.g,fallback and fallback[2] or 1,1)
            local b=bounded(c and c.b,fallback and fallback[3] or 1,1)
            for _,edge in ipairs(edges) do edge:SetVertexColor(r,g,b,alpha);edge:Show() end
            if state.borderIcon~=icon or state.borderInset~=inset then
                for _,edge in ipairs(edges) do edge:ClearAllPoints() end
                edges[1]:SetPoint('TOPLEFT',icon,'TOPLEFT',inset,-inset);edges[1]:SetPoint('TOPRIGHT',icon,'TOPRIGHT',-inset,-inset)
                edges[2]:SetPoint('BOTTOMLEFT',icon,'BOTTOMLEFT',inset,inset);edges[2]:SetPoint('BOTTOMRIGHT',icon,'BOTTOMRIGHT',-inset,inset)
                edges[3]:SetPoint('TOPLEFT',icon,'TOPLEFT',inset,-inset);edges[3]:SetPoint('BOTTOMLEFT',icon,'BOTTOMLEFT',inset,inset)
                edges[4]:SetPoint('TOPRIGHT',icon,'TOPRIGHT',-inset,-inset);edges[4]:SetPoint('BOTTOMRIGHT',icon,'BOTTOMRIGHT',-inset,inset)
                state.borderIcon=icon;state.borderInset=inset
            end
            if state.borderThickness~=thickness then
                edges[1]:SetHeight(thickness);edges[2]:SetHeight(thickness);edges[3]:SetWidth(thickness);edges[4]:SetWidth(thickness)
                state.borderThickness=thickness
            end
        else for _,edge in ipairs(state.border) do edge:Hide() end end
    end
end
local function styleAction(button)
	if not button or not button.__LAB_Version or not button.icon then return end
	local state = actions[button]
	if not state then state = {}; actions[button] = state end
	updateAction(button, state)
end
LAB.RegisterCallback(extras, 'OnButtonUpdate', function(_, button)
	local state = actions[button]
	if state then updateAction(button, state) end
end)
hooksecurefunc(AB, 'StyleButton', function(_, button) styleAction(button) end)

-- Aura finishes are event/configuration-driven, without touching cooldowns, scripts or secure attributes.
local function queueAuraRefresh()
    if auraPending then return end
    auraPending=true
    if not auraDeferred then
        auraDeferred=CreateFrame('Frame')
        auraDeferred:SetScript('OnEvent',function(self)
            self:UnregisterEvent('PLAYER_REGEN_ENABLED');auraPending=false
            for button,state in pairs(auraIcons) do extras:UpdateAuraFinish(button,state) end
        end)
    end
    auraDeferred:RegisterEvent('PLAYER_REGEN_ENABLED')
end
function extras:UpdateAuraFinish(button,state)
    if isForbidden(button) then return end
    local db=settings();if not db then return end
    local masque=button.__MSQ_BaseFrame or button.MasqueSkinned or button.useMasque
    if state.option=='playerAuraFinish' then
        local private=E.private and E.private.auras and E.private.auras.masque
        if private and (state.filter=='HELPFUL' and private.buffs or state.filter=='HARMFUL' and private.debuffs) then masque=true end
    end
    local enabled=db[state.option] and not masque
    if InCombatLockdown and InCombatLockdown() then queueAuraRefresh();return end
    if enabled and not state.texture then
        local t=button:CreateTexture(nil,state.layer,nil,1)
        t:SetTexture(WHITE);t:SetAllPoints(state.icon);state.texture=t;state.textureTarget=state.icon
    end
    if state.texture then
        if enabled then
            if state.textureTarget~=state.icon then state.texture:SetAllPoints(state.icon);state.textureTarget=state.icon end
            local strength=math.max(0,math.min(1,tonumber(db.auraFinishStrength) or 0.6))
            state.texture:SetGradientAlpha('VERTICAL',0,0,0,.45*strength,1,1,1,.3*strength)
            state.texture:Show()
        else state.texture:Hide() end
    end
    local borderKey=state.option=='playerAuraFinish' and 'playerAuraBorder' or 'unitAuraBorder'
    updateIconFrame(button,state.icon,state,db[borderKey] and not masque,db,'auraBorder')
end
function extras:RegisterAuraFinish(button,icon,option,layer,filter)
    if not button or not icon then return end
    local state=auraIcons[button]
    if not state then state={};auraIcons[button]=state end
    state.icon=icon;state.option=option;state.layer=layer;state.filter=filter
    self:UpdateAuraFinish(button,state)
end
if UF.Construct_AuraIcon then
    hooksecurefunc(UF,'Construct_AuraIcon',function(_,button) if button then extras:RegisterAuraFinish(button,button.icon,'unitAuraFinish','ARTWORK') end end)
end
if A and A.CreateIcon then
    hooksecurefunc(A,'CreateIcon',function(_,button)
        if not button then return end
        local parent=button:GetParent();local filter=parent and parent:GetAttribute('filter')
        extras:RegisterAuraFinish(button,button.texture,'playerAuraFinish','BORDER',filter)
    end)
end

-- Item icons are updated only when the bag reports a slot change, not per frame.
local updateItem,itemDeferred,itemPending
local function queueItemRefresh()
    if itemPending then return end
    itemPending=true
    if not itemDeferred then
        itemDeferred=CreateFrame('Frame')
        itemDeferred:SetScript('OnEvent',function(self)
            self:UnregisterEvent('PLAYER_REGEN_ENABLED');itemPending=false
            for slot,state in pairs(items) do updateItem(slot,state) end
        end)
    end
    itemDeferred:RegisterEvent('PLAYER_REGEN_ENABLED')
end
updateItem=function(slot, state)
    if isForbidden(slot) then return end
    if InCombatLockdown and InCombatLockdown() then queueItemRefresh();return end
	local db = settings()
	local icon = slot.iconTexture
	local visible = db and db.bagIconFinish and state.present and icon and not slot.MasqueSkinned and not slot.useMasque
	if visible and not state.texture then
		local t = slot:CreateTexture(nil, 'ARTWORK', nil, 1)
		t:SetTexture(WHITE)
		t:SetAllPoints(icon)
		t:SetGradientAlpha('VERTICAL', 0, 0, 0, 0.34, 1, 1, 1, 0.18)
		state.texture = t;state.textureTarget=icon
	end
	if state.texture then if visible then
        if state.textureTarget~=icon then state.texture:SetAllPoints(icon);state.textureTarget=icon end
        local amount=strength(db,'bagDepthStrength')
        state.texture:SetGradientAlpha('VERTICAL',0,0,0,math.min(1,.34*amount),1,1,1,math.min(1,.18*amount))
        state.texture:Show() else state.texture:Hide() end end
    local borderVisible=db and db.bagIconBorder and state.present and icon and not slot.MasqueSkinned and not slot.useMasque
    updateIconFrame(slot,icon,state,borderVisible,db,'bagBorder')
end
function extras:ShadeItem(slot, present)
	if not slot or not slot.iconTexture then return end
	local state = items[slot]
	if not state then state = {}; items[slot] = state end
	state.present = present and true or false
	updateItem(slot, state)
end

local function updatePanel(panel, state)
    if isForbidden(panel) then return end
	local db = settings()
	local enabled = db and db[state.option]
	local accented = db and db.accentEdges
	local _, _, _, alpha = panel:GetBackdropColor()
	alpha = alpha or 0
	if enabled and not state.texture then
		local t = panel:CreateTexture(nil, 'BACKGROUND', nil, 2)
		t:SetTexture(WHITE)
		t:SetAllPoints(panel)
		t:SetGradientAlpha('VERTICAL', 0, 0, 0, 0.26, 1, 1, 1, 0.13)
		state.texture = t
	end
	if state.texture then
        if enabled then
            local amount=strength(db,state.option=='tooltipFinish' and 'tooltipDepthStrength' or 'panelDepthStrength')
            state.texture:SetGradientAlpha('VERTICAL',0,0,0,math.min(1,.26*amount),1,1,1,math.min(1,.13*amount))
            state.texture:SetAlpha(alpha);state.texture:Show()
        else state.texture:Hide() end
	end
	if accented and not state.edge then
		local edge = panel:CreateTexture(nil, 'BACKGROUND', nil, 3)
		edge:SetTexture(WHITE)
		edge:SetPoint('TOPLEFT', panel, 'TOPLEFT', 1, -1)
		edge:SetPoint('TOPRIGHT', panel, 'TOPRIGHT', -1, -1)
		edge:SetHeight(2)
		state.edge = edge
	end
	if db and db.panelLowerEdge and not state.lower then
		local lower = panel:CreateTexture(nil, 'BACKGROUND', nil, 3)
		lower:SetTexture(WHITE)
		lower:SetPoint('BOTTOMLEFT', panel, 'BOTTOMLEFT', 2, 2)
		lower:SetPoint('BOTTOMRIGHT', panel, 'BOTTOMRIGHT', -2, 2)
		lower:SetHeight(1)
		state.lower = lower
	end
	if state.lower then
		if db and db.panelLowerEdge then
            local c = E.media and E.media.rgbvaluecolor
            local custom=type(db.panelAccentColor)=='table' and db.panelAccentColor or nil
            state.lower:SetVertexColor(bounded(custom and custom.r,c and c[1] or 1,1),bounded(custom and custom.g,c and c[2] or 1,1),bounded(custom and custom.b,c and c[3] or 1,1),bounded(db.panelLowerAlpha,.3,1))
			state.lower:SetAlpha(alpha)
			state.lower:Show()
		else state.lower:Hide() end
	end
	if state.edge then
		if accented then
            local color = E.media and E.media.rgbvaluecolor
            local custom=type(db.panelAccentColor)=='table' and db.panelAccentColor or nil
            state.edge:SetHeight(bounded(db.panelAccentHeight,2,4))
            state.edge:SetVertexColor(bounded(custom and custom.r,color and color[1] or 1,1),bounded(custom and custom.g,color and color[2] or 1,1),bounded(custom and custom.b,color and color[3] or 1,1),bounded(db.panelAccentAlpha,.65,1))
			state.edge:SetAlpha(alpha)
			state.edge:Show()
		else state.edge:Hide() end
	end
end

function extras:ShadePanel(panel, option)
	if not panel or not panel.GetBackdropColor or (panel.IsForbidden and panel:IsForbidden()) then return end
	local state = panels[panel]
	if not state then
		state = { option = option or 'panelGloss' }; panels[panel] = state
		hooksecurefunc(panel, 'SetBackdropColor', function(self) updatePanel(self, panels[self]) end)
	end
	updatePanel(panel, state)
end

-- Animate a settings tab only on an actual click, with no permanent OnUpdate.
function extras:AnimateTab(content)
	local db = settings()
	if not db or not db.tabAnimation or not content then return end
	if not content.modernTabAnimation then
		local group = content:CreateAnimationGroup()
		local fade = group:CreateAnimation('Alpha')
		fade:SetFromAlpha(0.72)
		fade:SetToAlpha(1)
		fade:SetDuration(0.14)
		content.modernTabAnimation = group
	end
	content.modernTabAnimation:Stop()
	content.modernTabAnimation:Play()
end
function extras:Refresh()
	for button, state in pairs(actions) do updateAction(button, state) end
	for slot, state in pairs(items) do updateItem(slot, state) end
	for button, state in pairs(auraIcons) do self:UpdateAuraFinish(button,state) end
	for bar, state in pairs(bars) do updateBar(bar, state) end
	for panel, state in pairs(panels) do updatePanel(panel, state) end
end

hooksecurefunc(NP, 'ConfigureElement_HealthBar', function(_, frame) extras:ShadeBar(frame.HealthBar, 'nameplateGloss') end)
hooksecurefunc(NP, 'ConfigureElement_PowerBar', function(_, frame) extras:ShadeBar(frame.PowerBar, 'barGloss') end)
hooksecurefunc(NP, 'ConfigureElement_CastBar', function(_, frame) extras:ShadeBar(frame.CastBar, 'barGloss') end)
hooksecurefunc(UF, 'Configure_Castbar', function(_, frame) extras:ShadeBar(frame.Castbar, 'barGloss') end)
hooksecurefunc(TT, 'SetStyle', function(_, tooltip)
	if tooltip and not tooltip:IsForbidden() then extras:ShadePanel(tooltip, 'tooltipFinish') end
end)
hooksecurefunc(S, 'HandleButton', function(_, frame) extras:ShadePanel(frame, 'buttonFinish') end)
hooksecurefunc(S, 'HandleEditBox', function(_, frame) if frame then extras:ShadePanel(frame.backdrop, 'inputFinish') end end)
hooksecurefunc(S, 'HandleDropDownBox', function(_, frame) if frame then extras:ShadePanel(frame.backdrop, 'inputFinish') end end)
hooksecurefunc(S, 'HandleCheckBox', function(_, frame, noBackdrop) if frame then extras:ShadePanel(noBackdrop and frame or frame.backdrop, 'inputFinish') end end)
hooksecurefunc(S, 'HandleSliderFrame', function(_, frame) if frame then extras:ShadePanel(frame.backdrop, 'sliderFinish') end end)
hooksecurefunc(S, 'HandleTab', function(_, tab) if tab then extras:ShadePanel(tab.backdrop, 'tabFinish') end end)
hooksecurefunc(CH, 'PositionChat', function()
	if LeftChatPanel then extras:ShadePanel(LeftChatPanel.backdrop) end
	if RightChatPanel then extras:ShadePanel(RightChatPanel.backdrop) end
end)
hooksecurefunc(E, 'UpdateAll', function() extras:Refresh() end)
