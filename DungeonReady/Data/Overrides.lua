local _, ns = ...

----------------------------------------------------------------------
-- Hand-made fixes on top of Data\Generated.lua (which is regenerated
-- from the source data and must not be edited by hand).
--
--   npcs   = { key = { id=, name=, map=, x=, y= } }       add/replace NPCs
--   steps  = { DM = { [12] = { x = 40.1, y = 77.3 } } }    patch fields of step #12
--   levels = { [questID] = { questLevel, requiredLevel } }
--   add    = { KEY = { titles = { [q] = "name" }, steps = { ... } } }
--            quests the source data does not have (new in Forever)
----------------------------------------------------------------------
local FIX = {
    npcs = {},
    steps = {},
    levels = {
        [98423] = { 16, 9 },
    },
    add = {
        THANES = {
            titles = { [98423] = "The Treaty of Understanding" },
            steps = {
                -- a stone tablet behind one of the vault doors in the last
                -- room (Reliquary of Kings, where Durgen Dirgehammer is)
                { faction = "Alliance", indoor = true, afterBoss = true, quest = 98423, type = "accept",
                  from = "the Treaty of Understanding tablet",
                  text = "Open the vault doors in the last room (where Durgen Dirgehammer is) and click the Treaty of Understanding tablet behind one of them. Easy to miss - take it before you leave." },
                { faction = "Alliance", map = 1455, npcKey = "n2784", quest = 98423, type = "turnin", x = 39.1, y = 56.2 },
            },
        },
    },
}

-- before the uids are made (ns.BuildData): extra quests into the dungeons
function ns.AddExtraSteps()
    for key, a in pairs(FIX.add) do
        for _, d in ipairs(ns.DUNGEON_LIST or {}) do
            if d.key == key and not d._extraAdded then
                d._extraAdded = true
                d.titles = d.titles or {}
                for q, t in pairs(a.titles or {}) do
                    d.titles[q] = t
                    if ns.QUEST_NAMES then ns.QUEST_NAMES[q] = ns.QUEST_NAMES[q] or t end
                end
                for _, s in ipairs(a.steps) do table.insert(d.steps, s) end
            end
        end
    end
end

function ns.ApplyOverrides()
    for k, n in pairs(FIX.npcs) do ns.NPCS[k] = n end
    for q, l in pairs(FIX.levels) do ns.QUEST_LEVELS[q] = l end
    for key, patch in pairs(FIX.steps) do
        local d = ns.dungeons[key]
        if d then
            for i, fields in pairs(patch) do
                local s = d.steps[i]
                if s then for f, v in pairs(fields) do s[f] = v end end
            end
        end
    end
end
