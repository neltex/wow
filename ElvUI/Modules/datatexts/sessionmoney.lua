local E = unpack(select(2, ...))
local DT = E:GetModule('DataTexts')

-- Session-only; this does not write or reset ElvUI's existing gold history.
local startingMoney
local function money(amount)
	return E:FormatMoney(amount, E.db.datatexts.goldFormat or 'BLIZZARD', not E.db.datatexts.goldCoins)
end
local function Update(self)
	local current = GetMoney()
	if not startingMoney then startingMoney = current end
	local delta = current - startingMoney
	self.text:SetText('Session: '..(delta < 0 and '-' or '+')..money(math.abs(delta)))
end
local function Enter(self)
	DT:SetupTooltip(self)
	DT.tooltip:AddLine('Session money')
	DT.tooltip:AddDoubleLine('Starting money', money(startingMoney or GetMoney()), 1, 1, 1, 1, 1, 1)
	DT.tooltip:AddDoubleLine('Current money', money(GetMoney()), 1, 1, 1, 1, 1, 1)
	DT.tooltip:AddLine('Shift + right-click to reset this session counter.', 0.7, 0.7, 0.7)
	DT.tooltip:Show()
end
local function Click(self, button)
	if button == 'RightButton' and IsShiftKeyDown() then
		startingMoney = GetMoney()
		Update(self)
		DT.tooltip:Hide()
	end
end
DT:RegisterDatatext('Session Money', {'PLAYER_ENTERING_WORLD', 'PLAYER_MONEY'}, Update, nil, Click, Enter, nil, 'Session Money')
