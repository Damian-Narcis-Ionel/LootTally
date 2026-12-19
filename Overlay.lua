local _, addon = ...
local Overlay = { rolls = {}, frames = {}, count = 0, badges = {} }
addon.Overlay = Overlay
local choices = { NeedButton = "need", GreedButton = "greed", PassButton = "pass",
    DisenchantButton = "disenchant", TransmogButton = "transmog" }
local colors = { need = { 0.45, 0.85, 1 }, greed = { 1, 0.82, 0.25 },
    pass = { 0.8, 0.8, 0.8 }, disenchant = { 0.8, 0.5, 1 }, transmog = { 0.9, 0.5, 1 } }
local titles = { need = "Need", greed = "Greed", pass = "Pass", disenchant = "Disenchant", transmog = "Transmog" }

local function ShowVoters(badge)
    if LootTallyDB and LootTallyDB.tooltips == false then return end
    GameTooltip:SetOwner(badge, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine((badge.preview and "Preview: " or "") .. titles[badge.choice] .. " - " .. (badge.available and tostring(badge.count) or "unavailable"), 1, 0.82, 0.25)
    if not badge.available then
        GameTooltip:AddLine("Waiting for an unambiguous loot-history match.", 0.75, 0.75, 0.75, true)
    elseif #badge.players == 0 then
        GameTooltip:AddLine("Nobody has chosen this yet.", 0.75, 0.75, 0.75)
    else
        for index = 1, math.min(#badge.players, 20) do
            local player = badge.players[index]
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[player.class]
            GameTooltip:AddLine(player.name .. (player.isMe and " (you)" or ""),
                color and color.r or 1, color and color.g or 1, color and color.b or 1)
        end
        if #badge.players > 20 then
            GameTooltip:AddLine("+ " .. (#badge.players - 20) .. " more players", 0.75, 0.75, 0.75)
        end
    end
    GameTooltip:Show()
end

local function HideVoters(badge)
    badge.hovered = false
    if GameTooltip:IsOwned(badge) then GameTooltip:Hide() end
end

function Overlay.ApplyAppearance()
    local size = LootTallyDB and LootTallyDB.badgeSize or 16
    local tooltips = not LootTallyDB or LootTallyDB.tooltips ~= false
    for _, label in ipairs(Overlay.badges) do
        local badge = label.lootTallyBadge
        badge:SetSize(math.ceil(size * 1.5), size + 4)
        label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
        badge:SetMouseMotionEnabled(tooltips)
        badge:SetMouseClickEnabled(false)
        if not tooltips then HideVoters(badge) end
    end
end

function Overlay.Start(rollID, milliseconds)
    if not rollID then return end
    local historyStart
    if C_LootHistory and C_LootHistory.GetLootHistoryTime then
        local ok, value = pcall(C_LootHistory.GetLootHistoryTime)
        if ok then historyStart = value end
    end
    Overlay.rolls[rollID] = { link = GetLootRollItemLink(rollID),
        deadline = GetTime() + (milliseconds or 60000) / 1000, historyStart = historyStart }
end

function Overlay.Cancel(rollID)
    Overlay.rolls[rollID] = nil
end

local function RememberPosition(frame)
    local state = Overlay.frames[frame]
    if state.positioning then return end
    state.originalPoints = {}
    for index = 1, frame:GetNumPoints() do
        state.originalPoints[index] = { frame:GetPoint(index) }
    end
end

local function RestoreFrame(frame)
    local state = Overlay.frames[frame]
    if not state.restorePending then return end
    if InCombatLockdown and InCombatLockdown() and frame:IsProtected() then return end
    state.positioning = true
    frame:ClearAllPoints()
    for _, point in ipairs(state.originalPoints or {}) do frame:SetPoint(unpack(point)) end
    state.positioning, state.restorePending, state.moved = false, false, false
end

local function Position(frame)
    local state = Overlay.frames[frame]
    if state.positioning then return end
    if not LootTallyDB or not LootTallyDB.movePrompts then RestoreFrame(frame); return end
    if not Overlay.anchor then return end
    state.restorePending = false
    -- Combat only restricts protected frames. Ordinary loot prompts can stay
    -- at their saved position even when loot appears before combat has ended.
    if InCombatLockdown and InCombatLockdown() and frame:IsProtected() then return end
    local y = -(Overlay.frames[frame].slot - 1) * 100 - 8
    if frame:GetNumPoints() == 1 then
        local point, relative, relativePoint, x, currentY = frame:GetPoint(1)
        if point == "TOPLEFT" and relative == Overlay.anchor and relativePoint == "BOTTOMLEFT"
            and x == 0 and currentY == y then return end
    end
    Overlay.frames[frame].positioning = true
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", Overlay.anchor, "BOTTOMLEFT", 0, y)
    Overlay.frames[frame].positioning = false
    state.moved = true
end

function Overlay.RestoreDefault()
    LootTallyDB.movePrompts = false
    local pending = false
    for frame, state in pairs(Overlay.frames) do
        state.restorePending = state.moved
        RestoreFrame(frame)
        pending = pending or state.restorePending
    end
    if not (InCombatLockdown and InCombatLockdown()) and GroupLootContainer and GroupLootContainer_Update then
        GroupLootContainer_Update(GroupLootContainer)
    end
    return pending
end

function Overlay.CreateBadge(button, choice)
    -- A child badge follows this button's visibility without stealing clicks.
    -- Keep it legible even when Blizzard fades an unavailable roll choice.
    local badge = CreateFrame("Frame", nil, button, "BackdropTemplate")
    badge:SetSize(24, 20)
    badge:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    badge:SetFrameLevel(button:GetFrameLevel() + 5)
    badge:SetIgnoreParentAlpha(true)
    badge:EnableMouse(false)
    badge.choice, badge.players, badge.available = choice, {}, false
    badge:SetScript("OnEnter", function(self) self.hovered = true; ShowVoters(self) end)
    badge:SetScript("OnLeave", HideVoters)
    badge:SetScript("OnHide", HideVoters)
    -- Register hover scripts first, then explicitly disable click capture.
    -- The badge lies inside the button so clicks reach its original handler.
    badge:SetMouseMotionEnabled(true)
    badge:SetMouseClickEnabled(false)
    badge:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    badge:SetBackdropColor(0.025, 0.03, 0.04, 0.96)
    badge:SetBackdropBorderColor(0.4, 0.43, 0.48, 1)
    local label = badge:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
    label:SetPoint("CENTER", badge, "CENTER", 0, 0)
    label:SetTextColor(unpack(colors[choice]))
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    label:SetText("-")
    label.lootTallyChoice = choice
    label.lootTallyBadge = badge
    Overlay.badges[#Overlay.badges + 1] = label
    Overlay.ApplyAppearance()
    return label
end

local function Attach(frame, slot)
    if not Overlay.frames[frame] then
        Overlay.frames[frame] = { labels = {}, slot = slot }
        RememberPosition(frame)
        frame:HookScript("OnShow", function(self)
            -- Pooled Blizzard frames are reused for new roll IDs: never leave old counts.
            for _, label in pairs(Overlay.frames[self].labels) do
                label:SetText("-")
                local badge = label.lootTallyBadge
                badge.available, badge.players = false, {}
                HideVoters(badge)
            end
            Position(self)
        end)
        local function Reposition()
            if Overlay.frames[frame].positioning then return end
            RememberPosition(frame)
            -- A native layout has already restored this frame when movement is off.
            if not LootTallyDB.movePrompts then
                Overlay.frames[frame].restorePending, Overlay.frames[frame].moved = false, false
            end
            Position(frame)
        end
        hooksecurefunc(frame, "SetPoint", Reposition)
        hooksecurefunc(frame, "SetAllPoints", Reposition)
    end
    local state = Overlay.frames[frame]
    state.slot = slot
    for field, choice in pairs(choices) do
        local button = (frame.LootButtonContainer and frame.LootButtonContainer[field]) or frame[field]
        if button and not state.labels[button] then
            state.labels[button] = Overlay.CreateBadge(button, choice)
        end
    end
    Position(frame)
end

local layoutHooks = {}
function Overlay.Layout(anchor)
    Overlay.anchor = anchor or Overlay.anchor
    -- Discover late-loaded/recreated frames as well as the usual numbered prompts.
    local found = {}
    for index = 1, 4 do
        local frame = _G["GroupLootFrame" .. index]
        if frame then found[frame] = index end
    end
    if GroupLootContainer and GroupLootContainer.rollFrames then
        for index, frame in pairs(GroupLootContainer.rollFrames) do
            if type(index) == "number" then found[frame] = index end
        end
    end
    for frame, index in pairs(found) do Attach(frame, index) end
    -- Run in Blizzard's creation/layout call, before the next screen render,
    -- rather than waiting for the quarter-second counter refresh.
    for _, name in ipairs({ "GroupLootContainer_AddFrame", "GroupLootContainer_Update", "GroupLootFrame_OnShow" }) do
        if not layoutHooks[name] and type(_G[name]) == "function" then
            layoutHooks[name] = true
            hooksecurefunc(name, function() Overlay.Layout() end)
        end
    end
    return found
end

function Overlay.Update(model, mode, failed, anchor)
    local found = Overlay.Layout(anchor)
    for rollID, roll in pairs(Overlay.rolls) do
        if GetTime() > roll.deadline + 2 then Overlay.rolls[rollID] = nil end
    end
    local visible = 0
    for frame in pairs(found) do
        if frame:IsShown() and frame.rollID then
            visible = visible + 1
            if not Overlay.rolls[frame.rollID] then
                -- Reload recovery: recover the start from the remaining roll time.
                local left = GetLootRollTimeLeft(frame.rollID)
                if left and left > 0 then
                    Overlay.Start(frame.rollID, left)
                    local roll = Overlay.rolls[frame.rollID]
                    if roll.historyStart and frame.rollTime then
                        roll.historyStart = roll.historyStart - math.max(0, frame.rollTime - left)
                    else
                        roll.historyStart = nil
                    end
                end
            end
            local roll = Overlay.rolls[frame.rollID]
            if roll and not roll.link then roll.link = GetLootRollItemLink(frame.rollID) end
        end
    end
    -- Include Blizzard's queue after a reload; these prompts may not be visible yet.
    if GroupLootContainer and GroupLootContainer.waitingRolls then
        for _, roll in ipairs(GroupLootContainer.waitingRolls) do
            if not Overlay.rolls[roll.rollID] then
                local left = GetLootRollTimeLeft(roll.rollID)
                if left and left > 0 then
                    Overlay.Start(roll.rollID, left)
                    Overlay.rolls[roll.rollID].historyStart = nil
                end
            end
        end
    end
    local matches = mode == "modern" and addon.Core.MatchRolls(Overlay.rolls, model.records) or {}
    for frame, state in pairs(Overlay.frames) do
        local key = mode == "classic" and ("roll:" .. tostring(frame.rollID)) or matches[frame.rollID]
        local record = key and model.records[key]
        local counts = not failed and record and record.counts
        for _, label in pairs(state.labels) do
            label:SetText(counts and tostring(counts[label.lootTallyChoice] or 0) or "-")
            local badge = label.lootTallyBadge
            badge.available = counts ~= nil and counts ~= false
            badge.count = counts and counts[label.lootTallyChoice] or 0
            badge.players = badge.available and record.players and record.players[label.lootTallyChoice] or {}
            if badge.hovered and badge:IsShown() then ShowVoters(badge) end
        end
    end
    Overlay.count = visible
    return visible
end
