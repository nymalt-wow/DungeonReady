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
-- buffs from a quest you sit through and may end yourself (a vision you
-- cannot move in): a button to end it ("Farsen's Far Sight")
ns.CANCEL_AURAS = {
    ["Farsen's Far Sight"] = "Seen enough? The quest is done when the vision starts.",
}

-- fields for steps, by their text (a tip where the step needs patience)
local CAGE_TIP = "Cage open already? Wait a few minutes until it closes, then open it again for the credit - kill some trolls while you wait."
local BY_TEXT = {
    ZF = {
        ["Use First Witherbark Cage"]  = { tip = CAGE_TIP, tipNear = true, arrowTip = "Cage open? Wait until it closes, then open it" },
        ["Use Second Witherbark Cage"] = { tip = CAGE_TIP, tipNear = true, arrowTip = "Cage open? Wait until it closes, then open it" },
        ["Use Third Witherbark Cage"]  = { tip = CAGE_TIP, tipNear = true, arrowTip = "Cage open? Wait until it closes, then open it" },
    },
}

local MALLET = 9000240 -- (not a real quest: our own number for the mallet)
ns.MALLET_QUEST = MALLET
-- optional parts you are asked about when you choose the dungeon
ns.OPTION_ASK = {
    ZF = { quest = MALLET, haveItem = { 9240 }, text = "Zul'Farrak: also get the Mallet of Zul'Farrak?\n\nIt summons Gahz'rilla, for the quest Gahz'rilla. Only one in the group needs it - and getting it takes a group (elites)." },
}
if ns.GUIDE_PLAN and ns.GUIDE_PLAN.ZF then ns.GUIDE_PLAN.ZF[MALLET] = "o" end
-- (and the quest it is for says so)
if ns.QUEST_NOTES then
    ns.QUEST_NOTES[2770] = ns.QUEST_NOTES[2770] or { text = "Needs the Mallet of Zul'Farrak - used at the gong inside to summon Gahz'rilla. Only one in the group needs it." }
end

local FIX = {
    -- clearer texts (the source data only says the container): by the text
    texts = {
        ULDA = {
            ["Shattered Necklace Topaz - in Conspicuous Urn"] =
                "Shattered Necklace Topaz - in Conspicuous Urn, in the room of the Lost Dwarves (Baelog). Easy to walk past",
        },
    },
    npcs = {
        -- positions checked against comments and old maps: confirm in game
        n7292 = { id = 7292, name = "Dinita Stonemantle", map = 1455, x = 35.6, y = 60.4 },
        n3009 = { id = 3009, name = "Bena Winterhoof", map = 1456, x = 46.9, y = 33.6 },
        n5770 = { id = 5770, name = "Nara Wildmane", map = 1456, x = 75.6, y = 31.2 },
        n2916 = { id = 2916, name = "Historian Karnik", map = 1455, x = 77.5, y = 11.8 },
    },
    steps = {},
    levels = {
        [98423] = { 16, 9 }, [96392] = { 15, 13 },
        [2439] = { 47, 40 }, [2440] = { 47, 40 },
        [2963] = { 50, 45 }, [2965] = { 50, 45 },
    },
    -- quests that need another first (not in the source data)
    prereqs = {
        [2439] = { 2279 }, [2440] = { 2280 },
        [2963] = { 2439 }, [2965] = { 2440 },
        [96392] = { 96391 },
    },
    -- steps you wait at: the quest giver does something first.
    -- wait = { on = "turnin" of quest `after` | "accept" of this quest,
    --          secs = about how long, npc = who talks, ready = what they say when done }
    waits = {
        ULDA = {
            -- after Restoring the Necklace (2204) Talvash goes into his house
            -- for a spell focus (about 30 s), then offers the next part
            { quest = 2361, type = "accept", wait = { on = "turnin", after = 2204, secs = 29,
                npc = "Talvash del Kissel", ready = "Fantastic",
                text = "Talvash goes into his house to fetch something. Stay here - talk to him when he is back out." } },
            -- then he restores the necklace (about 20 s) before you can hand it in
            { quest = 2361, type = "turnin", wait = { on = "accept", secs = 18,
                npc = "Talvash del Kissel", ready = "Success",
                text = "Talvash is restoring the necklace. Stay here - hand it in when he is done." } },
        },
    },
    add = {
        -- the Mallet of Zul'Farrak: no quest, an item you make - it summons
        -- Gahz'rilla in Zul'Farrak (the quest Gahz'rilla). Optional, asked
        -- when you choose Zul'Farrak. Done by what is in your bags.
        ZF = {
            titles = { [MALLET] = "Mallet of Zul'Farrak" },
            steps = {
                { map = 1425, x = 48.0, y = 67.0, quest = MALLET, type = "do", where = "Altar of Zul (top)",
                  text = "Kill Qiaga the Keeper at the top of the Altar of Zul - loot the Sacred Mallet",
                  haveItem = { 9241, 9240 },
                  tip = "A level 50 elite with a healer at her side - bring a group." },
                { map = 1425, x = 59.0, y = 77.0, quest = MALLET, type = "do", where = "Altar of Jintha'Alor",
                  text = "Right-click the Sacred Mallet by the Altar of Jintha'Alor, on the top tier of Jintha'Alor",
                  haveItem = { 9240 },
                  tip = "Elites (level 45-51) all the way up. Alone: mount up and run past them, die near the top and resurrect up there." },
            },
        },
        THANES = {
            titles = { [98423] = "The Treaty of Understanding", [96392] = "Farsen's Watch" },
            steps = {
                -- Farsen gives this with Old Ironforge Incursion: a vision you
                -- get by talking to him (not in the source data)
                { faction = "Alliance", map = 1426, npcKey = "n264936", quest = 96392, type = "accept", x = 64.9, y = 58.5 },
                { faction = "Alliance", map = 1426, npcKey = "n264936", quest = 96392, type = "do", x = 64.9, y = 58.5,
                  text = "Talk to Earthseer Farsen again and choose \"Earthseer, please share your far sight with me\"",
                  gossip = "share your far sight" },
                { faction = "Alliance", map = 1426, npcKey = "n264936", quest = 96392, type = "turnin", x = 64.9, y = 58.5 },
                -- a stone tablet behind one of the vault doors in the last
                -- room (Reliquary of Kings, where Durgen Dirgehammer is)
                { faction = "Alliance", indoor = true, afterBoss = true, quest = 98423, type = "accept",
                  from = "the Treaty of Understanding tablet",
                  text = "Open the vault doors in the last room (where Durgen Dirgehammer is) and click the Treaty of Understanding tablet behind one of them. Easy to miss - take it before you leave." },
                { faction = "Alliance", map = 1455, npcKey = "n2784", quest = 98423, type = "turnin", x = 39.1, y = 56.2 },
            },
        },
        -- the Platinum Discs: the reward voucher and the talk that ends the
        -- chain in town (Seeing What Happens in Tanaris is only a tip)
        ULDA = {
            titles = { [2439] = "The Platinum Discs", [2440] = "The Platinum Discs",
                       [2963] = "Portents of Uldum", [2965] = "Portents of Uldum" },
            steps = {
                { faction = "Alliance", map = 1455, npcKey = "n5387", quest = 2439, type = "accept", x = 69.9, y = 18.6 },
                { faction = "Alliance", map = 1455, npcKey = "n7292", quest = 2439, type = "turnin", x = 35.6, y = 60.4,
                  text = "to Dinita Stonemantle in the Vault (the bank) - pick your potions" },
                { faction = "Alliance", map = 1455, npcKey = "n5387", quest = 2963, type = "accept", x = 69.9, y = 18.6 },
                { faction = "Alliance", map = 1455, npcKey = "n2916", quest = 2963, type = "turnin", x = 77.5, y = 11.8,
                  text = "to Historian Karnik in the Hall of Explorers",
                  tip = "Next: Seeing What Happens, at the Uldum gates in southern Tanaris (group quest). Take it if you are heading that way." },
                { faction = "Horde", map = 1456, npcKey = "n3978", quest = 2440, type = "accept", x = 34.4, y = 46.9 },
                { faction = "Horde", map = 1456, npcKey = "n3009", quest = 2440, type = "turnin", x = 46.9, y = 33.6,
                  text = "to Bena Winterhoof, the alchemy trainer - pick your potions" },
                { faction = "Horde", map = 1456, npcKey = "n3978", quest = 2965, type = "accept", x = 34.4, y = 46.9 },
                { faction = "Horde", map = 1456, npcKey = "n5770", quest = 2965, type = "turnin", x = 75.6, y = 31.2,
                  text = "to Nara Wildmane on the Elder Rise",
                  tip = "Next: Seeing What Happens, at the Uldum gates in southern Tanaris (group quest). Take it if you are heading that way." },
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
    for q, p in pairs(FIX.prereqs) do ns.QUEST_PREREQS[q] = p end
    for key, list in pairs(FIX.waits) do
        local d = ns.dungeons[key]
        for _, w in ipairs(list) do
            ns.waitQuests = ns.waitQuests or {}
            ns.waitQuests[w.wait.after or w.quest] = true
            ns.waitQuests[w.quest] = true
            for _, st in ipairs(d and d.steps or {}) do
                if st.quest == w.quest and st.type == w.type then st.wait = w.wait end
            end
        end
    end
    for key, list in pairs(FIX.texts) do
        local d = ns.dungeons[key]
        for _, st in ipairs(d and d.steps or {}) do
            if st.text and list[st.text] then st.text = list[st.text] end
        end
    end
    for key, list in pairs(BY_TEXT) do
        local d = ns.dungeons[key]
        for _, st in ipairs(d and d.steps or {}) do
            local f = st.text and list[st.text]
            if f then for k, v in pairs(f) do st[k] = v end end
        end
    end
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
