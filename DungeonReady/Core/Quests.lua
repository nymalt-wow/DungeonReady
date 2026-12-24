local _, ns = ...
local Q = {}
ns.Quests = Q
ns:RegisterModule(Q)
Q._tag = "quests"

----------------------------------------------------------------------
-- Quest state from the game.
-- Forever runs on the modern client: C_QuestLog first, the old global
-- quest log functions only as a fallback. A quest of the data may use
-- another ID in game (class or faction variants): then it is matched by
-- title and the real ID is remembered (questAlias).
----------------------------------------------------------------------
local Try = ns.Try

local function Norm(s)
    if type(s) ~= "string" then return end
    s = s:lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%p%s]", "")
    return s ~= "" and s or nil
end

local log, logByID, logByTitle -- rebuilt on quest log changes
local function ScanLog()
    if log then return end
    log, logByID, logByTitle = {}, {}, {}
    local function Add(index, id, title, complete)
        local e = { index = index, id = id, title = title, complete = complete }
        log[#log + 1] = e
        logByID[id] = e
        local n = Norm(title)
        if n then logByTitle[n] = logByTitle[n] or e end
    end
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        for i = 1, Try(C_QuestLog.GetNumQuestLogEntries) or 0 do
            local info = Try(C_QuestLog.GetInfo, i)
            if info and not info.isHeader and info.questID and info.questID > 0 then
                Add(i, info.questID, info.title, Try(C_QuestLog.IsComplete, info.questID))
            end
        end
    end
    if #log == 0 and GetNumQuestLogEntries and GetQuestLogTitle then
        for i = 1, (GetNumQuestLogEntries()) or 0 do
            local title, _, _, isHeader, _, isComplete, _, id = GetQuestLogTitle(i)
            if title and not isHeader and id and id > 0 then
                Add(i, id, title, isComplete == 1 or isComplete == true)
            end
        end
    end
end

local completedCache = {}
local function Invalidate() log = nil; wipe(completedCache) end

----------------------------------------------------------------------
-- Waiting for a quest giver (he walks off, does something, comes back):
-- when the quest was handed in / taken, and what NPCs said since
----------------------------------------------------------------------
local turnedAt, acceptedAt, said = {}, {}, {}
local waitTicker, waitUntil
local function WaitTick()
    waitUntil = GetTime() + 90
    if waitTicker or not (C_Timer and C_Timer.NewTicker) then return end
    waitTicker = C_Timer.NewTicker(1, function()
        ns.RequestUpdate(0)
        if GetTime() > (waitUntil or 0) then waitTicker:Cancel(); waitTicker = nil return end
        local busy = false
        for _, t in pairs(turnedAt) do if GetTime() - t < 120 then busy = true end end
        for _, t in pairs(acceptedAt) do if GetTime() - t < 120 then busy = true end end
        if not busy then waitTicker:Cancel(); waitTicker = nil end
    end)
end

-- seconds left (<= 0: any moment now), or nil when there is nothing to wait for
function Q.WaitLeft(s)
    local w = s and s.wait
    if not w then return end
    local t0 = w.on == "turnin" and turnedAt[w.after] or (w.on == "accept" and acceptedAt[s.quest])
    if not t0 then return end
    if s.type == "turnin" and Q.State(s.quest, s.dungeon) >= 2 then return end
    if w.ready then
        for _, m in ipairs(said) do
            if m.t >= t0 and m.who == w.npc and m.text:find(w.ready, 1, true) then return end
        end
    end
    local left = w.secs - (GetTime() - t0)
    if left < -20 then return end -- something else happened: stop waiting
    return left
end

----------------------------------------------------------------------
-- A step that says what to choose in a talk ("share your far sight"):
-- chosen for you when you talk to that NPC on that step (Shift: you choose)
----------------------------------------------------------------------
local function GossipOptions()
    if C_GossipInfo and C_GossipInfo.GetOptions then return C_GossipInfo.GetOptions() or {} end
    return {}
end

-- a "talk to someone" objective (Story of Thaurissan, Advice from Lady
-- Prestor): the name of the one to talk to, or nil
function Q.TalkStep(e)
    if not (e and e.type == "do" and type(e.text) == "string") then return end
    local who = e.text:match("^Talk to (.+)$") or e.text:match("^Speak with (.+)$") or e.text:match("^Speak to (.+)$")
    if not who then return end
    if e.targets and #e.targets == 1 and ns.NPCS[e.targets[1]] then return ns.NPCS[e.targets[1]].name end
    if e.where and who:sub(1, #e.where) == e.where then return e.where end
    return (who:gsub(",.*$", ""))
end

local function AutoGossip()
    if ns.db.autoGossip == false or (IsShiftKeyDown and IsShiftKeyDown()) then return end
    local e = ns.Planner and ns.Planner.Current and ns.Planner.Current()
    if not e then return end
    -- a "Talk to X" objective (Story of Thaurissan): a story in pages, one
    -- choice on each - go through it for you
    local talkTo = not e.gossip and Q.TalkStep(e)
    if not (e.gossip or talkTo) then return end
    local talk = talkTo and true or false
    local name = UnitName and UnitName("npc")
    if talk then
        if ns.Secret(name) or name ~= talkTo then return end
    else
        local npc = ns.NPCS[e.npcKey or ""]
        if npc and (ns.Secret(name) or name ~= npc.name) then return end
    end
    if talk then
        if Q.StepDone(e) then return end
        local opts = GossipOptions()
        local quests = 0
        if C_GossipInfo.GetActiveQuests then quests = quests + #(C_GossipInfo.GetActiveQuests() or {}) end
        if C_GossipInfo.GetAvailableQuests then quests = quests + #(C_GossipInfo.GetAvailableQuests() or {}) end
        if #opts ~= 1 or quests > 0 then return end
        local o = opts[1]
        if o.gossipOptionID and C_GossipInfo.SelectOption then C_GossipInfo.SelectOption(o.gossipOptionID)
        elseif o.orderIndex and C_GossipInfo.SelectOptionByIndex then C_GossipInfo.SelectOptionByIndex(o.orderIndex) end
        return
    end
    local want = e.gossip:lower()
    for _, o in ipairs(GossipOptions()) do
        local text = o.name
        if type(text) == "string" and not ns.Secret(text) and text:lower():find(want, 1, true) then
            if o.gossipOptionID and C_GossipInfo.SelectOption then
                C_GossipInfo.SelectOption(o.gossipOptionID)
            elseif o.orderIndex and C_GossipInfo.SelectOptionByIndex then
                C_GossipInfo.SelectOptionByIndex(o.orderIndex)
            end
            ns.Print("chose \"%s\" for you (hold Shift to choose yourself).", text)
            return
        end
    end
end

-- items worth a line in the chat when they turn up in your bags (the
-- mallet for Gahz'rilla), chosen as part of the plan or not
local ITEM_NEWS = {
    [9241] = "|cffffd100Sacred Mallet|r looted - next: use it by the Altar of Jintha'Alor, on the top tier of Jintha'Alor (The Hinterlands 59, 77).",
    [9240] = "|cffffd100Mallet of Zul'Farrak|r made - ready for Gahz'rilla (use it at the gong in Zul'Farrak).",
}
local itemSeen
local function ItemNews()
    if not GetItemCount then return end
    local first = not itemSeen
    itemSeen = itemSeen or {}
    for id, text in pairs(ITEM_NEWS) do
        local n = ns.Try(GetItemCount, id, true) or 0
        if not first and n > (itemSeen[id] or 0) then ns.Print(text) end
        itemSeen[id] = n
    end
end
Q.ItemNews = ItemNews

function Q:Init()
    ns:On("BAG_UPDATE_DELAYED", function() ns.Safe("item news", ItemNews) end)
    C_Timer.After(5, function()
        ns.Safe("item news", ItemNews)
        if ns.Picker and ns.Picker.AskPending then ns.Safe("ask option", ns.Picker.AskPending) end
    end)
    ns:On("GOSSIP_SHOW", function() C_Timer.After(0.05, function() ns.Safe("auto gossip", AutoGossip) end) end)
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "UNIT_QUEST_LOG_CHANGED" }) do
        ns:On(e, function() Invalidate(); ns.RequestUpdate(0.4) end)
    end
    -- (only quests with a wait in the guide start the second-by-second count)
    ns:On("QUEST_TURNED_IN", function(q)
        if type(q) == "number" then turnedAt[q] = GetTime(); if ns.waitQuests and ns.waitQuests[q] then WaitTick() end end
    end)
    -- classic gives (log index, quest id), newer clients only the id
    ns:On("QUEST_ACCEPTED", function(a, b)
        local q = (type(b) == "number" and b > 0) and b or a
        if type(q) == "number" then acceptedAt[q] = GetTime(); if ns.waitQuests and ns.waitQuests[q] then WaitTick() end end
        -- (a quest well above your level, picked up on the way: say why the
        -- guide goes on without it)
        if type(q) == "number" and ns.Planner and ns.Planner.route then
            for _, n in ipairs(ns.Planner.route) do
                if n.quest == q and n.type == "accept" and n._earlyAccept then
                    local title = ns.QuestTitle(q, n.dungeon)
                    if ns.ELITE_WORLD and ns.ELITE_WORLD[q] and ns.ItemPopup and ns.ItemPopup.Ask then
                        -- (an elite: ask - with help it can be done now)
                        local d, lvl = n.dungeon, n._earlyAccept
                        C_Timer.After(1, function()
                            ns.ItemPopup.Ask(title .. " - now or later?", ("%s is an elite, for level %d. With a group you can do it now - and save coming back here to hand it in. Look for help in the chat.\n\n|cff9d9d9dAlone, wait till level %d: the guide brings it back then.|r"):format(title, lvl, lvl), {
                                { title = "Do it now - I'll find help", fn = function()
                                    ns.Planner.WithHelp(q, d, true); ns.Planner:Replan(); ns.RequestUpdate(0)
                                end },
                                { title = "Later", sub = "At level " .. lvl .. ".", close = true, fn = function() end },
                            })
                        end)
                    else
                        ns.Print("%s: picked up for later - the guide brings it back at level %d.", title, n._earlyAccept)
                    end
                    break
                end
            end
        end
    end)
    ns:On("CHAT_MSG_MONSTER_SAY", function(text, who)
        pcall(function()
            if type(text) ~= "string" or type(who) ~= "string" then return end
            if ns.Secret and (ns.Secret(text) or ns.Secret(who)) then return end
            said[#said + 1] = { t = GetTime(), who = who, text = text }
            if #said > 20 then table.remove(said, 1) end
            ns.RequestUpdate(0)
        end)
    end)
    ns:On("PLAYER_LEVEL_UP", function(newLevel)
        ns.RequestUpdate(0.5)
        -- (quests that waited for this level: say they are back)
        local back = {}
        for _, w in ipairs(ns.Planner and ns.Planner.warnings or {}) do
            local t = ns.QuestTitle(w.quest, w.dungeon)
            if w.early and type(newLevel) == "number" and w.level and w.level <= newLevel and not back[t] then
                back[t] = true; back[#back + 1] = t
            end
        end
        if #back > 0 then
            ns.Print("Level %d: back in the plan - %s%s.", newLevel, table.concat(back, ", ", 1, math.min(#back, 4)),
                #back > 4 and (" and %d more"):format(#back - 4) or "")
        end
    end)
end

local function Flagged(q)
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return Try(C_QuestLog.IsQuestFlaggedCompleted, q)
    end
    return Try(IsQuestFlaggedCompleted, q)
end

-- log entry for quest q (by ID, then by alias, then by title)
local function Entry(q, d)
    ScanLog()
    if logByID[q] then return logByID[q] end
    local n = Norm(ns.QuestTitle(q, d))
    -- by name only when it can be this quest: a quest of the same name
    -- further on in a chain whose start you have not done is another one
    -- (not The Bearer of Bad News before Kharan Mighthammer)
    local pre = ns.QUEST_PREREQS and ns.QUEST_PREREQS[q]
    if pre and #pre > 0 then
        local ok = false
        for _, p in ipairs(pre) do
            if logByID[p] or Q.IsCompleted(p) then ok = true break end
        end
        if not ok then ns.cdb.questAlias[q] = nil return end
    end
    local alias = ns.cdb.questAlias[q]
    if alias and logByID[alias] then
        -- only while the titles still match
        if Norm(logByID[alias].title or "") == n then return logByID[alias] end
        ns.cdb.questAlias[q] = nil
    end
    local e = n and logByTitle[n]
    if e and not Q.IsGuideQuest(e.id) then
        ns.cdb.questAlias[q] = e.id
        return e
    end
end

-- your quest log entry for a quest ID ({ index, id, title, complete })
function Q.LogEntry(id) ScanLog(); return logByID[id] end
Q.Norm = Norm

-- the dungeon (or extra) a quest belongs to, by ID or title
local ownerByTitle
-- every dungeon (or extra) a quest is part of: some are in more than one
-- (The God Hakkar: the Sunken Temple and Lower Blackrock Spire)
function Q.Owners(id, title)
    if not ownerByTitle then
        ownerByTitle = {}
        local function Add(k, d)
            local l = ownerByTitle[k]
            if not l then l = {}; ownerByTitle[k] = l end
            for _, x in ipairs(l) do if x == d then return end end
            l[#l + 1] = d
        end
        for _, d in ipairs(ns.DUNGEON_LIST) do
            for _, s in ipairs(d.steps) do
                if s.quest and s.quest > 0 then
                    Add(s.quest, d)
                    local n = Norm(ns.QuestTitle(s.quest, d))
                    if n then Add(n, d) end
                end
            end
        end
    end
    return (id and ownerByTitle[id]) or (title and ownerByTitle[Norm(title) or false]) or {}
end

-- the one to name: one you chose (or your side trip) first, else the first
function Q.Owner(id, title)
    local list = Q.Owners(id, title)
    for _, d in ipairs(list) do
        if ns.cdb.selected[d.key] or (ns.cdb.sideTrip and ns.cdb.sideTrip.key == d.key) then return d end
    end
    return list[1]
end

-- drop a quest from your log (as "Abandon" in the quest log)
function Q.Abandon(id)
    local e = Q.LogEntry(id)
    if not e then return false end
    local ok = pcall(function()
        if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.SetAbandonQuest and C_QuestLog.AbandonQuest then
            C_QuestLog.SetSelectedQuest(id)
            C_QuestLog.SetAbandonQuest()
            C_QuestLog.AbandonQuest()
        else
            SelectQuestLogEntry(e.index)
            SetAbandonQuest()
            AbandonQuest()
        end
    end)
    Invalidate()
    return ok
end

local guideQuests
function Q.IsGuideQuest(id)
    if not guideQuests then
        guideQuests = {}
        for _, d in pairs(ns.dungeons) do
            for _, s in ipairs(d.steps) do
                if s.quest and s.quest > 0 then guideQuests[s.quest] = true end
            end
        end
    end
    return guideQuests[id]
end

-- quests that need q first (from the prerequisite data): if one of them is
-- turned in or in the log, q must have been done, even if the game does not
-- flag it (breadcrumbs, quests done before a data change)
local followers
local function Followers()
    if followers then return followers end
    followers = {}
    for q, pres in pairs(ns.QUEST_PREREQS or {}) do
        for _, pre in ipairs(pres) do
            followers[pre] = followers[pre] or {}
            followers[pre][q] = true
        end
    end
    return followers
end

function Q.IsCompleted(q, depth)
    local c = completedCache[q]
    if c ~= nil then return c end
    c = Flagged(q) or false
    if not c then
        local alias = ns.cdb.questAlias[q]
        c = alias and Flagged(alias) or false
    end
    if not c then
        -- another way into the chain was taken, or a quest that rules this one out
        ScanLog()
        for _, alt in ipairs(ns.QUEST_ALTS and ns.QUEST_ALTS[q] or {}) do
            if Flagged(alt) or logByID[alt] then c = true break end
        end
    end
    if not c and (depth or 0) < 8 then
        ScanLog()
        for f in pairs(Followers()[q] or {}) do
            if logByID[f] or Q.IsCompleted(f, (depth or 0) + 1) then c = true break end
        end
    end
    if c or not depth then completedCache[q] = c end
    return c
end

-- 0 = not taken, 1 = in log, 2 = in log and objectives done, 3 = turned in
function Q.State(q, d)
    if not q or q == 0 then return 0 end
    if Q.IsCompleted(q) then return 3 end
    local e = Entry(q, d)
    if e then return e.complete and 2 or 1 end
    return 0
end

function Q.Objectives(q)
    local e = Entry(q)
    if not e then return end
    local out = {}
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        for _, o in ipairs(Try(C_QuestLog.GetQuestObjectives, e.id) or {}) do
            if o.text then out[#out + 1] = { text = o.text, done = o.finished } end
        end
    elseif GetNumQuestLeaderBoards then
        for j = 1, GetNumQuestLeaderBoards(e.index) or 0 do
            local text, _, finished = GetQuestLogLeaderBoard(j, e.index)
            if text then out[#out + 1] = { text = text, done = finished } end
        end
    end
    return out
end

----------------------------------------------------------------------
-- Levels: { questLevel, requiredLevel }
----------------------------------------------------------------------
function Q.RequiredLevel(q)
    local t = ns.QUEST_LEVELS[q]
    if t and t[2] then return t[2] end
    return ns.Questie and ns.Questie.RequiredLevel(q)
end

function Q.QuestLevel(q)
    local t = ns.QUEST_LEVELS[q]
    if t and t[1] then return t[1] end
    return ns.Questie and ns.Questie.QuestLevel(q)
end

-- Prerequisite quests (data first, Questie as fallback)
function Q.Prereqs(q)
    local t = ns.QUEST_PREREQS[q]
    if t then return t end
    return ns.Questie and ns.Questie.Prereqs(q) or {}
end

-- Step done automatically?
--  accept: quest in log or turned in; do: objectives done or turned in;
--  talk/turnin: turned in
-- the quest-log line that belongs to a "do" step: (text, finished)
local SKIP_WORDS = { use = true, the = true, check = true, talk = true, kill = true, pick = true, get = true, collect = true, ["and"] = true, ["for"] = true }
function Q.ObjectiveFor(s)
    local objs = s and s.quest and Q.Objectives(s.quest)
    if not objs or #objs == 0 then return end
    -- (named in the data: the words of the objective it is for)
    if s.objective then
        local want = s.objective:lower()
        for _, o in ipairs(objs) do
            if o.text and o.text:lower():find(want, 1, true) then return o.text, o.done end
        end
    end
    local t = (s.text or ""):match("^(.-)%s+%-%s") or s.text or ""
    t = t:gsub("^Pick up ", ""):gsub("^Kill ", ""):gsub("^Talk to ", ""):gsub("^Use ", "")
        :gsub("^%d+ x ", ""):gsub("^%d+ ", "")
    local want = t:lower():gsub("s$", "")
    if want ~= "" then
        for _, o in ipairs(objs) do
            if o.text and o.text:lower():find(want, 1, true) then return o.text, o.done end
        end
    end
    -- (worded differently: "Use First Witherbark Cage" is the objective
    -- "Check First Cage" - the one with most words in common, if only one)
    local function Words(str)
        local w = {}
        for word in str:lower():gmatch("%a+") do
            if #word >= 3 and not SKIP_WORDS[word] then w[word:gsub("s$", "")] = true end
        end
        return w
    end
    local mine = Words(s.text or "")
    local best, bestN, tie = nil, 0, false
    for _, o in ipairs(objs) do
        local n = 0
        for word in pairs(Words(o.text or "")) do if mine[word] then n = n + 1 end end
        if n > bestN then best, bestN, tie = o, n, false elseif n == bestN and n > 0 then tie = true end
    end
    if best and not tie then return best.text, best.done end
    if #objs == 1 then return objs[1].text, objs[1].done end
end

-- your standing with a faction (1 Hated ... 4 Neutral ... 8 Exalted), and
-- how far to the next one
-- (by ID where the game has it; else by name in the reputation list -
-- WoW Forever may not answer by ID)
local REP_NAMES = { [576] = "Timbermaw Hold" }
-- (the newer client: C_Reputation, a table per faction)
local function FromData(d)
    if d and d.reaction and d.name then
        return d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding, d.name
    end
end
function Q.RepInfo(id)
    local CR = C_Reputation
    if CR and CR.GetFactionDataByID then
        local ok, d = pcall(CR.GetFactionDataByID, id)
        if ok and d then
            local a, b, c, e, f = FromData(d)
            if a then return a, b, c, e, f end
        end
    end
    if CR and CR.GetNumFactions and CR.GetFactionDataByIndex then
        local want = REP_NAMES[id]
        local function Scan()
            for i = 1, CR.GetNumFactions() do
                local d = CR.GetFactionDataByIndex(i)
                if d and (d.factionID == id or (want and d.name == want)) and not (d.isHeader and not d.isHeaderWithRep) then
                    return FromData(d)
                end
            end
        end
        local a, b, c, e, f = Scan()
        if a then return a, b, c, e, f end
        if CR.ExpandAllFactionHeaders then
            CR.ExpandAllFactionHeaders()
            a, b, c, e, f = Scan()
            if a then return a, b, c, e, f end
        end
    end
    if GetFactionInfoByID then
        local ok, name, _, standing, barMin, barMax, value = pcall(GetFactionInfoByID, id)
        if ok and standing then return standing, barMin, barMax, value, name end
    end
    local want = REP_NAMES[id]
    if want and GetNumFactions and GetFactionInfo then
        for i = 1, GetNumFactions() do
            local name, _, standing, barMin, barMax, value, _, _, isHeader, isCollapsed = GetFactionInfo(i)
            if name == want and not isHeader then return standing, barMin, barMax, value, name end
        end
        -- (behind a collapsed heading: open them all for a moment)
        if ExpandAllFactionHeaders then
            ExpandAllFactionHeaders()
            for i = 1, GetNumFactions() do
                local name, _, standing, barMin, barMax, value, _, _, isHeader = GetFactionInfo(i)
                if name == want and not isHeader then return standing, barMin, barMax, value, name end
            end
        end
    end
end
function Q.RepStanding(id)
    local standing, _, barMax, value = Q.RepInfo(id)
    return standing or 0, barMax and value and (barMax - value) or nil
end
local STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
Q.STANDING = STANDING

-- one of these items in your bags (or bank)
function Q.HasItem(list)
    for _, id in ipairs(list or {}) do
        local n = GetItemCount and ns.Try(GetItemCount, id, true)
        if n and n > 0 then return true end
    end
    return false
end

function Q.StepDone(s)
    local m = ns.cdb.manual[s.uid]
    if m ~= nil then return m end
    -- (a standing with a faction: Unfriendly with Timbermaw Hold)
    if s.needRep then return Q.RepStanding(s.needRep.id) >= s.needRep.standing end
    -- (the quest is complete: all there is to do for it is done - not a
    -- step that is only over with the hand-in)
    -- (handed in: done - also a step done by an item that is gone with it)
    local st0 = Q.State(s.quest, s.dungeon)
    if st0 == 3 then return true end
    if s.type == "do" and not s.untilTurnin and st0 == 2 then return true end
    -- (a step done by having an item: the Sacred Mallet, the Mallet)
    if s.haveItem then return ns.cdb.skipQuest[s.quest] or Q.HasItem(s.haveItem) end
    if ns.cdb.skipQuest[s.quest] then return true end
    if s.doneBy then
        for _, q in ipairs(s.doneBy) do
            if Q.State(q) >= (s.type == "accept" and 1 or 3) then return true end
        end
    end
    local st = Q.State(s.quest, s.dungeon)
    if st == 3 then return true end
    if s.type == "accept" then return st >= 1 end
    -- (a step that is only over with the hand-in: kill Celebras the Cursed)
    if s.untilTurnin then return false end

    -- (gather enough of an item - done also when it is used up again on
    -- what it was for: those objectives done)
    if s.itemNeed and s.type == "do" then
        if st == 2 then return true end
        local n = GetItemCount and ns.Try(GetItemCount, s.itemNeed.id, true) or 0
        if n >= s.itemNeed.n then return true end
        for _, w in ipairs(s.itemNeed.orObjectives or {}) do
            local _, done = Q.ObjectiveFor({ quest = s.quest, dungeon = s.dungeon, type = "do", text = w })
            if done then return true end
        end
        return false
    end
    if s.type == "do" then
        if st == 2 then return true end
        -- this objective is done, even if others of the quest are not
        if st == 1 then
            local _, done = Q.ObjectiveFor(s)
            if done then return true end
        end
        return false
    end
    return false
end
