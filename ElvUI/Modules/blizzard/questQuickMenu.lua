local E = unpack(select(2, ...))
local B = E:GetModule('Blizzard')
local button, dropdown, ticker
local snapshot = {}

local function nativeSortAvailable(notify)
    local available=type(SortQuestWatches)=='function' and type(ObjectiveTracker_Update)=='function'
    if not available and notify then E:Print('Native quest sorting APIs are unavailable on this client.') end
    return available
end

-- Only explicit clicks change Blizzard's quest-tracking CVar or supertracked quest.
local function useProximity()
	if InCombatLockdown() or not nativeSortAvailable(true) then return end
	local current = GetCVar('trackQuestSorting')
	if not current or current == 'proximity' then return end
	ElvCharacterDB.modernQuestPreviousSorting = current
	SetCVar('trackQuestSorting', 'proximity')
	SortQuestWatches()
	ObjectiveTracker_Update(OBJECTIVE_TRACKER_UPDATE_MODULE_QUEST)
end

-- Checks run only when explicitly enabled; do not relayout unless the order changes.
local function tick(_, elapsed)
	ticker.elapsed = (ticker.elapsed or 0) + elapsed
    local interval=math.max(.5,math.min(5,tonumber(ElvCharacterDB.modernQuestLiveInterval) or .5))
	if ticker.elapsed < interval then return end
	ticker.elapsed = 0
	if InCombatLockdown() then return end
    if not nativeSortAvailable(true) then ticker:SetScript('OnUpdate',nil);return end
	if GetCVar('trackQuestSorting') ~= 'proximity' then
		ElvCharacterDB.modernQuestLiveSort = nil
		ticker:SetScript('OnUpdate', nil)
		return
	end
	local count = GetNumQuestWatches()
	if count < 2 then return end
	for i = 1, count do snapshot[i] = GetQuestWatchInfo(i) end
	SortQuestWatches()
	for i = 1, count do
		if snapshot[i] ~= GetQuestWatchInfo(i) then
			ObjectiveTracker_Update(OBJECTIVE_TRACKER_UPDATE_MODULE_QUEST)
			break
		end
	end
	for i = 1, count do snapshot[i] = nil end
end

local function setLiveSort(enabled)
	if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.'); return end
	if enabled then
        if not nativeSortAvailable(true) then return end
		useProximity()
		if GetCVar('trackQuestSorting') ~= 'proximity' then return end
	end
	ElvCharacterDB.modernQuestLiveSort = enabled and true or nil
	if ticker then ticker.elapsed = 0; ticker:SetScript('OnUpdate', enabled and tick or nil) end
end
E.ModernQuestLiveSort = setLiveSort

local function restoreSorting()
	if InCombatLockdown() then return end
	local previous = ElvCharacterDB.modernQuestPreviousSorting
	if not previous then return end
	setLiveSort(false)
	SetCVar('trackQuestSorting', previous)
	ElvCharacterDB.modernQuestPreviousSorting = nil
	if type(SortQuestWatches)=='function' then SortQuestWatches() end
	if type(ObjectiveTracker_Update)=='function' then ObjectiveTracker_Update(OBJECTIVE_TRACKER_UPDATE_MODULE_QUEST) end
end

E.ModernQuestRestoreSorting = restoreSorting

local function chooseQuest(_, questID)
	if InCombatLockdown() or not questID then return end
	-- The tracker can change while the menu is open; don't select a stale quest.
	for i = 1, GetNumQuestWatches() do
		if GetQuestWatchInfo(i) == questID then
			SetSuperTrackedQuestID(questID)
			return
		end
	end
end

local function questList(localOnly, incompleteOnly)
	local entries = {}
	local selected = GetSuperTrackedQuestID()
	for i = 1, GetNumQuestWatches() do
		local id, title, _, _, _, isComplete, _, _, _, _, _, _, _, _, _, localPOI = GetQuestWatchInfo(i)
		if id and title and (not localOnly or localPOI) and (not incompleteOnly or not isComplete or isComplete == 0 or isComplete == -1) then
			entries[#entries + 1] = { text = title, checked = id == selected, func = chooseQuest, arg1 = id }
		end
	end
	if #entries == 0 then entries[1] = { text = localOnly and 'No local map markers' or incompleteOnly and 'No incomplete watched quests' or 'No tracked quests', disabled = true, notCheckable = true } end
	return entries
end

-- View-only browser: never removes watches or replaces Blizzard tracker functions.
-- The tracker still uses Blizzard order; these settings affect only this submenu.
local function browserSettings()
    local d = ElvCharacterDB.modernQuestBrowser
    if type(d) ~= 'table' then d = {}; ElvCharacterDB.modernQuestBrowser = d end
    return d
end
local sortChoices = {{'watch','Watch order'}, {'closest','Closest first'}, {'farthest','Farthest first'}, {'name','Name'}, {'level','Level'}, {'zone','Quest log zone'}, {'manual','Manual order'}, {'difficulty','Difficulty (hardest first)'}, {'nameDesc','Name (Z to A)'}, {'levelDesc','Level (highest first)'}, {'zoneDesc','Quest log zone (Z to A)'}}
local statusChoices = {{'all','All statuses'}, {'active','Active only'}, {'complete','Completed only'}, {'failed','Failed only'}, {'bottom','Completed last'}, {'separate','Completed section'}, {'separateAll','Active, failed, completed sections'}}
local typeChoices = {{'all','All quest types'}, {'ordinary','Ordinary quests'}, {'story','Story quests'}, {'task','Task quests'}, {'bounty','Bounty quests'}, {'dungeon','Dungeon tagged'}, {'raid','Raid tagged'}, {'group','Group tagged'}, {'pvp','PvP tagged'}, {'scenario','Scenario tagged'}}
local objectiveTypeChoices = {{'all','All objective types'}, {'monster','Monster'}, {'item','Item'}, {'object','Object'}, {'event','Event'}}
local objectiveChoices = {{'all','All objectives'}, {'with','With objectives'}, {'without','Without objectives'}, {'unfinished','At least one unfinished objective'}, {'finished','All known objectives finished'}}
local function choices(options, key)
    local out = {}
    local db = browserSettings()
    for _, choice in ipairs(options) do
        local value, label = choice[1], choice[2]
        out[#out+1] = {text=label, checked=(db[key] or options[1][1])==value, func=function() browserSettings()[key]=value; if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end}
    end
    return out
end
local zoneCache,zoneCacheTime
E.ModernQuestInvalidateZones=function() zoneCache=nil;zoneCacheTime=nil end
local function questZones()
    local now=GetTime and GetTime()
    if zoneCache and type(now)=='number' and zoneCacheTime and now>=zoneCacheTime and now-zoneCacheTime<2 then return zoneCache end
    local zones, current = {}, nil
    if not GetNumQuestLogEntries or not GetQuestLogTitle then return zones end
    local count = GetNumQuestLogEntries() or 0
    for i=1,count do
        local name, _, _, header, _, _, _, id = GetQuestLogTitle(i)
        if header then current=name elseif id then zones[id]=current end
    end
    if type(now)=='number' then zoneCache=zones;zoneCacheTime=now end
    return zones
end
-- A quest-log index may become stale between watch and log updates. Refuse a
-- confirmed mismatch rather than displaying or acting on another quest's data.
local function questLogData(id,index)
    if type(index)~='number' or index<=0 or index>=math.huge or index~=math.floor(index) then return false end
    if not GetQuestLogTitle then return true end
    local name,level,_,isHeader,_,_,_,logID,_,_,_,_,_,_,_,_,scaling=GetQuestLogTitle(index)
    if not name or isHeader or (type(logID)=='number' and logID~=id) then return false end
    return true,level,scaling
end
E.ModernQuestValidIndex=questLogData
local function browserRows()
    local db=browserSettings(); local mode=db.sort or 'watch'; local filter=db.status or 'all'; local obj=db.objectives or 'all'; local kind=db.kind or 'all'; local objectiveType=db.objectiveType or 'all'
    local query=type(db.search)=='string' and db.search:match('^%s*(.-)%s*$'):lower() or ''
    local minLevel=math.max(0,math.min(120,tonumber(db.minLevel) or 0))
    local maxLevel=math.max(0,math.min(120,tonumber(db.maxLevel) or 0))
    local minDistance=math.max(0,math.min(10000,tonumber(db.minDistance) or 0))
    local maxDistance=math.max(0,math.min(10000,tonumber(db.maxDistance) or 0))
    local zones = (mode == 'zone' or mode == 'zoneDesc' or db.showZone or db.groupZone or (query~='' and db.searchZone)) and questZones() or {}
    local hiddenTypes=type(db.hideTypes)=='table' and db.hideTypes or {}
    local hiddenObjectives=type(db.hideObjectiveTypes)=='table' and db.hideObjectiveTypes or nil
    local hasHiddenObjectives=hiddenObjectives and next(hiddenObjectives)
    local needTags=kind=='ordinary' or kind=='dungeon' or kind=='raid' or kind=='group' or kind=='pvp' or kind=='scenario'
        or hiddenTypes.ordinary or hiddenTypes.dungeon or hiddenTypes.raid or hiddenTypes.group or hiddenTypes.pvp or hiddenTypes.scenario
    local ranks={}
    if mode=='manual' and type(db.manualOrder)=='table' then for i,id in ipairs(db.manualOrder) do ranks[id]=i end end
    local rows = {}
    for i=1,GetNumQuestWatches() do
        local id, title, index, objectives, _, complete, _, _, _, _, _, task, bounty, story, _, _, hidden = GetQuestWatchInfo(i)
        if id and title then
            local validIndex,logLevel,logScaling=questLogData(id,index)
            local failed = type(complete)=='number' and complete < 0
            local done = complete == true or (type(complete)=='number' and complete > 0)
            local status = failed and 'failed' or done and 'complete' or 'active'
            local num = type(objectives)=='number' and objectives or nil
            local tags={}
            if needTags and GetQuestTagInfo then
                local tag,_,worldTag=GetQuestTagInfo(id)
                local function matches(value,constant) return value~=nil and constant~=nil and value==constant end
                tags.dungeon=matches(tag,QUEST_TAG_DUNGEON) or matches(worldTag,LE_QUEST_TAG_TYPE_DUNGEON)
                tags.raid=matches(tag,QUEST_TAG_RAID) or matches(tag,QUEST_TAG_RAID10) or matches(tag,QUEST_TAG_RAID25) or matches(worldTag,LE_QUEST_TAG_TYPE_RAID)
                tags.group=matches(tag,QUEST_TAG_GROUP)
                tags.pvp=matches(tag,QUEST_TAG_PVP) or matches(worldTag,LE_QUEST_TAG_TYPE_PVP)
                tags.scenario=matches(tag,QUEST_TAG_SCENARIO)
            end
            tags.story=story and true or false;tags.task=task and true or false;tags.bounty=bounty and true or false
            tags.ordinary=not (tags.story or tags.task or tags.bounty or tags.dungeon or tags.raid or tags.group or tags.pvp or tags.scenario)
            local typeMatch=kind=='all' or tags[kind]
            local passes = typeMatch and (filter=='all' or (filter=='bottom' or filter=='separate' or filter=='separateAll') or filter==status) and (obj=='all' or ((obj=='unfinished' or obj=='finished') and true) or (num and ((obj=='with' and num>0) or (obj=='without' and num==0))))
            if passes then for name,value in pairs(hiddenTypes) do if value and tags[name] then passes=false;break end end end
            if passes and ((db.hideActive and status=='active') or (db.hideDone and done) or (db.hideFailed and failed) or (db.hideNoObjectives and (not num or num==0))) then passes=false end
            if passes and (obj=='unfinished' or obj=='finished') then
                local known,unfinished=0,0
                if validIndex and num and num>0 and GetQuestLogLeaderBoard then
                    for n=1,num do
                        local text,_,done=GetQuestLogLeaderBoard(n,index)
                        if text and text~='' then known=known+1;if not done then unfinished=unfinished+1 end end
                    end
                end
                -- An incomplete objective list is not evidence that all objectives are finished.
                passes=known>0 and (obj=='unfinished' and unfinished>0 or obj=='finished' and known==num and unfinished==0)
            end
            if passes and db.hideClientHidden and (hidden==true or hidden==1) then passes=false end
            if passes and db.hideMissingLog and not validIndex then passes=false end
            if passes and objectiveType~='all' then
                passes=false
                if validIndex and num and GetQuestLogLeaderBoard then
                    for n=1,num do local _,objectiveKind=GetQuestLogLeaderBoard(n,index);if objectiveKind==objectiveType then passes=true;break end end
                end
            end
            if passes and hasHiddenObjectives and validIndex and num and GetQuestLogLeaderBoard then
                for n=1,num do
                    local _,objectiveKind=GetQuestLogLeaderBoard(n,index)
                    if objectiveKind and hiddenObjectives[objectiveKind] then passes=false;break end
                end
            end
            if passes and query~='' then
                local function contains(text) return type(text)=='string' and text:lower():find(query,1,true)~=nil end
                local matched=contains(title) or (db.searchZone and contains(zones[id]))
                if not matched and db.searchObjectives and validIndex and num and GetQuestLogLeaderBoard then
                    for n=1,num do
                        local text=GetQuestLogLeaderBoard(n,index)
                        if contains(text) then matched=true;break end
                    end
                end
                if not matched then passes=false end
            end
            if passes then
                local level, scaling, difficulty
                if validIndex and type(logLevel)=='number' and logLevel>0 then level=logLevel;scaling=logScaling end
                local levelMatches=(minLevel==0 or (level and level>=minLevel)) and (maxLevel==0 or (level and level<=maxLevel))
                if mode=='difficulty' and level and GetQuestDifficultyColor and QuestDifficultyColors then
                    local color=GetQuestDifficultyColor(level,scaling)
                    local colors=QuestDifficultyColors
                    if color and color==colors.impossible then difficulty=5 elseif color and color==colors.verydifficult then difficulty=4 elseif color and color==colors.difficult then difficulty=3 elseif color and color==colors.standard then difficulty=2 elseif color and color==colors.trivial then difficulty=1 end
                end
                local distance
                if levelMatches and (mode=='closest' or mode=='farthest' or db.hideUnknownDistance or db.showDistance or minDistance>0 or maxDistance>0) and validIndex and GetDistanceSqToQuest then
                    local d, same = GetDistanceSqToQuest(index)
                    if same and type(d)=='number' and d>=0 and d<math.huge then distance=d end
                end
                local distanceMatches=(minDistance==0 or (distance and distance>=minDistance*minDistance)) and (maxDistance==0 or (distance and distance<=maxDistance*maxDistance))
                if levelMatches and distanceMatches and (not db.hideUnknownDistance or distance~=nil) then
                    rows[#rows+1]={id=id,title=title,index=i,logIndex=validIndex and index or nil,objectives=num,level=level,difficulty=difficulty,manualRank=ranks[id],distance=distance,zone=zones[id],status=status}
                end
            end
        end
    end
    local function compare(a,b)
        if filter=='separateAll' and a.status~=b.status then
            local order={active=1,failed=2,complete=3};return order[a.status]<order[b.status]
        end
        if (filter=='bottom' or filter=='separate') and (a.status=='complete') ~= (b.status=='complete') then return a.status~='complete' end
        if db.groupZone then
            local az,bz=a.zone and a.zone:lower(),b.zone and b.zone:lower()
            if az==nil and bz~=nil then return false end
            if az~=nil and bz==nil then return true end
            if az~=bz then if mode=='zoneDesc' then return az>bz else return az<bz end end
        end
        local x,y
        if mode=='name' or mode=='nameDesc' then x,y=a.title:lower(),b.title:lower()
        elseif mode=='level' or mode=='levelDesc' then x,y=a.level,b.level
        elseif mode=='zone' or mode=='zoneDesc' then x,y=a.zone and a.zone:lower(),b.zone and b.zone:lower()
        elseif mode=='manual' then x,y=a.manualRank,b.manualRank
        elseif mode=='difficulty' then x,y=a.difficulty,b.difficulty
        elseif mode=='closest' or mode=='farthest' then x,y=a.distance,b.distance end
        if x==nil and y~=nil then return false end
        if x~=nil and y==nil then return true end
        if x~=y then if mode=='farthest' or mode=='difficulty' or mode=='nameDesc' or mode=='levelDesc' or mode=='zoneDesc' then return x>y else return x<y end end
        return a.index<b.index
    end
    if db.groupZone or mode~='watch' or filter=='bottom' or filter=='separate' or filter=='separateAll' then table.sort(rows,compare) end
    if filter=='separateAll' then
        for i,row in ipairs(rows) do row.sectionStart=i==1 or row.status~=rows[i-1].status end
    elseif filter=='separate' then
        for i,row in ipairs(rows) do if row.status=='complete' and (i==1 or rows[i-1].status~='complete') then row.completedSectionStart=true;break end end
    end
    if db.groupZone then
        for i,row in ipairs(rows) do
            local previous=rows[i-1]
            local statusBreak=previous and ((filter=='separateAll' and previous.status~=row.status)
                or ((filter=='bottom' or filter=='separate') and (previous.status=='complete')~=(row.status=='complete')))
            local previousZone=previous and previous.zone and previous.zone:lower()
            local currentZone=row.zone and row.zone:lower()
            row.zoneSectionStart=not previous or statusBreak or previousZone~=currentZone
        end
    end
    if db.showSectionCounts then
        local statusHead,zoneHead
        for i,row in ipairs(rows) do
            if filter=='separateAll' or filter=='separate' then
                if i==1 or row.sectionStart or row.completedSectionStart then statusHead=row;statusHead.statusSectionCount=0 end
                statusHead.statusSectionCount=statusHead.statusSectionCount+1
            end
            if db.groupZone then
                if row.zoneSectionStart then zoneHead=row;zoneHead.zoneSectionCount=0 end
                if zoneHead then zoneHead.zoneSectionCount=zoneHead.zoneSectionCount+1 end
            end
        end
    end
    return rows
end
E.ModernQuestBrowserRows = browserRows
-- Reorder only our presentation. Capture the visible order the user is actually
-- looking at, while leaving filtered-out quests in their existing rank slots.
local function manualMove(id, direction)
    if InCombatLockdown() then E:Print('Move quests outside combat.');return end
    if direction~=-1 and direction~=1 then return end
    local d=browserSettings()
    local visible=browserRows(); local selected
    for i,row in ipairs(visible) do if row.id==id then selected=i;break end end
    if not selected then return end
    local neighbor=selected+direction
    if neighbor<1 or neighbor>#visible then return end
    local function group(row)
        if d.status=='separateAll' then return row.status end
        if d.status=='separate' or d.status=='bottom' then return row.status=='complete' and 'complete' or 'other' end
        return 'all'
    end
    if group(visible[selected])~=group(visible[neighbor]) then
        E:Print('Grouped quests cannot move across status sections.');return
    end
    if d.groupZone and (visible[selected].zone and visible[selected].zone:lower())~=(visible[neighbor].zone and visible[neighbor].zone:lower()) then
        E:Print('Grouped quests cannot move across zone sections.');return
    end
    visible[selected],visible[neighbor]=visible[neighbor],visible[selected]
    local rank={}
    if type(d.manualOrder)=='table' then for i,v in ipairs(d.manualOrder) do if not rank[v] then rank[v]=i end end end
    local all,tracked,shown={},{},{}
    for _,row in ipairs(visible) do shown[row.id]=true end
    for i=1,GetNumQuestWatches() do
        local q=GetQuestWatchInfo(i)
        if q and not tracked[q] then all[#all+1]={id=q,index=i,rank=rank[q]};tracked[q]=true end
    end
    table.sort(all,function(a,b)
        if a.rank and b.rank then return a.rank<b.rank end
        if a.rank then return true elseif b.rank then return false end
        return a.index<b.index
    end)
    local order,nextVisible={},1
    for _,entry in ipairs(all) do
        if shown[entry.id] then order[#order+1]=visible[nextVisible].id;nextVisible=nextVisible+1
        else order[#order+1]=entry.id end
    end
    -- Preserve ranks of previously watched quests so they can be watched again.
    if type(d.manualOrder)=='table' then
        for _,old in ipairs(d.manualOrder) do if old and not tracked[old] then order[#order+1]=old;tracked[old]=true end end
    end
    d.manualOrder=order;d.sort='manual'
    if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end
end

E.ModernQuestManualMove=manualMove

local function browserList()
    local mode=browserSettings().sort or 'watch'
    local rows, entries=browserRows(), {}
    local selected=GetSuperTrackedQuestID()
    for i,row in ipairs(rows) do
        local filter=browserSettings().status
        if (filter=='separate' and (i==1 or row.completedSectionStart)) or (filter=='separateAll' and row.sectionStart) then
            local title=row.status=='complete' and 'Completed quests' or row.status=='failed' and filter=='separateAll' and 'Failed quests' or filter=='separateAll' and 'Active quests' or 'Active and failed quests'
            if row.statusSectionCount then title=title..' ('..row.statusSectionCount..')' end
            entries[#entries+1]={text=title,isTitle=true,notCheckable=true}
        end
        if browserSettings().groupZone and row.zoneSectionStart then
            local title='Zone: '..(row.zone or 'Unknown zone')
            if row.zoneSectionCount then title=title..' ('..row.zoneSectionCount..')' end
            entries[#entries+1]={text=title,isTitle=true,notCheckable=true}
        end
        local prefix = row.status=='complete' and '[Done] ' or row.status=='failed' and '[Failed] ' or ''
        if (mode=='level' or mode=='levelDesc' or browserSettings().showLevel) and row.level then prefix='['..row.level..'] '..prefix end
        if (mode=='zone' or mode=='zoneDesc') and row.zone then prefix='['..row.zone..'] '..prefix end
        if (mode=='closest' or mode=='farthest' or browserSettings().showDistance) and row.distance then prefix=('[%.0f yd] '):format(math.sqrt(row.distance))..prefix end
        entries[#entries+1]={text=prefix..row.title, checked=row.id==selected,func=chooseQuest,arg1=row.id}
    end
    if #entries==0 then entries[1]={text='No matching watched quests',disabled=true,notCheckable=true} end
    return entries
end

local function typeExclusions()
    local items={}
    local d=browserSettings()
    local excluded=type(d.hideTypes)=='table' and d.hideTypes or {}
    for i=2,#typeChoices do
        local key,label=typeChoices[i][1],typeChoices[i][2]
        items[#items+1]={text='Hide '..label,checked=not not excluded[key],func=function()
            if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.');return end
            local current=browserSettings()
            if type(current.hideTypes)~='table' then current.hideTypes={} end
            current.hideTypes[key]=not current.hideTypes[key] and true or nil
            if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end
        end}
    end
    items[#items+1]={text='Clear type exclusions',notCheckable=true,func=function()
        if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.');return end
        browserSettings().hideTypes=nil
        if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end
    end}
    return items
end

local function objectiveExclusions()
    local items={}
    local d=browserSettings()
    local excluded=type(d.hideObjectiveTypes)=='table' and d.hideObjectiveTypes or {}
    for i=2,#objectiveTypeChoices do
        local key,label=objectiveTypeChoices[i][1],objectiveTypeChoices[i][2]
        items[#items+1]={text='Hide quests with '..label..' objectives',checked=not not excluded[key],func=function()
            if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.');return end
            local current=browserSettings()
            if type(current.hideObjectiveTypes)~='table' then current.hideObjectiveTypes={} end
            current.hideObjectiveTypes[key]=not current.hideObjectiveTypes[key] and true or nil
            if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end
        end}
    end
    items[#items+1]={text='Clear objective exclusions',notCheckable=true,func=function()
        if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.');return end
        browserSettings().hideObjectiveTypes=nil
        if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end
    end}
    return items
end

local function showMenu(self)
	if InCombatLockdown() then
		E:Print('Quest tracker options are unavailable in combat.')
		return
	end
    E.ModernQuestInvalidateZones()
	local current = GetCVar('trackQuestSorting')
	local previous = ElvCharacterDB.modernQuestPreviousSorting
	local menu = {
		{ text = 'Quest tracker', isTitle = true, notCheckable = true },
		{ text = 'Sort tracked quests by proximity', checked = current == 'proximity', disabled = not current or current == 'proximity', func = useProximity },
		{ text = ('Live proximity updates (every %.1f sec)'):format(math.max(.5,math.min(5,tonumber(ElvCharacterDB.modernQuestLiveInterval) or .5))), checked = not not ElvCharacterDB.modernQuestLiveSort, func = function() setLiveSort(not ElvCharacterDB.modernQuestLiveSort) end },
		{ text = 'Restore previous sorting', notCheckable = true, disabled = not previous, func = restoreSorting },
		{ text = 'Choose navigation quest', notCheckable = true, hasArrow = true, menuList = questList(false) },
		{ text = 'Incomplete watched quests', notCheckable = true, hasArrow = true, menuList = questList(false, true) },
		{ text = 'Quests with local map markers', notCheckable = true, hasArrow = true, menuList = questList(true) },
        { text = 'Quest browser (view only)', notCheckable=true, hasArrow=true, menuList=browserList() },
        { text = 'List sort (browser and custom panel)' , notCheckable=true, hasArrow=true, menuList=choices(sortChoices, 'sort') },
        { text = 'List status filter', notCheckable=true, hasArrow=true, menuList=choices(statusChoices, 'status') },
        { text = 'List objective filter', notCheckable=true, hasArrow=true, menuList=choices(objectiveChoices, 'objectives') },
        { text = 'List quest type filter', notCheckable=true, hasArrow=true, menuList=choices(typeChoices, 'kind') },
        { text = 'Show live quest panel', checked=not not browserSettings().panelEnabled, func=function() if E.ModernQuestPanelToggle then E.ModernQuestPanelToggle(not browserSettings().panelEnabled) end end },
        { text='Additional list filters', notCheckable=true, hasArrow=true, menuList={
            {text='Hide completed', checked=not not browserSettings().hideDone, func=function() local d=browserSettings();d.hideDone=not d.hideDone;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Hide failed', checked=not not browserSettings().hideFailed, func=function() local d=browserSettings();d.hideFailed=not d.hideFailed;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Hide quests flagged hidden by client', checked=not not browserSettings().hideClientHidden, func=function() local d=browserSettings();d.hideClientHidden=not d.hideClientHidden;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Hide quests without a quest-log index', checked=not not browserSettings().hideMissingLog, func=function() local d=browserSettings();d.hideMissingLog=not d.hideMissingLog;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Hide quests with unknown distance', checked=not not browserSettings().hideUnknownDistance, func=function() local d=browserSettings();d.hideUnknownDistance=not d.hideUnknownDistance;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Hide zero or unknown objectives', checked=not not browserSettings().hideNoObjectives, func=function() local d=browserSettings();d.hideNoObjectives=not d.hideNoObjectives;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Hide active', checked=not not browserSettings().hideActive, func=function() local d=browserSettings();d.hideActive=not d.hideActive;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
        }},
        { text='List objective type', notCheckable=true, hasArrow=true, menuList=choices(objectiveTypeChoices,'objectiveType') },
        {text='List display',notCheckable=true,hasArrow=true,menuList={
            {text='Show quest levels',checked=not not browserSettings().showLevel,func=function() local d=browserSettings();d.showLevel=not d.showLevel;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Show available distances',checked=not not browserSettings().showDistance,func=function() local d=browserSettings();d.showDistance=not d.showDistance;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Show quest-log zone in panel',checked=not not browserSettings().showZone,func=function() local d=browserSettings();d.showZone=not d.showZone;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Group list by quest-log zone',checked=not not browserSettings().groupZone,func=function() if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.');return end;local d=browserSettings();d.groupZone=not d.groupZone;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
            {text='Show section quest counts',checked=not not browserSettings().showSectionCounts,func=function() if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.');return end;local d=browserSettings();d.showSectionCounts=not d.showSectionCounts;if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end end},
        }},
        {text='Exclude quest types independently',notCheckable=true,hasArrow=true,menuList=typeExclusions()},
        {text='Exclude objective types independently',notCheckable=true,hasArrow=true,menuList=objectiveExclusions()},
        {text='Reset list filters',notCheckable=true,func=function()
            if InCombatLockdown() then E:Print('Quest tracker options are unavailable in combat.');return end
            local d=browserSettings()
            for _,key in ipairs({'status','objectives','kind','objectiveType','hideActive','hideDone','hideFailed','hideTypes','hideObjectiveTypes','hideNoObjectives','hideUnknownDistance','hideMissingLog','hideClientHidden','search','minLevel','maxLevel','minDistance','maxDistance'}) do d[key]=nil end
            if E.ModernQuestPanelChanged then E.ModernQuestPanelChanged() end
        end},
		{ text = 'Close', notCheckable = true },
	}
	EasyMenu(menu, dropdown, self, 0, 0, 'MENU')
end

E.ModernQuestOpenMenu=function(anchor)
    if not dropdown then E:Print('Quest tracker menu is not available yet.');return end
    if anchor then showMenu(anchor) end
end

local function createButton()
	if button or not ObjectiveTrackerFrame then return end
	local tracker = ObjectiveTrackerFrame
	button = CreateFrame('Button', 'ElvUIQuestQuickMenuButton', tracker)
	button:SetSize(18, 18)
	-- Outside the upper-left edge, not over tracker text or the collapse button.
	button:SetPoint('TOPRIGHT', tracker, 'TOPLEFT', -5, 0)
	button:SetFrameLevel(tracker:GetFrameLevel() + 5)
	button:SetTemplate('Default')
	local label = button:CreateFontString(nil, 'OVERLAY')
	label:FontTemplate(nil, 14, 'OUTLINE')
	label:SetPoint('CENTER', 0, 1)
	label:SetText('...')
	button:SetScript('OnClick', showMenu)
	button:SetScript('OnEnter', function(self)
		GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
		GameTooltip:SetText('Quest tracker options')
		GameTooltip:AddLine('Local map markers are not a zone-only tracker filter.', 1, 1, 1, true)
		GameTooltip:Show()
	end)
	button:SetScript('OnLeave', function() GameTooltip:Hide() end)
	dropdown = CreateFrame('Frame', 'ElvUIQuestQuickMenuDropdown', UIParent, 'UIDropDownMenuTemplate')
	ticker = CreateFrame('Frame')
	if ElvCharacterDB.modernQuestLiveSort and nativeSortAvailable(false) then ticker:SetScript('OnUpdate', tick) end
end

-- Blizzard's module runs after saved variables have been loaded.
hooksecurefunc(B, 'Initialize', createButton)
