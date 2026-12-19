-- Run from the addon directory with a standalone Lua runtime (5.2+ for this harness).
local passed = 0
local function check(condition, message)
    assert(condition, message)
    passed = passed + 1
end

local addon = {}
assert(loadfile("Core.lua"))("loottally", addon)
local Core = addon.Core
local counts = Core.Count({ { id = "a", state = 0 }, { id = "b", state = 1 },
    { id = "c", state = 3 }, { id = "d", state = 5 }, { id = "e", state = 4 },
    { id = "a", state = 0 } }, true)
check(counts.need == 2 and counts.greed == 1 and counts.pass == 1 and counts.pending == 1,
    "Modern choices, pending votes, and duplicate players")
counts = Core.Count({ { state = 0 }, { state = 1 }, { state = 2 }, { state = 3 }, {} }, false)
check(counts.pass == 1 and counts.need == 1 and counts.greed == 1 and counts.disenchant == 1 and counts.pending == 1,
    "Classic choice mapping")
local model = Core.New()
Core.Put(model, "roll:1", { link = "same", counts = { need = 2 } }, 0)
Core.Put(model, "roll:2", { link = "same", counts = { need = 1 } }, 0)
Core.Put(model, "roll:1", { counts = { need = 2 } }, 1)
check(#Core.Visible(model, 1) == 2 and model.records["roll:1"].counts.need == 2,
    "Identical items remain separate; repeated snapshot is idempotent")
Core.Finish(model, "roll:1", 2, "Complete")
Core.Finish(model, "roll:1", 5, "Complete")
check(#Core.Visible(model, 11) == 2 and #Core.Visible(model, 12) == 1, "Completion retention is not extended by duplicates")
check(Core.Put(model, "roll:1", {}, 13) == nil, "Old history cannot resurrect a finished roll")
Core.Put(model, "roll:3", { deadline = 20 }, 15)
Core.Visible(model, 22)
check(model.records["roll:3"].done, "Expired rolls finish")

local function harness(history, promptLinks, saved)
    local frames, clock, logs = {}, 100, {}
    local methods = {}
    local function object(name)
        local obj = setmetatable({ scripts = {}, shown = true, name = name }, { __index = methods })
        frames[#frames + 1] = obj
        return obj
    end
    for _, method in ipairs({ "SetSize", "SetPoint", "ClearAllPoints", "SetFrameStrata", "SetMovable",
        "SetClampedToScreen", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetAllPoints",
        "SetColorTexture", "SetJustifyH", "EnableMouse", "RegisterForDrag", "SetScrollChild", "SetWidth",
        "SetOwner", "SetHyperlink", "StartMoving", "StopMovingOrSizing", "RegisterEvent",
        "SetTextColor", "SetShadowColor", "SetShadowOffset", "SetFrameLevel", "SetIgnoreParentAlpha", "SetFont", "SetNormalTexture",
        "SetTexCoord", "SetAtlas", "SetVertexColor", "SetJustifyV", "SetStatusBarTexture", "SetStatusBarColor", "SetHighlightTexture", "SetPushedTexture" }) do
        methods[method] = function() end
    end
    function methods:SetHeight(value) self.height = value end
    function methods:GetHeight() return self.height or 1080 end
    function methods:GetFrameLevel() return 1 end
    function methods:SetChecked(value) self.checked = value end
    function methods:GetChecked() return self.checked end
    function methods:SetMinMaxValues(low, high) self.min, self.max = low, high end
    function methods:SetValueStep(value) self.step = value end
    function methods:SetObeyStepOnDrag() end
    function methods:SetValue(value)
        self.value = value
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
    end
    function methods:SetSize(width, height) self.width, self.height = width, height end
    function methods:SetFont(font, size) self.font, self.fontSize = font, size end
    function methods:IsProtected() return self.protected or false end
    function methods:GetNumPoints() return self.point and 1 or 0 end
    function methods:GetPoint() return table.unpack(self.point) end
    function methods:ClearAllPoints() self.point = nil end
    function methods:SetPoint(...)
        self.point = { ... }
        self.positionWrites = (self.positionWrites or 0) + 1
    end
    function methods:SetMouseMotionEnabled(value) self.mouseMotion = value end
    function methods:SetMouseClickEnabled(value) self.mouseClicks = value end
    function methods:SetOwner(owner) self.owner = owner end
    function methods:IsOwned(owner) return self.owner == owner end
    function methods:ClearLines() self.lines = {} end
    function methods:AddLine(text, r, g, b) table.insert(self.lines, { text = text, r = r, g = g, b = b }) end
    function methods:GetLeft() return 250 end
    function methods:GetTop() return 800 end
    function methods:SetScript(name, callback) self.scripts[name] = callback end
    function methods:HookScript(name, callback) self.scripts[name] = callback end
    function methods:IsShown() return self.shown end
    function methods:CreateTexture() return object() end
    function methods:CreateFontString() return object() end
    function methods:SetText(value) self.text = value end
    function methods:SetTexture(value) self.texture = value end
    function methods:SetShown(value) self.shown = value end
    function methods:Show() self.shown = true end
    function methods:Hide() self.shown = false end
    function methods:SetVerticalScroll(value) self.scroll = value end
    function methods:GetVerticalScroll() return self.scroll or 0 end
    local env = setmetatable({ C_LootHistory = history, SlashCmdList = {}, UIParent = object(),
        GameTooltip = object(), GetTime = function() return clock end,
        RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } },
        GetBuildInfo = function() return "1.60.1", "71139", "date", 16001 end,
        GetLootRollItemInfo = function() return 123, "Same sword" end,
        GetLootRollItemLink = function(id) return promptLinks and promptLinks[id] or "item:1" end,
        GetLootRollTimeLeft = function() return 60000 end,
        print = function(text) logs[#logs + 1] = text end,
    }, { __index = _G })
    env.LootTallyDB = saved
    env.Settings = {
        RegisterCanvasLayoutCategory = function(panel) return { panel = panel, GetID = function() return 42 end } end,
        RegisterAddOnCategory = function(category) env.registeredCategory = category end,
        OpenToCategory = function(id) env.openCategory = id end,
    }
    env._G = env
    env.unpack = table.unpack or unpack
    env.hooksecurefunc = function(target, name, hook)
        if type(target) == "string" then target, name, hook = env, target, name end
        local original = target[name]
        target[name] = function(...)
            original(...)
            hook(...)
        end
    end
    env.GroupLootContainer_Update = function() end
    env.InCombatLockdown = function() return env.inCombat or false end
    env.RollOnLoot = function() error("Preview must never submit a roll") end
    env.CreateFrame = function(kind, name, parent)
        local obj = object(name)
        obj.kind, obj.parent = kind, parent
        if name then env[name] = obj end
        return obj
    end
    local namespace = {}
    assert(loadfile("Core.lua", "t", env))("loottally", namespace)
    assert(loadfile("Overlay.lua", "t", env))("loottally", namespace)
    assert(loadfile("Settings.lua", "t", env))("loottally", namespace)
    assert(loadfile("LootTally.lua", "t", env))("loottally", namespace)
    local eventFrame = frames[3]
    for id in pairs(promptLinks or {}) do
        local frame = object()
        frame.rollID, frame.rollTime = id, 60000
        frame.LootButtonContainer = { NeedButton = object(), GreedButton = object(), PassButton = object() }
        env["GroupLootFrame" .. id] = frame
    end
    local function event(name, ...) eventFrame.scripts.OnEvent(eventFrame, name, ...) end
    event("ADDON_LOADED", "loottally")
    local function textCount(value)
        local result = 0
        for _, obj in ipairs(frames) do if obj.text == value then result = result + 1 end end
        return result
    end
    local function vote(id, choice)
        local frame = env["GroupLootFrame" .. id]
        for _, label in pairs(namespace.Overlay.frames[frame].labels) do
            if label.lootTallyChoice == choice then return label.text end
        end
    end
    local function badge(id, choice)
        for _, label in pairs(namespace.Overlay.frames[env["GroupLootFrame" .. id]].labels) do
            if label.lootTallyChoice == choice then return label.lootTallyBadge end
        end
    end
    return { env = env, event = event, textCount = textCount, logs = logs, vote = vote, badge = badge, object = object, frames = frames, addon = namespace,
        tick = function(value) clock = value; eventFrame.scripts.OnUpdate(eventFrame, 0.3) end }
end

local drops = {
    { lootListID = 11, itemHyperlink = "item:1", startTime = 100000, duration = 60000,
      rollInfos = { { playerGUID = "a", playerName = "Alice", playerClass = "MAGE", isSelf = true, state = 0 },
          { playerGUID = "b", playerName = "Bob", state = 5 } } },
    { lootListKey = 12, itemHyperlink = "item:2", startTime = 100000, duration = 60000,
      rollInfos = { { playerGUID = "a", state = 3 }, { playerGUID = "b", state = 4 } } },
}
local h = harness({ GetAllEncounterInfos = function() return { { encounterID = 42 } } end,
    GetSortedDropsForEncounter = function() return drops end, GetLootHistoryTime = function() return 100000 end },
    { [1] = "item:1", [2] = "item:2" })
check(h.vote(1, "need") == "1" and h.vote(1, "pass") == "1", "Counts attach to Blizzard buttons")
check(h.vote(2, "greed") == "1" and h.vote(2, "need") == "0", "Each prompt receives its own counts")
local needBadge = h.badge(1, "need")
needBadge.scripts.OnEnter(needBadge)
check(h.env.GameTooltip.lines[2].text == "Alice (you)" and h.env.GameTooltip.lines[2].b == 0.92,
    "Hover shows player names, class colors and self marker")
check(needBadge.mouseMotion and needBadge.mouseClicks == false and not needBadge.scripts.OnClick,
    "Badges receive hover without capturing clicks or replacing voting handlers")
needBadge.scripts.OnLeave(needBadge)
check(not h.env.GameTooltip.shown, "Leaving a badge hides its tooltip")
local emptyBadge = h.badge(1, "greed")
emptyBadge.scripts.OnEnter(emptyBadge)
check(h.env.GameTooltip.lines[2].text == "Nobody has chosen this yet.", "Zero votes show a clear empty tooltip")
emptyBadge.scripts.OnLeave(emptyBadge)
check(not h.env.LootTallyWindow.shown, "Separate window stays hidden during live rolls")
h.event("LOOT_HISTORY_UPDATE_DROP", 42, 11)
check(h.vote(1, "need") == "1", "Duplicate events do not inflate counters")
h.env.SlashCmdList.LOOTTALLY("test")
check(not h.env.LootTallyWindow.shown, "Preview cannot cover live loot prompts")
drops[3] = { lootListID = 13, itemHyperlink = "item:1", startTime = 100000, duration = 60000,
    rollInfos = { { playerGUID = "a", state = 3 } } }
h.event("LOOT_HISTORY_UPDATE_DROP", 42, 13)
check(h.vote(1, "need") == "-" and h.vote(1, "pass") == "-", "Ambiguous identical history drops clear stale counters")
needBadge.scripts.OnEnter(needBadge)
check(h.env.GameTooltip.lines[1].text == "Need - unavailable" and #h.env.GameTooltip.lines == 2,
    "Ambiguous matches never expose stale player names")
needBadge.scripts.OnHide(needBadge)
check(not h.env.GameTooltip.shown and not needBadge.hovered, "Hidden prompts clear hovered tooltips")
drops[3] = nil
h.event("LOOT_HISTORY_CLEAR_HISTORY")
check(h.vote(1, "need") == "-", "History clear removes stale counters")
h.env.SlashCmdList.LOOTTALLY("unlock")
check(not h.env.LootTallyDB.locked and h.env.LootTallyDB.movePrompts and h.env.LootTallyWindow.shown, "Unlock shows mover")
h.env.SlashCmdList.LOOTTALLY("lock")
check(h.env.LootTallyDB.locked and h.env.LootTallyDB.x == 250 and not h.env.LootTallyWindow.shown, "Lock saves position and hides mover")
h.env.SlashCmdList.LOOTTALLY("reset")
check(h.env.LootTallyDB.x == nil and not h.env.LootTallyDB.locked, "Reset clears position")

local classic = harness({ GetNumItems = function() return 2 end,
    GetItem = function(index) return index, "item:1", 1, false end,
    GetPlayerInfo = function(index) return "Alice", "MAGE", index end }, { [1] = "item:1", [2] = "item:1" })
check(classic.vote(1, "need") == "1" and classic.vote(2, "greed") == "1", "Classic identical drops use exact roll IDs")
local unsupported = harness(nil, { [1] = "item:1" })
check(unsupported.vote(1, "need") == "-", "Missing API displays a dash, never false zero")
local broken = harness({ GetAllEncounterInfos = function() error("test failure") end,
    GetSortedDropsForEncounter = function() end, GetLootHistoryTime = function() return 100 end }, { [1] = "item:1" })
broken.env.SlashCmdList.LOOTTALLY("status")
check(broken.logs[#broken.logs]:find("test failure", 1, true) ~= nil and broken.vote(1, "need") == "-", "API errors clear counts and appear in diagnostics")

local records = { a = { link = "same", historyStart = 1000 }, b = { link = "same", historyStart = 5000 } }
local matched = Core.MatchRolls({ [1] = { link = "same", historyStart = 1000 }, [2] = { link = "same", historyStart = 5000 } }, records)
check(matched[1] == "a" and matched[2] == "b", "Separated start times disambiguate identical items")
matched = Core.MatchRolls({ [1] = { link = "same", historyStart = 1000 }, [2] = { link = "same", historyStart = 1000 } }, records)
check(matched[1] == nil and matched[2] == nil, "Two prompts cannot claim one history entry")
matched = Core.MatchRolls({ [1] = { link = "same", historyStart = 10000 } }, records)
check(matched[1] == nil, "Old history never matches a new roll")
local preview = harness(nil)
preview.env.SlashCmdList.LOOTTALLY("test")
check(preview.env.LootTallyWindow.shown, "Standalone sample is available outside live rolls")
local positioning = harness(nil, { [1] = "item:1" })
local prompt = positioning.env.GroupLootFrame1
positioning.env.inCombat = true
positioning.env.SlashCmdList.LOOTTALLY("unlock")
check(prompt.point[1] == "TOPLEFT" and prompt.point[3] == "BOTTOMLEFT", "Unprotected prompts move immediately during combat")
local savedAnchor = prompt.point[2]
prompt:SetPoint("CENTER", positioning.env.UIParent, "CENTER", 50, 50)
check(prompt.point[2] == savedAnchor, "Blizzard SetPoint is corrected synchronously")
local writes = prompt.positionWrites
positioning.tick(101)
check(prompt.positionWrites == writes, "Counter refresh does not re-anchor correctly positioned prompts")
prompt.protected = true
prompt:SetPoint("CENTER", positioning.env.UIParent, "CENTER", 50, 50)
check(prompt.point[1] == "CENTER", "Protected prompts are not moved during combat")
positioning.env.inCombat = false
positioning.event("PLAYER_REGEN_ENABLED")
check(prompt.point[2] == savedAnchor, "Deferred positioning applies immediately when combat ends")
local late = positioning.object()
late.rollID, late.rollTime = 2, 60000
positioning.env.GroupLootFrame2 = late
positioning.env.GroupLootContainer_Update()
check(late.point and late.point[2] == savedAnchor and late.point[5] == -108,
    "Late-created prompts attach during Blizzard layout without waiting for a tick")
local sampleBadges = {}
for _, frame in ipairs(preview.frames) do
    if frame.preview then sampleBadges[#sampleBadges + 1] = frame end
end
check(#sampleBadges == 6, "Preview uses six actual badge widgets on two sample prompts")
local sampleNeed
for _, badge in ipairs(sampleBadges) do
    if badge.choice == "need" and badge.count == 2 then sampleNeed = badge end
end
sampleNeed.scripts.OnEnter(sampleNeed)
check(preview.env.GameTooltip.lines[1].text == "Preview: Need - 2"
    and preview.env.GameTooltip.lines[3].text == "Mira (you)", "Sample tooltip uses live voter rendering with clearly labeled fake names")
preview.tick(101)
check(sampleNeed.hovered and sampleNeed.parent.parent.shown, "Refresh preserves visible preview and hover state")
check(not sampleNeed.parent.scripts.OnClick and sampleNeed.mouseClicks == false, "Preview buttons have no voting handler")
preview.env.SlashCmdList.LOOTTALLY("test")
check(not sampleNeed.parent.parent.shown and not preview.env.LootTallyWindow.shown, "Preview toggle hides sample prompts")

local defaults = harness(nil, { [1] = "item:1" })
local defaultFrame = defaults.env.GroupLootFrame1
defaultFrame:SetPoint("CENTER", defaults.env.UIParent, "CENTER", 10, 20)
defaults.env.SlashCmdList.LOOTTALLY("unlock")
defaults.env.SlashCmdList.LOOTTALLY("lock")
local savedX = defaults.env.LootTallyDB.x
defaults.env.SlashCmdList.LOOTTALLY("default")
check(defaultFrame.point[1] == "CENTER" and defaultFrame.point[4] == 10 and defaultFrame.point[5] == 20,
    "Default command restores native anchors")
check(not defaults.env.LootTallyDB.movePrompts and defaults.env.LootTallyDB.locked
    and defaults.env.LootTallyDB.x == savedX, "Default disables custom movement but remembers its position")
defaultFrame:SetPoint("CENTER", defaults.env.UIParent, "CENTER", 30, 40)
check(defaultFrame.point[4] == 30, "Blizzard can freely position prompts after default")
check(defaults.badge(1, "need") ~= nil, "Default positioning retains counter badges")
defaults.env.SlashCmdList.LOOTTALLY("unlock")
defaultFrame.protected, defaults.env.inCombat = true, true
defaults.env.SlashCmdList.LOOTTALLY("default")
check(defaultFrame.point[1] == "TOPLEFT", "Protected default restoration waits during combat")
defaults.env.inCombat = false
defaults.event("PLAYER_REGEN_ENABLED")
check(defaultFrame.point[1] == "CENTER" and defaultFrame.point[4] == 30,
    "Protected prompts return to native anchors after combat")
defaults.env.SlashCmdList.LOOTTALLY("unlock")
check(defaultFrame.point[1] == "TOPLEFT", "Unlock re-enables custom positioning after default")
local settings = harness(nil, { [1] = "item:1" })
local controls = settings.addon.Options.controls
check(settings.env.registeredCategory.panel == settings.addon.Options.panel, "Settings category registers the LootTally panel")
settings.env.SlashCmdList.LOOTTALLY("settings")
check(settings.env.openCategory == 42, "Settings command opens the registered category ID")
controls.badgeSize:SetValue(20)
check(settings.env.LootTallyDB.badgeSize == 20 and settings.badge(1, "need").width == 30,
    "Badge slider persists and updates existing live badges")
local tooltipBadge = settings.badge(1, "need")
tooltipBadge.scripts.OnEnter(tooltipBadge)
controls.tooltips:SetChecked(false)
controls.tooltips.scripts.OnClick(controls.tooltips)
check(not settings.env.LootTallyDB.tooltips and not tooltipBadge.mouseMotion
    and not tooltipBadge.mouseClicks and not settings.env.GameTooltip.shown,
    "Disabling voter tooltips immediately hides the open tooltip without intercepting clicks")
controls.tooltips:SetChecked(true)
controls.tooltips.scripts.OnClick(controls.tooltips)
check(tooltipBadge.mouseMotion and not tooltipBadge.mouseClicks, "Re-enabling hover retains click-through")
settings.env.SlashCmdList.LOOTTALLY("unlock")
check(not controls.locked:GetChecked(), "Slash commands update settings checkboxes")
controls.default.scripts.OnClick()
check(not settings.env.LootTallyDB.movePrompts and controls.locked:GetChecked(), "Default-position button uses existing restoration behavior")
controls.locked:SetChecked(false)
controls.locked.scripts.OnClick(controls.locked)
check(settings.env.LootTallyDB.movePrompts and not settings.env.LootTallyDB.locked, "Panel unlock enables custom movement")
controls.reset.scripts.OnClick()
check(settings.env.LootTallyDB.x == nil and not settings.env.LootTallyDB.locked, "Panel reset restores custom mover defaults")
local noLoot = harness(nil)
local previewControl = noLoot.addon.Options.controls.preview
previewControl:SetChecked(true)
previewControl.scripts.OnClick(previewControl)
check(noLoot.env.LootTallyWindow.shown, "Panel preview toggle opens sample prompts")
noLoot.addon.SetOption("badgeSize", 12)
noLoot.addon.SetOption("tooltips", false)
local sampleBadge
for _, frame in ipairs(noLoot.frames) do if frame.preview then sampleBadge = frame; break end end
check(sampleBadge.width == 18 and not sampleBadge.mouseMotion, "Appearance controls affect sample badges too")
local loaded = harness(nil, { [1] = "item:1" }, { badgeSize = 19, tooltips = false, locked = true })
check(loaded.badge(1, "need").width == 29 and not loaded.badge(1, "need").mouseMotion
    and loaded.addon.Options.controls.badgeSize.value == 19, "Saved appearance is applied on login and reflected in the panel")
local invalid = harness(nil, nil, { badgeSize = 999 })
check(invalid.env.LootTallyDB.badgeSize == 20 and invalid.env.LootTallyDB.tooltips,
    "Settings migration clamps invalid sizes and enables tooltips by default")
local nativePreview = harness(nil)
nativePreview.env.SlashCmdList.LOOTTALLY("test")
local samplePrompt
for _, frame in ipairs(nativePreview.frames) do
    if frame.preview then samplePrompt = frame.parent.parent; break end
end
check(samplePrompt and samplePrompt.width == 277 and samplePrompt.height == 67
    and samplePrompt.rollID == nil and not samplePrompt.scripts.OnEvent,
    "Native-size preview stays separate from live roll events and IDs")
local oldTimer = samplePrompt.timer.value
nativePreview.tick(110)
check(samplePrompt.timer.value ~= oldTimer and samplePrompt.timer.value >= 0 and samplePrompt.timer.value <= 60,
    "Preview timer animates using local sample time")
nativePreview.env.SlashCmdList.LOOTTALLY("test")
check(not samplePrompt.shown, "Native artwork preview still hides when toggled off")
print("PASS: " .. passed .. " checks (counting, overlays, preview, positioning and settings)")
