local E, L, V, P, G = unpack(select(2, ...)); --Import: Engine, Locales, PrivateDB, ProfileDB, GlobalDB
local DT = E:GetModule('DataTexts')

--Cache global variables
--Lua functions
local join = string.join
--WoW API / Variables
local GetPlayerMapPosition = GetPlayerMapPosition
local ToggleFrame = ToggleFrame

--Global variables that we don't cache, list them here for mikk's FindGlobals script
-- GLOBALS: WorldMapFrame

local displayString = ""
local function Update(self, elapsed)
	self.timeSinceUpdate = (self.timeSinceUpdate or 0) + elapsed
	if self.timeSinceUpdate < 0.25 then return end
	self.timeSinceUpdate = 0
	local x, y = GetPlayerMapPosition("player")
	if not x or not y then
		if self.lastCoords ~= false then self.text:SetText("N/A"); self.lastCoords = false end
		return
	end
	x, y = E:Round(100 * x, 1), E:Round(100 * y, 1)
	local coords = string.format(displayString, x, y)
	if self.lastCoords ~= coords then self.text:SetText(coords); self.lastCoords = coords end
end

local function OnEvent(self)
	self.lastCoords = nil
	Update(self, 1)
end

local function Click()
	ToggleFrame(WorldMapFrame)
end

local function ValueColorUpdate(hex)
	displayString = join("", hex, "%.1f|r", " , ", hex, "%.1f|r")
end
E['valueColorUpdateFuncs'][ValueColorUpdate] = true

DT:RegisterDatatext('Coords', {"PLAYER_ENTERING_WORLD"}, OnEvent, Update, Click, nil, nil, L["Coords"])
