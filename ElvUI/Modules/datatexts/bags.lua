local E, L, V, P, G = unpack(select(2, ...)); --Import: Engine, Locales, PrivateDB, ProfileDB, GlobalDB
local DT = E:GetModule('DataTexts')

--Cache global variables
--Lua functions
local join = string.join
--WoW API / Variables
local GetContainerNumFreeSlots = GetContainerNumFreeSlots
local GetContainerNumSlots = GetContainerNumSlots
local ToggleAllBags = ToggleAllBags
local GetBackpackCurrencyInfo = GetBackpackCurrencyInfo
local CURRENCY = CURRENCY
local NUM_BAG_SLOTS = NUM_BAG_SLOTS
local MAX_WATCHED_TOKENS = MAX_WATCHED_TOKENS

local displayString = '';
local lastPanel

local function OnEvent(self)
	lastPanel = self
	local free, total = 0, 0
	for i = 0, NUM_BAG_SLOTS do
        local bagFree,bagTotal=GetContainerNumFreeSlots(i),GetContainerNumSlots(i)
        if type(bagFree)~='number' or type(bagTotal)~='number' then
            self.text:SetText(L["Bags"]..': ?')
            return
        end
        free,total=free+bagFree,total+bagTotal
	end
	self.text:SetFormattedText(displayString, L["Bags"]..': ', total - free, total)
end

local function OnClick()
	ToggleAllBags()
end

-- Read-only bag audit, performed only on hover when explicitly enabled.
-- It does not scan the bank or invoke item movement, deletion or vendor APIs.
local function AddBagAudit(qualityEnabled,junkEnabled)
    if not (qualityEnabled or junkEnabled) or not GetContainerItemInfo then return end
    local qualityStacks,qualityItems={},{}
    local poorStacks,unpriced,unknownQuality,value=0,0,0,0
    for bag=0,NUM_BAG_SLOTS do
        local slots=GetContainerNumSlots(bag) or 0
        for slot=1,slots do
            local texture,count,_,quality,_,_,link,_,noValue,itemID=GetContainerItemInfo(bag,slot)
            if texture then
                if type(quality)=='number' and quality>=0 and quality<=7 and quality==math.floor(quality) then
                    qualityStacks[quality]=(qualityStacks[quality] or 0)+1
                    if type(count)=='number' and count>0 then qualityItems[quality]=(qualityItems[quality] or 0)+count end
                    if junkEnabled and quality==0 then
                        poorStacks=poorStacks+1
                        if not noValue then
                            local item=itemID or link
                            local price=item and GetItemInfo and select(11,GetItemInfo(item))
                            if type(price)=='number' and price>=0 and type(count)=='number' and count>0 then value=value+price*count
                            else unpriced=unpriced+1 end
                        end
                    end
                else unknownQuality=unknownQuality+1 end
            end
        end
    end
    if qualityEnabled then
        DT.tooltip:AddLine('Item quality (bags)')
        for quality=0,7 do
            if qualityStacks[quality] then
                local label=_G['ITEM_QUALITY'..quality..'_DESC'] or ('Quality '..quality)
                DT.tooltip:AddDoubleLine(label,('%d stacks / %d known items'):format(qualityStacks[quality],qualityItems[quality] or 0),1,1,1,1,1,1)
            end
        end
        if unknownQuality>0 then DT.tooltip:AddDoubleLine('Unknown quality',unknownQuality..' stacks',1,1,1,1,1,1) end
    end
    if junkEnabled then
        DT.tooltip:AddLine('Poor-quality estimate (bags)')
        DT.tooltip:AddDoubleLine('Poor-quality stacks',tostring(poorStacks),1,1,1,1,1,1)
        local fmt=E.db.datatexts.goldFormat or 'BLIZZARD'
        DT.tooltip:AddDoubleLine('Known vendor value',E:FormatMoney(value,fmt,not E.db.datatexts.goldCoins),1,1,1,1,1,1)
        if unpriced>0 then DT.tooltip:AddDoubleLine('Unpriced poor-quality stacks',tostring(unpriced),1,.75,.25,1,.75,.25) end
        if unknownQuality>0 then DT.tooltip:AddDoubleLine('Unknown-quality stacks',tostring(unknownQuality),1,.75,.25,1,.75,.25) end
        DT.tooltip:AddLine('Estimate only; no items are sold or deleted.',.7,.7,.7,true)
    end
end

local function OnEnter(self)
	DT:SetupTooltip(self)
	DT.tooltip:AddLine(L["Bags"])
    local modern=E.db.unitframe and E.db.unitframe.modern or {}
    local general,special,unknown=0,0,0
	for bag = 0, NUM_BAG_SLOTS do
		local total = GetContainerNumSlots(bag)
		if total and total > 0 then
			local free,family = GetContainerNumFreeSlots(bag)
            free=tonumber(free) or 0
            if type(family)=='number' then if family==0 then general=general+free else special=special+free end else unknown=unknown+free end
			local label = bag == 0 and (BACKPACK_TOOLTIP or 'Backpack') or ((BAG or 'Bag')..' '..bag)
			DT.tooltip:AddDoubleLine(label, string.format('%d / %d free', free, total), 1, 1, 1, 1, 1, 1)
		end
	end
    if modern.bagAuditCapacity then
        DT.tooltip:AddDoubleLine('General free slots',tostring(general),1,1,1,1,1,1)
        DT.tooltip:AddDoubleLine('Specialty free slots',tostring(special),1,1,1,1,1,1)
        if unknown>0 then DT.tooltip:AddDoubleLine('Unclassified free slots',tostring(unknown),1,1,1,1,1,1) end
    end
    AddBagAudit(modern.bagAuditQuality,modern.bagAuditJunk)
	DT.tooltip:AddLine(' ')

	for i = 1, MAX_WATCHED_TOKENS do
		local name, count = GetBackpackCurrencyInfo(i)
		if name and i == 1 then
			DT.tooltip:AddLine(CURRENCY)
			DT.tooltip:AddLine(" ")
		end
		if name and count then DT.tooltip:AddDoubleLine(name, count, 1, 1, 1) end
	end

	DT.tooltip:Show()
end

local function ValueColorUpdate(hex)
	displayString = join("", "%s", hex, "%d/%d|r")

	if lastPanel ~= nil then
		OnEvent(lastPanel)
	end
end
E['valueColorUpdateFuncs'][ValueColorUpdate] = true

DT:RegisterDatatext('Bags', {"PLAYER_ENTERING_WORLD", "BAG_UPDATE"}, OnEvent, nil, OnClick, OnEnter, nil, L["Bags"])
