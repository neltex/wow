local E = unpack(select(2, ...))
local T = {}
E.ModernTheme = T

local FONT, BAR = 'Expressway', 'Minimalist'

local presets = {
    midnight = { classHealth = false, backdrop = {.07,.08,.11}, fade = {.04,.05,.08,.85}, border = {0,0,0}, accent = {.30,.72,1} },
    class    = { classHealth = true,  backdrop = {.09,.09,.09}, fade = {.05,.05,.05,.80}, border = {0,0,0}, accent = 'class' },
    violet   = { classHealth = false, backdrop = {.10,.08,.14}, fade = {.07,.05,.11,.85}, border = {.02,.01,.04}, accent = {.66,.45,1} },
}

local function copy(value)
    if type(value) ~= 'table' then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

local function locate(path)
    local node, last = E.db, nil
    for key in path:gmatch('[^.]+') do
        if last then node = node and node[last] end
        last = key
    end
    return node, last
end

local function color(c) return { r = c[1], g = c[2], b = c[3], a = c[4] } end

local function changes(preset)
    local accent = preset.accent
    if accent == 'class' then
        local c = RAID_CLASS_COLORS[E.myclass]
        accent = { c.r, c.g, c.b }
    end
    local list = {
        ['general.font'] = FONT, ['general.fontSize'] = 12,
        ['general.backdropcolor'] = color(preset.backdrop),
        ['general.backdropfadecolor'] = color(preset.fade),
        ['general.bordercolor'] = color(preset.border),
        ['general.valuecolor'] = color(accent),
        ['unitframe.statusbar'] = BAR, ['unitframe.font'] = FONT,
        ['unitframe.fontSize'] = 11, ['unitframe.fontOutline'] = 'OUTLINE',
        ['unitframe.smoothbars'] = true,
        ['unitframe.colors.healthclass'] = preset.classHealth,
        ['nameplates.statusbar'] = BAR, ['nameplates.font'] = FONT,
        ['actionbar.font'] = FONT, ['actionbar.fontOutline'] = 'OUTLINE',
        ['auras.font'] = FONT, ['auras.fontOutline'] = 'OUTLINE',
        ['bags.itemLevelFont'] = FONT, ['bags.itemLevelFontOutline'] = 'OUTLINE',
        ['bags.countFont'] = FONT, ['bags.countFontOutline'] = 'OUTLINE',
        ['chat.font'] = FONT, ['chat.tabFont'] = FONT,
        ['datatexts.font'] = FONT, ['tooltip.font'] = FONT,
        ['tooltip.healthBar.font'] = FONT,
    }
    for i = 1, 5 do list['actionbar.bar'..i..'.buttonspacing'] = 4 end
    return list
end

local function write(path, value)
    local node, key = locate(path)
    if node then node[key] = copy(value) end
end

local function blocked()
    if InCombatLockdown() then E:Print('Change themes outside combat.'); return true end
end

function T:Apply(name)
    local preset = presets[name]
    if not preset or blocked() then return end
    local modern = E.db.unitframe.modern
    -- Keep the first backup, so Undo always returns to the pre-theme settings.
    local backup = modern.themeBackup or {}
    for path, value in pairs(changes(preset)) do
        local node, key = locate(path)
        if node then
            if backup[path] == nil then backup[path] = { value = copy(node[key]) } end
            write(path, value)
        end
    end
    modern.themeBackup = backup
    E:UpdateAll(true)
end

function T:Undo()
    if blocked() then return end
    local modern = E.db.unitframe.modern
    if not modern.themeBackup then return end
    for path, saved in pairs(modern.themeBackup) do write(path, saved.value) end
    modern.themeBackup = nil
    E:UpdateAll(true)
end

function T:HasBackup() return E.db.unitframe.modern.themeBackup ~= nil end

-- Short on-screen notice when combat starts or ends.
local alert, fade
function T:ShowAlert(text, r, g, b)
    if not alert then
        alert = CreateFrame('Frame', nil, UIParent)
        alert:SetSize(400, 40)
        alert:SetFrameStrata('HIGH')
        alert.text = alert:CreateFontString(nil, 'OVERLAY')
        alert.text:SetPoint('CENTER')
        fade = alert:CreateAnimationGroup()
        local anim = fade:CreateAnimation('Alpha')
        anim:SetFromAlpha(1); anim:SetToAlpha(0); anim:SetStartDelay(1.2); anim:SetDuration(0.6)
        fade:SetScript('OnFinished', function() alert:Hide() end)
    end
    alert:ClearAllPoints()
    alert:SetPoint('CENTER', UIParent, 'CENTER', 0, E.db.unitframe.modern.combatAlertY or 180)
    alert.text:FontTemplate(nil, 22, 'OUTLINE')
    alert.text:SetText(text)
    alert.text:SetTextColor(r, g, b)
    fade:Stop(); alert:Show(); fade:Play()
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_REGEN_DISABLED')
events:RegisterEvent('PLAYER_REGEN_ENABLED')
events:SetScript('OnEvent', function(_, event)
    local modern = E.db and E.db.unitframe and E.db.unitframe.modern
    if not modern or not modern.combatAlert then return end
    if event == 'PLAYER_REGEN_DISABLED' then T:ShowAlert('+ Combat', 1, .3, .3)
    else T:ShowAlert('- Combat', .4, 1, .5) end
end)
