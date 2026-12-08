local _, addon = ...
local Core = {}
addon.Core = Core

function Core.New()
    return { records = {}, dismissed = {}, serial = 0 }
end

-- Modern history has no rollID. Only accept a unique, reciprocal match.
-- Include queued rolls too, so two identical drops never share one history row.
function Core.MatchRolls(rolls, records)
    local candidates, claims, matches = {}, {}, {}
    for rollID, roll in pairs(rolls) do
        candidates[rollID] = {}
        for key, record in pairs(records) do
            local sameTime = not roll.historyStart or not record.historyStart
                or math.abs(roll.historyStart - record.historyStart) <= 1500
            if roll.link and roll.link == record.link and sameTime then
                table.insert(candidates[rollID], key)
                claims[key] = (claims[key] or 0) + 1
            end
        end
    end
    for rollID, options in pairs(candidates) do
        if #options == 1 and claims[options[1]] == 1 then matches[rollID] = options[1] end
    end
    return matches
end

-- A snapshot replaces counts; repeated events can never increment them twice.
function Core.Count(votes, modern)
    local counts = { need = 0, greed = 0, pass = 0, transmog = 0, disenchant = 0, pending = 0 }
    local mapping = modern and { [0] = "need", [1] = "need", [2] = "transmog", [3] = "greed", [5] = "pass" }
        or { [0] = "pass", [1] = "need", [2] = "greed", [3] = "disenchant" }
    local players = {}
    local names = { need = {}, greed = {}, pass = {}, transmog = {}, disenchant = {}, pending = {} }
    for index, vote in ipairs(votes) do
        -- Index is only a fallback inside one snapshot, never an item identity.
        players[vote.id or index] = { choice = mapping[vote.state] or "pending", vote = vote }
    end
    for _, player in pairs(players) do
        local choice, vote = player.choice, player.vote
        counts[choice] = counts[choice] + 1
        table.insert(names[choice], { name = vote.name or "Unknown player", class = vote.class, isMe = vote.isMe })
    end
    for _, list in pairs(names) do
        table.sort(list, function(a, b) return a.name < b.name end)
    end
    return counts, names
end

function Core.Put(model, key, data, now)
    if model.dismissed[key] then return end
    local record = model.records[key]
    if not record then
        model.serial = model.serial + 1
        record = { key = key, order = model.serial, firstSeen = now }
        model.records[key] = record
    end
    for field, value in pairs(data) do record[field] = value end
    if data.done and not record.finishedAt then record.finishedAt = now end
    return record
end

function Core.Finish(model, key, now, status)
    local record = model.records[key]
    if record and not record.finishedAt then
        record.done, record.finishedAt, record.status = true, now, status
    end
end

function Core.Visible(model, now)
    local result = {}
    for key, record in pairs(model.records) do
        if not record.done and record.deadline and now >= record.deadline + 2 then
            Core.Finish(model, key, now, "Roll ended")
        end
        if record.finishedAt and now >= record.finishedAt + 10 then
            model.records[key] = nil
            model.dismissed[key] = true
        else
            result[#result + 1] = record
        end
    end
    table.sort(result, function(a, b) return a.order < b.order end)
    return result
end
