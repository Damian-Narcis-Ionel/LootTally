local addonName, addon = ...
local Core = addon.Core
local Overlay = addon.Overlay
local model = Core.New()
local window, header, scroll, content, emptyText
local rows, preview = {}, false
local mode, ready, elapsedTotal = "unavailable", false, 0
local apiError, dirty = nil, true
local Render, Refresh
local events = CreateFrame("Frame")
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

local function Say(message)
    print("|cff69ccf0LootTally:|r " .. message)
end

local function SelectAPI()
    local api = C_LootHistory
    if api and api.GetAllEncounterInfos and api.GetSortedDropsForEncounter and api.GetLootHistoryTime then return "modern" end
    if api and api.GetNumItems and api.GetItem and api.GetPlayerInfo then return "classic" end
    return "unavailable"
end

local function ReadModern()
    local now = GetTime()
    local historyNow = C_LootHistory.GetLootHistoryTime()
    for _, encounter in ipairs(C_LootHistory.GetAllEncounterInfos() or {}) do
        for _, drop in ipairs(C_LootHistory.GetSortedDropsForEncounter(encounter.encounterID) or {}) do
            -- Forever builds may call this lootListKey; other builds use lootListID.
            local dropID = drop.lootListID or drop.lootListKey
            if dropID ~= nil then
                local key = "history:" .. tostring(encounter.encounterID) .. ":" .. tostring(dropID)
                -- Loot history times are milliseconds, unlike GetTime()'s seconds.
                local startTime = drop.startTime or encounter.startTime or historyNow
                local duration = drop.duration or encounter.duration or 0
                local remaining = math.max(0, startTime + duration - historyNow) / 1000
                local done = drop.winner ~= nil or drop.allPassed == true or remaining == 0
                -- Do not replay completed history on login, reload, or a full refresh.
                if not model.records[key] and done then
                    model.dismissed[key] = true
                elseif not model.dismissed[key] then
                    local votes = {}
                    for i, player in ipairs(drop.rollInfos or {}) do
                        votes[#votes + 1] = { id = player.playerGUID or player.playerName or i, state = player.state,
                            name = player.playerName, class = player.playerClass, isMe = player.isSelf }
                    end
                    local status = drop.allPassed and "Everyone passed" or (done and "Complete" or "Rolling")
                    if drop.winner and drop.winner.playerName then status = "Won by " .. drop.winner.playerName end
                    local counts, players = Core.Count(votes, true)
                    Core.Put(model, key, {
                        link = drop.itemHyperlink, counts = counts, players = players,
                        deadline = now + remaining, historyStart = startTime, done = done, status = status,
                    }, now)
                end
            end
        end
    end
end

local function ReadClassic()
    local now = GetTime()
    for index = 1, C_LootHistory.GetNumItems() do
        local rollID, link, numPlayers, done, winner, masterLoot = C_LootHistory.GetItem(index)
        if rollID ~= nil and not masterLoot then
            local key = "roll:" .. tostring(rollID)
            if not model.records[key] and done then
                model.dismissed[key] = true
            elseif not model.dismissed[key] then
                local votes = {}
                for playerIndex = 1, numPlayers or 0 do
                    local name, class, choice, _, _, isMe = C_LootHistory.GetPlayerInfo(index, playerIndex)
                    votes[#votes + 1] = { id = name or playerIndex, state = choice, name = name, class = class, isMe = isMe }
                end
                local status = done and "Complete" or "Rolling"
                if done and winner then
                    local name = C_LootHistory.GetPlayerInfo(index, winner)
                    if name then status = "Won by " .. name end
                end
                local left = GetLootRollTimeLeft and GetLootRollTimeLeft(rollID)
                local counts, players = Core.Count(votes, false)
                Core.Put(model, key, {
                    rollID = rollID, link = link, counts = counts, players = players,
                    deadline = left and left > 0 and (now + left / 1000) or nil,
                    done = done, status = status,
                }, now)
            end
        end
    end
end

Refresh = function()
    local ok, err = true, nil
    if mode == "modern" then ok, err = pcall(ReadModern)
    elseif mode == "classic" then ok, err = pcall(ReadClassic) end
    if not ok then
        if not apiError then Say("Could not read loot history. Use /loottally status for details.") end
        apiError = tostring(err)
    else
        apiError = nil
    end
    dirty = false
end

local function SavePosition()
    window:StopMovingOrSizing()
    local x, y = window:GetLeft(), window:GetTop()
    if x and y then
        LootTallyDB.x, LootTallyDB.y = x, y - UIParent:GetHeight()
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", LootTallyDB.x, LootTallyDB.y)
    end
end

local function RestorePosition()
    window:ClearAllPoints()
    if type(LootTallyDB.x) == "number" and type(LootTallyDB.y) == "number" then
        window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", LootTallyDB.x, LootTallyDB.y)
    else
        window:SetPoint("TOPLEFT", UIParent, "CENTER", 220, 140)
    end
end

local function MakeRow(index)
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(340, 76)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 80)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.12, 0.16, 0.95)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("TOPLEFT", 8, -8)
    row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.title:SetPoint("TOPLEFT", 48, -8)
    row.title:SetSize(282, 18)
    row.title:SetJustifyH("LEFT")
    row.counts = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.counts:SetPoint("TOPLEFT", 48, -29)
    row.counts:SetSize(282, 16)
    row.counts:SetJustifyH("LEFT")
    row.status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.status:SetPoint("TOPLEFT", 8, -53)
    row.status:SetSize(322, 16)
    row.status:SetJustifyH("LEFT")
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if self.link then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(self.link)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[index] = row
    return row
end

local function CreateWindow()
    window = CreateFrame("Frame", "LootTallyWindow", UIParent, "BackdropTemplate")
    window:SetSize(380, 140)
    window:SetFrameStrata("MEDIUM")
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    window:SetBackdropColor(0.04, 0.05, 0.07, 0.94)
    window:SetBackdropBorderColor(0.3, 0.45, 0.6, 1)
    header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT", 8, -4)
    header:SetPoint("TOPRIGHT", -8, -4)
    header:SetHeight(28)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() if not LootTallyDB.locked then window:StartMoving() end end)
    header:SetScript("OnDragStop", SavePosition)
    header:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and not LootTallyDB.locked then
            SavePosition()
            LootTallyDB.locked = true
            Say("Position locked. /loottally unlock to move it again.")
            Render()
        end
    end)
    header.text = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header.text:SetPoint("LEFT", 2, 0)
    scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -36)
    scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(340, 80)
    scroll:SetScrollChild(content)
    emptyText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("TOPLEFT", 8, -12)
    emptyText:SetWidth(322)
    emptyText:SetJustifyH("LEFT")
    RestorePosition()
end

local function PreviewRows()
    return {
        { name = "Example sword - copy 1", counts = { need = 2, greed = 1, pass = 1, pending = 1, transmog = 0, disenchant = 0 }, status = "Preview - waiting for 1 player" },
        { name = "Example sword - copy 2", counts = { need = 0, greed = 3, pass = 2, pending = 0, transmog = 0, disenchant = 0 }, status = "Preview - everyone has chosen" },
    }
end

Render = function()
    if not window then return end
    Core.Visible(model, GetTime())
    local visiblePrompts = Overlay.Update(model, mode, apiError, header)
    -- Live votes belong on Blizzard's buttons. This window is only a mover/preview.
    if not preview or visiblePrompts > 0 then
        scroll:Hide()
        for _, row in ipairs(rows) do row:Hide() end
        header.text:SetText("LootTally |cffaaaaaaDrag / right-click to lock|r")
        emptyText:Hide()
        window:SetHeight(48)
        window:SetShown(not LootTallyDB.locked)
        return
    end
    scroll:Show()
    local list = Core.Visible(model, GetTime())
    -- Real rolls always take priority over preview data.
    local showingPreview = #list == 0 and preview
    if showingPreview then list = PreviewRows() end
    header.text:SetText("LootTally" .. (showingPreview and " |cffaaaaaaPreview|r" or "") ..
        (not LootTallyDB.locked and " |cffaaaaaaDrag / right-click to lock|r" or ""))
    for _, row in ipairs(rows) do row:Hide() end
    for index, record in ipairs(list) do
        local row = rows[index] or MakeRow(index)
        row.link = record.link
        row.title:SetText(record.link or record.name or "Loading item...")
        local icon = record.icon
        if not icon and record.link and C_Item and C_Item.GetItemIconByID then
            icon = C_Item.GetItemIconByID(record.link)
        end
        row.icon:SetTexture(icon or QUESTION_MARK)
        local counts = record.counts
        if counts and (not apiError or showingPreview) then
            row.counts:SetText(string.format("|cff70cfffNeed: %d|r   |cffffd060Greed: %d|r   |cffaaaaaaPass: %d|r", counts.need, counts.greed, counts.pass))
        else
            row.counts:SetText(mode == "unavailable" and "Counts unavailable on this client" or "Waiting for loot history...")
        end
        local status = record.status or "Rolling"
        if counts and not record.done and not showingPreview then status = counts.pending .. " waiting" end
        if record.deadline and not record.done then
            status = status .. "  |  " .. math.ceil(math.max(0, record.deadline - GetTime())) .. "s"
        end
        if counts and counts.transmog > 0 then status = status .. "  |  Transmog: " .. counts.transmog end
        if counts and counts.disenchant > 0 then status = status .. "  |  Disenchant: " .. counts.disenchant end
        if apiError and not showingPreview then status = "Counts unavailable - /loottally status" end
        row.status:SetText(status)
        row:Show()
    end
    emptyText:SetShown(#list == 0)
    emptyText:SetText("Drag the header to position LootTally.\n/loottally test shows example items.")
    local bodyHeight = math.max(80, #list * 80)
    local height = math.min(bodyHeight, math.max(80, UIParent:GetHeight() - 100), 480)
    window:SetHeight(height + 46)
    content:SetHeight(bodyHeight)
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, bodyHeight - height)))
    window:SetShown(#list > 0 or not LootTallyDB.locked)
end

SLASH_LOOTTALLY1 = "/loottally"
SlashCmdList.LOOTTALLY = function(message)
    if not ready then return end
    local command = string.lower((message or ""):match("^%s*(%S*)") or "")
    if command == "unlock" then LootTallyDB.locked = false; LootTallyDB.movePrompts = true
    elseif command == "lock" then SavePosition(); LootTallyDB.locked = true
    elseif command == "test" then preview = not preview
    elseif command == "reset" then
        LootTallyDB.x, LootTallyDB.y, LootTallyDB.locked = nil, nil, false
        LootTallyDB.movePrompts = true
        RestorePosition()
    elseif command == "status" then
        local version, build, _, interface = GetBuildInfo()
        Say("v0.3.0; client " .. version .. " (" .. build .. "); interface " .. interface .. "; API: " .. mode .. "; Blizzard prompts: " .. Overlay.count)
        Say(apiError or "No API read errors. Live server behavior still needs an in-game test.")
    else
        Say("Commands: unlock, lock, test, reset, status. Example: /loottally test")
    end
    Render()
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        LootTallyDB = type(LootTallyDB) == "table" and LootTallyDB or {}
        if LootTallyDB.locked == nil then LootTallyDB.locked = true end
        mode = SelectAPI()
        CreateWindow()
        ready = true
        Say("Loaded. /loottally test to preview; /loottally unlock to move.")
    elseif not ready then return
    elseif event == "START_LOOT_ROLL" then
        local rollID, milliseconds = ...
        Overlay.Start(rollID, milliseconds)
        if mode ~= "modern" then
            local key = "roll:" .. tostring(rollID)
            model.dismissed[key] = nil
            local icon, name = GetLootRollItemInfo(rollID)
            Core.Put(model, key, { rollID = rollID, name = name, icon = icon,
                link = GetLootRollItemLink(rollID), deadline = GetTime() + (milliseconds or 60000) / 1000,
                status = "Rolling" }, GetTime())
        end
    elseif event == "CANCEL_LOOT_ROLL" then
        local rollID = ...
        Overlay.Cancel(rollID)
        if mode ~= "modern" then Core.Finish(model, "roll:" .. tostring(rollID), GetTime(), "Roll ended") end
    elseif event == "CANCEL_ALL_LOOT_ROLLS" or event == "LOOT_HISTORY_CLEAR_HISTORY" then
        for key in pairs(model.records) do model.dismissed[key] = true end
        model.records = {}
        Overlay.rolls = {}
    end
    dirty = true
    if ready then Refresh(); Render() end
end)

-- Unknown events differ across client families; registration is deliberately guarded.
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "START_LOOT_ROLL",
    "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS", "LOOT_HISTORY_CLEAR_HISTORY",
    "LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER",
    "LOOT_HISTORY_ROLL_CHANGED", "LOOT_HISTORY_ROLL_COMPLETE", "LOOT_HISTORY_FULL_UPDATE" }) do
    pcall(events.RegisterEvent, events, event)
end

events:SetScript("OnUpdate", function(_, elapsed)
    if not ready then return end
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < 0.25 then return end
    elapsedTotal = 0
    if dirty or next(model.records) then Refresh() end
    Render()
end)
