local E, L, V, P, G = unpack(select(2, ...)); --Import: Engine, Locales, PrivateDB, ProfileDB, GlobalDB
local UF = E:GetModule('UnitFrames');

--Modern visuals: purely cosmetic overlays. No existing setting is changed.

local CreateFrame = CreateFrame
local UnitGUID = UnitGUID
local hooksecurefunc = hooksecurefunc
local min = math.min

local WHITE = [[Interface\Buttons\WHITE8X8]]
local frames = {}

local function Settings()
	return UF.db and UF.db.modern
end

local function Stop(driver)
	if driver.active then
		driver:SetScript('OnUpdate', nil)
		driver.trail:Hide()
		driver.active = nil
	end
	driver.elapsed = 0
end

local function Animate(driver, elapsed)
	local db = Settings()
	local health, frame = driver.health, driver.frame
	if not db or not db.enable or not db.damageTrail then
		Stop(driver)
		driver.value = nil
		return
	end
	driver.elapsed = (driver.elapsed or 0) + elapsed
	local fps=math.max(15,math.min(60,tonumber(db.trailUpdateRate) or 30))
	if driver.elapsed < 1 / fps then return end
	elapsed, driver.elapsed = driver.elapsed, 0
	local value = health:GetValue()
	local _, maxValue = health:GetMinMaxValues()
	local guid = frame.unit and UnitGUID(frame.unit)
	if not value or not maxValue or maxValue <= 0 or not guid or guid ~= driver.guid or maxValue ~= driver.maxValue or not driver.value or value >= driver.value then
		driver.value, driver.guid, driver.maxValue = value, guid, maxValue
		Stop(driver)
		return
	end

	local rate=math.max(1,math.min(10,tonumber(db.trailDecayRate) or 4))
	driver.value = driver.value - (driver.value - value) * min(1, elapsed * rate)
	local share = (driver.value - value) / maxValue
	if share < 0.002 then
		driver.value = value
		Stop(driver)
		return
	end

	local fill = health:GetStatusBarTexture()
	if not fill then Stop(driver); return end
	local trail = driver.trail
	trail:ClearAllPoints()
	local reverse = health.GetReverseFill and health:GetReverseFill()
	if health:GetOrientation() == 'VERTICAL' then
		if reverse then
			trail:SetPoint('TOPLEFT', fill, 'BOTTOMLEFT')
			trail:SetPoint('TOPRIGHT', fill, 'BOTTOMRIGHT')
		else
			trail:SetPoint('BOTTOMLEFT', fill, 'TOPLEFT')
			trail:SetPoint('BOTTOMRIGHT', fill, 'TOPRIGHT')
		end
		trail:SetHeight(health:GetHeight() * share)
	else
		if reverse then
			trail:SetPoint('TOPRIGHT', fill, 'TOPLEFT')
			trail:SetPoint('BOTTOMRIGHT', fill, 'BOTTOMLEFT')
		else
			trail:SetPoint('TOPLEFT', fill, 'TOPRIGHT')
			trail:SetPoint('BOTTOMLEFT', fill, 'BOTTOMRIGHT')
		end
		trail:SetWidth(health:GetWidth() * share)
	end
	trail:Show()
end

local function HealthChanged(driver, value)
	local db, health, frame = Settings(), driver.health, driver.frame
	if not db or not db.enable or not db.damageTrail then
		driver.value, driver.guid, driver.maxValue = nil, nil, nil
		Stop(driver)
		return
	end
	local _, maxValue = health:GetMinMaxValues()
	local guid = frame.unit and UnitGUID(frame.unit)
	if not value or not maxValue or maxValue <= 0 or not guid
		or guid ~= driver.guid or maxValue ~= driver.maxValue or not driver.value or value >= driver.value then
		driver.value, driver.guid, driver.maxValue = value, guid, maxValue
		Stop(driver)
		return
	end
	if not driver.active then
		driver.active = true
		driver:SetScript('OnUpdate', Animate)
	end
end

local function CreateGloss(bar)
	local fill = bar:GetStatusBarTexture()

	local shade = bar:CreateTexture(nil, 'ARTWORK', nil, 6)
	shade:SetTexture(WHITE)
	shade:SetAllPoints(fill)
	shade:SetGradientAlpha('VERTICAL', 0, 0, 0, 0.35, 0, 0, 0, 0)

	local shine = bar:CreateTexture(nil, 'ARTWORK', nil, 7)
	shine:SetTexture(WHITE)
	shine:SetPoint('TOPLEFT', fill)
	shine:SetPoint('BOTTOMRIGHT', fill, 'RIGHT')
	shine:SetBlendMode('ADD')
	shine:SetGradientAlpha('VERTICAL', 1, 1, 1, 0, 1, 1, 1, 0.12)

	return { shade, shine }
end

local function SetShown(textures, shown)
	if not textures then return end
	for i = 1, #textures do
		if shown then textures[i]:Show() else textures[i]:Hide() end
	end
end

local function Apply(frame)
	local db, health = Settings(), frame.Health
	if not db or not health or not frame.VARIABLES_SET or not health:GetStatusBarTexture() then return end

	local driver = frames[frame]
	if not driver then
		if not db.enable or (not db.gradient and not db.damageTrail) then return end

		driver = CreateFrame('Frame', nil, health)
		driver.frame, driver.health = frame, health

		driver.trail = health:CreateTexture(nil, 'ARTWORK', nil, 1)
		driver.trail:SetTexture(WHITE)
		driver.trail:SetVertexColor(1, 0.85, 0.6, 0.7)
		driver.trail:Hide()

		driver.healthGloss = CreateGloss(health)

		health:HookScript('OnValueChanged', function(_, value) HealthChanged(driver, value) end)
		driver:SetScript('OnShow', function(self)
			self.value, self.guid, self.maxValue = nil, nil, nil
			HealthChanged(self, self.health:GetValue())
		end)
		frames[frame] = driver
	end

	if not driver.powerGloss and db.enable and db.gradient and frame.Power and frame.Power:GetStatusBarTexture() then
		driver.powerGloss = CreateGloss(frame.Power)
	end

    local color=type(db.trailColor)=='table' and db.trailColor or nil
    local alpha=math.max(0,math.min(1,tonumber(db.trailOpacity) or .7))
    driver.trail:SetVertexColor(color and color.r or 1,color and color.g or .85,color and color.b or .6,alpha)
    local strength=math.max(0,math.min(2,tonumber(db.unitGlossStrength) or 1))
    for _,gloss in ipairs({driver.healthGloss,driver.powerGloss}) do
        if gloss then
            gloss[1]:SetGradientAlpha('VERTICAL',0,0,0,.35*strength,0,0,0,0)
            gloss[2]:SetGradientAlpha('VERTICAL',1,1,1,0,1,1,1,.12*strength)
        end
    end
	SetShown(driver.healthGloss, db.enable and db.gradient)
	SetShown(driver.powerGloss, db.enable and db.gradient)

	driver.value, driver.guid, driver.maxValue = nil, nil, nil
	Stop(driver)
	if db.enable and db.damageTrail then HealthChanged(driver, health:GetValue()) end
end

--Every unit frame runs this when it is built or its options change
hooksecurefunc(UF, 'Configure_HealthBar', function(_, frame)
	Apply(frame)
end)
