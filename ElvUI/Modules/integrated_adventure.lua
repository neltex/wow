local E = unpack(select(2, ...))
local M = E:NewModule('IntegratedAdventure')
local opt = function() return E.db and E.db.unitframe and E.db.unitframe.modern end
local movementEntry = {stat='MOVESPEED'}
local inserted = false
local extraRows = setmetatable({}, {__mode='k'})
local extraStats = {MASTERY=true,LIFESTEAL=true,AVOIDANCE=true,SPEED=true}
local coords, launcher, drawer, label, manager
local gearLabels, durabilityLabels = {}, {}
local proxies, stored, entries = {}, {}, {}
-- Session-only visibility changes for eligible legacy frames, keyed by frame identity.
local legacyVisibility={}
local namedVisibility={}
local deferredRestores=setmetatable({}, {__mode='k'})
local iconPage, PAGE_SIZE = 1, 36
local collected, pending, rescanQueued = false, false, false
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function statsRefresh()
    local category = PAPERDOLL_STATCATEGORIES and PAPERDOLL_STATCATEGORIES[1]
    if not category or not category.stats or not PAPERDOLL_STATINFO or not PAPERDOLL_STATINFO.MOVESPEED then return end
    local list = category.stats
    if opt().integratedStats and not inserted then
        local exists
        for _, row in ipairs(list) do if row.stat == 'MOVESPEED' then exists=true; break end end
        if not exists then list[#list+1] = movementEntry; inserted=true end
    elseif not opt().integratedStats and inserted then
        for i=#list,1,-1 do if list[i] == movementEntry then table.remove(list,i) end end
        inserted=false
    end
    -- Use the client's own stat renderers and formulas. Replace only owned entries,
    -- preserving native role restrictions and restoring the exact originals on disable.
    local enhancements=PAPERDOLL_STATCATEGORIES[2] and PAPERDOLL_STATCATEGORIES[2].stats
    if enhancements then
        for i,row in ipairs(enhancements) do
            local original=extraRows[row]
            if original and not opt().toolsStats then enhancements[i]=original;extraRows[row]=nil
            elseif opt().toolsStats and extraStats[row.stat] and row.hideAt~=nil and not original then
                local copy={};for k,v in pairs(row) do copy[k]=v end;copy.hideAt=nil
                extraRows[copy]=row;enhancements[i]=copy
            end
        end
    end
    if CharacterFrame and CharacterFrame:IsShown() and PaperDollFrame_UpdateStats then PaperDollFrame_UpdateStats() end
end
local function mapUpdate(self, elapsed)
    local settings=opt();if not settings then return end
    self.elapsed=(self.elapsed or 0)+elapsed
    local interval=math.max(0.1,math.min(2,tonumber(settings.mapCoordInterval) or 0.2))
    if self.elapsed < interval then return end
    self.elapsed=0
    local precision=math.floor(math.max(0,math.min(2,tonumber(settings.mapCoordPrecision) or 1)))
    local formatString='%.'..precision..'f, %.'..precision..'f'
    local parts={}
    if settings.mapCoordPlayer~=false then
        local x,y=GetPlayerMapPosition('player')
        local player=x and y and (x~=0 or y~=0) and formatString:format(x*100,y*100) or '--'
        parts[#parts+1]='Player: '..player
    end
    if settings.mapCoordCursor~=false then
        local cursor='--'
        if WorldMapButton and WorldMapButton:IsMouseOver() then
            local cx,cy=GetCursorPosition();local scale=WorldMapButton:GetEffectiveScale()
            local centerX,centerY=WorldMapButton:GetCenter();local w,h=WorldMapButton:GetWidth(),WorldMapButton:GetHeight()
            if cx and cy and scale and scale>0 and centerX and centerY and w and h and w>0 and h>0 then
                local px=(cx/scale-(centerX-w/2))/w;local py=(centerY+h/2-cy/scale)/h
                if px>=0 and px<=1 and py>=0 and py<=1 then cursor=formatString:format(px*100,py*100) end
            end
        end
        parts[#parts+1]='Cursor: '..cursor
    end
    self.text:SetText(table.concat(parts,'   '))
end
local function createCoords()
    if coords or not WorldMapFrame then return end
    coords=CreateFrame('Frame',nil,WorldMapFrame)
    coords:SetSize(260,20); coords:SetPoint('BOTTOMLEFT',WorldMapFrame,'BOTTOMLEFT',24,12)
    coords.text=coords:CreateFontString(nil,'OVERLAY','GameFontNormalSmall'); coords.text:SetPoint('LEFT'); coords.text:SetTextColor(1,0.86,0.63)
end
local function addonHides(button) return type(button.db)=='table' and button.db.hide end
local function ownerHides(button) local legacy=legacyVisibility[button];local named=namedVisibility[button];return addonHides(button) or (legacy and legacy.hide) or (named and named.hide) end
local function safeLegacy(button)
    return button and (not button.IsForbidden or not button:IsForbidden()) and (not button.IsProtected or not button:IsProtected()) and button.Show and button.Hide and button.IsShown and not addonHides(button)
end
local function retryRestores()
    if inCombat() then return end
    for b in pairs(deferredRestores) do
        if (not b.IsForbidden or not b:IsForbidden()) and (not b.IsProtected or not b:IsProtected()) then
            if not ownerHides(b) and b.Show then b:Show() end
            deferredRestores[b]=nil
        end
    end
end
local function restore()
    for _, b in ipairs(stored) do
        if b then
            if (b.IsForbidden and b:IsForbidden()) or (b.IsProtected and b:IsProtected()) then
                deferredRestores[b]=true
            else
                if not ownerHides(b) and b.Show then b:Show() end
                deferredRestores[b]=nil
            end
        end
    end
    stored={}; entries={}
    for _, p in ipairs(proxies) do p:Hide(); p.original=nil end
end
local function restoreLegacyVisibility(pendingOnly)
    for button,change in pairs(legacyVisibility) do
        if not pendingOnly or change.restoreRequested then
            if safeLegacy(button) then
                if change.wasShown then button:Show() else button:Hide() end
                legacyVisibility[button]=nil
            elseif button and (not button.IsForbidden or not button:IsForbidden()) and (not button.IsProtected or not button:IsProtected()) and addonHides(button) then
                legacyVisibility[button]=nil
            else
                change.restoreRequested=true
            end
        end
    end
end
-- Restoration requests survive temporarily restricted frames, but are session-only.
local function requestNamedRestore()
    for _,change in pairs(namedVisibility) do change.restoreRequested=true end
end
local function restoreNamedVisibility()
    for button,change in pairs(namedVisibility) do
        if change.restoreRequested then
            if safeLegacy(button) then
                if change.wasShown then button:Show() else button:Hide() end
                namedVisibility[button]=nil
            elseif button and (not button.IsForbidden or not button:IsForbidden()) and (not button.IsProtected or not button:IsProtected()) and addonHides(button) then
                namedVisibility[button]=nil
            end
        end
    end
end
-- Conservative optional discovery for named non-LibDBIcon minimap buttons.
-- Built-in controls and frame types other than Button are never collected.
local nativeNames={MiniMapWorldMapButton=true,MinimapZoomIn=true,MinimapZoomOut=true,
    MinimapZoneTextButton=true,MiniMapTrackingButton=true,GameTimeFrame=true,
    GarrisonLandingPageMinimapButton=true,QueueStatusMinimapButton=true,
    MiniMapTrackingDropDownButton=true,ElvUIQuestQuickMenuButton=true}
local function iconTexture(button)
    local icon=button.icon
    if (type(icon)=='table' or type(icon)=='userdata') and icon.GetTexture then return icon:GetTexture() end
    if button.GetNormalTexture then
        local tex=button:GetNormalTexture()
        if type(tex)=='string' or type(tex)=='number' then return tex end
        if (type(tex)=='table' or type(tex)=='userdata') and tex.GetTexture and tex:GetTexture() then return tex:GetTexture() end
    end
    if button.GetRegions then
        for _,region in ipairs({button:GetRegions()}) do
            if region.GetObjectType and region:GetObjectType()=='Texture' and region:GetDrawLayer()~='OVERLAY' and region:GetDrawLayer()~='HIGHLIGHT' then
                local tex=region:GetTexture()
                local lowered=type(tex)=='string' and tex:lower() or ''
                if tex and not lowered:find('border',1,true) and not lowered:find('background',1,true) and not lowered:find('highlight',1,true) then return tex end
            end
        end
    end
end
-- Pick a stable name per library frame, retaining an existing saved choice when possible.
local function libraryNames(lib)
    local names={}
    if not lib or type(lib.objects)~='table' then return names end
    for name,button in pairs(lib.objects) do if type(name)=='string' and button then names[#names+1]=name end end
    table.sort(names)
    local excluded=type(ElvCharacterDB.modernMinimapExcluded)=='table' and ElvCharacterDB.modernMinimapExcluded or {}
    local previous=type(ElvCharacterDB.modernMinimapVisibilityPrevious)=='table' and ElvCharacterDB.modernMinimapVisibilityPrevious or {}
    local selected,rank={},{}
    for _,name in ipairs(names) do
        local button=lib.objects[name];local priority=excluded[name] and 2 or previous[name] and 1 or 0
        if not selected[button] or priority>rank[button] then selected[button]=name;rank[button]=priority end
    end
    local unique={};for _,name in pairs(selected) do unique[#unique+1]=name end;table.sort(unique)
    return unique
end
local function sources()
    local result, seen = {}, {}
    local lib=LibStub('LibDBIcon-1.0',true)
    if lib and type(lib.objects)=='table' then
        for _,name in ipairs(libraryNames(lib)) do
            local button=lib.objects[name];result[name]=button;seen[button]=true
        end
    end
    -- Explicit names are opt-in and never trigger a global frame scan. Library
    -- identities win when the same frame is registered through multiple paths.
    local named=ElvCharacterDB.modernMinimapNamedButtons
    if opt() and opt().minimapNamed and type(named)=='table' then
        for i=1,math.min(#named,40) do
            local name=named[i]
            local button=type(name)=='string' and _G[name]
            local t=type(button)
            if (t=='table' or t=='userdata') and not nativeNames[name] and button~=launcher and not seen[button]
                and (not button.IsForbidden or not button:IsForbidden()) and (not button.IsProtected or not button:IsProtected())
                and button.GetName and button:GetName()==name and button.GetObjectType and button:GetObjectType()=='Button'
                and button.GetScript and type(button:GetScript('OnClick'))=='function' and iconTexture(button) then
                result['Named: '..name]=button;seen[button]=true
            end
        end
    end
    if opt() and opt().minimapLegacy and Minimap and Minimap.GetChildren then
        local visited=0
        local function walk(parent,depth)
            if depth>2 or not parent.GetChildren or visited>=400 then return end
            local children={parent:GetChildren()}
            for _,button in ipairs(children) do
                visited=visited+1
                if visited>400 then return end
                local safe=button and (not button.IsForbidden or not button:IsForbidden())
                if safe and not seen[button] and button.GetName and button.GetObjectType then
                    local name=button:GetName()
                    local lowered=type(name)=='string' and name:lower() or ''
                    local candidate=(lowered:find('minimap',1,true) and not lowered:find('pin',1,true) and not lowered:find('^minimap') and not lowered:find('^elvui')) or name=='AtlasButton' or name=='AtlasButtonFrame'
                    if candidate and not nativeNames[name] and button:GetObjectType()=='Button' and button.GetScript and button:GetScript('OnClick') then
                        result['Legacy: '..name]=button; seen[button]=true
                    end
                end
                if safe then walk(button,depth+1) end
            end
        end
        walk(Minimap,1)
    end
    return result
end
local function reconcileVisibility(icons)
    local namedPresent,legacyPresent={},{}
    for name,button in pairs(icons) do
        if name:sub(1,7)=='Named: ' then namedPresent[button]=true
        elseif name:sub(1,8)=='Legacy: ' then legacyPresent[button]=true end
    end
    for button,change in pairs(namedVisibility) do if not namedPresent[button] then change.restoreRequested=true end end
    for button,change in pairs(legacyVisibility) do if not legacyPresent[button] then change.restoreRequested=true end end
    restoreNamedVisibility();restoreLegacyVisibility(true)
end
local function showPage()
    local pages=math.max(1, math.ceil(#entries/PAGE_SIZE))
    iconPage=math.max(1,math.min(iconPage,pages))
    for _,p in ipairs(proxies) do p:Hide();p.original=nil end
    local first=(iconPage-1)*PAGE_SIZE
    local count=math.min(PAGE_SIZE,#entries-first)
    for i=1,count do
        local item=entries[first+i]
        local p=proxies[i]
        if not p then
            p=CreateFrame('Button',nil,drawer);p:SetSize(28,28);p:RegisterForClicks('LeftButtonUp','RightButtonUp','MiddleButtonUp')
            p.icon=p:CreateTexture(nil,'ARTWORK');p.icon:SetAllPoints(p);p.icon:SetTexCoord(0.08,0.92,0.08,0.92)
            p:SetScript('OnClick',function(self,btn)
                if inCombat() then E:Print('Minimap drawer actions are unavailable in combat.');return end
                local original=self.original
                if not original or (original.IsForbidden and original:IsForbidden()) or (original.IsProtected and original:IsProtected()) or ownerHides(original) or not original.GetScript then return end
                local f=original:GetScript('OnClick')
                if f then f(original,btn) end
            end)
            p:SetScript('OnEnter',function(self)
                GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:SetText(self.displayName or 'Addon');GameTooltip:Show()
            end)
            p:SetScript('OnLeave',function() GameTooltip:Hide() end)
            proxies[i]=p
        end
        p:ClearAllPoints();p:SetPoint('TOPLEFT',drawer,'TOPLEFT',8+((i-1)%6)*30,-28-math.floor((i-1)/6)*30)
        p.icon:SetTexture(item.tex);p.original=item.button;p.displayName=item.name;p:Show()
    end
    drawer:SetSize(196,37+math.max(1,math.ceil(count/6))*30)
    label:SetText(#entries==0 and 'No supported icons' or pages>1 and ('Icons %d  |  %d/%d (wheel)'):format(#entries,iconPage,pages) or ('Addon icons  ('..#entries..')'))
end
local function scanDrawer(showWhenDone)
    if inCombat() then pending=true;return end
    retryRestores()
    restore()
    local icons=sources()
    reconcileVisibility(icons)
    local names={}
    for name in pairs(icons) do names[#names+1]=name end
    table.sort(names)
    local excluded=ElvCharacterDB.modernMinimapExcluded or {}
    for _,name in ipairs(names) do
        local b=icons[name]
        if not excluded[name] and b and (not b.IsForbidden or not b:IsForbidden()) and (not b.IsProtected or not b:IsProtected()) and not ownerHides(b) and b.GetScript and b:GetScript('OnClick') and b.IsShown and b:IsShown() then
            local tex=iconTexture(b)
            if tex then
                entries[#entries+1]={button=b,tex=tex,name=name}
                stored[#stored+1]=b;b:Hide()
            end
        end
    end
    showPage()
    if showWhenDone then drawer:Show() end
    collected=true;pending=false
end
local function openDrawer()
    if inCombat() then E:Print('Minimap icon drawer: try outside combat.'); return end
    if drawer:IsShown() then drawer:Hide(); return end
    scanDrawer(true)
end
-- Right-click launcher: choose which supported icons the drawer collects.
local function manageDrawer()
    if inCombat() then E:Print('Minimap icon options are unavailable in combat.'); return end
    local icons=sources()
    local names={}
    for name in pairs(icons) do names[#names+1]=name end
    table.sort(names)
    local excluded=ElvCharacterDB.modernMinimapExcluded
    if type(excluded)~='table' then excluded={};ElvCharacterDB.modernMinimapExcluded=excluded end
    local function apply() if collected and opt() and opt().minimapDrawer then scanDrawer(drawer:IsShown()) end end
    local function permitted() if inCombat() then E:Print('Minimap icon options are unavailable in combat.');return false end;return true end
    local function appendGroups(target,list)
        local limit=15
        if #list<=limit then for _,entry in ipairs(list) do target[#target+1]=entry end;return end
        for first=1,#list,limit do
            local last=math.min(first+limit-1,#list);local group={}
            for i=first,last do group[#group+1]=list[i] end
            target[#target+1]={text=('Icons %d–%d'):format(first,last),notCheckable=true,hasArrow=true,menuList=group}
        end
    end
    local items={{text='Collect supported icons',isTitle=true,notCheckable=true},
        {text='Collect all eligible icons',notCheckable=true,func=function() if not permitted() then return end;ElvCharacterDB.modernMinimapExcluded={};apply() end},
        {text='Return listed icons to minimap',notCheckable=true,func=function()
            if not permitted() then return end
            local ex=ElvCharacterDB.modernMinimapExcluded
            for _,name in ipairs(names) do ex[name]=true end
            apply()
        end},
        {text='Restore collection defaults',notCheckable=true,func=function() if not permitted() then return end;ElvCharacterDB.modernMinimapExcluded={};apply() end}}
    local collectionItems={}
    for _,name in ipairs(names) do
        local key=name
        local b=icons[key]
        local unavailable=not b or (b.IsForbidden and b:IsForbidden()) or (b.IsProtected and b:IsProtected()) or ownerHides(b)
        collectionItems[#collectionItems+1]={text=key..(unavailable and ' (unavailable)' or ''),checked=not excluded[key],disabled=unavailable,func=function()
            if not permitted() then return end
            local ex=ElvCharacterDB.modernMinimapExcluded
            ex[key]=not ex[key] and true or nil
            apply()
        end}
    end
    appendGroups(items,collectionItems)
    if #names==0 then items[#items+1]={text='No supported buttons found',disabled=true,notCheckable=true} end
    -- Explicit visibility actions use the library's own saved settings; collection alone never changes them.
    local lib=LibStub('LibDBIcon-1.0',true)
    if lib and type(lib.objects)=='table' and type(lib.Hide)=='function' and type(lib.Show)=='function' then
        local supported,seen={},{}
        for _,name in ipairs(libraryNames(lib)) do
            local b=lib.objects[name]
            if b and not seen[b] and (not b.IsForbidden or not b:IsForbidden()) and (not b.IsProtected or not b:IsProtected()) and type(b.db)=='table' then
                supported[#supported+1]=name;seen[b]=true
            end
        end
        table.sort(supported)
        local function visibleAction(action,name)
            if inCombat() then E:Print('Minimap visibility is unavailable in combat.');return end
            restore()
            local previous=ElvCharacterDB.modernMinimapVisibilityPrevious
            if type(previous)~='table' then previous={};ElvCharacterDB.modernMinimapVisibilityPrevious=previous end
            local function applyVisibility(key)
                local b=lib.objects[key]
                if b and (not b.IsForbidden or not b:IsForbidden()) and (not b.IsProtected or not b:IsProtected()) and type(b.db)=='table' then
                    local desired
                    if action=='Restore' then
                        local old=previous[key]
                        if type(old)~='table' then return end
                        if old.wasNil then b.db.hide=nil else b.db.hide=old.value end
                        desired=b.db.hide and 'Hide' or 'Show'
                        previous[key]=nil
                    else
                        if previous[key]==nil then previous[key]={wasNil=b.db.hide==nil,value=b.db.hide} end
                        b.db.hide=(action=='Hide');desired=action
                    end
                    lib[desired](lib,key)
                end
            end
            if name then applyVisibility(name) else for _,key in ipairs(supported) do applyVisibility(key) end end
            if collected and opt() and opt().minimapDrawer then scanDrawer(drawer:IsShown()) end
        end
        local visibility={{text='LibDBIcon visibility',isTitle=true,notCheckable=true},
            {text='Show all supported library icons',notCheckable=true,func=function() visibleAction('Show') end},
            {text='Hide all supported library icons',notCheckable=true,func=function() visibleAction('Hide') end},
            {text='Restore visibility before our changes',notCheckable=true,func=function() visibleAction('Restore') end}}
        local visibilityItems={}
        for _,name in ipairs(supported) do
            local key=name;local b=lib.objects[key]
            visibilityItems[#visibilityItems+1]={text=key,checked=not b.db.hide,func=function()
                local current=lib.objects[key]
                if current and type(current.db)=='table' then visibleAction(current.db.hide and 'Show' or 'Hide',key) end
            end}
        end
        appendGroups(visibility,visibilityItems)
        if #supported==0 then visibility[#visibility+1]={text='No manageable library icons',disabled=true,notCheckable=true} end
        items[#items+1]={text='LibDBIcon visibility (changes addon settings)',notCheckable=true,hasArrow=true,menuList=visibility}
    end
    if opt() and opt().minimapLegacy and opt().minimapLegacyVisibility then
        local legacyNames={}
        for _,name in ipairs(names) do if name:sub(1,8)=='Legacy: ' then legacyNames[#legacyNames+1]=name end end
        local function currentlyShown(b)
            if not safeLegacy(b) then return false end
            local change=legacyVisibility[b]
            if change and change.hide then return false end
            for _,storedButton in ipairs(stored) do if storedButton==b then return true end end
            return b:IsShown() and true or false
        end
        local function legacyAction(action,key)
            if not permitted() then return end
            local db=opt()
            if not db or not db.minimapDrawer or not db.minimapLegacy or not db.minimapLegacyVisibility then return end
            restore()
            local current=sources()
            local function changeOne(name)
                local b=current[name]
                if not safeLegacy(b) or (legacyVisibility[b] and legacyVisibility[b].restoreRequested) then return end
                if action=='Restore' then
                    local old=legacyVisibility[b]
                    if old then if old.wasShown then b:Show() else b:Hide() end;legacyVisibility[b]=nil end
                else
                    local previous=legacyVisibility[b]
                    if not previous then previous={wasShown=b:IsShown() and true or false};legacyVisibility[b]=previous end
                    previous.hide=action=='Hide'
                    if previous.hide then b:Hide() else b:Show() end
                end
            end
            if action=='Restore' and not key then restoreLegacyVisibility()
            elseif key then changeOne(key) else for _,name in ipairs(legacyNames) do changeOne(name) end end
            if collected then scanDrawer(drawer:IsShown()) end
        end
        local legacyMenu={{text='Legacy visibility (session only)',isTitle=true,notCheckable=true},
            {text='Show eligible legacy buttons',notCheckable=true,func=function() legacyAction('Show') end},
            {text='Hide eligible legacy buttons',notCheckable=true,func=function() legacyAction('Hide') end},
            {text='Restore previous session visibility',notCheckable=true,func=function() legacyAction('Restore') end}}
        local visibilityItems={}
        for _,name in ipairs(legacyNames) do
            local key=name;local b=icons[key]
            visibilityItems[#visibilityItems+1]={text=key:sub(9),checked=currentlyShown(b),disabled=not safeLegacy(b),func=function()
                legacyAction(currentlyShown(b) and 'Hide' or 'Show',key)
            end}
        end
        appendGroups(legacyMenu,visibilityItems)
        local restoreItems={}
        for _,name in ipairs(legacyNames) do
            local key=name;local b=icons[key]
            if legacyVisibility[b] then
                restoreItems[#restoreItems+1]={text=key:sub(9),notCheckable=true,disabled=not safeLegacy(b),func=function() legacyAction('Restore',key) end}
            end
        end
        if #restoreItems>0 then
            local grouped={};appendGroups(grouped,restoreItems)
            legacyMenu[#legacyMenu+1]={text='Restore one legacy button',notCheckable=true,hasArrow=true,menuList=grouped}
        end
        if #legacyNames==0 then legacyMenu[#legacyMenu+1]={text='No eligible named legacy buttons found',disabled=true,notCheckable=true} end
        items[#items+1]={text='Legacy visibility (session only)',notCheckable=true,hasArrow=true,menuList=legacyMenu}
    end
    if opt() and opt().minimapNamed and opt().minimapNamedVisibility then
        local namedNames={}
        for _,name in ipairs(names) do if name:sub(1,7)=='Named: ' then namedNames[#namedNames+1]=name end end
        local function currentlyShown(b)
            if not safeLegacy(b) then return false end
            local change=namedVisibility[b]
            if change and change.hide then return false end
            for _,storedButton in ipairs(stored) do if storedButton==b then return true end end
            return b:IsShown() and true or false
        end
        local function namedAction(action,key)
            if not permitted() then return end
            local db=opt()
            if not db or not db.minimapDrawer or not db.minimapNamed or not db.minimapNamedVisibility then return end
            restore()
            local current=sources()
            local function changeOne(name)
                local b=current[name]
                if not safeLegacy(b) or (namedVisibility[b] and namedVisibility[b].restoreRequested) then return end
                if action=='Restore' then
                    local old=namedVisibility[b]
                    if old then if old.wasShown then b:Show() else b:Hide() end;namedVisibility[b]=nil end
                else
                    local previous=namedVisibility[b]
                    if not previous then previous={wasShown=b:IsShown() and true or false};namedVisibility[b]=previous end
                    previous.hide=action=='Hide'
                    if previous.hide then b:Hide() else b:Show() end
                end
            end
            if action=='Restore' and not key then requestNamedRestore();restoreNamedVisibility()
            elseif key then changeOne(key) else for _,name in ipairs(namedNames) do changeOne(name) end end
            if collected then scanDrawer(drawer:IsShown()) end
        end
        local namedMenu={{text='Named visibility (session only)',isTitle=true,notCheckable=true},
            {text='Show eligible named buttons',notCheckable=true,func=function() namedAction('Show') end},
            {text='Hide eligible named buttons',notCheckable=true,func=function() namedAction('Hide') end},
            {text='Restore previous session visibility',notCheckable=true,func=function() namedAction('Restore') end}}
        local visibilityItems={}
        for _,name in ipairs(namedNames) do
            local key=name;local b=icons[key]
            visibilityItems[#visibilityItems+1]={text=key:sub(8),checked=currentlyShown(b),disabled=not safeLegacy(b) or (namedVisibility[b] and namedVisibility[b].restoreRequested),func=function()
                namedAction(currentlyShown(b) and 'Hide' or 'Show',key)
            end}
        end
        appendGroups(namedMenu,visibilityItems)
        local restoreItems={}
        for _,name in ipairs(namedNames) do
            local key=name;local b=icons[key]
            if namedVisibility[b] then
                restoreItems[#restoreItems+1]={text=key:sub(8),notCheckable=true,disabled=not safeLegacy(b) or (namedVisibility[b] and namedVisibility[b].restoreRequested),func=function() namedAction('Restore',key) end}
            end
        end
        if #restoreItems>0 then
            local grouped={};appendGroups(grouped,restoreItems)
            namedMenu[#namedMenu+1]={text='Restore one named button',notCheckable=true,hasArrow=true,menuList=grouped}
        end
        if #namedNames==0 then namedMenu[#namedMenu+1]={text='No eligible named buttons found',disabled=true,notCheckable=true} end
        items[#items+1]={text='Named visibility (session only)',notCheckable=true,hasArrow=true,menuList=namedMenu}
    end
    EasyMenu(items,manager,launcher,0,0,'MENU')
end
-- Item levels are printed directly on the character equipment slots.
local slots = {'HeadSlot','NeckSlot','ShoulderSlot','BackSlot','ChestSlot','ShirtSlot','TabardSlot','WristSlot','HandsSlot','WaistSlot','LegsSlot','FeetSlot','Finger0Slot','Finger1Slot','Trinket0Slot','Trinket1Slot','MainHandSlot','SecondaryHandSlot'}
local function updateGear()
    local db=opt()
    if not db then return end
    for _,name in ipairs(slots) do
        local slot=_G['Character'..name]
        if slot and db.gearItemLevels and not gearLabels[name] then
            local text=slot:CreateFontString(nil,'OVERLAY','GameFontNormalSmall')
            text:SetPoint('BOTTOMRIGHT',slot,'BOTTOMRIGHT',-1,2)
            text:SetTextColor(1,0.88,0.68)
            gearLabels[name]=text
        end
        if slot and db.gearDurability and not durabilityLabels[name] then
            local text=slot:CreateFontString(nil,'OVERLAY','GameFontNormalSmall')
            text:SetPoint('TOPRIGHT',slot,'TOPRIGHT',-1,-2)
            durabilityLabels[name]=text
        end
        local durability=durabilityLabels[name]
        if durability then
            durability:SetScale(math.max(0.7,math.min(1.5,tonumber(db.gearDurabilityScale) or 1)))
            if db.gearDurability and CharacterFrame and CharacterFrame:IsShown() and GetInventoryItemDurability then
                local id=GetInventorySlotInfo(name)
                local current, maximum
                if id then current,maximum=GetInventoryItemDurability(id) end
                if type(current)=='number' and type(maximum)=='number' and maximum>0 then
                    local pct=math.floor(current/maximum*100+0.5)
                    durability:SetText(pct..'%')
                    local critical=math.max(0,math.min(100,tonumber(db.gearDurabilityCritical) or 20))
                    local warning=math.max(critical,math.min(100,tonumber(db.gearDurabilityWarning) or 50))
                    if pct<=critical then durability:SetTextColor(1,0.25,0.25) elseif pct<=warning then durability:SetTextColor(1,0.75,0.25) else durability:SetTextColor(0.55,0.9,0.55) end
                else durability:SetText('') end
                durability:Show()
            else durability:Hide() end
        end
        local label=gearLabels[name]
        if label then
            label:SetScale(math.max(0.7,math.min(1.5,tonumber(db.gearItemLevelScale) or 1)))
            if db.gearItemLevels and CharacterFrame and CharacterFrame:IsShown() then
                local id=GetInventorySlotInfo(name)
                local link=id and GetInventoryItemLink('player',id)
                local level=link and GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link)
                local color=type(db.gearItemLevelColor)=='table' and db.gearItemLevelColor or {}
                local r,g,b=tonumber(color.r) or 1,tonumber(color.g) or .88,tonumber(color.b) or .68
                if db.gearItemLevelQuality and link and GetItemInfo and GetItemQualityColor then
                    local quality=select(3,GetItemInfo(link))
                    if type(quality)=='number' then
                        local qr,qg,qb=GetItemQualityColor(quality)
                        if type(qr)=='number' and type(qg)=='number' and type(qb)=='number' then r,g,b=qr,qg,qb end
                    end
                end
                label:SetTextColor(math.max(0,math.min(1,r)),math.max(0,math.min(1,g)),math.max(0,math.min(1,b)))
                label:SetText(type(level)=='number' and level>0 and tostring(level) or '')
                label:Show()
            else label:Hide() end
        end
    end
end
local function createDrawer()
    if launcher or not Minimap then return end
    launcher=CreateFrame('Button',nil,Minimap)
    launcher:SetSize(24,22); launcher:SetPoint('BOTTOMRIGHT',Minimap,'BOTTOMRIGHT',-5,7); launcher:SetFrameLevel(Minimap:GetFrameLevel()+8)
    launcher:SetFrameStrata('HIGH'); launcher:SetTemplate('Default')
    local icon=launcher:CreateTexture(nil,'ARTWORK'); icon:SetPoint('TOPLEFT',2,-2); icon:SetPoint('BOTTOMRIGHT',-2,2); icon:SetTexture([[Interface\Icons\INV_Misc_Gear_01]]); icon:SetTexCoord(.08,.92,.08,.92)
    drawer=CreateFrame('Frame',nil,UIParent); drawer:SetSize(196,67); drawer:SetPoint('TOPRIGHT',Minimap,'TOPLEFT',-8,0); drawer:SetFrameStrata('DIALOG'); drawer:SetTemplate('Transparent'); drawer:Hide()
    drawer:EnableMouseWheel(true)
    drawer:SetScript('OnMouseWheel',function(_,delta) if inCombat() then return end;iconPage=iconPage-delta;showPage() end)
    label=drawer:CreateFontString(nil,'OVERLAY','GameFontNormalSmall');label:SetPoint('TOPLEFT',10,-8)
    manager=CreateFrame('Frame',nil,UIParent,'UIDropDownMenuTemplate')
    launcher:RegisterForClicks('LeftButtonUp','RightButtonUp')
    launcher:SetScript('OnClick',function(_,button) if button=='RightButton' then manageDrawer() else openDrawer() end end)
    launcher:SetScript('OnEnter',function(self) GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:SetText('Addon icons');GameTooltip:AddLine('Left-click: drawer  |  Right-click: manage',1,1,1,true);GameTooltip:Show() end)
    launcher:SetScript('OnLeave',function() GameTooltip:Hide() end)
end
local function refresh()
    local db=opt(); if not db then return end
    statsRefresh()
    updateGear()
    if db.mapCoordinates then createCoords() end
    if coords then
        if db.mapCoordinates then
            coords:ClearAllPoints();coords:SetPoint('BOTTOMLEFT',WorldMapFrame,'BOTTOMLEFT',math.max(-200,math.min(400,tonumber(db.mapCoordX) or 24)),math.max(-100,math.min(400,tonumber(db.mapCoordY) or 12)))
            local color=type(db.mapCoordColor)=='table' and db.mapCoordColor or {}
            coords.text:SetTextColor(tonumber(color.r) or 1,tonumber(color.g) or 0.86,tonumber(color.b) or 0.63)
            coords:SetScale(math.max(0.7,math.min(1.4,tonumber(db.mapCoordScale) or 1)))
            coords:SetAlpha(math.max(0.2,math.min(1,tonumber(db.mapCoordAlpha) or 1)))
            coords.elapsed=2;mapUpdate(coords,0)
            coords:SetScript('OnUpdate',(db.mapCoordPlayer~=false or db.mapCoordCursor~=false) and mapUpdate or nil);coords:Show()
        else coords:SetScript('OnUpdate',nil);coords:Hide() end
    end
    if inCombat() then if db.minimapDrawer and db.minimapAutoCollect then pending=true end;return end
    retryRestores()
    if db.minimapDrawer then createDrawer() end
    if launcher then
        if db.minimapDrawer then
            launcher:ClearAllPoints();launcher:SetPoint('BOTTOMRIGHT',Minimap,'BOTTOMRIGHT',math.max(-100,math.min(100,tonumber(db.drawerLauncherX) or -5)),math.max(-100,math.min(100,tonumber(db.drawerLauncherY) or 7)))
            drawer:ClearAllPoints();drawer:SetPoint('TOPRIGHT',Minimap,'TOPLEFT',math.max(-200,math.min(200,tonumber(db.drawerX) or -8)),math.max(-200,math.min(200,tonumber(db.drawerY) or 0)))
            drawer:SetScale(math.max(.6,math.min(1.5,tonumber(db.drawerScale) or 1)))
            drawer:SetAlpha(math.max(.25,math.min(1,tonumber(db.drawerAlpha) or 1)))
            launcher:Show()
        else launcher:Hide(); drawer:Hide(); restore(); collected=false; pending=false end
        if not db.minimapDrawer or not db.minimapNamed or not db.minimapNamedVisibility then
            if next(namedVisibility) then
                if collected then restore() end
                requestNamedRestore();restoreNamedVisibility()
                if collected and db.minimapDrawer then scanDrawer(drawer:IsShown()) end
            end
        else
            restoreNamedVisibility()
        end
        if not db.minimapDrawer or not db.minimapLegacy or not db.minimapLegacyVisibility then
            if next(legacyVisibility) then
                if collected then restore() end
                restoreLegacyVisibility()
                if collected and db.minimapDrawer then scanDrawer(drawer:IsShown()) end
            end
        else
            restoreLegacyVisibility(true)
        end
        if not collected and (next(namedVisibility) or next(legacyVisibility)) then reconcileVisibility(sources()) end
        -- Gather icons without waiting for the first click, so they stay collected after /reload.
        if db.minimapDrawer and db.minimapAutoCollect and not collected then scanDrawer(drawer:IsShown()) end
    end
end
E.IntegratedAdventureRefresh=refresh
-- /elvcheck prints what the minimap drawer sees, for troubleshooting in game.
SLASH_ELVMODERNCHECK1='/elvcheck'
SlashCmdList.ELVMODERNCHECK=function()
    local db=opt()
    local ok,err=pcall(refresh)
    E:Print('Refresh: '..(ok and 'OK' or ('ERROR '..tostring(err))))
    E:Print(('Drawer enabled: %s | button created: %s | visible: %s'):format(tostring(db and db.minimapDrawer),tostring(launcher~=nil),tostring(launcher~=nil and launcher:IsVisible() and true or false)))
    local good,found=pcall(sources)
    if not good then E:Print('Icon search ERROR: '..tostring(found));return end
    local names={}
    for name in pairs(found) do names[#names+1]=name end
    table.sort(names)
    E:Print(('Minimap addon buttons found: %d %s'):format(#names,table.concat(names,', ')))
    E:Print(('Icons in drawer: %d | minimap enabled in ElvUI: %s'):format(#entries,tostring(E.private and E.private.general and E.private.general.minimap.enable)))
end
E.ModernMinimapRescan=function() if collected and opt() and opt().minimapDrawer then scanDrawer(drawer:IsShown()) end end
E.ModernMinimapGetNamedList=function()
    local names=ElvCharacterDB.modernMinimapNamedButtons
    local valid={}
    if type(names)=='table' then for i=1,math.min(#names,40) do if type(names[i])=='string' then valid[#valid+1]=names[i] end end end
    return table.concat(valid,', ')
end
E.ModernMinimapSetNamedList=function(text)
    if inCombat() then E:Print('Change named minimap buttons outside combat.');return end
    if type(text)~='string' or #text>4096 then E:Print('Invalid minimap button list.');return end
    local names,seen={},{}
    for name in text:gmatch('[^,%s;]+') do
        if #name>100 or not name:match('^[%a_][%w_]*$') or nativeNames[name] then
            E:Print('Invalid or reserved button name: '..name);return
        end
        if not seen[name] then
            if #names>=40 then E:Print('At most 40 named buttons are supported.');return end
            names[#names+1]=name;seen[name]=true
        end
    end
    -- Preserve the original state of named frames before changing the source list.
    if collected then restore() end
    requestNamedRestore();restoreNamedVisibility()
    ElvCharacterDB.modernMinimapNamedButtons=#names>0 and names or nil
    E.ModernMinimapRescan()
end
function M:Initialize()
    local f=CreateFrame('Frame'); f:RegisterEvent('PLAYER_ENTERING_WORLD'); f:RegisterEvent('PLAYER_REGEN_ENABLED'); f:RegisterEvent('PLAYER_EQUIPMENT_CHANGED'); f:RegisterEvent('GET_ITEM_INFO_RECEIVED'); f:RegisterEvent('UPDATE_INVENTORY_DURABILITY'); f:RegisterEvent('ADDON_LOADED')
    f:SetScript('OnEvent',function(_,event)
        if event=='PLAYER_REGEN_ENABLED' then
            refresh()
            if pending and collected and drawer and opt() and opt().minimapDrawer then scanDrawer(drawer:IsShown()) end
        elseif event=='PLAYER_ENTERING_WORLD' then
            refresh()
            -- Some addons create their button late; look again shortly after loading.
            if C_Timer and C_Timer.After then
                for _,delay in ipairs({2,8}) do C_Timer.After(delay,function()
                    local db=opt()
                    if db and db.minimapDrawer and db.minimapAutoCollect and drawer then
                        if inCombat() then pending=true else scanDrawer(drawer:IsShown()) end
                    end
                end) end
            end
        elseif event=='ADDON_LOADED' then
            if not launcher and opt() and opt().minimapDrawer then refresh() end
            if (collected or next(deferredRestores) or next(namedVisibility) or next(legacyVisibility)) and not rescanQueued and C_Timer and C_Timer.After then
                rescanQueued=true
                C_Timer.After(1,function()
                    rescanQueued=false
                    retryRestores()
                    if collected and opt() and opt().minimapDrawer then scanDrawer(drawer:IsShown())
                    elseif not inCombat() then reconcileVisibility(sources()) end
                end)
            end
        else updateGear() end
    end)
    if CharacterFrame then CharacterFrame:HookScript('OnShow',updateGear) end
    refresh()
end
E:RegisterModule(M:GetName(),function() M:Initialize() end)
hooksecurefunc(E,'UpdateAll',refresh)
