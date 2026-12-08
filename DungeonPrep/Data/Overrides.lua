local _, ns = ...

----------------------------------------------------------------------
-- Hand-made fixes on top of Data\Generated.lua (which is regenerated
-- from the source data and must not be edited by hand).
--
--   npcs   = { key = { id=, name=, map=, x=, y= } }       add/replace NPCs
--   steps  = { DM = { [12] = { x = 40.1, y = 77.3 } } }    patch fields of step #12
--   levels = { [questID] = { questLevel, requiredLevel } }
----------------------------------------------------------------------
local FIX = {
    npcs = {},
    steps = {},
    levels = {},
}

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
