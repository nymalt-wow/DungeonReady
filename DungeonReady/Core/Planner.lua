local _, ns = ...
local P = {}
ns.Planner = P
ns:RegisterModule(P)
P._tag = "planner"
local G, Q, T = ns.Geo, ns.Quests, ns.Travel

----------------------------------------------------------------------
-- Planner
--  1. where every step is done: a place in the world, or INSIDE the dungeon
--  2. its phase: BEFORE the run, IN the dungeon, AFTER (turn-ins)
--  3. what is locked by level (and everything that depends on it)
--  4. the route: all BEFORE steps of the chosen dungeons, sorted as a
--     trip (nearest next stop, travel time with your flight paths),
--     then each dungeon, then the turn-ins.
----------------------------------------------------------------------
local INSIDE = "inside"
local BEFORE, IN, AFTER = 0, 1, 2
P.BEFORE, P.IN, P.AFTER = BEFORE, IN, AFTER

local function Role(d, q)
    local plan = ns.GUIDE_PLAN[d.key]
    local r = plan and plan[q]
    if type(r) == "number" then return "p", r end
    return r
end
P.Role = Role

local function Npc(key) return key and ns.NPCS[key] end

-- quests that another quest of the dungeon needs first
function P.IsPreQuest(d, q)
    if not d._pre then
        d._pre = {}
        for _, st in ipairs(d.steps) do
            for _, pre in ipairs(ns.Quests.Prereqs(st.quest or 0) or {}) do d._pre[pre] = true end
        end
    end
    return d._pre[q] or Role(d, q) == "p"
end

local function Place(map, x, y, name)
    return { map = map, x = x, y = y, name = name }
end

-- continent of the dungeon entrance (to tell outdoor camps from instance spawns)
local function EntranceCont(d)
    if d._econt == nil then d._econt = (d.entrance and G.World(d.entrance.map, d.entrance.x, d.entrance.y)) or false end
    return d._econt
end

-- a place name from a step's text: "Go to: Search the Altar of Zul" is the
-- Altar of Zul (not "Go to"); "Pocket Litter (in a box)" is Pocket Litter
local function TextPlace(t)
    if not t then return end
    t = t:gsub("^Go to:%s*", ""):gsub("^Go to%s+", "")
        :gsub("^Search the ", ""):gsub("^Search ", ""):gsub("^Explore the ", ""):gsub("^Explore ", "")
        :gsub("^Find the ", ""):gsub("^Find ", "")
    local name = t:match("^[^:(]+")
    name = name and name:gsub("%s+$", "")
    if name and name ~= "" then return name end
end
P.TextPlace = TextPlace

local function StepPlace(s)
    local d = s.dungeon
    if s.indoor then return INSIDE end -- Wowhead: done inside the instance
    if s.map and s.x then
        local n = Npc(s.npcKey)
        return Place(s.map, s.x, s.y, s.where or (n and n.name) or TextPlace(s.text) or nil)
    end
    local n = Npc(s.npcKey)
    if n then
        if n.map and n.x then return Place(n.map, n.x, n.y, n.name) end
        local spot = not n.enemy and ns.Questie.NpcSpot(n.id)
        if spot then return Place(spot.map, spot.x, spot.y, n.name) end
        return INSIDE
    end
    local outdoorMobs = false
    for _, k in ipairs(s.targets or {}) do
        local t = Npc(k)
        if t and t.map and t.x then return Place(t.map, t.x, t.y, t.name) end
        if t and t.boss then return INSIDE end
        -- where do these mobs live? (Questie)
        local spot = t and ns.Questie.NpcSpot(t.id)
        if spot then
            local c = G.World(spot.map, spot.x, spot.y)
            if c and c == EntranceCont(d) then return Place(spot.map, spot.x, spot.y, t.name) end
        end
        if t and not t.boss then outdoorMobs = true end
    end
    if not s.quest or s.quest == 0 then return end
    -- a quest that another quest of this dungeon needs first is done out in
    -- the world (pre-quest chain), as are ordinary mobs that are no bosses
    if outdoorMobs or P.IsPreQuest(d, s.quest) then
        local areas = ns.Questie.ObjectiveAreas(s.quest)
        local a = areas and areas[1]
        if a and G.World(a.map, a.x, a.y) == EntranceCont(d) then return Place(a.map, a.x, a.y, "quest area") end
        return nil -- where the quest's other steps are
    end
    if s.type == "do" or s.type == "accept" then
        -- Questie: where are the mobs / objects of this quest?
        local areas = ns.Questie.ObjectiveAreas(s.quest)
        local a = areas and areas[1]
        if a then
            local c = G.World(a.map, a.x, a.y)
            if c and c == EntranceCont(d) then
                local name = s.targets and s.targets[1] and Npc(s.targets[1]) and Npc(s.targets[1]).name
                return Place(a.map, a.x, a.y, name or "quest area")
            end
            if c then return INSIDE end
        end
        if Role(d, s.quest) == "p" then return nil end -- pre-quest: where its other steps are
        if s.type == "do" then return "guess" end -- probably inside (checked in Analyse)
        return "item" -- quest started by an item: where the step before it is
    end
end

----------------------------------------------------------------------
-- Analysis of one dungeon: places, phases, dependencies (cached; the
-- places may change once Questie is ready)
----------------------------------------------------------------------
local function Analyse(d)
    if d._analysed then return end
    d._analysed = true
    local lastOfQuest, inside = {}, {}
    local gateOfQuest, openDos = {}, {}
    local prevStep
    -- (the hand-ins first: a quest can come before the quest it needs in
    -- the list - Return of the Ring before Grime-Encrusted Ring)
    d._turnin = {}
    for _, s in ipairs(d.steps) do
        if s.type == "turnin" and s.quest and ns.StepVisible(s) then d._turnin[s.quest] = s end
    end
    for _, s in ipairs(d.steps) do
      if not ns.StepVisible(s) then
        -- the other faction's / class's step: never part of this character's plan
        s.deps, s.inside, s.place, s.phase = {}, false, nil, BEFORE
      else
        local place = StepPlace(s)
        local q = s.quest or 0
        local last = lastOfQuest[q]
        if place == "item" then
            -- started by an item: right after the step written before it
            if prevStep and prevStep.inside then place = INSIDE
            else place = prevStep and prevStep.place or nil end
        elseif place == "guess" then
            -- an objective without a place: inside the dungeon, unless the
            -- quest is a follow-up given after the run (then: in town)
            if last and last.phase == AFTER and not last.inside then place = last.place
            else place = INSIDE end
        end
        -- coordinates written in the text: "(54.1, 49.4)", same zone as the quest's last step
        if place ~= INSIDE and s.text and not (s.map and s.x) then
            local x, y = s.text:match("%((%d+%.?%d*), (%d+%.?%d*)%)")
            local zone = (last and last.place and last.place.map) or (place and place.map)
            if x and zone then place = Place(zone, tonumber(x), tonumber(y), place and place.name) end
        end
        if place == INSIDE then
            s.inside, s.place = true, nil
        else
            s.inside = false
            s.place = place or (lastOfQuest[q] and not lastOfQuest[q].inside and lastOfQuest[q].place) or nil
        end
        -- dependencies
        -- (objectives of one quest inside a dungeon are done side by side:
        -- each waits only for the step before them, and the step after them
        -- waits for all of them)
        s.deps = {}
        -- (or out in the world, where any order goes: the nearest first)
        if (s.inside or s.anyOrder) and s.type == "do" and not s.last then
            local gate = gateOfQuest[q]
            if gate then table.insert(s.deps, gate) end
            openDos[q] = openDos[q] or {}
            table.insert(openDos[q], s)
        elseif openDos[q] then
            for _, o in ipairs(openDos[q]) do table.insert(s.deps, o) end
            openDos[q] = nil
        elseif lastOfQuest[q] then table.insert(s.deps, lastOfQuest[q]) end
        -- an extra (a quest chain) goes step by step, in the order written
        if d.extra and prevStep and prevStep ~= lastOfQuest[q] then table.insert(s.deps, prevStep) end
        if not ((s.inside or s.anyOrder) and s.type == "do" and not s.last) then gateOfQuest[q] = s end
        if s.type == "accept" then
            for _, pre in ipairs(Q.Prereqs(q)) do
                local turn = d._turnin and d._turnin[pre]
                if turn then table.insert(s.deps, turn) end
            end
        end
        -- phase
        local phase = BEFORE
        if s.inside then phase = IN
        else
            for _, dep in ipairs(s.deps) do
                if dep.phase and dep.phase >= IN then phase = AFTER end
            end
            if inside[q] then phase = AFTER end
        end
        s.phase = phase
        if s.inside then inside[q] = true end
        lastOfQuest[q] = s
        if s.type == "turnin" then d._turnin = d._turnin or {}; d._turnin[q] = s end
        prevStep = s
      end
    end
    -- a step with no known place: where the next step of its quest is
    local nextPlace = {}
    for i = #d.steps, 1, -1 do
        local s = d.steps[i]
        local q = s.quest or 0
        if not s.inside then
            if not s.place then s.place = nextPlace[q] end
            if s.place then nextPlace[q] = s.place end
        end
    end
    -- main quests: something to do inside
    d.mainQuests = {}
    for q in pairs(inside) do if q > 0 then d.mainQuests[q] = true end end
    -- follow-ups of a dungeon quest (back in town: an upgraded reward, the
    -- next voucher) are part of the dungeon too: it is not done before them
    -- Only quick ones: nothing to kill or collect, and in the same town
    -- where the quest before it was handed in.
    d.followQuests = {}
    if not d.extra then
        local maps, hasDo = {}, {}
        for _, s in ipairs(d.steps) do
            local q = s.quest
            if q and q > 0 and ns.StepVisible(s) then
                if s.type == "do" or s.inside or not s.map then hasDo[q] = true end
                maps[q] = maps[q] or {}
                maps[q][s.type] = s.map
            end
        end
        local function Quick(q, pre)
            if hasDo[q] or not maps[q] or not maps[pre] then return false end
            local town = maps[pre].turnin
            return town ~= nil and maps[q].accept == town and (maps[q].turnin or town) == town
        end
        local changed = true
        while changed do
            changed = false
            for _, s in ipairs(d.steps) do
                local q = s.quest
                if q and q > 0 and not d.mainQuests[q] and ns.StepVisible(s) then
                    for _, pre in ipairs(Q.Prereqs(q)) do
                        if d.mainQuests[pre] and Quick(q, pre) then
                            d.mainQuests[q] = true
                            d.followQuests[q] = true
                            changed = true
                            break
                        end
                    end
                end
            end
        end
    end
    -- an extra has no inside: every quest of the chain counts
    if d.extra then
        for _, s in ipairs(d.steps) do
            if s.quest and s.quest > 0 and ns.StepVisible(s) then d.mainQuests[s.quest] = true end
        end
    end
end

function P.ResetAnalysis()
    for _, d in pairs(ns.dungeons) do d._analysed = nil; d._turnin = nil; d._econt = nil; d._pre = nil end
end

----------------------------------------------------------------------
-- Which steps count for this character right now
----------------------------------------------------------------------
local function Optional(s)
    local r = Role(s.dungeon, s.quest)
    if r == "o" and (ns.db.includeOptional or ns.cdb.includeQuest[s.quest]) then return false end -- included by you
    return r == "i" or r == "o" or s.optional or s.onlyIfStarted
end

local function Excluded(s)
    return Role(s.dungeon, s.quest) == "x"
end

-- a quest whose pre-quest is done inside another dungeon: locked until you
-- have run that one, unless it is planned in the same trip
local function RunLock(q, d)
    local other = ns.QUEST_NEEDS_RUN and ns.QUEST_NEEDS_RUN[q]
    if not other or other == d.key or not ns.dungeons[other] or Q.State(q, d) ~= 0 then return end
    for _, pre in ipairs(Q.Prereqs(q)) do
        if not Q.IsCompleted(pre) then
            if ns.cdb.selected[other] then return end
            return { run = ns.dungeons[other] }
        end
    end
end
P.RunLock = RunLock

-- a quest well above your level (more than EARLY levels): picked up only
-- on the way, the rest waits till then. So do the quests of a dungeon you
-- are not near the level of yet (BRD at 49). A hand-in of a quest that is
-- complete never waits.
local EARLY = 3
P.EARLY = EARLY
-- elites out in the world: they wait till the quest's own level
ns.ELITE_WORLD = ns.ELITE_WORLD or {}
for _, q in ipairs({ 4262, 3906, 4182 }) do ns.ELITE_WORLD[q] = true end
-- "I have help": do this quest and the rest of its chain now, not at its
-- level (Overview, a quest that opens at a higher level). Only the level the
-- game asks for still counts.
function P.WithHelp(q, d, on)
    ns.cdb.withHelp = ns.cdb.withHelp or {}
    local set = { [q] = true }
    local grew = true
    while grew do
        grew = false
        for _, s in ipairs(d.steps) do
            local x = s.quest
            if x and not set[x] then
                for _, pre in ipairs(Q.Prereqs(x) or {}) do
                    if set[pre] then set[x] = true grew = true break end
                end
            end
        end
    end
    for x in pairs(set) do ns.cdb.withHelp[x] = on and true or nil end
    return set
end

-- on the run of that dungeon now (inside it, or going in now)
function P.InRunOf(key)
    local d = ns.dungeons[key]
    if not d then return false end
    if P.CurrentInstance and P.CurrentInstance() == d then return true end
    return ns.cdb.runNow == key
end

function P.EarlyLock(q, d, level)
    if P.CurrentInstance and P.CurrentInstance() == d then return end
    local st = Q.State(q, d)
    if st == 2 then return end
    local at, outside
    local ql = Q.QuestLevel(q)
    -- (an elite out in the world - Overmaster Pyron: not before its level,
    -- and with a group)
    local margin = (ns.ELITE_WORLD and ns.ELITE_WORLD[q]) and 0 or EARLY
    -- (a quest picked up inside the dungeon - a drop, Essence of Eranikus:
    -- you get it on the run, with the group)
    local startsInside = false
    for _, s in ipairs(d.steps) do
        if s.quest == q and s.type == "accept" then startsInside = s.inside and true or false break end
    end
    -- (only takes and hand-ins - In Eranikus' Own Words: a talk, no fight -
    -- waits for nothing but the level the game asks)
    local fights = false
    for _, s in ipairs(d.steps) do
        -- (a stop to buy something, or using an item at a place: no fight)
        -- (and a fight inside the dungeon is the group's: the dungeon is made
        -- for its level range - The Fate of the Kingdom, a level 59 quest
        -- you may take at 50: not held to 56, Bartur)
        if s.quest == q and s.type == "do" and not s.noFight and not s.buyOpt and not s.inside then fights = true break end
    end
    local need = Q.RequiredLevel and Q.RequiredLevel(q)
    -- (you said you have help for it - Overview: only the level the game asks)
    if ns.cdb.withHelp and ns.cdb.withHelp[q] then fights = false end
    if not fights then
        if need and need > level then at = need end
    elseif ql and ql > level + margin and not startsInside then
        at = ql - margin
        for _, s in ipairs(d.steps) do
            if s.quest == q and s.type == "do" and not s.inside then outside = true break end
        end
    end
    if d.minLevel and not d.extra and d.mainQuests and d.mainQuests[q] and level < d.minLevel - 1 then
        at, outside = math.max(at or 0, d.minLevel - 1), true
    end
    if not at then return end
    -- (in your log, with nothing to do out in the world: inside, the
    -- group helps)
    if st == 1 and not outside then return end
    -- (picked up on the way only when you can: what comes before it done -
    -- not The True Masters before Dragonkin Menace is handed in)
    local can = st == 0
    if can then
        for _, pre in ipairs(Q.Prereqs(q) or {}) do
            if not Q.IsCompleted(pre) then can = false break end
        end
    end
    if can then
        for _, s in ipairs(d.steps) do
            if s.quest == q and s.type == "accept" then
                for _, dep in ipairs(s.deps or {}) do
                    if dep.quest ~= q and not Q.StepDone(dep) then can = false break end
                end
            end
        end
    end
    return { early = at, accept = can }
end

-- Start gates: a chain whose later part needs a level (Scholomance 55
-- after Clear the Way and the towers). Start it at that level - or just
-- before, when the XP of the quests before it gets you there, so you ding
-- before the hand-in. (Bartur: start the whole line at 55, or right before.)
ns.START_GATE = ns.START_GATE or {}
-- XP a quest gives: learned at the hand-in (ns.db.questXP), else this
ns.QUEST_XP = ns.QUEST_XP or {}
function P.QuestXP(q)
    local learned = ns.db and ns.db.questXP and ns.db.questXP[q]
    return learned or ns.QUEST_XP[q] or 0
end
function P.GateOpen(g, level)
    if level >= g.level then return true end
    if level < g.level - 1 then return false end
    local left = (UnitXPMax and UnitXPMax("player") or 0) - (UnitXP and UnitXP("player") or 0)
    if left <= 0 then return false end
    local gets = 0
    for _, q in ipairs(g.chain or {}) do
        if not Q.IsCompleted(q) then gets = gets + P.QuestXP(q) end
    end
    return gets >= left, gets, left
end

-- locked quests: { [quest] = requiredLevel or { run = dungeon } or
-- { early = level, accept = picked up on the way } }
-- (with the quests that need them)
local function LockedQuests(d, level)
    local locked = {}
    for _, s in ipairs(d.steps) do
        if ns.StepVisible(s) and s.quest and s.quest > 0 and s.type == "accept" and not locked[s.quest] then
            local req = Q.RequiredLevel(s.quest)
            local gate = ns.START_GATE[s.quest]
            if gate and Q.State(s.quest, d) == 0 and not P.GateOpen(gate, level) then req = math.max(req or 0, gate.level) end
            if req and req > level and Q.State(s.quest, d) == 0 then locked[s.quest] = req
            else locked[s.quest] = RunLock(s.quest, d) or P.EarlyLock(s.quest, d, level) end
        end
    end
    -- everything that depends on a locked quest is locked too
    local changed = true
    while changed do
        changed = false
        for _, s in ipairs(d.steps) do
            if not locked[s.quest] and ns.StepVisible(s) then
                for _, dep in ipairs(s.deps or {}) do
                    if dep.quest ~= s.quest and locked[dep.quest] and Q.State(s.quest, d) == 0 then
                        local l = locked[dep.quest]
                        -- (after an early quest: not even picked up yet)
                        if type(l) == "table" and l.early then l = { early = l.early } end
                        locked[s.quest] = l
                        changed = true
                        break
                    end
                end
            end
        end
    end
    return locked
end

-- A quest you skipped - or an optional one you are not doing - takes the
-- quests that need it along, unless those are already in your log or done.
local dropMemo = {}
function P.ResetDropped() dropMemo = {} end
local function NotDoing(q, d)
    if ns.cdb.skipQuest[q] then return true end
    local r = Role(d, q)
    return (r == "o" or r == "i") and not (ns.db.includeOptional or ns.cdb.includeQuest[q]) and Q.State(q, d) == 0
end
local function Dropped(q, d, depth)
    if not q or q == 0 then return false end
    local m = dropMemo[q]
    if m ~= nil then return m end
    depth = depth or 0
    if depth > 12 then return false end
    dropMemo[q] = false -- (a loop in the data counts as not dropped)
    local r = ns.cdb.skipQuest[q] and true or false
    if not r and Q.State(q, d) == 0 then
        for _, pre in ipairs(Q.Prereqs(q)) do
            if not Q.IsCompleted(pre) and (NotDoing(pre, d) or Dropped(pre, d, depth + 1)) then r = true break end
        end
    end
    dropMemo[q] = r
    return r
end
P.Dropped = Dropped

----------------------------------------------------------------------
-- Dungeons with more than one way in (ns.WINGS): what the run is for,
-- and the side you are on
----------------------------------------------------------------------
function P.Goal(d)
    local w = d and ns.WINGS and ns.WINGS[d.key]
    if not w then return end
    local g = ns.cdb.runGoal and ns.cdb.runGoal[d.key]
    return w.goals[g] and g or w.goalDefault, w
end
-- quests left out for this goal ("fastest to Princess": all that has a
-- part on the orange side)
local function GoalSkip(s)
    local d = s.dungeon
    local g, w = P.Goal(d)
    local skip = g and w.goals[g].skip
    if not skip then return false end
    d._skipSet = d._skipSet or {}
    local set = d._skipSet[g]
    if not set then
        set = {}
        for _, o in ipairs(d.steps) do
            if o.quest and (o.cave == skip or o.wing == skip) then set[o.quest] = true end
        end
        -- (and what comes after those: the Scepter after the Legends)
        local more = true
        while more do
            more = false
            for _, o in ipairs(d.steps) do
                if o.quest and not set[o.quest] then
                    for _, pre in ipairs(Q.Prereqs(o.quest)) do
                        if set[pre] and not Q.IsCompleted(pre) then set[o.quest] = true; more = true break end
                    end
                end
            end
        end
        d._skipSet[g] = set
    end
    return set[s.quest] or false
end
P.GoalSkip = GoalSkip

-- the side inside, by the subzone (or what you said with the button)
function P.CurrentWing(d)
    local w = d and ns.WINGS and ns.WINGS[d.key]
    if not w or P.CurrentInstance() ~= d then return end
    local rw = ns.cdb.runWing and ns.cdb.runWing[d.key]
    local sub = ((GetSubZoneText and GetSubZoneText()) or "") .. " " .. ((GetMinimapZoneText and GetMinimapZoneText()) or "")
    sub = sub:lower()
    local found
    for k, side in pairs(w.subzones) do if sub:find(k, 1, true) then found = side break end end
    -- (the button: holds until the subzone changes from where you pressed it)
    if rw and rw.manual then
        if found == rw.manualAt or not found then return rw.manual end
        rw.manual, rw.manualAt = nil, nil
    end
    return found
end

-- the order of the sides inside: the one you came in by (or the goal's
-- first) first; the other before or after the falls, as you chose
function P.WingOrder(d)
    local g, w = P.Goal(d)
    if not w then return end
    local rw = ns.cdb.runWing and ns.cdb.runWing[d.key] or {}
    local first = rw.entered or w.goals[g].first
    local second = first == "orange" and "purple" or "orange"
    if rw.back == "later" then return { [first] = 1, falls = 2, [second] = 3 } end
    return { [first] = 1, [second] = 2, falls = 3 }
end

-- a step on the other side, which you said waits for the next run
function P.WingLater(n)
    local rw = n.wing and ns.cdb.runWing and ns.cdb.runWing[n.dungeon.key]
    if not (rw and rw.back == "later" and rw.entered) then return false end
    local other = rw.entered == "orange" and "purple" or "orange"
    return n.wing == other
end

-- the level at which a quest turns grey (little XP): the classic rule
function P.GreyAt(q)
    local lv = ns.QUEST_LEVELS and ns.QUEST_LEVELS[q]
    local ql = type(lv) == "table" and lv[1] or lv
    if not ql then return end
    for L = 1, 70 do
        local diff = L <= 5 and 5 or (L <= 39 and (math.floor(L / 10) + 5)) or (L <= 59 and (math.floor(L / 5) + 1)) or 9
        if ql <= L - diff then return L end
    end
end

-- quests of dungeons you have not chosen (or that are done) that are
-- complete in your log: their hand-ins are planned anyway
P.loose = {}
P.nearLoose = {} -- quests of those dungeons to finish while you are there
local NEAR_LOOSE = 1500 -- yards
local function Active(s, locked)
    if not ns.StepVisible(s) or Excluded(s) then return false end
    if P.loose[s.dungeon] and not ns.cdb.selected[s.dungeon.key] then
        -- (not one inside the dungeon: you did not choose to run it - Into the
        -- Depths at the altar in the Sunken Temple sent you in)
        if s.type == "turnin" and not s.inside and not s.cave and Q.State(s.quest, s.dungeon) == 2 then return true end
        -- (a quest of it in your log with its work right here: finish it
        -- while here - Chillwind Horns at Everlook, after Felnok)
        if P.nearLoose[s.quest] and not s.inside and not s.cave then
            if s.type == "accept" then return Q.State(s.quest, s.dungeon) == 0 end
            return Q.State(s.quest, s.dungeon) >= 1
        end
        return false
    end
    if GoalSkip(s) then return false end
    -- (left for later, your choice: "on to Moonglade")
    if ns.cdb.later and ns.cdb.later[s.quest] then return false end
    if Dropped(s.quest, s.dungeon) then return false end
    -- (a hand-in of a quest in your log that is not complete, with nothing
    -- left in the plan that would complete it: it cannot be handed in -
    -- The God Hakkar before the egg is filled. Not planned.)
    if s.type == "turnin" and s.quest and s.quest > 0 and s.dungeon and Q.State(s.quest, s.dungeon) == 1 then
        local open = false
        for _, o in ipairs(s.dungeon.steps) do
            if o.quest == s.quest and o.type ~= "accept" and o.type ~= "turnin" and ns.StepVisible(o) and not Q.StepDone(o) then open = true break end
        end
        if not open then s._incomplete = true return false end
    end
    s._incomplete = nil
    local l = locked[s.quest]
    if l then
        -- (early: picked up on the way - see P.EarlyOnTheWay)
        if type(l) == "table" and l.early and l.accept and s.type == "accept" and not s.inside then s._earlyAccept = l.early
        else return false end
    else
        s._earlyAccept = nil
    end
    if Optional(s) and Q.State(s.quest, s.dungeon) == 0 and ns.cdb.manual[s.uid] == nil then return false end
    return true
end

-- why a step is (not) in the plan - for /dr why <quest>
function P.WhyStep(s)
    local d = s.dungeon
    local locked = LockedQuests(d, UnitLevel("player") or 1)
    local at
    for i, n in ipairs(P.route or {}) do if n == s or n.uid == s.uid then at = i break end end
    return {
        visible = ns.StepVisible(s) and true or false, excluded = Excluded(s), dropped = Dropped(s.quest, d),
        locked = locked[s.quest] and tostring(locked[s.quest]) or nil, optional = Optional(s) and true or false,
        goalSkip = GoalSkip(s), done = Q.StepDone(s), state = Q.State(s.quest, d), route = at,
    }
end

----------------------------------------------------------------------
-- Picker summary of a dungeon
--  status: "done" | "ready" | "almost" | "later" | "high"
----------------------------------------------------------------------
function P.Assess(d)
    P.ResetDropped()
    Analyse(d)
    local level = UnitLevel("player") or 1
    local locked = LockedQuests(d, level)
    local quests, seen = {}, {}
    for _, s in ipairs(d.steps) do
        local q = s.quest
        if q and q > 0 and not seen[q] and ns.StepVisible(s) and not Excluded(s) and not Optional(s) then
            seen[q] = true
            quests[#quests + 1] = q
        end
    end
    local a = { main = 0, mainDone = 0, pre = 0, open = 0, locks = {}, steps = 0, tough = {} }
    -- very hard quests (left out unless you include them)
    local toughSeen = {}
    for _, s in ipairs(d.steps) do
        local q = s.quest
        local note = q and ns.QUEST_NOTES and ns.QUEST_NOTES[q]
        if note and note.tough and not toughSeen[q] and s.type == "accept" and ns.StepVisible(s)
            and not Excluded(s) and Q.State(q, d) < 3 then
            toughSeen[q] = true
            a.tough[#a.tough + 1] = { quest = q, title = ns.QuestTitle(q, d), included = not Optional(s) }
        end
    end
    for _, q in ipairs(quests) do
        local isMain = d.mainQuests[q]
        local st = Q.State(q, d)
        -- a follow-up you are too low for yet does not hold the dungeon back
        if d.followQuests[q] and locked[q] and st == 0 then isMain = nil end
        if isMain then
            a.main = a.main + 1
            if st == 3 then a.mainDone = a.mainDone + 1 end
        elseif not d.followQuests[q] then
            a.pre = a.pre + 1
        end
        if locked[q] and isMain then
            local l = locked[q]
            a.locks[#a.locks + 1] = { quest = q, title = ns.QuestTitle(q, d),
                level = type(l) == "number" and l or (type(l) == "table" and l.early) or nil,
                early = type(l) == "table" and l.early and true or nil, run = type(l) == "table" and l.run or nil }
        end
    end
    table.sort(a.locks, function(x, y) return (x.level or 999) < (y.level or 999) end)
    -- (a quest of it in your log not handed in yet - a side quest too,
    -- Shadowshard Fragments: the dungeon is not done before that)
    a.handIns = 0
    for _, s in ipairs(d.steps) do
        if Active(s, locked) and not Q.StepDone(s) then
            a.steps = a.steps + 1
            if s.type == "turnin" and Q.State(s.quest, d) >= 1 then a.handIns = a.handIns + 1 end
        end
    end
    a.available = a.main - a.mainDone - #a.locks

    local minL, maxL = d.minLevel or 1, d.maxLevel or 60
    if a.main > 0 and a.mainDone == a.main and a.handIns == 0 then a.status = "done"
    elseif a.main > 0 and a.mainDone == a.main then a.status = "ready" -- (only hand-ins left)
    elseif level > maxL + 2 then a.status = "high"
    elseif level < minL - (ns.db.levelsAbove or 3) or (a.available <= 0 and #a.locks > 0) then a.status = "later"
    elseif #a.locks > 0 or level < minL then a.status = "almost"
    else a.status = "ready" end
    a.locked = locked
    return a
end

----------------------------------------------------------------------
-- Instance detection
----------------------------------------------------------------------
local function Norm(s) return s and s:lower():gsub("^the ", ""):gsub("[%p%s]", "") end
-- where a step comes inside a dungeon (low first): see the route above.
-- Boss order per dungeon: ns.BOSS_ORDER (the last one is the end boss).
local RankBase
function P.InsideRank(n)
    local base = RankBase(n)
    return base + P.InsideRank0(n)
end
-- (a side inside: all of the first side, then the next)
RankBase = function(n)
    if not n.wing then return 0 end
    local order = P.WingOrder(n.dungeon)
    return order and (order[n.wing] or 0) * 20 or 0
end
function P.InsideRank0(n)
    if n.afterBoss then return n.afterBoss == "last" and 110 or 100 end -- found after the end boss (a vault in the last room)
    if n.type == "accept" or n.type == "talk" then return 0 end
    if n.type == "turnin" then return 0 end -- ready only once its kill is done: right after it
    local text = n.text or ""
    local counted = text:match("^%a[%a ]- %d+ ") or text:match("%d+ x ")
    local order = ns.BOSS_ORDER and n.dungeon and ns.BOSS_ORDER[n.dungeon.key]
    if order then
        for i, key in ipairs(order) do
            for _, t in ipairs(n.targets or {}) do
                if t == key then return 2 + i end
            end
            -- "Kill Herod" with no target in the data: by the name
            local boss = ns.NPCS[key]
            if boss and boss.name and text:find(boss.name, 1, true) then return 2 + i end
        end
    end
    if counted or not n.targets or #n.targets > 2 then return 1 end -- along the way (a group of mobs, a count)
    return 2 + (order and #order or 0) - 0.5 -- a boss we have no order for: before the known end boss
end

-- an extra (quest chain) you have not chosen: its next step, when you can
-- do it now (level, faction), and you have not said "not now" to it
function P.ExtraNext(d)
    if not d.extra or ns.cdb.selected[d.key] or ns.cdb.ignored[d.key] then return end
    if (UnitLevel("player") or 1) < (d.minLevel or 1) then return end
    P.Assess(d) -- places and order
    for _, s in ipairs(d.steps) do
        if ns.StepVisible(s) and not Q.StepDone(s) then
            if ns.cdb.extraSnooze and ns.cdb.extraSnooze[s.uid] then return end
            return s
        end
    end
end

-- A boss you must not kill yet: a step of his (a drop) needs something
-- else in the dungeon first, and that is not done. Kill him too early and
-- the drop is gone for this run (Archaedas and the Power Source).
--   returns { { boss = step, name = "Archaedas", npc = id, missing = { steps } } }
function P.BossLocks(d)
    local out = {}
    if not d then return out end
    for _, s in ipairs(d.steps) do
        if s.inside and s.type == "do" and s.targets and #s.targets <= 2 and ns.StepVisible(s) and not Q.StepDone(s) then
            -- what it waits for, all the way back, that is not done yet
            local missing, seen = {}, {}
            local function Walk(x)
                for _, dep in ipairs(x.deps or {}) do
                    if not seen[dep] then
                        seen[dep] = true
                        if not P.EntryDone(dep) and not Q.StepDone(dep) then
                            if dep.inside then table.insert(missing, dep) end
                            Walk(dep)
                        end
                    end
                end
            end
            Walk(s)
            if #missing > 0 then
                local npc = ns.NPCS[s.targets[1]]
                table.sort(missing, function(a, b) return (a.index or 0) < (b.index or 0) end)
                out[#out + 1] = { boss = s, name = npc and npc.name or "the boss", npc = npc and npc.id, missing = missing }
            end
        end
    end
    return out
end

-- the game's instance ids (8th value of GetInstanceInfo) and other names the
-- game may give a dungeon (the Temple of Atal'Hakkar is "Sunken Temple")
local INSTANCE_IDS = {
    [389] = "RFC", [43] = "WC", [36] = "DM", [33] = "SFK", [34] = "STOCKS", [48] = "BFD",
    [189] = "SM", [90] = "GNOMER", [47] = "RFK", [129] = "RFD", [70] = "ULDA", [209] = "ZF",
    [349] = "MARA", [109] = "ST", [230] = "BRD", [429] = "DIREMAUL", [289] = "SCHOLO", [329] = "STRAT",
}
local INSTANCE_NAMES = {
    ST = { "Sunken Temple", "Temple of Atal'Hakkar" },
    STOCKS = { "Stormwind Stockade" },
}
function P.CurrentInstance()
    local inInst, kind = IsInInstance()
    if not inInst or (kind ~= "party" and kind ~= "raid") then return end
    local name, _, _, _, _, _, _, instID = GetInstanceInfo()
    local key = instID and INSTANCE_IDS[instID]
    if key and ns.dungeons[key] then return ns.dungeons[key] end
    local n = Norm(name)
    local function Match(dn) return dn == n or (n and dn and (n:find(dn, 1, true) or dn:find(n, 1, true))) end
    for k, d in pairs(ns.dungeons) do
        if Match(Norm(d.name)) then return d end
        for _, a in ipairs(INSTANCE_NAMES[k] or {}) do if Match(Norm(a)) then return d end end
    end
    -- one we do not know by this name: keep it, to add it
    if name and name ~= "" then
        ns.db.unknownInstances = ns.db.unknownInstances or {}
        ns.db.unknownInstances[name] = instID or true
    end
end

----------------------------------------------------------------------
-- Route
----------------------------------------------------------------------
P.route = {}

function P.Selected()
    local list = {}
    for _, key in ipairs(ns.dungeonOrder) do
        if ns.cdb.selected[key] then list[#list + 1] = ns.dungeons[key] end
    end
    table.sort(list, function(a, b) return (a.minLevel or 0) < (b.minLevel or 0) end)
    return list
end

-- One trip over every open step of the chosen dungeons:
--  * a step waits for the steps it depends on;
--  * "enter dungeon" waits for every outside step that comes before the
--    dungeon part of its quests (all pick-ups and pre-quests);
--  * entering a dungeon does all its inside steps that are ready at once;
--  * otherwise the next stop is the closest one (travel time estimate
--    with your flight paths).
local function BuildRoute(dungeons, level)
    P.ResetDropped()
    local warnings, canon, nodes = {}, {}, {}
    local doneBefore = 0 -- steps already done (they are not in the route)
    local enters = {}
    for _, d in ipairs(dungeons) do
        Analyse(d)
        local locked = LockedQuests(d, level)
        local warned = {}
        for _, s in ipairs(d.steps) do
            if ns.StepVisible(s) and locked[s.quest] and not warned[s.quest] and s.type == "accept"
                and not Excluded(s) and not Optional(s) and not Dropped(s.quest, d) then
                warned[s.quest] = true
                local l = locked[s.quest]
                warnings[#warnings + 1] = { dungeon = d, quest = s.quest,
                    level = type(l) == "number" and l or (type(l) == "table" and l.early) or nil,
                    early = type(l) == "table" and l.early and true or nil, run = type(l) == "table" and l.run or nil }
            end
        end
        -- pre-quests that open at a level you do not have yet (needs level
        -- 50, or well above you): the run waits for them - going in now
        -- leaves a hole. "Run it now" (ns.cdb.runNow) goes in anyway.
        d._waitLevel, d._waitCount = nil, 0
        if not d.extra and ns.cdb.runNow ~= d.key and P.CurrentInstance() ~= d then
            local seenQ = {}
            for _, s in ipairs(d.steps) do
                local l = s.quest and locked[s.quest]
                local at = (type(l) == "number" and l) or (type(l) == "table" and l.early) or nil
                if at and s.type == "accept" and not s.inside and not seenQ[s.quest] and ns.StepVisible(s)
                    and d.mainQuests and d.mainQuests[s.quest] and not Excluded(s) and not Optional(s) and not Dropped(s.quest, d) then
                    -- (only quests with something to do in there)
                    local inside = false
                    for _, o in ipairs(d.steps) do if o.quest == s.quest and o.inside then inside = true break end end
                    if inside then
                        seenQ[s.quest] = true
                        d._waitCount = d._waitCount + 1
                        if not d._waitLevel or at < d._waitLevel then d._waitLevel = at end
                    end
                end
            end
            if d._waitCount == 0 then d._waitLevel = nil end
            -- (wait only when it is worth it: the level is close (1 more),
            -- or a big part of the run waits (a third or more). Else go in
            -- now, and what waits is a second run later - BRD with 14 ready
            -- and 2 at 57, Bartur. "Wait" in the ask keeps one run.)
            d._laterLevel, d._laterCount, d._readyCount = nil, 0, 0
            if d._waitLevel then
                local ready, seenR = 0, {}
                for _, s in ipairs(d.steps) do
                    local q = s.quest
                    if q and s.inside and not seenR[q] and not locked[q] and d.mainQuests and d.mainQuests[q]
                        and ns.StepVisible(s) and not Q.IsCompleted(q) and not Excluded(s) and not Optional(s) and not Dropped(q, d) then
                        seenR[q] = true
                        ready = ready + 1
                    end
                end
                d._readyCount = ready
                local close = d._waitLevel - level <= 1
                local big = d._waitCount * 3 >= ready + d._waitCount
                local keep = ns.cdb.runWait and ns.cdb.runWait[d.key] == d._waitLevel
                if ready > 0 and not close and not big and not keep then
                    d._laterLevel, d._laterCount = d._waitLevel, d._waitCount
                    d._waitLevel, d._waitCount = nil, 0
                end
            end
        end
        local nth, heldBack = {}, {}
        for _, s in ipairs(d.steps) do
            -- (while the run waits for a level: nothing inside, and nothing
            -- that comes after it - not The Bearer of Bad News to Magni
            -- before Kharan in the prison gave it)
            local held = false
            if d._waitLevel and (s.inside or s.phase == AFTER) then
                held = s.inside
                for _, dep in ipairs(s.deps or {}) do
                    if heldBack[dep] or (dep.inside and not Q.StepDone(dep)) then held = true break end
                end
                if held then heldBack[s] = true end
            end
            -- a step of another dungeon's run (the Onyxia chain's Marshal
            -- Windsor, in a cell in Blackrock Depths): only on that run -
            -- and what needs it waits too (Abandoned Hope back to Maxwell)
            if not held and not Q.StepDone(s) then
                if s.runOf and not P.InRunOf(s.runOf) then held = true end
                if not held then
                    for _, dep in ipairs(s.deps or {}) do
                        if heldBack[dep] then held = true break end
                    end
                end
                if held then heldBack[s] = true end
            end
            if Active(s, locked) and not held then
                -- the same quest step in two chosen dungeons: keep the first
                -- (a quest can have several objectives: count them)
                local base = s.type .. ":" .. (s.quest or 0) .. ":"
                nth[base] = (nth[base] or 0) + 1
                local key = base .. (s.quest == 0 and s.uid or "") .. (nth[base] > 1 and nth[base] or "")
                if canon[key] then
                    canon[s] = canon[key]
                else
                    canon[key], canon[s] = s, s
                    if not Q.StepDone(s) then nodes[#nodes + 1] = s else doneBefore = doneBefore + 1 end
                end
            end
        end
    end
    local inSet = {}
    for _, s in ipairs(nodes) do inSet[s] = true end
    -- pre-quests done in another chosen dungeon: wait for their turn-in there
    for _, s in ipairs(nodes) do
        if s.type == "accept" and ns.QUEST_NEEDS_RUN and ns.QUEST_NEEDS_RUN[s.quest] then
            for _, pre in ipairs(Q.Prereqs(s.quest)) do
                local t = canon["turnin:" .. pre .. ":"]
                if t and t ~= s then table.insert(s.deps, t) end
            end
        end
    end

    -- enter nodes and their requirements
    for _, d in ipairs(dungeons) do
        local firstInside = {}
        for _, s in ipairs(d.steps) do
            if s.inside and inSet[s] and not firstInside[s.quest] then firstInside[s.quest] = s end
        end
        if next(firstInside) then
            local de = ns.Entrance(d)
            local en = { type = "enter", dungeon = d, uid = d.key .. ":enter", deps = {}, run = 1,
                place = de and Place(de.map, de.x, de.y, d.name .. " entrance") }
            if en.place then en.place.cave = de.cave end -- the portal is under ground
            for _, s in ipairs(d.steps) do
                local fi = firstInside[s.quest]
                if fi and not s.inside and s.phase == BEFORE and s.index < fi.index and inSet[canon[s]] then
                    table.insert(en.deps, canon[s])
                end
            end
            enters[d] = en
            nodes[#nodes + 1] = en
            inSet[en] = true
        end
    end

    local flights = T.KnownFlights()
    for _, n in ipairs(nodes) do
        n._pos = n.place and G.Pos(n.place) or nil
        T.AttachNearestFlight(n._pos, flights)
    end
    -- errands right by the entrance (a camp, a cave next to the portal) come
    -- last: do the rest of the trip first, then those, then go in - so you
    -- do not have to come back to the hard part twice
    local NEAR = 350 -- yards from the entrance
    local function DependsOn(a, b, seen)
        -- does node a (directly or through others) wait for node b?
        seen = seen or {}
        if seen[a] then return false end
        seen[a] = true
        for _, dep in ipairs(a.deps or {}) do
            local c = canon[dep] or dep
            if c == b or (inSet[c] and DependsOn(c, b, seen)) then return true end
        end
        return false
    end
    for _, n in ipairs(nodes) do n._extra = {}; n._near = nil end
    for d, en in pairs(enters) do
        local ep = en._pos
        if ep then
            local near, far = {}, {}
            for _, n in ipairs(nodes) do
                if n.dungeon == d and n.type ~= "enter" and not n.inside and n.phase == BEFORE and n._pos then
                    if G.Dist(n._pos, ep) <= NEAR then near[#near + 1] = n; n._near = d else far[#far + 1] = n end
                end
            end
            -- the errands out in the world that do not wait for anything by
            -- the entrance: those first
            local free = {}
            for _, f in ipairs(far) do
                local waits = false
                for _, n in ipairs(near) do
                    if DependsOn(f, n) then waits = true break end
                end
                if not waits then free[#free + 1] = f end
            end
            -- (not the hand-in of a quest done in the caves of a dungeon with
            -- more than one way in: that waits until after the run)
            local caveQ = {}
            if ns.WINGS and ns.WINGS[d.key] then
                for _, st in ipairs(d.steps) do if st.cave and st.quest then caveQ[st.quest] = true end end
            end
            for _, n in ipairs(near) do
                for _, f in ipairs(free) do
                    if not caveQ[f.quest] then table.insert(n._extra, f) end
                end
            end
        end
    end
    -- the caves outside a dungeon with more than one way in: done last,
    -- right before you go in - after every other errand for it that does
    -- not need them
    for d in pairs(enters) do
        if ns.WINGS and ns.WINGS[d.key] then
            local caves, rest = {}, {}
            for _, n in ipairs(nodes) do
                if n.dungeon == d and n.type ~= "enter" and not n.inside and n.phase == BEFORE then
                    if n.cave then caves[#caves + 1] = n else rest[#rest + 1] = n end
                end
            end
            -- (a quest with a part in the caves - done or not - is not an
            -- errand to finish first: its hand-in comes when it comes)
            local caveQuest = {}
            for _, st in ipairs(d.steps) do if st.cave and st.quest then caveQuest[st.quest] = true end end
            for _, f in ipairs(rest) do
                local waits = caveQuest[f.quest] or false
                for _, c in ipairs(caves) do if waits or DependsOn(f, c) then waits = true break end end
                if not waits then
                    for _, c in ipairs(caves) do table.insert(c._extra, f) end
                end
            end
            -- in by the stone door: what is there first
            for _, c in ipairs(caves) do
                if c.cave ~= "door" then
                    for _, o in ipairs(caves) do
                        if o.cave == "door" and not DependsOn(o, c) then table.insert(c._extra, o) end
                    end
                end
            end
            -- the path to the portal you go in by: last, so you end by it
            local order = P.WingOrder(d)
            local entry = order and (order.orange == 1 and "orange" or "purple")
            for _, c in ipairs(caves) do
                if c.cave == entry then
                    for _, o in ipairs(caves) do
                        if o.cave ~= entry and not DependsOn(o, c) then table.insert(c._extra, o) end
                    end
                end
            end
        end
    end
    -- a step that is best done after another one of another quest, maybe of
    -- another dungeon (Sharpbeak after the Ancient Egg, same trip)
    for _, n in ipairs(nodes) do
        -- (one, or a list: { { quest, type }, ... })
        local list = n.afterStep and (n.afterStep.quest and { n.afterStep } or n.afterStep) or {}
        for _, a in ipairs(list) do
            for _, m in ipairs(nodes) do
                if m ~= n and m.quest == a.quest and m.type == a.type and (not a.objective or m.objective == a.objective)
                    and not DependsOn(m, n) then
                    n._extra = n._extra or {}
                    table.insert(n._extra, m)
                end
            end
        end
    end
    -- hand-ins after a dungeon, in the order the data gives (ns.AFTER_ORDER)
    -- (also when the run is over: no entrance left in the plan)
    local withSteps = {}
    for _, n in ipairs(nodes) do if n.dungeon then withSteps[n.dungeon] = true end end
    for d in pairs(withSteps) do
        local order = ns.AFTER_ORDER and ns.AFTER_ORDER[d.key]
        if order then
            local byQuest = {}
            for _, n in ipairs(nodes) do
                if n.dungeon == d and not n.inside and n.quest and (n.phase == AFTER or n.type == "turnin") then
                    byQuest[n.quest] = byQuest[n.quest] or {}
                    table.insert(byQuest[n.quest], n)
                end
            end
            -- (an entry may be a group: those in any order, after the ones before)
            local earlier = {}
            for _, entry in ipairs(order) do
                local group = type(entry) == "table" and entry or { entry }
                local now = {}
                for _, q in ipairs(group) do
                    for _, n in ipairs(byQuest[q] or {}) do
                        for _, e in ipairs(earlier) do
                            if not DependsOn(e, n) then table.insert(n._extra, e) end
                        end
                        now[#now + 1] = n
                    end
                end
                for _, n in ipairs(now) do earlier[#earlier + 1] = n end
            end
        end
    end

    local here = G.Pos and G.PlayerPos() or nil
    if not here then
        -- in a dungeon (no map there): you come out at its entrance, so the
        -- trip afterwards starts from there
        local inst = P.CurrentInstance()
        local en = inst and ns.Entrance and ns.Entrance(inst)
        here = en and G.Pos(en) or nil
    end
    T.AttachNearestFlight(here, flights)
    T.PrepareEstimates(flights)

    local scheduled, route = {}, {}
    local function Ready(n)
        for _, dep in ipairs(n.deps) do
            local c = canon[dep] or dep
            if inSet[c] and not scheduled[c] and c ~= n then return false end
        end
        for _, c in ipairs(n._extra or {}) do
            if inSet[c] and not scheduled[c] and c ~= n then return false end
        end
        if n.inside then
            local en = enters[n.dungeon]
            if en and not scheduled[en] then return false end
        end
        return true
    end
    local function Push(n) scheduled[n] = true; route[#route + 1] = n end

    local cur, inDungeon = here, P.CurrentInstance()
    -- (the run you are in: the other side waits, if you said "next run")
    local firstRun = inDungeon and true or false
    if inDungeon and enters[inDungeon] then Push(enters[inDungeon]) end
    local total = #nodes
    local count = inDungeon and enters[inDungeon] and 1 or 0
    while count < total do
        -- inside the dungeon: everything ready in there first
        local progressed = false
        if inDungeon then
            -- in the order you meet it: talk first, kill counts and pick-ups
            -- along the way, a hand-in right after its kill, the end boss last
            while true do
                local best, bestRank
                for _, n in ipairs(nodes) do
                    if not scheduled[n] and n.inside and n.dungeon == inDungeon and Ready(n) and not (firstRun and P.WingLater(n)) then
                        local r = P.InsideRank(n) + (n.index or 0) * 0.0001
                        if not bestRank or r < bestRank then best, bestRank = n, r end
                    end
                end
                if not best then break end
                Push(best); count = count + 1; progressed = true
            end
        end
        if not progressed then
            local best, bestCost
            -- by the entrance: finish everything there before leaving again
            local stay = route[#route] and route[#route]._near
            if stay then
                local any = false
                for _, n in ipairs(nodes) do
                    if not scheduled[n] and n._near == stay and Ready(n) then any = true break end
                end
                if not any then stay = nil end
            end
            for _, n in ipairs(nodes) do
                if not scheduled[n] and not n.inside and Ready(n) and (not stay or n._near == stay or (n.type == "enter" and n.dungeon == stay)) then
                    local cost = n._pos and T.Estimate(cur, n._pos) or 0
                    if n.type == "enter" then cost = cost + 30 end -- finish nearby errands first
                    -- (a hand-in that turns grey soon: sooner)
                    if n.type == "turnin" and n._greySoon then cost = cost * 0.5 end
                    cost = cost + (n.index or 0) * 0.001
                    if not bestCost or cost < bestCost then best, bestCost = n, cost end
                end
            end
            if not best then
                -- an inside step that became ready later: a second run
                local again
                for _, n in ipairs(nodes) do
                    if not scheduled[n] and n.inside and Ready(n) and n.dungeon ~= inDungeon then
                        local d = n.dungeon
                        local en = enters[d]
                        firstRun = false
                        again = { type = "enter", dungeon = d, uid = d.key .. ":enter2", deps = {}, run = 2,
                            place = en and en.place }
                        route[#route + 1] = again
                        inDungeon = d
                        break
                    end
                end
                if not again then
                    -- dependency loop: take the rest in data order
                    for _, n in ipairs(nodes) do if not scheduled[n] then best = n break end end
                end
            end
            if best then
                Push(best); count = count + 1
                if best.type == "enter" then inDungeon = best.dungeon
                elseif not best.inside then inDungeon = nil end
                if best._pos then cur = best._pos end
            end
        end
    end
    table.sort(warnings, function(a, b) return (a.level or 999) < (b.level or 999) end)
    route = P.Improve(route, here, canon, inSet, flights)
    route = P.EarlyOnTheWay(route, here, canon)
    route = P.HereFirst(route, here, canon, inSet)
    route = P.BeforeHearth(route, here, canon, inSet)
    route = P.BeforeLeaving(route, here, canon, inSet)
    route = P.HandInFirst(route, here, canon, inSet)
    route = P.LoneStopNow(route, here, canon, inSet)
    route = P.CaveFirst(route, here)
    route = P.RunNowFirst(route)
    -- (the run first - but what is right here and ready, hand-ins by the
    -- flight master you landed at, still before you go: Incendius! at
    -- Morgan's Vigil before going back into Blackrock Depths, Bartur)
    if ns.cdb.runNow then route = P.BeforeLeaving(route, here, canon, inSet) end
    route = P.RunOfHere(route)
    route = P.Guard(route)
    P.MarkAlsoHere(route)
    -- (a quest in your log we cannot help complete: in "Locked for now", so
    -- it does not just vanish)
    local inc = {}
    for _, d in ipairs(dungeons) do
        for _, st in ipairs(d.steps) do
            if st._incomplete and st.type == "turnin" and not inc[st.quest] then
                inc[st.quest] = true
                warnings[#warnings + 1] = { dungeon = d, quest = st.quest, incomplete = true }
            end
        end
    end
    -- (what the guard took out: in "Locked for now", after the quest it needs)
    local seen = {}
    for _, n in ipairs(P.guardDropped) do
        if n.type == "accept" and n._guardPre and not seen[n.quest] then
            seen[n.quest] = true
            warnings[#warnings + 1] = { dungeon = n.dungeon, quest = n.quest, after = n._guardPre }
        end
    end
    return route, warnings, doneBefore
end

----------------------------------------------------------------------
-- Improve the trip after the "nearest next stop" pass (or-opt):
-- move a stop, or a run of 2-3 stops, to another place in the trip when
-- the total travel time goes down and nothing comes before what it
-- needs. A whole dungeon run (enter + everything inside) moves as one
-- block. The hearthstone may be used once, where it saves the most.
----------------------------------------------------------------------
-- What you can do where you stand (a quest giver right next to you) comes
-- first, even when the shortest trip would come back here later: nobody
-- walks past an NPC they could hand in to now.
local HERE = 80 -- yards on foot
-- in the caves of a dungeon with more than one way in (by its entrance):
-- what is left in the caves, then the run - no trip away in between
local CAVE_NEAR = 600 -- yards from the entrance
function P.CaveFirst(route, here)
    if not here or P.CurrentInstance() then return route end
    for _, n in ipairs(route) do
        local d = n.type == "enter" and n.dungeon
        if d and ns.WINGS and ns.WINGS[d.key] then
            local ep = n._pos or (n.place and G.Pos(n.place)) or (d.entrance and G.Pos(d.entrance))
            if not (ep and ep.cont == here.cont and G.Dist(here, ep) <= CAVE_NEAR) then return route end
            local caves, run, rest, inRun, moved = {}, {}, {}, false, {}
            -- (only what can be done now: what it needs is done, or moved too)
            local function CanMove(m)
                for _, dep in ipairs(m.deps or {}) do
                    if not (P.EntryDone(dep) or moved[dep] or moved[dep.uid or ""]) then return false end
                end
                for _, dep in ipairs(m._extra or {}) do
                    if not (P.EntryDone(dep) or moved[dep]) and not dep.cave then return false end
                end
                return true
            end
            for _, m in ipairs(route) do
                if m == n then inRun = true; run[#run + 1] = m
                elseif inRun and m.inside and m.dungeon == d then run[#run + 1] = m
                else
                    inRun = false
                    if m.cave and m.dungeon == d and CanMove(m) then
                        caves[#caves + 1] = m; moved[m] = true; moved[m.uid or ""] = true
                    else rest[#rest + 1] = m end
                end
            end
            -- (the run needs everything before it: a cave step left behind
            -- means the run cannot move up either)
            for _, m in ipairs(rest) do
                if m.cave and m.dungeon == d then return route end
            end
            local out = {}
            for _, m in ipairs(caves) do out[#out + 1] = m end
            for _, m in ipairs(run) do out[#out + 1] = m end
            for _, m in ipairs(rest) do out[#out + 1] = m end
            return out
        end
    end
    return route
end

-- "Run it now" (a dungeon ready to run): the way in and the run first,
-- the rest of the trip after
function P.RunNowFirst(route)
    local key = ns.cdb.runNow
    local d = key and ns.dungeons[key]
    if not d then return route end
    local enter
    for _, n in ipairs(route) do if n.type == "enter" and n.dungeon == d then enter = n break end end
    if not enter then ns.cdb.runNow = nil return route end
    local front, rest, inRun = {}, {}, false
    -- (what is left for it outside: the caves of Maraudon)
    for _, n in ipairs(route) do
        if n.dungeon == d and n.cave and not n.inside then front[#front + 1] = n end
    end
    local moved = {}
    for _, n in ipairs(front) do moved[n] = true end
    for _, n in ipairs(route) do
        if n == enter then inRun = true; front[#front + 1] = n; moved[n] = true
        elseif inRun and ((n.inside and n.dungeon == d) or n.runOf == key) then front[#front + 1] = n; moved[n] = true
        else inRun = false end
    end
    for _, n in ipairs(route) do if not moved[n] then rest[#rest + 1] = n end end
    for _, n in ipairs(rest) do front[#front + 1] = n end
    return front
end

-- inside a dungeon: steps of other chains done on this run (Marshal
-- Windsor in Blackrock Depths) go with the run, first
function P.RunOfHere(route)
    local cur = P.CurrentInstance and P.CurrentInstance()
    if not cur then return route end
    local front, rest = {}, {}
    for _, n in ipairs(route) do
        if n.runOf == cur.key or (n.inside and n.dungeon == cur) then front[#front + 1] = n else rest[#rest + 1] = n end
    end
    if #front == 0 then return route end
    for _, n in ipairs(rest) do front[#front + 1] = n end
    return front
end

-- where each chosen dungeon stands: ready to run (everything for it out in
-- the world is done), pre-quests left, locked, or only hand-ins left
function P.RunStatus()
    local out = {}
    local level = UnitLevel("player") or 1
    for _, d in ipairs(P.Selected()) do
        local enter, pre, hand = nil, 0, 0
        for _, n in ipairs(P.route or {}) do
            if n.dungeon == d and not P.EntryDone(n) then
                if n.type == "enter" and not enter then enter = n
                elseif not n.inside and not n.cave and n.phase == BEFORE then pre = pre + 1
                elseif n.type == "turnin" and not n.inside then hand = hand + 1 end
            end
        end
        local a = P.Assess(d)
        local st
        if d._waitLevel and pre == 0 then st = "waitlevel"
        elseif enter and pre == 0 then st = "ready"
        elseif enter then st = "pre"
        elseif hand > 0 then st = "handin"
        elseif #a.locks > 0 then st = "locked"
        else st = "pre" end
        local low
        for _, lk in ipairs(a.locks) do if lk.level and (not low or lk.level < low) then low = lk.level end end
        out[#out + 1] = { d = d, state = st, pre = pre, hand = hand, level = d._waitLevel or low, enter = enter, wait = d._waitCount }
    end
    return out
end

-- The overview, one entry per dungeon: what is left to pick up before the
-- run, what you do inside, how many runs, and what waits for a level.
-- Chosen dungeons first, then the ones you did not choose that have quests
-- in your log ({ unchosen = true }).
function P.Overview()
    local out = {}
    local level = UnitLevel("player") or 1
    for _, r in ipairs(P.RunStatus()) do
        local d = r.d
        local e = { d = d, state = r.state, level = r.level, wait = r.wait, hand = r.hand, pick = {}, run1 = {}, run2 = {}, later = {} }
        local seenP, seen1, seen2 = {}, {}, {}
        local runNo, maxRun = 1, 0
        for _, n in ipairs(P.route or {}) do
            if n.dungeon == d and not P.EntryDone(n) then
                if n.type == "enter" then
                    runNo = n.run or 1
                    if runNo > maxRun then maxRun = runNo end
                elseif n.inside and n.quest and n.quest > 0 then
                    local t, seenR = (runNo >= 2) and e.run2 or e.run1, (runNo >= 2) and seen2 or seen1
                    if not seenR[n.quest] then seenR[n.quest] = true; t[#t + 1] = n.quest end
                elseif not n.inside and not n.cave and n.phase == BEFORE and n.quest and n.quest > 0 and not seenP[n.quest] then
                    seenP[n.quest] = true; e.pick[#e.pick + 1] = n.quest
                end
            end
        end
        -- (quests for inside that open at a higher level: a run then)
        local seenL = {}
        for _, w in ipairs(P.warnings or {}) do
            if w.dungeon == d and w.level and not seenL[w.quest] then
                local inside = false
                for _, s in ipairs(d.steps) do if s.quest == w.quest and s.inside then inside = true break end end
                if inside then seenL[w.quest] = true; e.later[#e.later + 1] = { quest = w.quest, level = w.level } end
            end
        end
        table.sort(e.later, function(a, b) return a.level < b.level end)
        e.runs = math.max(maxRun, (#e.run1 > 0 or #e.run2 > 0) and 1 or 0) + (#e.later > 0 and 1 or 0)
        e.forRun = #e.run1 + #e.run2
        -- (of those, already in your log)
        e.inLog = 0
        for _, list in ipairs({ e.run1, e.run2 }) do
            for _, q in ipairs(list) do
                local st = Q.State(q, d)
                if st == 1 or st == 2 then e.inLog = e.inLog + 1 end
            end
        end
        out[#out + 1] = e
    end
    -- dungeons you did not choose, with quests of theirs in your log
    for _, d in ipairs(ns.DUNGEON_LIST) do
        if not d.extra and not ns.cdb.selected[d.key] then
            -- (only quests with something left to do inside: a follow-up
            -- after the run - Krol'dok - is no reason to choose it)
            local n, seen = 0, {}
            for _, s in ipairs(d.steps) do
                if s.quest and s.quest > 0 and s.inside and not seen[s.quest] and ns.StepVisible(s) and not Q.StepDone(s) then
                    local st = Q.State(s.quest, d)
                    if st == 1 or st == 2 then seen[s.quest] = true; n = n + 1 end
                end
            end
            if n > 0 then out[#out + 1] = { d = d, unchosen = true, inLog = n } end
        end
    end
    return out
end

-- A run begun and not finished (left before the end): some steps inside
-- are done, some are not - go back in and go on where you stopped
function P.RunBegun(d)
    -- (inside now: not "left before the end")
    if P.CurrentInstance and P.CurrentInstance() == d then return false, 0 end
    local done, left = 0, 0
    for _, s in ipairs(d.steps) do
        if s.inside and s.quest and s.quest > 0 and ns.StepVisible(s) and not Excluded(s) and not Optional(s) and not Dropped(s.quest, d) then
            local st = Q.State(s.quest, d)
            if st ~= 3 then
                if Q.StepDone(s) then done = done + 1 else left = left + 1 end
            end
        end
    end
    return done > 0 and left > 0, left
end

-- Inside, at the end of the run: what is left in there are only hand-ins
-- and quests to take (no boss, nothing to kill) - say so before you leave,
-- after that it takes a new run (Mason Connery: The Man in the Iron Chains)
function P.LeaveCheck()
    local d = P.CurrentInstance and P.CurrentInstance()
    if not d then return end
    local left, other = {}, false
    for _, n in ipairs(P.route or {}) do
        if n.dungeon == d and n.inside and not P.EntryDone(n) then
            if n.type == "turnin" or n.type == "accept" then left[#left + 1] = n
            else other = true end
        end
    end
    if other or #left == 0 then return end
    return d, left
end

-- Every quest of a chosen dungeon, in words, for the overview:
--   { q, what = "log" | "get" | "inside" | "level" | "after", zone, level }
-- "after" (handed in out in the world after the run) only once nothing is
-- left inside.
function P.QuestList(d)
    local out, seen = {}, {}
    local nodes = {}
    for _, n in ipairs(P.route or {}) do
        if n.dungeon == d and n.quest and n.quest > 0 and not P.EntryDone(n) then
            nodes[n.quest] = nodes[n.quest] or {}
            table.insert(nodes[n.quest], n)
        end
    end
    local lockLevel = {}
    for _, w in ipairs(P.warnings or {}) do
        if w.dungeon == d and w.level then lockLevel[w.quest] = w.level end
    end
    local anyInside = false
    for _, list in pairs(nodes) do for _, n in ipairs(list) do if n.inside then anyInside = true end end end
    for _, s in ipairs(d.steps) do
        local q = s.quest
        if q and q > 0 and not seen[q] and ns.StepVisible(s) and not Excluded(s) and not Optional(s) and not Dropped(q, d) then
            seen[q] = true
            local st = Q.State(q, d)
            if st ~= 3 then
                local e = { q = q }
                local before, inside, after
                for _, n in ipairs(nodes[q] or {}) do
                    if n.inside then inside = true
                    elseif n.phase == BEFORE then before = before or n
                    else after = after or n end
                end
                if lockLevel[q] then e.what, e.level = "level", lockLevel[q]
                elseif before then
                    e.what = "get"
                    local p = before._pos or (before.map and G.Pos(before))
                    e.zone = p and G.ZoneName(G.ZoneAt(p) or p.map)
                elseif inside then e.what = (st == 1 or st == 2) and "log" or "inside"
                elseif after then
                    if not anyInside then
                        e.what = "after"
                        local p = after._pos or (after.map and G.Pos(after))
                        e.zone = p and G.ZoneName(G.ZoneAt(p) or p.map)
                    end
                end
                -- (on another dungeon's run: Marshal Windsor in Blackrock Depths)
                if not e.what then
                    for _, s2 in ipairs(d.steps) do
                        if s2.quest == q and s2.runOf and not Q.StepDone(s2) and ns.StepVisible(s2) then
                            e.what, e.run = "inrun", s2.runOf
                            break
                        end
                    end
                end
                if e.what then out[#out + 1] = e end
            end
        end
    end
    -- quests still to get that follow each other (a chain you are working
    -- on): one entry - { what = "chain", quests, left, total, now = node }
    local get = {}
    for _, e in ipairs(out) do if e.what == "get" then get[e.q] = e end end
    local nextOf, hasPrev = {}, {}
    for q in pairs(get) do
        for _, pre in ipairs(Q.Prereqs(q) or {}) do
            if type(pre) == "number" and get[pre] and pre ~= q then nextOf[pre] = q; hasPrev[q] = true end
        end
    end
    local inChain = {}
    local chains = {}
    for q in pairs(get) do
        if not hasPrev[q] and nextOf[q] then
            local list, cur, guard = {}, q, 0
            while cur and not inChain[cur] and guard < 20 do
                inChain[cur] = true; list[#list + 1] = cur; cur = nextOf[cur]; guard = guard + 1
            end
            -- (done ones before it, back along the chain)
            local done, back = 0, q
            for _ = 1, 20 do
                local pre
                for _, x in ipairs(Q.Prereqs(back) or {}) do
                    if type(x) == "number" and Q.IsCompleted(x) then pre = x break end
                end
                if not pre then break end
                local known = false
                for _, st in ipairs(d.steps) do if st.quest == pre then known = true break end end
                if not known then break end
                done = done + 1; back = pre
            end
            -- what you do now: the first stop of the chain in the trip
            local now
            local set = {}
            for _, x in ipairs(list) do set[x] = true end
            for _, n in ipairs(P.route or {}) do
                if n.dungeon == d and set[n.quest] and not P.EntryDone(n) then now = n break end
            end
            chains[q] = { what = "chain", quests = list, left = #list, total = #list + done, now = now }
        end
    end
    if next(chains) then
        local merged = {}
        for _, e in ipairs(out) do
            if chains[e.q] then merged[#merged + 1] = chains[e.q]
            elseif not inChain[e.q] then merged[#merged + 1] = e end
        end
        out = merged
    end
    -- parts of one chain with the same name, all waiting for a level (The
    -- True Masters, six of them): one entry, with the lowest level
    local byTitle, merged = {}, {}
    for _, e in ipairs(out) do
        local t = e.what == "level" and ns.QuestTitle(e.q, d)
        local m = t and byTitle[t]
        if m then
            m.parts = m.parts + 1
            if e.level < m.level then m.level = e.level end
        else
            if t then e.parts = 1; byTitle[t] = e end
            merged[#merged + 1] = e
        end
    end
    return merged
end

-- hand-ins from dungeons that are done or not chosen (quests complete in the log)
function P.LooseHandIns()
    local out = {}
    for _, n in ipairs(P.route or {}) do
        if n.type == "turnin" and n.dungeon and P.loose[n.dungeon] and not ns.cdb.selected[n.dungeon.key] and not P.EntryDone(n) then
            out[#out + 1] = n
        end
    end
    -- (and those inside a dungeon you did not choose: not in the trip, but
    -- not forgotten - "inside: choose it to run it")
    local seen = {}
    for _, n in ipairs(out) do seen[n.quest] = true end
    for d in pairs(P.loose or {}) do
        if not ns.cdb.selected[d.key] then
            for _, s in ipairs(d.steps) do
                if s.type == "turnin" and (s.inside or s.cave) and s.quest and not seen[s.quest]
                    and ns.StepVisible(s) and Q.State(s.quest, d) == 2 then
                    seen[s.quest] = true
                    out[#out + 1] = setmetatable({ insideOnly = true }, { __index = s })
                end
            end
        end
    end
    return out
end

-- The last check, whatever the rules before it did: never a quest to
-- pick up before the quest it needs is handed in (earlier in the trip, or
-- done) - the NPC cannot give it to you. Such a stop (and the rest of
-- that quest) is taken out; P.guardDropped tells the tests (and /dr why).
function P.Guard(route)
    P.guardDropped = {}
    local turnedIn, gone, out = {}, {}, {}
    local function Chosen(d)
        return d and (ns.cdb.selected[d.key] or (ns.cdb.sideTrip and ns.cdb.sideTrip.key == d.key)
            or ns.cdb.runNow == d.key or (P.CurrentInstance and P.CurrentInstance() == d))
    end
    for _, n in ipairs(route) do
        local ok = true
        -- (never into a dungeon you did not choose - hand-ins inside one
        -- made the guide take you into the Sunken Temple)
        if (n.inside or n.type == "enter") and n.dungeon and not n.dungeon.extra and not Chosen(n.dungeon) then
            ok, n._guardWhy = false, "not chosen"
        elseif n.quest and gone[n.quest] then
            ok = false
        elseif n.type == "accept" and n.quest and n.quest > 0 and Q.State(n.quest, n.dungeon) == 0 then
            for _, pre in ipairs(Q.Prereqs(n.quest) or {}) do
                local known = false
                -- (a quest of yours that we know: one of the other faction
                -- - or a second way to it - is not)
                for _, d in ipairs(P.Selected and P.Selected() or {}) do
                    if d._turnin and d._turnin[pre] then known = true break end
                end
                if not known and n.dungeon._turnin and n.dungeon._turnin[pre] then known = true end
                if known and not Q.IsCompleted(pre) and not turnedIn[pre] then ok, n._guardPre = false, pre break end
            end
            if not ok then gone[n.quest] = true end
        end
        if ok then
            out[#out + 1] = n
            if n.type == "turnin" and n.quest then turnedIn[n.quest] = true end
        else
            P.guardDropped[#P.guardDropped + 1] = n
        end
    end
    return out
end

-- quests well above your level: picked up where it is on the way (a
-- detour of 2 minutes at most), not a trip of their own
local EARLY_DETOUR = 120 -- seconds
function P.EarlyOnTheWay(route, here, canon)
    local early, rest = {}, {}
    for _, n in ipairs(route) do
        if n._earlyAccept and n.type == "accept" and n._pos then early[#early + 1] = n else rest[#rest + 1] = n end
    end
    if #early == 0 then return route end
    local function E(a, b)
        if not (a and b) then return 0 end
        if a.cont and b.cont and a.cont ~= b.cont then return 99999 end
        return T.Estimate(a, b) or 99999
    end
    for _, n in ipairs(early) do
        -- (after what it needs)
        local from = 0
        for i, m in ipairs(rest) do
            for _, dep in ipairs(n.deps or {}) do if (canon[dep] or dep) == m then from = i end end
            for _, c in ipairs(n._extra or {}) do if c == m then from = i end end
        end
        local p = { [0] = here }
        for i, m in ipairs(rest) do p[i] = m._pos or p[i - 1] end
        local best, bestI
        for i = from, #rest do
            local nb = rest[i + 1]
            local a, b = p[i], nb and nb._pos
            if a and not (nb and nb.inside) then -- (not in the middle of a run)
                local extra = E(a, n._pos) + (b and E(n._pos, b) or 0) - (b and E(a, b) or 0)
                if extra <= EARLY_DETOUR and (not best or extra < best) then best, bestI = extra, i end
            end
        end
        if bestI then table.insert(rest, bestI + 1, n) end
    end
    return rest
end

-- a stop later in the trip that stands alone (nothing else near it before
-- or after - its own trip there) but is close now (5 minutes): now, while
-- you are here (In Search of The Temple, from Blasted Lands)
local LONE_NEAR = 300 -- seconds from here
local LONE_FAR = 1500 -- yards to the stops before and after it
function P.LoneStopNow(route, here, canon, inSet)
    local first = route[1]
    if not (here and first) or P.CurrentInstance() or first.inside then return route end
    local best, bestCost, bestI
    for i = 2, #route do
        local n = route[i]
        if not n.inside and n._pos and n.type ~= "enter" and (n.type == "do" or n.type == "accept" or n.type == "turnin") then
            local prev, nxt = route[i - 1], route[i + 1]
            local alone = (not prev or not prev._pos or prev._pos.cont ~= n._pos.cont or G.Dist(prev._pos, n._pos) > LONE_FAR)
                and (not nxt or not nxt._pos or nxt._pos.cont ~= n._pos.cont or G.Dist(nxt._pos, n._pos) > LONE_FAR)
            if alone then
                local free = true
                for _, dep in ipairs(n.deps or {}) do
                    local c = canon[dep] or dep
                    if inSet[c] and not P.EntryDone(c) then free = false break end
                end
                for _, c in ipairs(n._extra or {}) do
                    if inSet[c] and not P.EntryDone(c) then free = false break end
                end
                local c = free and here.cont == n._pos.cont and T.Estimate(here, n._pos)
                if c and c <= LONE_NEAR and (not bestCost or c < bestCost) then best, bestCost, bestI = n, c, i end
            end
        end
    end
    if not best then return route end
    -- (the next stop itself just as close: no need)
    if first._pos and T.Estimate(here, first._pos) and T.Estimate(here, first._pos) <= bestCost then return route end
    local out = { best }
    for i, n in ipairs(route) do if i ~= bestI then out[#out + 1] = n end end
    return out
end

-- a quest ready to hand in about as close as the next stop (3 minutes
-- more at most): hand it in first, before starting something new
local HANDIN_SLACK = 180 -- seconds
local HANDIN_DETOUR = 60 -- seconds more for the trip, at most
function P.HandInFirst(route, here, canon, inSet)
    local first = route[1]
    if not (here and first and first._pos) or P.CurrentInstance() then return route end
    if first.type == "turnin" or first.inside then return route end
    local nextCost = T.Estimate(here, first._pos)
    if not nextCost then return route end
    local best, bestCost, bestI
    for i, n in ipairs(route) do
        if i > 1 and n.type == "turnin" and not n.inside and n._pos and n.quest and Q.State(n.quest, n.dungeon) == 2 then
            -- (only when nothing it needs comes before it in the trip)
            local free = true
            for _, dep in ipairs(n.deps or {}) do
                local c = canon[dep] or dep
                if inSet[c] and not P.EntryDone(c) then free = false break end
            end
            for _, c in ipairs(n._extra or {}) do
                if inSet[c] and not P.EntryDone(c) then free = false break end
            end
            local c = free and T.Estimate(here, n._pos)
            -- (and not a trip away from it and back: the next stop right
            -- by you and the hand-in a minute away - the next stop first)
            local back = c and T.Estimate(n._pos, first._pos)
            local detour = back and c + back - nextCost
            if c and c <= nextCost + HANDIN_SLACK and detour <= math.max(HANDIN_DETOUR, nextCost * 0.5)
                and (not bestCost or c < bestCost) then best, bestCost, bestI = n, c, i end
        end
    end
    if not best then return route end
    local out = { best }
    for i, n in ipairs(route) do if i ~= bestI then out[#out + 1] = n end end
    return out
end

-- about to use the hearthstone for the next stop: the hand-ins and quests
-- to take close by first - the hearthstone works as well from there
local BEFORE_HEARTH = 2000 -- yards
function P.BeforeHearth(route, here, canon, inSet)
    local first = route[1]
    if not (here and first and first._pos) or P.CurrentInstance() then return route end
    local bind = ns.cdb.bind
    local bindPos = bind and T.HearthReady and T.HearthReady() and G.Pos(bind)
    if not bindPos then return route end
    local viaHearth = T.EstimateHearth(first._pos, bindPos)
    local direct = T.Estimate(here, first._pos)
    if not (viaHearth and direct and viaHearth + 60 < direct) then return route end
    return P.HereFirst(route, here, canon, inSet, BEFORE_HEARTH, { turnin = true, accept = true })
end

-- about to leave for another zone far away (fly to Redridge): the hand-ins
-- and quests to take close by first - not "away and back" later
-- (Bartur: Broodling Essence at Flame Crest left for after Redridge)
local BEFORE_LEAVE, LEAVE_FAR, LEAVE_LOOK = 1500, 1500, 4 -- yards, yards, steps
-- (Redridge from Flame Crest is not 2500 yd away in a straight line - but a
-- flight; any other zone more than 1500 yd off counts as leaving)
function P.BeforeLeaving(route, here, canon, inSet)
    if not here or P.CurrentInstance() then return route end
    local hz = G.ZoneAt(here)
    local k
    for i = 1, math.min(LEAVE_LOOK, #route) do
        local n = route[i]
        local p = n._pos
        if p and not n.inside and (p.cont ~= here.cont or (G.ZoneAt(p) ~= hz and G.Dist(here, p) > LEAVE_FAR)) then
            k = i break
        end
    end
    if not k then return route end
    -- what is close by, later in the trip, and can be done now: moved to
    -- before leaving, in its order (a kill and then its hand-in)
    local moved, before = {}, {}
    for i = 1, k - 1 do before[route[i]] = true end
    for i = k, #route do
        local n = route[i]
        local p = n._pos
        if p and not n.inside and n.type ~= "enter" and p.cont == here.cont
            and G.ZoneAt(p) == hz and G.Dist(here, p) < BEFORE_LEAVE then
            local free = true
            for _, dep in ipairs(n.deps or {}) do
                local c = canon[dep] or dep
                if inSet[c] and not P.EntryDone(c) and not before[c] then free = false break end
            end
            for _, c in ipairs(n._extra or {}) do
                if inSet[c] and not P.EntryDone(c) and not before[c] then free = false break end
            end
            if free then moved[#moved + 1] = n; before[n] = true end
        end
    end
    if #moved == 0 then return route end
    local head = {}
    for i = 1, k - 1 do head[#head + 1] = route[i] end
    for _, n in ipairs(moved) do head[#head + 1] = n end
    -- the best order of these few (what a step needs stays before it)
    if #head <= 7 then
        local pos = {}
        for i, n in ipairs(head) do pos[n] = i end
        local function Needs(n)
            local t = {}
            for _, dep in ipairs(n.deps or {}) do local c = canon[dep] or dep; if pos[c] then t[#t + 1] = c end end
            for _, c in ipairs(n._extra or {}) do if pos[c] then t[#t + 1] = c end end
            return t
        end
        local needs = {}
        for _, n in ipairs(head) do needs[n] = Needs(n) end
        local nextP = route[k]._pos
        local best, bestC = head, nil
        local cur, used = {}, {}
        local function Cost(list)
            local c, at = 0, here
            for _, n in ipairs(list) do
                if n._pos then c = c + (T.Estimate(at, n._pos) or 1e5); at = n._pos end
            end
            return c + (nextP and (T.Estimate(at, nextP) or 0) or 0)
        end
        local function Go()
            if #cur == #head then
                local c = Cost(cur)
                if not bestC or c < bestC - 1 then bestC = c; best = {}; for j, x in ipairs(cur) do best[j] = x end end
                return
            end
            for _, n in ipairs(head) do
                if not used[n] then
                    local ok = true
                    for _, c in ipairs(needs[n]) do if not used[c] then ok = false break end end
                    if ok then
                        used[n] = true; cur[#cur + 1] = n
                        Go()
                        cur[#cur] = nil; used[n] = nil
                    end
                end
            end
        end
        bestC = Cost(head)
        Go()
        head = best
    end
    local out = {}
    for _, n in ipairs(head) do out[#out + 1] = n end
    for i = k, #route do if not before[route[i]] then out[#out + 1] = route[i] end end
    return out
end

function P.HereFirst(route, here, canon, inSet, radius, kinds)
    if not here then return route end
    local R = radius or HERE
    -- (inside a dungeon "here" is its entrance: what is outside by it is
    -- not right where you stand - the run comes first)
    if P.CurrentInstance() then return route end
    local before, front, dist = {}, {}, {}
    local Walk = ns.Guide and ns.Guide.WalkDist
    for _, n in ipairs(route) do
        -- (the way you walk is never shorter than straight: only a step close
        -- by straight needs the slower look along the ways)
        local d = n._pos and G.Dist(here, n._pos)
        if d and d < HERE and Walk then d = Walk(here, n._pos) or d end
        dist[n] = d
        local near = d and not n.inside and n.type ~= "enter" and d < R and (not kinds or kinds[n.type])
        local free = near
        if near then
            -- only when nothing it needs comes later in the trip
            for _, dep in ipairs(n.deps or {}) do
                local c = canon[dep] or dep
                if inSet[c] and not P.EntryDone(c) and not before[c] then free = false break end
            end
            -- (the caves of a dungeon with more than one way in: in their order)
            if free and n.cave then
                for _, c in ipairs(n._extra or {}) do
                    if inSet[c] and not P.EntryDone(c) and not before[c] then free = false break end
                end
            end
        end
        if free then front[#front + 1] = n; before[n] = true end
    end
    if #front == 0 then return route end
    -- nearest first (a step and what it needs keep their order: same place)
    local pos = {}
    for i, n in ipairs(front) do pos[n] = i end
    table.sort(front, function(a, b)
        local da, db = dist[a] or 0, dist[b] or 0
        if math.abs(da - db) < 5 then return pos[a] < pos[b] end
        return da < db
    end)
    local out = {}
    for _, n in ipairs(front) do out[#out + 1] = n end
    for _, n in ipairs(route) do if not before[n] then out[#out + 1] = n end end
    return out
end

local MAX_EVALS = 8000
local SEARCH_MS = 40 -- milliseconds at most for a better order

function P.Improve(route, here, canon, inSet, flights)
    -- units: single outdoor steps, or a dungeon run
    local units, unitOf = {}, {}
    local i = 1
    while i <= #route do
        local n = route[i]
        local u = { nodes = { n }, pos = n._pos }
        if n.type == "enter" then
            local j = i + 1
            while route[j] and route[j].inside and route[j].dungeon == n.dungeon do
                table.insert(u.nodes, route[j]); j = j + 1
            end
            u.run = true
            u.pos = n._pos or (n.place and G.Pos(n.place))
            i = j
        else
            i = i + 1
        end
        units[#units + 1] = u
        for _, m in ipairs(u.nodes) do unitOf[m] = u end
    end
    P.lastSaving = 0
    if #units < 3 then return route end
    for _, u in ipairs(units) do
        u.deps = {}
        for _, m in ipairs(u.nodes) do
            for _, d in ipairs(m.deps or {}) do
                local du = unitOf[canon[d] or d]
                if du and du ~= u then u.deps[du] = true end
            end
            for _, d in ipairs(m._extra or {}) do
                local du = unitOf[d]
                if du and du ~= u then u.deps[du] = true end
            end
        end
    end
    -- already inside a dungeon: that run stays first
    local fixed = (route[1] and route[1].type == "enter" and P.CurrentInstance() == route[1].dungeon) and 1 or 0

    local bind = T.Bind()
    local bindPos = bind and T.HearthReady() and G.Pos(bind)
    if bindPos then T.AttachNearestFlight(bindPos, flights) end

    -- travel times between all stops, computed once (the search only looks them up)
    local START = {}
    local cache = {}
    local function Est(from, u)
        local row = cache[from]
        if not row then row = {}; cache[from] = row end
        local c = row[u]
        if not c then
            local a = from == START and here or from.pos
            c = T.Estimate(a, u.pos)
            row[u] = c
        end
        return c
    end
    local hearthCost = {}
    for _, u in ipairs(units) do
        hearthCost[u] = (bindPos and u.pos) and T.EstimateHearth(u.pos, bindPos) or nil
    end
    local function Cost(seq)
        local cur, total, hearth = START, 0, bindPos ~= nil
        for _, u in ipairs(seq) do
            if u.pos then
                local c = Est(cur, u)
                if hearth and hearthCost[u] and hearthCost[u] < c - 60 then c = hearthCost[u]; hearth = false end
                total = total + c
                cur = u
            end
        end
        return total
    end
    local function Valid(seq)
        local at = {}
        for k, u in ipairs(seq) do at[u] = k end
        for k, u in ipairs(seq) do
            for d in pairs(u.deps) do
                if at[d] and at[d] > k then return false end
            end
        end
        return true
    end

    local best = Cost(units)
    local start = best
    local cand = {}
    local evals, improved = 0, true
    -- (a time limit too: with a long plan - two dungeons, ~100 stops - the
    -- search must not freeze the game; a good order early is good enough)
    local clock = debugprofilestop or function() return os.clock() * 1000 end
    local t0 = clock()
    local function OutOfTime() return evals % 200 == 0 and clock() - t0 > SEARCH_MS end
    local n
    local function Put(u) n = n + 1; cand[n] = u end
    while improved and evals < MAX_EVALS do
        improved = false
        for len = 1, 3 do
            for a = fixed + 1, #units - len + 1 do
                for b = fixed, #units - len do
                    if b ~= a - 1 and (b < a or b >= a + len) then
                        evals = evals + 1
                        if OutOfTime() then evals = MAX_EVALS break end
                        -- units[a..a+len-1] moved after position b (filled in place, no new tables)
                        n = 0
                        if b < a then
                            for k = 1, b do Put(units[k]) end
                            for k = a, a + len - 1 do Put(units[k]) end
                            for k = b + 1, #units do if k < a or k >= a + len then Put(units[k]) end end
                        else
                            for k = 1, b do if k < a or k >= a + len then Put(units[k]) end end
                            for k = a, a + len - 1 do Put(units[k]) end
                            for k = b + 1, #units do Put(units[k]) end
                        end
                        local c = Cost(cand)
                        if c < best - 5 and Valid(cand) then
                            local copy = {}
                            for k = 1, #units do copy[k] = cand[k] end
                            units, best, improved = copy, c, true
                            break
                        end
                    end
                end
                if improved or evals >= MAX_EVALS then break end
            end
            if improved or evals >= MAX_EVALS then break end
        end
    end
    P.lastSaving = start - best
    local out = {}
    for _, u in ipairs(units) do for _, m in ipairs(u.nodes) do out[#out + 1] = m end end
    return out
end

function P:Replan()
    local level = UnitLevel("player") or 1
    -- (quests left out by a goal: worked out afresh, quests get done)
    for key in pairs(ns.WINGS or {}) do if ns.dungeons[key] then ns.dungeons[key]._skipSet = nil end end
    -- a dungeon with every quest done is no longer chosen: it is in "Done"
    for key in pairs(ns.cdb.selected) do
        local d = ns.dungeons[key]
        if d and P.Assess(d).status == "done" then
            ns.cdb.selected[key] = nil
            ns.cdb.lastFinished = d.name
            ns.Print("%s: every quest is done - taken off your list.", d.name)
        end
    end
    -- hand-ins of quests complete in your log, from dungeons you have not chosen
    P.loose, P.nearLoose = {}, {}
    local list = P.Selected()
    local me = G.PlayerPos and G.PlayerPos()
    local meZ = me and G.ZoneAt(me)
    for _, d in ipairs(ns.DUNGEON_LIST) do
        if not ns.cdb.selected[d.key] then
            local add = false
            for _, st in ipairs(d.steps) do
                if st.type == "turnin" and st.quest and ns.StepVisible(st) and Q.State(st.quest, d) == 2 then
                    add = true
                    break
                end
            end
            -- a quest of it in your log, all of it out here and close by
            -- (same zone): finished while you are here - and the next one
            -- from the same person, if it is just as close
            if me and not P.CurrentInstance() then
                local near, far = {}, {}
                for _, st in ipairs(d.steps) do
                    local q = st.quest
                    if q and q > 0 and ns.StepVisible(st) and Q.State(q, d) == 1 then
                        local p = (st.map and G.Pos(st))
                        if st.inside or st.cave or not p or p.cont ~= me.cont or G.ZoneAt(p) ~= meZ or G.Dist(me, p) > NEAR_LOOSE then
                            far[q] = true
                        else near[q] = true end
                    end
                end
                for q in pairs(near) do
                    if not far[q] then P.nearLoose[q] = true; add = true end
                end
                for _, st in ipairs(d.steps) do
                    local q = st.quest
                    if st.type == "accept" and q and ns.StepVisible(st) and Q.State(q, d) == 0 and not Q.IsCompleted(q) then
                        for _, pre in ipairs(Q.Prereqs(q)) do
                            if P.nearLoose[pre] then
                                for _, t in ipairs(d.steps) do
                                    if t.quest == pre and t.type == "turnin" and t.npcKey and t.npcKey == st.npcKey then
                                        P.nearLoose[q] = true
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if add then
                P.loose[d] = true
                list[#list + 1] = d
            end
        end
    end
    -- and which hand-ins turn grey soon (2 levels or less)
    for _, d in ipairs(list) do
        for _, st in ipairs(d.steps) do
            if st.type == "turnin" and st.quest then
                local g = P.GreyAt(st.quest)
                st._greySoon = g and g - level <= 2 and true or nil
            end
        end
    end
    P.route, P.warnings, P.doneBefore = BuildRoute(list, level)
    if ns.cdb.sideTrip and P.BuildSide then P.BuildSide() end
    P.planLevel = level
    P.plannedAt = GetTime()
    ns.RequestUpdate(0)
end

----------------------------------------------------------------------
-- Plan again by itself when you leave the plan:
--  * a step later in the trip got done before the current one
--  * you are far from the current stop after changing zone
----------------------------------------------------------------------
local lastAuto = 0
local function AutoReplan(why)
    local now = GetTime()
    if now - lastAuto < 15 or now - (P.plannedAt or 0) < 5 then return end
    lastAuto = now
    P:Replan()
    if ns.Guide and ns.Guide.dirtyLegs ~= nil then ns.Guide.dirtyLegs = true end
end

-- a quest you skipped and then took after all comes back into the route
-- (skipQuest[q] = the quest state when you skipped it; true = not taken)
local function CheckSkips()
    local back = {}
    for q, at in pairs(ns.cdb.skipQuest) do
        local was = type(at) == "number" and at or 0
        local st = Q.State(q)
        if st >= 1 and st > was then back[#back + 1] = q end
    end
    if #back == 0 then return false end
    for _, q in ipairs(back) do
        ns.cdb.skipQuest[q] = nil
        ns.Print("%s is back in the route - you took it after all.", ns.QuestTitle(q))
    end
    P.ResetDropped()
    P:Replan()
    return true
end
P.CheckSkips = CheckSkips

-- the quests of the route that are ready to turn in: when one more is ready
-- (the last item looted), its turn-in may come much earlier now
local function ReadyKey()
    local ids = {}
    for _, e in ipairs(P.route or {}) do
        if e.type == "turnin" and e.quest and Q.State(e.quest, e.dungeon) == 2 then ids[#ids + 1] = e.quest end
    end
    table.sort(ids)
    return table.concat(ids, ",")
end

function P:Refresh()
    if CheckSkips() then return end
    local rk = ReadyKey()
    if P.readyKey and rk ~= P.readyKey then
        P.readyKey = rk
        P:Replan()
        return
    end
    P.readyKey = rk
    local cur, idx = P.Current()
    if not cur then return end
    for i = idx + 1, #P.route do
        local e = P.route[i]
        if e.type ~= "enter" and P.EntryDone(e) then
            AutoReplan("out of order")
            return
        end
    end
end

-- you came into another zone (or off the tram, out of a portal): the plan
-- is made again from where you are now, if the next stop is not just here -
-- you took the tram to Stormwind instead of flying from Ironforge, so what
-- is in Stormwind comes first now (the guide follows you, it does not hold
-- on to the first plan)
local MOVED_REPLAN = 120 -- seconds to the next stop
local function CheckFar()
    if UnitOnTaxi and UnitOnTaxi("player") then return end
    local cur = P.Current()
    local target = cur and cur.place and G.Pos(cur.place)
    local me = G.PlayerPos()
    if target and me and T.Estimate(me, target) > MOVED_REPLAN then AutoReplan("moved") end
end

----------------------------------------------------------------------
-- Safety net: the quests of a dungeon you should carry when you go in.
-- A quest counts when it has something to do inside and is part of your
-- plan (not locked by level, skipped, or an optional quest not started).
-- Returns { {quest=, have=true|false, npc=, zone=} ... }
----------------------------------------------------------------------
function P.Checklist(d)
    local out, seen = {}, {}
    local level = UnitLevel("player") or 1
    local locked = LockedQuests(d, level)
    for _, s in ipairs(d.steps) do
        local q = s.quest
        if s.inside and q and q > 0 and not seen[q] and Active(s, locked) then
            seen[q] = true
            local st = Q.State(q, d)
            if st < 3 then
                local acc
                for _, a in ipairs(d.steps) do
                    if a.quest == q and a.type == "accept" then acc = a break end
                end
                local npc = acc and acc.npcKey and ns.NPCS[acc.npcKey]
                out[#out + 1] = { quest = q, have = st >= 1, insideStart = acc and acc.inside,
                    npc = npc and npc.name, zone = acc and acc.place and G.ZoneName(acc.place.map) }
            end
        end
    end
    return out
end

-- entering an instance of the plan: warn about quests left behind
local warnedFor
local function CheckEntering()
    if not ns.db.warnEnter then return end
    local d = P.CurrentInstance()
    if not d then warnedFor = nil return end
    if warnedFor == d or not ns.cdb.selected[d.key] then return end
    warnedFor = d
    local missing = {}
    for _, c in ipairs(P.Checklist(d)) do
        if not c.have and not c.insideStart then missing[#missing + 1] = c end
    end
    if #missing == 0 then
        ns.Print("|cff73d973all quests for %s are in your log.|r Good luck!", d.name)
        return
    end
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
    ns.Print("|cffff6060you entered %s without %d quest(s):|r", d.name, #missing)
    for _, c in ipairs(missing) do
        ns.Print("  - %s  |cff9d9d9d(%s%s)|r", ns.QuestTitle(c.quest, d), c.npc or "?", c.zone and (", " .. c.zone) or "")
    end
end
P.CheckEntering = CheckEntering

-- done state of a route entry
function P.EntryDone(e)
    if e.type == "enter" then
        if ns.cdb.manual[e.uid] ~= nil then return ns.cdb.manual[e.uid] end
        local cur = P.CurrentInstance()
        if cur == e.dungeon then return true end
        return false
    end
    return Q.StepDone(e)
end

----------------------------------------------------------------------
-- A side trip: the quests of a dungeon you have not chosen that start
-- where you are (Wailing Caverns in Ratchet). Picked up now - and done
-- as far as they go out in the world - before the plan goes on. What is
-- left is in the dungeon, for when you choose it later.
--   ns.cdb.sideTrip = { key = "WC", quests = { [q] = true } }
----------------------------------------------------------------------
-- the steps of those quests out in the world, up to the first one inside
function P.SideSteps(d, quests)
    P.Assess(d)
    -- (a step by the entrance counts as the dungeon part too: mobs of the
    -- instance are often put at its entrance in the data - Mad Magglish)
    local de = ns.Entrance and ns.Entrance(d)
    local ep = de and G.Pos(de)
    local function AtDungeon(s)
        if s.inside then return true end
        local p = s.place and G.Pos(s.place)
        return ep and p and s.type == "do" and p.cont == ep.cont and G.Dist(p, ep) < 300
    end
    local out, stopped = {}, {}
    -- (one you cannot take yet - what it needs is not done and not in the
    -- trip: left out, also from a trip started before this was checked)
    -- (round after round: a quest left out takes along what needs it -
    -- no Gryphon Master Talonaxe, so no Rhapsody Shindigger either)
    local changed = true
    while changed do
        changed = false
        for q in pairs(quests) do
            if not stopped[q] then
                for _, pre in ipairs(Q.Prereqs(q)) do
                    if type(pre) == "number" and Q.State(pre) < 3 and (not quests[pre] or stopped[pre]) then
                        stopped[q] = true; changed = true
                        break
                    end
                end
                if not stopped[q] and ns.Questie.IsDoable(q) == false then
                    local listed = false
                    for _, pre in ipairs(Q.Prereqs(q)) do if quests[pre] and not stopped[pre] then listed = true end end
                    if not listed then stopped[q] = true; changed = true end
                end
            end
        end
    end
    for _, s in ipairs(d.steps) do
        local q = s.quest
        if q and quests[q] and not stopped[q] and ns.StepVisible(s) then
            if AtDungeon(s) then stopped[q] = true
            elseif not Q.StepDone(s) then out[#out + 1] = s end
        end
    end
    return out
end

-- does the quest have something to do in the dungeon?
function P.SideInside(d, q)
    local n = 0
    for _, s in ipairs(d.steps) do
        if s.quest == q and ns.StepVisible(s) and not s.inside then n = n + 1 end
    end
    return #P.SideSteps(d, { [q] = true }) < n or (function()
        for _, s in ipairs(d.steps) do if s.quest == q and s.inside then return true end end
        return false
    end)()
end

-- the side trip in order: a step after the steps of its quest before it,
-- otherwise the closest next
local function BuildSide()
    P.side = nil
    local st = ns.cdb.sideTrip
    local d = st and ns.dungeons[st.key]
    if not d then ns.cdb.sideTrip = nil return end
    local steps = P.SideSteps(d, st.quests or {})
    if #steps == 0 then ns.cdb.sideTrip = nil return end
    local cur = G.PlayerPos and G.PlayerPos()
    local left, out, pos = {}, {}, {}
    for _, s in ipairs(steps) do left[#left + 1] = s; pos[s] = s.place and G.Pos(s.place) end
    local nextOf = {} -- quest -> the first of its steps not placed yet
    local inSide = {}
    for _, s in ipairs(steps) do inSide[s] = true end
    local function DepsOK(s)
        -- (a step it waits for in this trip comes first: Smart Drinks
        -- after Raptor Horns is handed in)
        for _, dep in ipairs(s.deps or {}) do
            if inSide[dep] then return false end
        end
        return true
    end
    while #left > 0 do
        wipe(nextOf)
        for _, s in ipairs(left) do if not nextOf[s.quest] then nextOf[s.quest] = s end end
        local best, bestD, bestI
        for i, s in ipairs(left) do
            if nextOf[s.quest] == s and DepsOK(s) then
                local p = pos[s]
                local dd = (cur and p and p.cont == cur.cont) and G.Dist(cur, p) or 1e6
                if not bestD or dd < bestD then best, bestD, bestI = s, dd, i end
            end
        end
        if not best then best, bestI = left[1], 1 end -- (a loop: data order)
        table.remove(left, bestI)
        inSide[best] = nil
        out[#out + 1] = best
        cur = pos[best] or cur
    end
    P.side = out
    P.sideDungeon = d
end
P.BuildSide = BuildSide

----------------------------------------------------------------------
-- Same trip: a dungeon you have not chosen whose quest chain stops at an
-- NPC your trip goes to anyway (Gryphon Master Talonaxe: Zul'Farrak's
-- Return to the Hinterlands, and the Sunken Temple's To The Hinterlands).
-- Done first, you go there once instead of twice. Offered when it saves
-- at least PAIR_SAVE seconds in all.
--   returns { d, quests = { [q] = true }, steps, npc, at, now, later }
----------------------------------------------------------------------
-- "Also here": quests of dungeons you did not choose that you can pick up
-- at a stop of your trip (within ALSO_NEAR yards) - a line on that step
local ALSO_NEAR = 40
function P.MarkAlsoHere(route)
    if not P._acceptIdx then
        P._acceptIdx = {}
        for _, d in ipairs(ns.DUNGEON_LIST) do
            if not d.extra then
                for _, s in ipairs(d.steps) do
                    if s.type == "accept" and not s.inside and s.quest and s.quest > 0 then
                        local p = G.Pos(s.place or s)
                        if p then
                            -- (in squares of 100 yd: only the squares by a stop are looked at)
                            local k = p.cont .. ":" .. math.floor(p.wx / 100) .. ":" .. math.floor(p.wy / 100)
                            P._acceptIdx[k] = P._acceptIdx[k] or {}
                            table.insert(P._acceptIdx[k], { s = s, d = d, p = p })
                        end
                    end
                end
            end
        end
    end
    local level = UnitLevel("player") or 1
    for _, n in ipairs(route) do
        n._alsoHere = nil
        local near = {}
        if n._pos and not n.inside and n._pos.wx then
            local cx, cy = math.floor(n._pos.wx / 100), math.floor(n._pos.wy / 100)
            for dx = -1, 1 do for dy = -1, 1 do
                for _, a in ipairs(P._acceptIdx[n._pos.cont .. ":" .. (cx + dx) .. ":" .. (cy + dy)] or {}) do near[#near + 1] = a end
            end end
        end
        if #near > 0 then
            for _, a in ipairs(near) do
                local q, d = a.s.quest, a.d
                if not ns.cdb.selected[d.key] and a.p.cont == n._pos.cont and G.Dist(a.p, n._pos) <= ALSO_NEAR
                    and ns.StepVisible(a.s) and Q.State(q, d) == 0 then
                    local ok = true
                    for _, pre in ipairs(Q.Prereqs(q) or {}) do if type(pre) == "number" and not Q.IsCompleted(pre) then ok = false break end end
                    local req, ql = Q.RequiredLevel(q), Q.QuestLevel(q)
                    if (req and req > level) or (ql and (ql > level + P.EARLY or ql < level - 8)) then ok = false end
                    if ok then
                        n._alsoHere = n._alsoHere or {}
                        local dup = false
                        for _, x in ipairs(n._alsoHere) do if x.q == q then dup = true end end
                        if not dup then table.insert(n._alsoHere, { q = q, d = d }) end
                    end
                end
            end
        end
    end
end

local PAIR_SAVE = 300
local PAIR_DEPTH = 4 -- quests back along the chain, at most
function P.PairOffer()
    if ns.cdb.sideTrip or not P.route then return end
    local me = G.PlayerPos and G.PlayerPos()
    if not me then return end
    local level = UnitLevel("player") or 1
    ns.cdb.pairNo = ns.cdb.pairNo or {}
    -- NPCs (and their place) the trip goes to
    local stops = {}
    for _, n in ipairs(P.route) do
        if n.npcKey and not n.inside and not P.EntryDone(n) and not stops[n.npcKey] then stops[n.npcKey] = n end
    end
    local best
    for _, d in ipairs(ns.DUNGEON_LIST) do
        if not d.extra and not ns.cdb.selected[d.key] then
            for _, m in ipairs(d.steps) do
                local stop = m.npcKey and stops[m.npcKey]
                local q = m.quest
                if stop and q and q > 0 and not m.inside and ns.StepVisible(m) and not Q.StepDone(m)
                    and Q.State(q, d) ~= 3 and not ns.cdb.pairNo[d.key .. ":" .. m.npcKey] then
                    -- the chain back to what you have done (all of it in this dungeon)
                    local quests, ok, frontier, depth = { [q] = true }, true, { q }, 0
                    while #frontier > 0 and ok and depth < PAIR_DEPTH do
                        depth = depth + 1
                        local nextF = {}
                        for _, x in ipairs(frontier) do
                            for _, pre in ipairs(Q.Prereqs(x) or {}) do
                                if type(pre) == "number" and not Q.IsCompleted(pre) and not quests[pre] then
                                    local known = false
                                    for _, s2 in ipairs(d.steps) do if s2.quest == pre then known = true break end end
                                    if not known then ok = false break end
                                    quests[pre] = true; nextF[#nextF + 1] = pre
                                end
                            end
                        end
                        frontier = nextF
                    end
                    if #frontier > 0 then ok = false end
                    -- (none of them above you: needs a level you lack, or well above)
                    for x in pairs(quests) do
                        local req, ql = Q.RequiredLevel(x), Q.QuestLevel(x)
                        if (req and req > level) or (ql and ql > level + P.EARLY) then ok = false end
                    end
                    local steps = ok and P.SideSteps(d, quests) or {}
                    local hasM = false
                    for _, s2 in ipairs(steps) do if s2 == m then hasM = true end end
                    if hasM then
                        -- time: now (the chain, then on to that NPC) against later
                        -- (from your inn: the chain, up to the NPC and back)
                        local sp = G.Pos(stop)
                        local pts = {}
                        for _, s2 in ipairs(steps) do
                            local p = s2.place and G.Pos(s2.place) or G.Pos(s2)
                            if p then pts[#pts + 1] = p end
                        end
                        local function Path(from, list, to)
                            local t, cur = 0, from
                            for _, p in ipairs(list) do t = t + (T.Estimate(cur, p) or 0); cur = p end
                            if to then t = t + (T.Estimate(cur, to) or 0) end
                            return t
                        end
                        local b = ns.cdb.bind and G.Pos(ns.cdb.bind) or me
                        local now = sp and (Path(me, pts, sp) - (T.Estimate(me, sp) or 0)) or 0
                        local later = sp and (Path(b, pts, nil) + (T.Estimate(sp, b) or 0)) or 0
                        local save = later - now
                        if sp and save >= PAIR_SAVE and (not best or save > best.save) then
                            best = { d = d, quests = quests, steps = steps, npc = m.npcKey, at = stop, now = math.max(0, now), later = later, save = save, quest = q }
                        end
                    end
                end
            end
        end
    end
    return best
end

-- a quest of another dungeon done on the same mobs as one in your plan
-- (ns.PAIR_AREA): { d, quests, with, text } when the planned quest still has
-- something to do out there and the other one is not done or in the plan
function P.AreaPairOffer()
    if ns.cdb.sideTrip or not P.route or not ns.PAIR_AREA then return end
    local level = UnitLevel("player") or 1
    for _, a in ipairs(ns.PAIR_AREA) do
        local d = ns.dungeons[a.dungeon]
        local planned = false
        for _, n in ipairs(P.route) do
            if n.quest == a.with and n.type == "do" and not P.EntryDone(n) then planned = true break end
        end
        if d and planned and not ns.cdb.selected[d.key] then
            local quests, ok = {}, false
            for _, q in ipairs(a.quests) do
                local req = Q.RequiredLevel(q)
                if Q.State(q, d) == 0 and not Q.IsCompleted(q) and not (req and req > level) then
                    quests[q] = true; ok = true
                end
            end
            if ok then return { d = d, quests = quests, with = a.with, text = a.text } end
        end
    end
end

-- quests of a dungeon you have not chosen that you can pick up right
-- where you are (a quest giver within 150 yd; then every pick-up of that
-- dungeon within 300 yd comes along). The closest such dungeon:
--   returns d, { { s = accept step, d = yards, inside = has a dungeon part } }
local SIDE_NEAR, SIDE_TOWN = 150, 300
function P.SideOffer(me)
    if not me then return end
    -- (where every pick-up is does not change: found once; then only the
    -- dungeons with one near you are looked at closer - checking all of
    -- them every few seconds was slow)
    if not P.sideIndex then
        P.sideIndex = {}
        for _, key in ipairs(ns.dungeonOrder) do
            local d = ns.dungeons[key]
            for _, s in ipairs(d and not d.extra and d.steps or {}) do
                -- (where the step is, from its own place or its NPC: no full
                -- look at the dungeon - that took 300 ms at login)
                local n = s.npcKey and ns.NPCS[s.npcKey]
                local at = s.place or (s.map and s) or (n and n.map and n)
                local p = s.type == "accept" and not s.inside and not s.indoor and at and G.Pos(at)
                if p then P.sideIndex[#P.sideIndex + 1] = { d = d, pos = p } end
            end
        end
    end
    local nearKeys = {}
    for _, it in ipairs(P.sideIndex) do
        if it.pos.cont == me.cont and not nearKeys[it.d.key] and G.Dist(me, it.pos) <= SIDE_TOWN then nearKeys[it.d.key] = true end
    end
    if not next(nearKeys) then return end
    local level = UnitLevel("player") or 1
    local bestD, bestList, bestDist
    for _, key in ipairs(ns.dungeonOrder) do
        local d = ns.dungeons[key]
        if d and nearKeys[key] and not d.extra and not ns.cdb.selected[key] and not ns.cdb.ignored[key] then
            local a = P.Assess(d)
            if a.status == "ready" or a.status == "almost" then
                local list, seen, closest = {}, {}, nil
                for _, s in ipairs(d.steps) do
                    local q = s.quest
                    if s.type == "accept" and q and q > 0 and not seen[q] and not s.inside and s.place
                        and ns.StepVisible(s) and not Q.StepDone(s) and not (a.locked and a.locked[q])
                        and Q.State(q, d) == 0 then
                        local p = G.Pos(s.place)
                        local dist = p and p.cont == me.cont and G.Dist(me, p)
                        if dist and dist <= SIDE_TOWN then
                            seen[q] = true
                            local after
                            for _, pre in ipairs(Q.Prereqs(q)) do
                                if Q.State(pre) < 3 then after = pre end
                            end
                            list[#list + 1] = { s = s, d = dist, inside = P.SideInside(d, q), after = after }
                            if not closest or dist < closest then closest = dist end
                        end
                    end
                end
                -- (a quest you cannot take yet: one it needs is not done and
                -- not part of this trip - Gryphon Master Talonaxe without To
                -- The Hinterlands. Out, and whatever needed it)
                local changed = true
                while changed do
                    changed = false
                    local inList = {}
                    for _, it in ipairs(list) do inList[it.s.quest] = true end
                    for i = #list, 1, -1 do
                        local q = list[i].s.quest
                        -- (Questie says you cannot take it - and nothing in
                        -- this trip would change that: out)
                        if ns.Questie.IsDoable(q) == false then
                            local needsListed = false
                            for _, pre in ipairs(Q.Prereqs(q)) do if inList[pre] then needsListed = true end end
                            if not needsListed then table.remove(list, i); changed = true end
                        end
                        q = list[i] and list[i].s.quest
                        for _, pre in ipairs(q and Q.Prereqs(q) or {}) do
                            if type(pre) == "number" and Q.State(pre) < 3 and not inList[pre] then
                                table.remove(list, i); changed = true
                                break
                            end
                        end
                    end
                end
                closest = nil
                for _, it in ipairs(list) do if not closest or it.d < closest then closest = it.d end end
                if closest and closest <= SIDE_NEAR and (not bestDist or closest < bestDist) then
                    bestD, bestList, bestDist = d, list, closest
                end
            end
        end
    end
    if bestD then
        table.sort(bestList, function(x, y) return x.d < y.d end)
        return bestD, bestList
    end
end

function P.StartSide(d, quests)
    ns.cdb.sideTrip = { key = d.key, quests = quests }
    BuildSide()
    if P.side then
        local n = 0
        for _ in pairs(quests) do n = n + 1 end
        ns.Print("side trip: %d quest(s) for %s - the guide takes you through them, then back to your plan.", n, d.name)
    end
    if ns.Guide then ns.Guide.dirtyLegs = true end
    ns.RequestUpdate(0)
end

function P.EndSide(quiet)
    local d = P.sideDungeon
    ns.cdb.sideTrip, P.side, P.sideDungeon = nil, nil, nil
    if not quiet and d then
        ns.Print("|cff73d973side trip done|r - the quests for %s are in your log. Back to your plan.", d.name)
    end
    if ns.Guide then ns.Guide.dirtyLegs = true end
    ns.RequestUpdate(0)
end

-- steps done of the side trip, and how many
function P.SideProgress()
    if not P.side then return end
    local done = 0
    for _, e in ipairs(P.side) do if P.EntryDone(e) then done = done + 1 end end
    return done, #P.side
end

-- A hand-in of the side trip far from you (Raptor Horns, back in Ratchet)
-- does not pull you back: it waits ("open"), and the plan goes on. It
-- comes up again when you are near it, or as you chose when the plan
-- leaves its zone (see P.SideChoice):
--   mode nil / "later" / "hearth": when you are near it again
--   "now": at once      "fly": once the plan has left the zone it went to
local SIDE_HERE = 300 -- yards: a hand-in this near is done now
local function SidePos(e) return e.place and G.Pos(e.place) end
local function MainCurrent()
    for i, e in ipairs(P.route or {}) do
        if not P.EntryDone(e) then return e, i end
    end
end
P.MainCurrent = MainCurrent

-- the open (waiting) steps of the side trip, and whether one comes now
function P.SideOpen()
    if not P.side then return end
    local st = ns.cdb.sideTrip or {}
    local me = G.PlayerPos()
    local open, waiting = {}, {}
    for _, e in ipairs(P.side) do
        if not P.EntryDone(e) then
            local wait = false
            for _, dep in ipairs(e.deps or {}) do if waiting[dep] then wait = true end end
            if not wait and e.type == "turnin" then
                local p = SidePos(e)
                wait = not (me and p and p.cont == me.cont and G.Dist(me, p) <= SIDE_HERE)
            end
            if wait then waiting[e] = true; open[#open + 1] = e end
        end
    end
    -- what you chose: all of it now
    if #open > 0 and st.mode == "now" then return {}, open end
    if #open > 0 and st.mode == "fly" then
        local m = MainCurrent()
        if not (m and m.place and m.place.map == st.zone) then return {}, open end
    end
    return open
end

-- The plan is about to leave the zone of an open hand-in (the next step
-- is in Stonetalon, the hand-in in Ratchet): time to choose how. Returns
-- the open steps, the next step of the plan, and the ways:
--   { kind = "now"|"fly"|"hearth", extra = seconds, ... }
function P.SideChoice()
    local st = ns.cdb.sideTrip
    if not (st and P.side) or st.mode or st.asked then return end
    local open = P.SideOpen()
    local first = open and open[1]
    local fp = first and SidePos(first)
    local m = MainCurrent()
    local me = G.PlayerPos()
    if not (fp and m and m.place and me) then return end
    if m.place.map == fp.map or me.map ~= fp.map then return end
    local np = G.Pos(m.place)
    if not np then return end
    local ways = {}
    -- via the hand-in now
    ways[#ways + 1] = { kind = "now", extra = T.Estimate(me, fp) + T.Estimate(fp, np) - T.Estimate(me, np) }
    -- on, then learn a flight path there and fly back
    local near -- a flight path you have by the hand-in
    for _, f in ipairs(T.KnownFlights()) do
        if f.cont == fp.cont and G.Dist(f, fp) < 800 and (not near or G.Dist(f, fp) < G.Dist(near, fp)) then near = f end
    end
    if near and T.UnknownFlightNear then
        -- (one in the zone the plan goes to: Stonetalon Peak, not the
        -- closer Nijel's Point over the border)
        local uf, _, uid = T.UnknownFlightIn(m.place.map, np)
        local up = uf and G.Pos(uf)
        -- (only a flight someone on this account has taken: two flight paths
        -- you have need not be joined - Stonetalon Peak and Ratchet are not,
        -- without the ones in between, and the flight map does not tell)
        -- (no flight path there you do not have yet: no such way)
        local flown = uid and near.id and ns.db.flightTimes and ns.db.flightTimes[uid .. ">" .. near.id]
        if up and up.cont == np.cont and flown and not T.NoPath(uid, near.id) then
            local fly = T.FlightPlan(uid, near.id) or (G.Dist(up, near) * 1.3 / 30)
            ways[#ways + 1] = { kind = "fly", extra = T.Estimate(np, up) + fly + T.Estimate(near, fp),
                fp = { id = uid, name = uf.name, map = uf.map, x = uf.x, y = uf.y }, to = near.name }
        end
    end
    -- on, then home with the hearthstone; the hand-in another time
    local bind = T.Bind()
    ways[#ways + 1] = { kind = "hearth", extra = 0, bind = bind and bind.name, ready = T.HearthReady() }
    return open, m, ways, near and near.name
end

function P.ChooseSide(kind, way)
    local st = ns.cdb.sideTrip
    if not st then return end
    st.asked = true
    st.mode = kind
    local m = MainCurrent()
    st.zone = m and m.place and m.place.map
    if kind == "fly" and way and way.fp then
        -- the flight path to learn on the way back: a stop that stays
        ns.cdb.learnStop = ns.cdb.learnStop or {}
        st.flyFp = way.fp
    end
    if ns.Guide then ns.Guide.dirtyLegs = true end
    ns.RequestUpdate(0)
end

function P.Current()
    if ns.cdb.sideTrip and not P.side then BuildSide() end
    if P.side then
        local open = P.SideOpen() or {}
        local isOpen = {}
        for _, e in ipairs(open) do isOpen[e] = true end
        local any = false
        local sideNext
        for _, e in ipairs(P.side) do
            if not P.EntryDone(e) then
                any = true
                if not isOpen[e] then sideNext = e break end
            end
        end
        if not any then P.EndSide() end
        if sideNext then
            -- (the side trip goes far away, and the plan has work right
            -- here: that first - Chillwind Horns at Everlook before flying
            -- to Darnassus for the side trip)
            local me = G.PlayerPos and G.PlayerPos()
            local sp = sideNext._pos or (sideNext.map and G.Pos(sideNext))
            if me and sp and not sideNext.inside and (sp.cont ~= me.cont or G.Dist(me, sp) > LEAVE_FAR) then
                for i, e in ipairs(P.route) do
                    if not P.EntryDone(e) then
                        local rp = e._pos or (e.map and G.Pos(e))
                        if rp and not e.inside and rp.cont == me.cont and G.ZoneAt(rp) == G.ZoneAt(me) and G.Dist(me, rp) < BEFORE_LEAVE then
                            return e, i
                        end
                        break
                    end
                end
            end
            return sideNext, 0
        end
    end
    for i, e in ipairs(P.route) do
        if not P.EntryDone(e) then
            -- (the next step takes you away, and a quest ready to hand in
            -- is right here: that first - Incendius! to Jalinda Sprig at
            -- Morgan's Vigil before going back into Blackrock Depths, Bartur)
            local h, hi = P.ReadyHere(e)
            if h then return h, hi end
            return e, i
        end
    end
end

-- a quest ready to hand in, its NPC close by (HANDIN_HERE), while the step
-- e is elsewhere (another zone, or far)
local HANDIN_HERE = 120
function P.ReadyHere(e)
    local me = G.PlayerPos and G.PlayerPos()
    if not me or P.CurrentInstance() then return end
    local ep = e._pos or (e.map and G.Pos(e))
    if e.type == "turnin" or (ep and not e.inside and ep.cont == me.cont and G.Dist(me, ep) <= LEAVE_FAR and G.ZoneAt(ep) == G.ZoneAt(me)) then return end
    for i, n in ipairs(P.route) do
        if n.type == "turnin" and not n.inside and n.quest and not P.EntryDone(n) and Q.State(n.quest, n.dungeon) == 2 then
            local p = n._pos or (n.map and G.Pos(n))
            if p and p.cont == me.cont and G.Dist(me, p) <= HANDIN_HERE then return n, i end
        end
    end
end

-- steps done of all the steps for the chosen dungeons: those already done
-- when the route was planned count too, so a new plan does not start at 0
function P.Progress()
    local done = P.doneBefore or 0
    for _, e in ipairs(P.route) do if P.EntryDone(e) then done = done + 1 end end
    return done, (P.doneBefore or 0) + #P.route
end

function P:Init()
    ns:On("PLAYER_LEVEL_UP", function() C_Timer.After(1, function() P:Replan() end) end)
    -- (a start gate opens with XP, late in the level before: look again
    -- when it would change)
    local gateWas
    ns:On("PLAYER_XP_UPDATE", function()
        local level = UnitLevel("player") or 0
        local open
        for _, g in pairs(ns.START_GATE) do
            if level == g.level - 1 then open = (open or "") .. tostring(P.GateOpen(g, level)) end
        end
        if open and open ~= gateWas then gateWas = open; C_Timer.After(1, function() P:Replan() end) end
    end)
    ns:On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(2, CheckFar) end)
    ns:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3, CheckEntering); C_Timer.After(4, CheckFar) end)
    -- Questie builds its database some seconds after login: places get
    -- better then, so analyse again once it is ready
    local tries = 0
    local function WaitQuestie()
        tries = tries + 1
        if ns.Questie.Ready() then
            P.ResetAnalysis()
            P:Replan()
        elseif tries < 12 and QuestieLoader then
            C_Timer.After(5, WaitQuestie)
        end
    end
    C_Timer.After(5, WaitQuestie)
    C_Timer.After(2, function() P:Replan() end)
end
