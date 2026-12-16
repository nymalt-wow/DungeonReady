local _, ns = ...
local Q = {}
ns.Questie = Q

----------------------------------------------------------------------
-- Optional: Questie's database fills the gaps of our own data
-- (levels, prerequisites, and above all WHERE the mobs / objects of a
-- quest objective are). Everything is wrapped in pcall: a Questie update
-- can never break Dungeon Ready.
----------------------------------------------------------------------
local DB, ZoneDB
local function Ready()
    if DB then return true end
    if not QuestieLoader then return false end
    local ok, qdb = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
    local ok2, zdb = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
    if ok and qdb and qdb.QueryQuestSingle and ok2 and zdb then
        DB, ZoneDB = qdb, zdb
        return true
    end
    return false
end
Q.Ready = Ready

local function Query(kind, id, key)
    if not Ready() then return end
    local fn = DB[kind]
    if not fn then return end
    local ok, v = pcall(fn, id, key)
    if ok then return v end
end

-- can you take this quest now? Questie knows more than we do (quests that
-- shut each other out, race and class, groups of prerequisites). nil when
-- Questie is not there or cannot say.
function Q.IsDoable(q)
    if not Ready() or type(DB.IsDoable) ~= "function" then return nil end
    local ok, v = pcall(DB.IsDoable, q)
    if ok and v ~= nil then return v and true or false end
end

function Q.RequiredLevel(q) return Query("QueryQuestSingle", q, "requiredLevel") end
function Q.QuestLevel(q) return Query("QueryQuestSingle", q, "questLevel") end
function Q.QuestName(q) return Query("QueryQuestSingle", q, "name") end

function Q.Prereqs(q)
    local out = {}
    for _, key in ipairs({ "preQuestSingle", "preQuestGroup" }) do
        local v = Query("QueryQuestSingle", q, key)
        if type(v) == "table" then
            for _, id in pairs(v) do if type(id) == "number" and id > 0 then out[#out + 1] = id end end
        end
    end
    return out
end

local function UiMap(areaId)
    local ok, map = pcall(ZoneDB.GetUiMapIdByAreaId, ZoneDB, areaId)
    if ok then return map end
end

-- Group spawn points into camps, return the biggest camps
local RADIUS, MAX = 6, 3
local function Cluster(points)
    local clusters = {}
    for _, p in ipairs(points) do
        local hit
        for _, c in ipairs(clusters) do
            if c.map == p.map and (c.x - p.x) ^ 2 + (c.y - p.y) ^ 2 < RADIUS * RADIUS then hit = c break end
        end
        if hit then
            hit.n, hit.sx, hit.sy = hit.n + 1, hit.sx + p.x, hit.sy + p.y
            hit.x, hit.y = hit.sx / hit.n, hit.sy / hit.n
        else
            clusters[#clusters + 1] = { map = p.map, x = p.x, y = p.y, sx = p.x, sy = p.y, n = 1 }
        end
    end
    table.sort(clusters, function(a, b) return a.n > b.n end)
    local out = {}
    for _, c in ipairs(clusters) do
        if #out < MAX and (c.n >= 2 or #clusters == 1) then out[#out + 1] = { map = c.map, x = c.x, y = c.y, n = c.n } end
    end
    return out
end

local function AddSpawns(points, spawns)
    if type(spawns) ~= "table" then return end
    for areaId, coords in pairs(spawns) do
        local map = UiMap(areaId)
        if map and type(coords) == "table" then
            for _, c in ipairs(coords) do
                if c[1] and c[1] > 0 then points[#points + 1] = { map = map, x = c[1], y = c[2] } end
            end
        end
    end
end

-- Where to do the objectives of quest q: list of { map, x, y } camps
-- (mobs to kill, objects to click, mobs that drop the quest items)
local areaCache = {}
function Q.ObjectiveAreas(q)
    if areaCache[q] ~= nil then return areaCache[q] or nil end
    if not Ready() then return end
    local obj = Query("QueryQuestSingle", q, "objectives")
    local points = {}
    if type(obj) == "table" then
        for _, o in ipairs(obj[1] or {}) do  -- creatures
            AddSpawns(points, Query("QueryNPCSingle", o[1], "spawns"))
        end
        for _, o in ipairs(obj[2] or {}) do  -- objects
            AddSpawns(points, Query("QueryObjectSingle", o[1], "spawns"))
        end
        for _, o in ipairs(obj[3] or {}) do  -- items: who drops them
            for _, npc in ipairs(Query("QueryItemSingle", o[1], "npcDrops") or {}) do
                AddSpawns(points, Query("QueryNPCSingle", npc, "spawns"))
            end
            for _, go in ipairs(Query("QueryItemSingle", o[1], "objectDrops") or {}) do
                AddSpawns(points, Query("QueryObjectSingle", go, "spawns"))
            end
        end
    end
    local areas = #points > 0 and Cluster(points) or nil
    areaCache[q] = areas or false
    return areas
end

-- First spawn of an NPC: { map, x, y }
function Q.NpcSpot(npcID)
    if not npcID or npcID == 0 then return end
    local spawns = Query("QueryNPCSingle", npcID, "spawns")
    if type(spawns) ~= "table" then return end
    for areaId, coords in pairs(spawns) do
        local map = UiMap(areaId)
        local c = coords and coords[1]
        if map and c and c[1] and c[1] > 0 then return { map = map, x = c[1], y = c[2] } end
    end
end
