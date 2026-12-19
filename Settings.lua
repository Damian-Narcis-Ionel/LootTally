local _, addon = ...
local Options = { controls = {} }
addon.Options = Options

local function Text(parent, text, x, y, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    return label
end

function Options.Refresh()
    if not Options.panel or Options.refreshing then return end
    Options.refreshing = true
    local values = addon.GetOptions()
    for _, key in ipairs({ "preview", "locked", "tooltips" }) do
        Options.controls[key]:SetChecked(values[key])
    end
    Options.controls.badgeSize:SetValue(values.badgeSize)
    Options.sizeText:SetText("Badge text size: " .. values.badgeSize)
    Options.positionText:SetText("Position: " .. (values.customPosition and "Custom" or "Blizzard default"))
    Options.refreshing = false
end

function Options.Initialize()
    if Options.panel then return end
    local panel = CreateFrame("Frame", "LootTallySettingsPanel", UIParent)
    panel.name = "LootTally"
    panel:Hide()
    Options.panel = panel
    Text(panel, "LootTally", 20, -20, "GameFontNormalLarge")
    Text(panel, "Loot vote counters on Blizzard's buttons. Changes apply immediately.", 20, -52)
    local function Check(key, title, y)
        local control = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        control:SetSize(28, 28)
        control:SetPoint("TOPLEFT", 20, y)
        local label = control:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        label:SetPoint("LEFT", control, "RIGHT", 6, 0)
        label:SetText(title)
        control:SetScript("OnClick", function(self) addon.SetOption(key, self:GetChecked() == true) end)
        Options.controls[key] = control
    end
    Check("preview", "Show preview", -88)
    Text(panel, "Sample prompts let you inspect badges and hover names without loot.", 54, -119, "GameFontHighlightSmall")
    Check("locked", "Lock position", -151)
    Text(panel, "Uncheck to show the drag handle. Right-click the handle to lock it.", 54, -182, "GameFontHighlightSmall")
    Options.positionText = Text(panel, "", 24, -218)
    local function Button(key, title, x, command)
        local control = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        control:SetSize(190, 26)
        control:SetPoint("TOPLEFT", x, -246)
        control:SetText(title)
        control:SetScript("OnClick", function() addon.RunCommand(command) end)
        Options.controls[key] = control
    end
    Button("default", "Use Blizzard's position", 24, "default")
    Button("reset", "Reset custom position", 228, "reset")
    Options.sizeText = Text(panel, "", 24, -300)
    local slider = CreateFrame("Slider", "LootTallyBadgeSizeSlider", panel, "OptionsSliderTemplate")
    slider:SetSize(270, 18)
    slider:SetPoint("TOPLEFT", 24, -330)
    slider:SetMinMaxValues(12, 20)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    -- Set template labels only when this client provides them.
    local low, high = _G.LootTallyBadgeSizeSliderLow, _G.LootTallyBadgeSizeSliderHigh
    if low then low:SetText("12") end
    if high then high:SetText("20") end
    slider:SetScript("OnValueChanged", function(_, value)
        if not Options.refreshing then addon.SetOption("badgeSize", value) end
    end)
    Options.controls.badgeSize = slider
    Check("tooltips", "Show player names on hover", -390)
    Text(panel, "Slash commands remain available. /loottally settings opens this panel.", 24, -445, "GameFontHighlightSmall")
    panel:SetScript("OnShow", Options.Refresh)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        Options.category = Settings.RegisterCanvasLayoutCategory(panel, "LootTally")
        Settings.RegisterAddOnCategory(Options.category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        Options.legacy = true
    end
    Options.Refresh()
end

function Options.Open()
    if Options.category and Settings.OpenToCategory then
        Settings.OpenToCategory(Options.category:GetID())
    elseif Options.legacy and InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(Options.panel)
    else
        print("LootTally: Settings are unavailable on this client. Slash commands still work.")
    end
end
