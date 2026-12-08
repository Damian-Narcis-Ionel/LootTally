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

local function harness(history, promptLinks)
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
        "SetTextColor", "SetShadowColor", "SetShadowOffset", "SetFrameLevel", "SetIgnoreParentAlpha", "SetFont" }) do
        methods[method] = function() end
    end
    function methods:SetHeight(value) self.height = value end
    function methods:GetHeight() return self.height or 1080 end
    function methods:GetFrameLevel() return 1 end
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
    env._G = env
    env.unpack = table.unpack or unpack
    env.hooksecurefunc = function() end
    env.CreateFrame = function(_, name) local obj = object(name); if name then env[name] = obj end; return obj end
    local namespace = {}
    assert(loadfile("Core.lua", "t", env))("loottally", namespace)
    assert(loadfile("Overlay.lua", "t", env))("loottally", namespace)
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
    return { env = env, event = event, textCount = textCount, logs = logs, vote = vote, badge = badge,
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
print("PASS: " .. passed .. " checks (counting, matching, overlays and commands)")
