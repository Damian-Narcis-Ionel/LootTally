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
    -- Visual-only reproduction of Blizzard's MKB loot prompt. No loot template
    -- is inherited: its OnShow, OnUpdate and button scripts require a real roll.
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(277, 67)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 100)
    local backdrop = row:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints(row)
    backdrop:SetTexture("Interface\\LootFrame\\LootToast")
    backdrop:SetTexCoord(0.28222656, 0.55273438, 0.30859375, 0.57031250)
    row.border = row:CreateTexture(nil, "BORDER")
    row.border:SetSize(286, 76)
    row.border:SetPoint("CENTER", row, "CENTER")
    row.border:SetTexture("Interface\\LootFrame\\LootToast")
    row.border:SetTexCoord(0.00097656, 0.28027344, 0.43750000, 0.73437500)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(34, 34)
    row.icon:SetPoint("TOPLEFT", 10, -11)
    row.iconBorder = row:CreateTexture(nil, "OVERLAY")
    row.iconBorder:SetSize(42, 42)
    row.iconBorder:SetPoint("CENTER", row.icon, "CENTER", 0, -2)
    row.title = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.title:SetPoint("TOPLEFT", 60, -15)
    row.title:SetSize(125, 30)
    row.title:SetJustifyH("LEFT")
    row.title:SetJustifyV("MIDDLE")
    row.timer = CreateFrame("StatusBar", nil, row)
    row.timer:SetSize(190, 8)
    row.timer:SetPoint("BOTTOMLEFT", 3, 2)
    row.timer:SetStatusBarTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
    row.timer:SetStatusBarColor(1, 1, 0)
    row.timer:SetMinMaxValues(0, 60)
    local track = row.timer:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(row.timer)
    track:SetColorTexture(0, 0, 0, 1)
    row.labels = {}
    local options = {
        { choice = "need", x = 202, y = -7 },
        { choice = "greed", x = 202, y = -34 },
        { choice = "pass", x = 240, y = -5 },
    }
    for _, option in ipairs(options) do
        local button = CreateFrame("Button", nil, row)
        button:SetSize(32, 32)
        button:SetPoint("TOPLEFT", option.x, option.y)
        local normal = button:CreateTexture(nil, "ARTWORK")
        normal:SetAllPoints(button)
        normal:SetAtlas("lootroll-toast-icon-" .. option.choice .. "-up")
        button:SetNormalTexture(normal)
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(button)
        highlight:SetAtlas("lootroll-toast-icon-" .. option.choice .. "-highlight")
        button:SetHighlightTexture(highlight, "ADD")
        local pushed = button:CreateTexture(nil, "ARTWORK")
        pushed:SetAllPoints(button)
        pushed:SetAtlas("lootroll-toast-icon-" .. option.choice .. "-down")
        button:SetPushedTexture(pushed)
        local label = Overlay.CreateBadge(button, option.choice)
        label.lootTallyBadge.preview = true
        row.labels[option.choice] = label
    end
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
    -- Anchor the sample exactly where the live custom-position stack begins.
    -- A plain frame avoids clipping Blizzard's border artwork or adding a scrollbar.
    scroll = CreateFrame("Frame", nil, window)
    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -8)
    scroll:SetSize(340, 230)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(340, 230)
    content:SetPoint("TOPLEFT", scroll, "TOPLEFT")
    emptyText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("TOPLEFT", 8, -12)
    emptyText:SetWidth(322)
    emptyText:SetJustifyH("LEFT")
    RestorePosition()
end

local function PreviewRows()
    return {
        { name = "Sample blade", quality = 2, icon = "Interface\\Icons\\INV_Sword_04", votes = {
            { id = 1, name = "Arlen", class = "WARRIOR", state = 0 },
            { id = 2, name = "Mira", class = "MAGE", isMe = true, state = 0 },
            { id = 3, name = "Thorn", class = "DRUID", state = 3 },
            { id = 4, name = "Vale", class = "ROGUE", state = 5 },
        } },
        { name = "Sample boots", quality = 3, icon = "Interface\\Icons\\INV_Boots_01", votes = {
            { id = 1, name = "Arlen", class = "WARRIOR", state = 3 },
            { id = 2, name = "Mira", class = "MAGE", isMe = true, state = 5 },
            { id = 3, name = "Thorn", class = "DRUID", state = 3 },
            { id = 4, name = "Vale", class = "ROGUE", state = 3 },
        } },
    }
end

Render = function()
    if not window then return end
    Core.Visible(model, GetTime())
    local visiblePrompts = Overlay.Update(model, mode, apiError, header)
    local showPreview = preview and visiblePrompts == 0
    if not showPreview then
        for _, row in ipairs(rows) do row:Hide() end
    end
    scroll:SetShown(showPreview)
    emptyText:Hide()
    window:SetHeight(36)
    header.text:SetText(showPreview and "LootTally |cffaaaaaaPreview - sample votes|r"
        or "LootTally |cffaaaaaaDrag / right-click to lock|r")
    if showPreview then
        for index, sample in ipairs(PreviewRows()) do
            local row = rows[index] or MakeRow(index)
            row.title:SetText(sample.name)
            row.icon:SetTexture(sample.icon)
            local color = sample.quality == 3 and { 0, 0.44, 0.87 } or { 0.12, 1, 0 }
            row.title:SetTextColor(unpack(color))
            row.border:SetVertexColor(unpack(color))
            row.iconBorder:SetAtlas(sample.quality == 3 and "loottoast-itemborder-blue" or "loottoast-itemborder-green")
            row.timer:SetValue(60 - ((GetTime() + (index - 1) * 15) % 60))
            local counts, players = Core.Count(sample.votes, true)
            for choice, label in pairs(row.labels) do
                label:SetText(tostring(counts[choice]))
                local badge = label.lootTallyBadge
                badge.available, badge.count, badge.players = true, counts[choice], players[choice]
            end
            row:Show()
        end
        emptyText:ClearAllPoints()
        emptyText:SetPoint("TOPLEFT", 0, -202)
        emptyText:SetText("Hover the numbers to see sample voters.\nSample buttons do not roll on real loot.")
        emptyText:Show()
        content:SetHeight(230)

    end
    window:SetShown(showPreview or not LootTallyDB.locked)
    if addon.Options then addon.Options.Refresh() end
end

function addon.GetOptions()
    return { preview = preview, locked = LootTallyDB.locked, tooltips = LootTallyDB.tooltips,
        badgeSize = LootTallyDB.badgeSize, customPosition = LootTallyDB.movePrompts }
end

function addon.SetOption(key, value)
    if key == "preview" then preview = value == true
    elseif key == "locked" then
        addon.RunCommand(value and "lock" or "unlock")
        return
    elseif key == "badgeSize" then
        LootTallyDB.badgeSize = math.max(12, math.min(20, math.floor((tonumber(value) or 16) + 0.5)))
        Overlay.ApplyAppearance()
    elseif key == "tooltips" then
        LootTallyDB.tooltips = value == true
        Overlay.ApplyAppearance()
    end
    Render()
end

SLASH_LOOTTALLY1 = "/loottally"
SlashCmdList.LOOTTALLY = function(message)
    if not ready then return end
    local command = string.lower((message or ""):match("^%s*(%S*)") or "")
    if command == "settings" or command == "options" then addon.Options.Open()
    elseif command == "unlock" then LootTallyDB.locked = false; LootTallyDB.movePrompts = true
    elseif command == "lock" then SavePosition(); LootTallyDB.locked = true
    elseif command == "test" then preview = not preview
    elseif command == "default" then
        SavePosition()
        LootTallyDB.locked, preview = true, false
        local pending = Overlay.RestoreDefault()
        Say(pending and "Blizzard positioning selected. Protected prompts will return after combat."
            or "Blizzard positioning restored. Counters stay enabled; /loottally unlock restores your custom position.")
    elseif command == "reset" then
        LootTallyDB.x, LootTallyDB.y, LootTallyDB.locked = nil, nil, false
        LootTallyDB.movePrompts = true
        RestorePosition()
    elseif command == "status" then
        local version, build, _, interface = GetBuildInfo()
        Say("v0.5.1; client " .. version .. " (" .. build .. "); interface " .. interface .. "; API: " .. mode .. "; Blizzard prompts: " .. Overlay.count .. "; position: " .. (LootTallyDB.movePrompts and "custom" or "Blizzard"))
        Say(apiError or "No API read errors. Live server behavior still needs an in-game test.")
    else
        Say("Commands: settings, unlock, lock, test, default, reset, status. Example: /loottally settings")
    end
    Render()
end
addon.RunCommand = SlashCmdList.LOOTTALLY

events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then
            if ready then Overlay.Layout(header) end
            return
        end
        LootTallyDB = type(LootTallyDB) == "table" and LootTallyDB or {}
        if LootTallyDB.locked == nil then LootTallyDB.locked = true end
        LootTallyDB.tooltips = LootTallyDB.tooltips ~= false
        LootTallyDB.badgeSize = math.max(12, math.min(20, math.floor((tonumber(LootTallyDB.badgeSize) or 16) + 0.5)))
        mode = SelectAPI()
        CreateWindow()
        ready = true
        addon.Options.Initialize()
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
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "START_LOOT_ROLL",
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
