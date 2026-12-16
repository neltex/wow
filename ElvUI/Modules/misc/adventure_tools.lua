local E = unpack(select(2, ...))
local T = E:NewModule('AdventureTools', 'AceEvent-3.0')
local buttons, menu = {}, nil
local function settings() return E.db and E.db.unitframe and E.db.unitframe.modern end
local function enabled(key) local db = settings(); return db and db[key] end
local function notify(msg) E:Print('Adventure Tools: '..msg) end
local function isCombat() if InCombatLockdown() then notify('Unavailable in combat.'); return true end end

local function button(parent, text, y, click)
	local b = CreateFrame('Button', nil, parent)
	b:SetSize(82, 20)
	if parent == WorldMapFrame then
		b:SetPoint('BOTTOMRIGHT', parent, 'BOTTOMRIGHT', -34, 10)
	else
		b:SetPoint('TOPRIGHT', parent, 'TOPRIGHT', -40, -32)
	end
	b:SetTemplate('Default')
	local label = b:CreateFontString(nil, 'OVERLAY')
	label:FontTemplate(nil, 11, 'OUTLINE')
	label:SetPoint('CENTER')
	label:SetText(text)
	b:SetScript('OnClick', click)
	return b
end

local function equipmentMenu(self)
	if isCombat() then return end
	if not C_EquipmentSet or not C_EquipmentSet.GetEquipmentSetIDs or not C_EquipmentSet.GetEquipmentSetInfo or not C_EquipmentSet.UseEquipmentSet then notify('Equipment-set API unavailable.'); return end
	local list = {{text='Equipment sets', isTitle=true, notCheckable=true}}
	for _, id in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
		local name, _, setID, equipped, _, _, _, lost = C_EquipmentSet.GetEquipmentSetInfo(id)
		if name and setID then
			local suffix = lost and lost > 0 and (' (missing: '..lost..')') or ''
			list[#list+1] = {text=name..suffix, checked=not not equipped, disabled=lost and lost > 0,
				func=function(_, selected)
					if isCombat() then return end
					local name, _, _, _, _, _, _, missing = C_EquipmentSet.GetEquipmentSetInfo(selected)
					if not name or (missing and missing > 0) then notify('That set is unavailable or has missing items.'); return end
					C_EquipmentSet.UseEquipmentSet(selected)
				end, arg1=setID}
		end
	end
	if #list == 1 then list[2] = {text='Create sets in the equipment manager', disabled=true, notCheckable=true} end
	EasyMenu(list, menu, self, 0, 0, 'MENU')
end

local function specID()
	local index = GetSpecialization()
	if not index then return nil end
	return GetSpecializationInfo(index)
end
local function snapshots()
	ElvCharacterDB.adventureTalentSnapshots = ElvCharacterDB.adventureTalentSnapshots or {}
	local id = specID()
	if not id then return end
	local all = ElvCharacterDB.adventureTalentSnapshots
	all[id] = all[id] or {}
	return all[id]
end
local function capture()
	local group = GetActiveSpecGroup()
	local selected = {}
	for row = 1, (MAX_TALENT_TIERS or 7) do
		for col = 1, (NUM_TALENT_COLUMNS or 3) do
			local id, name, _, chosen = GetTalentInfo(row, col, group)
			if chosen and id and name then selected[row] = {id=id, name=name} end
		end
	end
	return selected
end
local function showSnapshot(_, index)
	local list = snapshots(); local preset = list and list[index]
	if not preset then return end
	local current = capture()
	notify('Saved talents: '..preset.name..' (select changes manually in the talent window)')
	for row = 1, (MAX_TALENT_TIERS or 7) do
		local want = preset.rows[row]
		if want then
			local same = current[row] and current[row].id == want.id
			notify(('Tier %d: %s%s'):format(row, want.name, same and ' (selected)' or ' (different)'))
		end
	end
end
StaticPopupDialogs['ELVUI_ADVENTURE_SAVE_TALENTS'] = {
	text='Name this talent snapshot (current specialization):', button1=SAVE, button2=CANCEL,
	hasEditBox=true, maxLetters=32, timeout=0, whileDead=true, hideOnEscape=true,
	OnAccept=function(self)
		local name = self.editBox:GetText():match('^%s*(.-)%s*$')
		local list = snapshots()
		if not list or name == '' then notify('A specialization and name are required.'); return end
		if #list >= 10 then notify('Maximum of 10 snapshots per specialization.'); return end
		local rows = capture()
		if not next(rows) then notify('No selected talents to save.'); return end
		list[#list+1] = {name=name, rows=rows}
		notify('Saved '..name..'.')
	end,
	EditBoxOnEnterPressed=function(self) self:GetParent().button1:Click() end,
}
local function talentMenu(self)
	local list = snapshots()
	if not list then notify('Select a specialization first.'); return end
	local m = {{text='Talent snapshots', isTitle=true, notCheckable=true},
		{text='Save current talents', notCheckable=true, func=function() StaticPopup_Show('ELVUI_ADVENTURE_SAVE_TALENTS') end}}
	for i, preset in ipairs(list) do
		local index, saved = i, preset
		m[#m+1] = {text=preset.name, hasArrow=true, notCheckable=true, menuList={
			{text='Compare in chat', func=showSnapshot, arg1=index, notCheckable=true},
			{text='Delete snapshot', notCheckable=true, func=function() local current = snapshots(); if current and current[index] == saved then table.remove(current,index); notify('Deleted '..saved.name..'.') end end},
		}}
	end
	EasyMenu(m, menu, self, 0, 0, 'MENU')
end

local function copyPlayerCoordinates()
	local x, y = GetPlayerMapPosition('player')
	if not x or not y or (x == 0 and y == 0) then notify('Player coordinates are unavailable for this map.'); return end
	local edit = ChatEdit_ChooseBoxForSend()
	if not edit then notify('No chat input is available.'); return end
	if not edit:IsShown() then ChatEdit_ActivateChat(edit) end
	local mapID = GetCurrentMapAreaID and GetCurrentMapAreaID()
	local mapName = mapID and GetMapNameByID and GetMapNameByID(mapID) or nil
	edit:Insert(('%s %.1f, %.1f'):format(mapName or 'Map', x*100, y*100))
	notify('Coordinates inserted into chat; not sent.')
end

local function setupTalent()
	if buttons.talent or not PlayerTalentFrame then return end
	buttons.talent = button(PlayerTalentFrame, 'Snapshots', -28, talentMenu)
	T:Refresh()
end
function T:Refresh()
	if E.IntegratedAdventureRefresh then E.IntegratedAdventureRefresh() end
	if buttons.map then if enabled('toolsMap') then buttons.map:Show() else buttons.map:Hide() end end
	if buttons.talent then if enabled('toolsTalents') then buttons.talent:Show() else buttons.talent:Hide() end end
end
function T:Initialize()
	menu = CreateFrame('Frame', 'ElvUIAdventureToolsMenu', UIParent, 'UIDropDownMenuTemplate')
	-- Use the existing equipment sidebar tab instead of placing a button over gear slots.
	if PaperDollSidebarTab3 then
		PaperDollSidebarTab3:RegisterForClicks('LeftButtonUp','RightButtonUp')
		PaperDollSidebarTab3:HookScript('OnClick',function(self,which)
			if which=='RightButton' and enabled('toolsEquipment') then equipmentMenu(self) end
		end)
	end
	buttons.map = button(WorldMapFrame, 'Copy Coords', -38, copyPlayerCoordinates)
	setupTalent()
	self:RegisterEvent('ADDON_LOADED', function(_, name) if name == 'Blizzard_TalentUI' then setupTalent() end end)
	self:Refresh()
end
E.AdventureTools = T
hooksecurefunc(E, 'UpdateAll', function() T:Refresh() end)
E:RegisterModule(T:GetName(), function() T:Initialize() end)
