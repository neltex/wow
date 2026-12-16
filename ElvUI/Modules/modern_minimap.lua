local E = unpack(select(2, ...))
local WHITE = [[Interface\Buttons\WHITE8X8]]
local hud, title, deck, tools = nil, nil, nil, {}
local accentParts, backgroundParts = {}, {}
local events = CreateFrame('Frame')
local function opts() return E.db and E.db.unitframe and E.db.unitframe.modern end
local function zone()
    if title then
        local name = GetMinimapZoneText() or ''
        if title.lastZone ~= name then
            title.lastZone = name; title:SetText(name)
            local db=opts()
            if db and db.heroMapAnimation and title.zoneFade then title.zoneFade:Stop(); title.zoneFade:Play() end
        end
    end
end
local function rect(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(WHITE); t:SetVertexColor(r, g, b, a)
    return t
end
local function palettePart(list,texture,r,g,b,a)
    list[#list+1]={texture=texture,r=r,g=g,b=b,a=a}
    return texture
end
local function recolor()
    local db=opts();if not db then return end
    local accent=type(db.mapFrameAccent)=='table' and db.mapFrameAccent or nil
    local background=type(db.mapFrameBackground)=='table' and db.mapFrameBackground or nil
    local alpha=math.max(0,math.min(1,tonumber(db.mapFrameBackgroundAlpha) or 1))
    local text=type(db.mapFrameTextColor)=='table' and db.mapFrameTextColor or nil
    if title then title:SetTextColor(text and text.r or .9,text and text.g or .85,text and text.b or 1) end
    for _,v in ipairs(accentParts) do v.texture:SetVertexColor(accent and accent.r or v.r,accent and accent.g or v.g,accent and accent.b or v.b,v.a) end
    for _,v in ipairs(backgroundParts) do v.texture:SetVertexColor(background and background.r or v.r,background and background.g or v.g,background and background.b or v.b,v.a*alpha) end
end
local function line(parent, anchor1, anchor2, height, r, g, b, a)
    local t = palettePart(accentParts,rect(parent, 'ARTWORK', r, g, b, a),r,g,b,a)
    t:SetPoint(anchor1, parent, anchor1); t:SetPoint(anchor2, parent, anchor2); t:SetHeight(height)
    return t
end
local function createButton(label, tip, x, fn)
    local b = CreateFrame('Button', nil, deck)
    b:SetSize(25, 21); b:SetPoint('LEFT', deck, 'LEFT', x, 0)
    local bg = palettePart(backgroundParts,rect(b, 'BACKGROUND', 0.07, 0.065, 0.12, 0.95),0.07,0.065,0.12,0.95); bg:SetAllPoints(b)
    local edge = palettePart(accentParts,rect(b, 'ARTWORK', 0.65, 0.48, 0.95, 0.9),0.65,0.48,0.95,0.9)
    edge:SetPoint('BOTTOMLEFT', b, 'BOTTOMLEFT', 1, 0); edge:SetPoint('BOTTOMRIGHT', b, 'BOTTOMRIGHT', -1, 0); edge:SetHeight(2)
    local text = b:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall'); text:SetPoint('CENTER', 0, 0); text:SetText(label); text:SetTextColor(0.92, 0.9, 1)
    b:SetScript('OnClick', fn)
    b:SetScript('OnEnter', function(self) GameTooltip:SetOwner(self, 'ANCHOR_LEFT'); GameTooltip:SetText(tip); GameTooltip:Show() end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    tools[#tools+1] = b
end
local function build()
    if hud or not Minimap or not E.private or not E.private.general or not E.private.general.minimap.enable then return end
    hud = CreateFrame('Frame', nil, Minimap)
    hud:SetAllPoints(Minimap); hud:SetFrameLevel(Minimap:GetFrameLevel() + 4); hud:EnableMouse(false)
    local header = palettePart(backgroundParts,rect(hud, 'BACKGROUND', 0.025, 0.023, 0.055, 0.88),0.025,0.023,0.055,0.88)
    header:SetPoint('TOPLEFT', hud, 'TOPLEFT', 0, 0); header:SetPoint('TOPRIGHT', hud, 'TOPRIGHT', 0, 0); header:SetHeight(24)
    local footer = palettePart(backgroundParts,rect(hud, 'BACKGROUND', 0.025, 0.023, 0.055, 0.85),0.025,0.023,0.055,0.85)
    footer:SetPoint('BOTTOMLEFT', hud, 'BOTTOMLEFT', 0, 0); footer:SetPoint('BOTTOMRIGHT', hud, 'BOTTOMRIGHT', 0, 0); footer:SetHeight(5)
    line(hud, 'TOPLEFT', 'TOPRIGHT', 3, 0.62, 0.39, 0.95, 1)
    line(hud, 'BOTTOMLEFT', 'BOTTOMRIGHT', 2, 0.62, 0.39, 0.95, 1)
    for _, side in ipairs({'LEFT','RIGHT'}) do
        local edge=palettePart(accentParts,rect(hud, 'ARTWORK', 0.42, 0.30, 0.7, 0.85),0.42,0.30,0.7,0.85)
        edge:SetPoint('TOP'..side, hud, 'TOP'..side, 0, -3); edge:SetPoint('BOTTOM'..side, hud, 'BOTTOM'..side, 0, 2); edge:SetWidth(2)
    end
    local marker=palettePart(accentParts,rect(hud, 'OVERLAY', 0.80, 0.65, 1, 1),0.80,0.65,1,1)
    marker:SetPoint('TOPLEFT', hud, 'TOPLEFT', 6, -10); marker:SetSize(4, 4)
    title = hud:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
    title:SetPoint('TOPLEFT', hud, 'TOPLEFT', 15, -7); title:SetPoint('TOPRIGHT', hud, 'TOPRIGHT', -5, -7)
    title:SetJustifyH('LEFT'); title:SetTextColor(0.9, 0.85, 1)
    title.zoneFade=title:CreateAnimationGroup()
    local fade=title.zoneFade:CreateAnimation('Alpha'); fade:SetFromAlpha(0.25); fade:SetToAlpha(1); fade:SetDuration(0.25)
    deck = CreateFrame('Frame', nil, hud)
    deck:SetSize(84, 23); deck:SetPoint('BOTTOMLEFT', hud, 'BOTTOMLEFT', 5, 8)
    deck:SetFrameLevel(hud:GetFrameLevel()+1); deck:EnableMouse(false)
    createButton('M', 'World map', 0, function() if ToggleWorldMap then ToggleWorldMap() end end)
    createButton('+', 'Zoom in', 28, function() if Minimap:GetZoom() < Minimap:GetZoomLevels()-1 then Minimap:SetZoom(Minimap:GetZoom()+1) end end)
    createButton('-', 'Zoom out', 56, function() if Minimap:GetZoom() > 0 then Minimap:SetZoom(Minimap:GetZoom()-1) end end)
    zone()
end
local function refresh()
    local db=opts()
    if not db then return end
    if (db.heroMinimap or db.heroMapTools) and not hud and InCombatLockdown and InCombatLockdown() then return end
    if db.heroMinimap or db.heroMapTools then build() end
    if not hud then return end
    -- The frame carries both parts so the toolbar can be used independently.
    if db.heroMinimap or db.heroMapTools then hud:Show() else hud:Hide() end
    if db.heroMinimap then
        for _,region in ipairs({hud:GetRegions()}) do region:Show() end
    else
        for _,region in ipairs({hud:GetRegions()}) do region:Hide() end
    end
    if db.heroMapTools then deck:Show() else deck:Hide() end
    if db.heroMinimap and db.mapFrameTitle~=false then title:Show() else title:Hide() end
    recolor()
    zone()
end
E.ModernMinimapRefresh = refresh
local module = E:NewModule('ModernMinimap')
function module:Initialize()
    events:RegisterEvent('PLAYER_REGEN_ENABLED'); events:RegisterEvent('ZONE_CHANGED_NEW_AREA'); events:RegisterEvent('ZONE_CHANGED'); events:RegisterEvent('ZONE_CHANGED_INDOORS')
    events:SetScript('OnEvent', function(_, event) if event == 'PLAYER_REGEN_ENABLED' then refresh() else zone() end end)
    refresh()
end
E:RegisterModule(module:GetName(), function() module:Initialize() end)
hooksecurefunc(E, 'UpdateAll', refresh)
