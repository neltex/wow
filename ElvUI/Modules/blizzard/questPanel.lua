local E = unpack(select(2, ...))
local B = E:GetModule('Blizzard')
local panel, rows, offset, elapsed, signature, rowMenu = nil, {}, 0, 0, nil, nil
local MAX_ROWS = 12
local dragging = false
local headerBand,sideRail
-- Ephemeral UI state, never written to profiles or quest watches.
local collapsedSections,knownSections={},{}
local function db()
    ElvCharacterDB.modernQuestBrowser = ElvCharacterDB.modernQuestBrowser or {}
    return ElvCharacterDB.modernQuestBrowser
end
local function visibleRows()
    return math.floor(math.max(3, math.min(MAX_ROWS, tonumber(db().panelRows) or 7)))
end
local function objectiveLines()
    return math.floor(math.max(0, math.min(4, tonumber(db().panelObjectiveLines) or 2)))
end
local function draw()
    if not panel or not panel:IsShown() or not E.ModernQuestBrowserRows then return end
    local data=E.ModernQuestBrowserRows()
    local settings=db()
    local view,seenSections={},{}
    local collapsing=settings.panelCollapseGroups and true or false
    if not collapsing then collapsedSections={} end
    for i,q in ipairs(data) do
        local statusGroup='all'
        if settings.status=='separateAll' then statusGroup='separateAll:'..q.status
        elseif settings.status=='separate' or settings.status=='bottom' then statusGroup=settings.status..':'..(q.status=='complete' and 'complete' or 'other') end
        local statusKey='status:'..statusGroup
        local hasStatus=(settings.status=='separate' and (i==1 or q.completedSectionStart)) or (settings.status=='separateAll' and q.sectionStart)
        if hasStatus then
            local name=q.status=='complete' and 'Completed quests' or q.status=='failed' and settings.status=='separateAll' and 'Failed quests' or settings.status=='separateAll' and 'Active quests' or 'Active and failed quests'
            if q.statusSectionCount then name=name..' ('..q.statusSectionCount..')' end
            view[#view+1]={header=name,key=statusKey}
        end
        local inStatus=settings.status=='separate' or settings.status=='separateAll'
        if inStatus then seenSections[statusKey]=true end
        local statusHidden=collapsing and inStatus and collapsedSections[statusKey]
        local zone=q.zone and q.zone:lower()
        local zoneKey='zone:'..statusGroup..':'..(zone and ('1'..#zone..':'..zone) or '0')
        if settings.groupZone then
            seenSections[zoneKey]=true
            if q.zoneSectionStart and not statusHidden then
                local name='Zone: '..(q.zone or 'Unknown zone')
                if q.zoneSectionCount then name=name..' ('..q.zoneSectionCount..')' end
                view[#view+1]={header=name,key=zoneKey}
            end
        end
        if not statusHidden and not (collapsing and settings.groupZone and collapsedSections[zoneKey]) then view[#view+1]=q end
    end
    if collapsing then for key in pairs(collapsedSections) do if not seenSections[key] then collapsedSections[key]=nil end end end
    knownSections=seenSections
    local VISIBLE=visibleRows()
    offset=math.max(0,math.min(offset,math.max(0,#view-VISIBLE)))
    local totalWatched=settings.panelWatchCount and GetNumQuestWatches and GetNumQuestWatches()
    if type(totalWatched)~='number' or totalWatched<0 then totalWatched=nil end
    local chunks={tostring(offset),tostring(#data),tostring(#view),tostring(totalWatched)}
    local formatted={}
    local selected=settings.panelSelected and GetSuperTrackedQuestID and GetSuperTrackedQuestID()
    for i=1,VISIBLE do
        local q=view[offset+i]
        if q and q.header then
            local marker=collapsing and (collapsedSections[q.key] and '+ ' or '- ') or ''
            formatted[i]={header=true,key=collapsing and q.key or nil,title='|cff88d8ed'..marker..q.header..'|r',detail=''}
            chunks[#chunks+1]='section:'..tostring(q.key)..':'..marker..q.header
        elseif q then
            local title=(q.status=='complete' and '|cff90d49a[Done]|r ' or q.status=='failed' and '|cffff7777[Failed]|r ' or '')..q.title
            if selected and q.id==selected then title='|cff88d8ed> |r'..title end
            if settings.showZone and q.zone then title='|cffb1a8db['..q.zone..']|r '..title end
            if settings.showLevel and q.level then title=('['..q.level..'] ')..title end
            if q.distance and (settings.sort=='closest' or settings.sort=='farthest' or settings.showDistance) then title=('[%.0f yd] '):format(math.sqrt(q.distance))..title end
            local lines={}
            if type(q.logIndex)=='number' and q.logIndex>0 and q.objectives and GetQuestLogLeaderBoard then
                local known,finished=0,0
                local count=settings.panelProgress and q.objectives or math.min(q.objectives,objectiveLines())
                for j=1,count do
                    local text,_,done=GetQuestLogLeaderBoard(j,q.logIndex)
                    if text and text~='' then
                        known=known+1;if done then finished=finished+1 end
                        if j<=objectiveLines() then lines[#lines+1]=(done and '|cff90d49a' or '|cffc4c7ce')..text..'|r' end
                    end
                end
                if settings.panelProgress and q.objectives>0 and known==q.objectives then title=('[%d/%d] '):format(finished,known)..title end
            end
            local detail=table.concat(lines,'\n')
            formatted[i]={id=q.id,title=title,detail=detail}
            chunks[#chunks+1]=q.id..':'..title..':'..detail
        else chunks[#chunks+1]='-' end
    end
    local combined=table.concat(chunks,'\n')
    if combined==signature then return end
    signature=combined
    for i=1,MAX_ROWS do
        local row=rows[i];local value=i<=VISIBLE and formatted[i] or nil
        if value then
            row.questID=value.id;row.sectionKey=value.key;row:EnableMouse(not value.header or value.key~=nil)
            row.title:SetText(value.title);row.detail:SetText(value.detail);row:Show()
        else row.questID=nil;row.sectionKey=nil;row:Hide() end
    end
    local questCount=totalWatched and (('%d / %d quests'):format(#data,totalWatched)) or (#data..' quests')
    if #view>VISIBLE then
        panel.count:SetText(('%d-%d / %d rows  |  %s'):format(offset+1,math.min(offset+VISIBLE,#view),#view,questCount))
    else panel.count:SetText(questCount) end
end
local function update(_,delta)
    elapsed=elapsed+delta
    local interval=tonumber(db().interval) or 0.5
    interval=math.max(0.5,math.min(5,interval))
    if elapsed < interval then return end
    elapsed=0
    draw()
end
local function watchedIndex(id)
    for i=1,GetNumQuestWatches() do
        local questID,_,index=GetQuestWatchInfo(i)
        if questID==id then
            if E.ModernQuestValidIndex and not E.ModernQuestValidIndex(id,index) then return true,nil end
            return true,index
        end
    end
    return false
end
local function selectQuest(self, button)
    if type(self.sectionKey)=='string' then
        if button=='LeftButton' and db().panelCollapseGroups then
            collapsedSections[self.sectionKey]=not collapsedSections[self.sectionKey] and true or nil
            signature=nil;draw()
        end
        return
    end
    if InCombatLockdown() or not self.questID then return end
    if button=='RightButton' then
        local id=self.questID
        local items={{text='Quest actions',isTitle=true,notCheckable=true},
            {text='Move up',notCheckable=true,func=function() if not InCombatLockdown() and watchedIndex(id) then E.ModernQuestManualMove(id,-1) end end},
            {text='Move down',notCheckable=true,func=function() if not InCombatLockdown() and watchedIndex(id) then E.ModernQuestManualMove(id,1) end end}}
        if db().panelMapAction and QuestMapFrame_OpenToQuestDetails then
            items[#items+1]={text='Open quest on map',notCheckable=true,func=function() if not InCombatLockdown() and watchedIndex(id) then QuestMapFrame_OpenToQuestDetails(id) end end}
        end
        if db().panelDetailsAction and QuestLogPopupDetailFrame_Show then
            items[#items+1]={text='Open quest details',notCheckable=true,func=function()
                if InCombatLockdown() then return end
                local watched,index=watchedIndex(id)
                if watched and type(index)=='number' and index>0 then QuestLogPopupDetailFrame_Show(index) end
            end}
        end
        if db().panelLinkAction and GetQuestLink and ChatEdit_InsertLink then
            items[#items+1]={text='Insert quest link in chat',notCheckable=true,func=function()
                if InCombatLockdown() or not watchedIndex(id) then return end
                local link=GetQuestLink(id);if link then ChatEdit_InsertLink(link) end
            end}
        end
        EasyMenu(items,rowMenu,self,0,0,'MENU')
        return
    end
    if watchedIndex(self.questID) then SetSuperTrackedQuestID(self.questID) end
end
local function build()
    if panel then return end
    rowMenu=CreateFrame('Frame',nil,UIParent,'UIDropDownMenuTemplate')
    panel=CreateFrame('Frame','ElvUIModernQuestPanel',UIParent)
    panel:SetSize(280,366);panel:SetFrameStrata('MEDIUM');panel:SetTemplate('Transparent');panel:SetMovable(true);panel:SetClampedToScreen(true)
    panel:EnableMouse(true);panel:EnableMouseWheel(true);panel:RegisterForDrag('LeftButton')
    local pos=db().panelPosition
    if type(pos)=='table' and type(pos.x)=='number' and type(pos.y)=='number' then panel:SetPoint('CENTER',UIParent,'CENTER',pos.x,pos.y) else panel:SetPoint('RIGHT',UIParent,'RIGHT',-250,0) end
    panel.title=panel:CreateFontString(nil,'OVERLAY');panel.title:FontTemplate(nil,13,'OUTLINE');panel.title:SetPoint('TOPLEFT',12,-10);panel.title:SetText('QUESTS  |  LIVE')
    panel.count=panel:CreateFontString(nil,'OVERLAY');panel.count:FontTemplate(nil,10);panel.count:SetPoint('BOTTOMLEFT',12,10)
    local close=CreateFrame('Button',nil,panel,'UIPanelCloseButton');close:SetPoint('TOPRIGHT',0,0)
    close:SetScript('OnClick',function() if E.ModernQuestPanelToggle then E.ModernQuestPanelToggle(false) end end)
    panel.menuButton=CreateFrame('Button',nil,panel)
    panel.menuButton:SetSize(20,20);panel.menuButton:SetPoint('TOPRIGHT',-27,-3);panel.menuButton:SetTemplate('Default');panel.menuButton:Hide()
    local menuLabel=panel.menuButton:CreateFontString(nil,'OVERLAY');menuLabel:FontTemplate(nil,12,'OUTLINE');menuLabel:SetPoint('CENTER',0,1);menuLabel:SetText('...')
    panel.menuButton:SetScript('OnClick',function(self) if E.ModernQuestOpenMenu then E.ModernQuestOpenMenu(self) end end)
    panel.menuButton:SetScript('OnEnter',function(self) GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:SetText('Quest list options');GameTooltip:Show() end)
    panel.menuButton:SetScript('OnLeave',function() GameTooltip:Hide() end)
    panel:SetScript('OnDragStart',function(self) if not InCombatLockdown() and not db().panelLocked then dragging=true;self:StartMoving() end end)
    panel:SetScript('OnDragStop',function(self)
        if not dragging then return end
        dragging=false;self:StopMovingOrSizing()
        local x,y=self:GetCenter();local px,py=UIParent:GetCenter()
        if x and y and px and py then db().panelPosition={x=x-px,y=y-py} end
    end)
    panel:SetScript('OnMouseWheel',function(_,delta) offset=math.max(0,offset-delta); signature=nil;draw() end)
    for i=1,MAX_ROWS do
        local row=CreateFrame('Button',nil,panel)
        row:SetSize(256,42);row:SetPoint('TOPLEFT',panel,'TOPLEFT',12,-35-(i-1)*43)
        row.title=row:CreateFontString(nil,'OVERLAY');row.title:FontTemplate(nil,11,'OUTLINE');row.title:SetPoint('TOPLEFT',0,0);row.title:SetWidth(256);row.title:SetJustifyH('LEFT');row.title:SetWordWrap(false)
        row.detail=row:CreateFontString(nil,'OVERLAY');row.detail:FontTemplate(nil,10);row.detail:SetPoint('TOPLEFT',0,-18);row.detail:SetWidth(256);row.detail:SetJustifyH('LEFT');row.detail:SetWordWrap(false)
        row:RegisterForClicks('LeftButtonUp','RightButtonUp')
        row:SetScript('OnClick',selectQuest)
        row:SetScript('OnEnter',function(self)
            if type(self.sectionKey)=='string' then
                GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:SetText(self.title:GetText() or 'Quest section')
                GameTooltip:AddLine('Left-click to expand or collapse this section.',.7,.7,.7,true);GameTooltip:Show();return
            end
            if not self.questID then return end
            GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:SetText(self.title:GetText() or 'Quest')
            for j=1,GetNumQuestWatches() do
                local id,_,index,num=GetQuestWatchInfo(j)
                if id==self.questID then
                    if type(index)=='number' and index>0 and (not E.ModernQuestValidIndex or E.ModernQuestValidIndex(id,index)) and type(num)=='number' and GetQuestLogLeaderBoard then
                        for n=1,num do local text,_,done=GetQuestLogLeaderBoard(n,index);if text and text~='' then GameTooltip:AddLine(text,done and 0.5 or 1,1,done and 0.5 or 1,true) end end
                    end
                    break
                end
            end
            GameTooltip:AddLine('Left-click: track  |  Right-click: quest actions',0.7,0.7,0.7,true);GameTooltip:Show()
        end)
        row:SetScript('OnLeave',function() GameTooltip:Hide() end)
        rows[i]=row
    end
    panel:Hide()
end
local function updatePanelAppearance(settings)
    if settings.panelHeaderBand and not headerBand then
        headerBand=panel:CreateTexture(nil,'BACKGROUND',nil,2)
        headerBand:SetTexture([[Interface\Buttons\WHITE8X8]])
        headerBand:SetPoint('TOPLEFT',panel,'TOPLEFT',4,-4)
        headerBand:SetPoint('TOPRIGHT',panel,'TOPRIGHT',-4,-4)
        headerBand:SetHeight(26)
    end
    if headerBand then
        if settings.panelHeaderBand then
            local c=type(settings.panelHeaderColor)=='table' and settings.panelHeaderColor or {}
            headerBand:SetVertexColor(math.max(0,math.min(1,tonumber(c.r) or .13)),math.max(0,math.min(1,tonumber(c.g) or .27)),math.max(0,math.min(1,tonumber(c.b) or .34)),math.max(0,math.min(1,tonumber(settings.panelHeaderAlpha) or .65)))
            headerBand:Show()
        else headerBand:Hide() end
    end
    if settings.panelSideRail and not sideRail then
        sideRail=panel:CreateTexture(nil,'ARTWORK',nil,1)
        sideRail:SetTexture([[Interface\Buttons\WHITE8X8]])
        sideRail:SetPoint('TOPLEFT',panel,'TOPLEFT',2,-4)
        sideRail:SetPoint('BOTTOMLEFT',panel,'BOTTOMLEFT',2,4)
    end
    if sideRail then
        if settings.panelSideRail then
            local c=type(settings.panelRailColor)=='table' and settings.panelRailColor or {}
            sideRail:SetWidth(math.max(1,math.min(4,tonumber(settings.panelRailWidth) or 2)))
            sideRail:SetVertexColor(math.max(0,math.min(1,tonumber(c.r) or .45)),math.max(0,math.min(1,tonumber(c.g) or .76)),math.max(0,math.min(1,tonumber(c.b) or .82)),math.max(0,math.min(1,tonumber(settings.panelRailAlpha) or .8)))
            sideRail:Show()
        else sideRail:Hide() end
    end
end
local questEvents={'QUEST_LOG_UPDATE','QUEST_WATCH_LIST_CHANGED','QUEST_WATCH_UPDATE','QUEST_ACCEPTED','QUEST_REMOVED','PLAYER_ENTERING_WORLD','PLAYER_LEVEL_UP'}
local function changed()
    if not panel or not panel:IsShown() then return end
    local settings=db(); local mode=settings.sort
    updatePanelAppearance(settings)
    if settings.panelQuickMenu then panel.menuButton:Show() else panel.menuButton:Hide() end
    panel:SetScale(math.max(0.65,math.min(1.5,tonumber(settings.panelScale) or 1)))
    panel:SetAlpha(math.max(0.3,math.min(1,tonumber(settings.panelAlpha) or 1)))
    local lineCount=objectiveLines()
    local titleSize=math.floor(math.max(9,math.min(16,tonumber(settings.panelTitleSize) or 11)))
    local detailSize=math.floor(math.max(8,math.min(14,tonumber(settings.panelDetailSize) or 10)))
    local titleHeight=titleSize+7
    local detailHeight=detailSize+3
    local rowHeight=titleHeight+lineCount*detailHeight
    local width=math.max(220,math.min(400,tonumber(settings.panelWidth) or 280))
    panel:SetSize(width,58+visibleRows()*(rowHeight+1))
    for i,row in ipairs(rows) do
        row:SetSize(width-24,rowHeight);row.title:SetWidth(width-24);row.detail:SetWidth(width-24);row:ClearAllPoints()
        row.title:FontTemplate(nil,titleSize,'OUTLINE');row.detail:FontTemplate(nil,detailSize)
        row.detail:ClearAllPoints();row.detail:SetPoint('TOPLEFT',row,'TOPLEFT',0,-titleHeight)
        row:SetPoint('TOPLEFT',panel,'TOPLEFT',12,-35-(i-1)*(rowHeight+1))
        row.detail:SetHeight(math.max(1,lineCount*detailHeight))
        row.detail:SetJustifyV('TOP')
    end
    if settings.panelSelected then panel:RegisterEvent('SUPER_TRACKED_QUEST_CHANGED') else panel:UnregisterEvent('SUPER_TRACKED_QUEST_CHANGED') end
    panel:SetScript('OnUpdate',(mode=='closest' or mode=='farthest' or settings.hideUnknownDistance or settings.showDistance or (tonumber(settings.minDistance) or 0)>0 or (tonumber(settings.maxDistance) or 0)>0) and update or nil)
    signature=nil; elapsed=0; draw()
end
E.ModernQuestPanelChanged=changed
E.ModernQuestPanelResetGroups=function() collapsedSections={};signature=nil end
E.ModernQuestPanelSetGroups=function(collapse)
    if not panel or not panel:IsShown() or not db().panelCollapseGroups then return end
    collapsedSections={}
    if collapse then for key in pairs(knownSections) do collapsedSections[key]=true end end
    signature=nil;draw()
end
E.ModernQuestPanelResetPosition=function()
    if InCombatLockdown() then E:Print('Reset quest panel position outside combat.');return end
    db().panelPosition=nil
    if panel then panel:ClearAllPoints();panel:SetPoint('RIGHT',UIParent,'RIGHT',-250,0) end
end
local function toggle(enabled)
    if InCombatLockdown() then E:Print('Change quest panel visibility outside combat.');return end
    db().panelEnabled=enabled and true or nil
    if enabled then
        build(); panel:Show()
        if E.ModernQuestInvalidateZones then E.ModernQuestInvalidateZones() end
        panel:SetScript('OnEvent',function() if E.ModernQuestInvalidateZones then E.ModernQuestInvalidateZones() end;signature=nil;draw() end)
        for _,event in ipairs(questEvents) do panel:RegisterEvent(event) end
        changed()
    elseif panel then
        panel:SetScript('OnUpdate',nil);panel:SetScript('OnEvent',nil)
        for _,event in ipairs(questEvents) do panel:UnregisterEvent(event) end
        panel:UnregisterEvent('SUPER_TRACKED_QUEST_CHANGED')
        panel:Hide()
    end
end
E.ModernQuestPanelToggle=toggle
hooksecurefunc(B,'Initialize',function()
    if not db().panelEnabled then return end
    if not InCombatLockdown() then toggle(true);return end
    local deferred=CreateFrame('Frame')
    deferred:RegisterEvent('PLAYER_REGEN_ENABLED')
    deferred:SetScript('OnEvent',function(self)
        self:UnregisterEvent('PLAYER_REGEN_ENABLED');self:SetScript('OnEvent',nil)
        if db().panelEnabled then toggle(true) end
    end)
end)
