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

-- fields for steps by quest and place ("quest:x:y"): steps with the same
-- text that are for different objectives (the Shen'dralar pylons)
local BY_PLACE = {
    MARA = {
        -- (places as players give them)
        ["92914:43.7:34.7"] = { text = "Western pylon: use the Shen'dralar Pylon", x = 43.6, y = 34.8 },
        ["92914:73.6:23.1"] = { text = "Eastern pylon: use the Shen'dralar Pylon", x = 73.5, y = 23.0 },
        ["92914:47.4:77.3"] = { text = "Temple pylon: find and use it, by the temple", x = 47.4, y = 77.7 },
    },
}

-- a quest's own steps out in the world, written anew (the source data has
-- them in the wrong order or misses some): replaces its "do" steps
-- the Khans are friendly spirits until the amulet is used on them
local KHAN_TIP = "A friendly (green) spirit until you use the Amulet of Spirits on it: Target button, use the amulet from your bags, kill it, loot the gem."
local REDO = {
    MARA = {
        -- The Pariah's Instructions: the Nameless Prophet's amulet, then the
        -- five Khans (three in the caves, one inside on each side), their
        -- gems make the Amulet of Union (Wowhead comments, own words).
        -- Places in the caves are rough: the caves have no map of their own here.
        [7067] = {
            { type = "do", cave = "door", map = 1443, x = 28.0, y = 62.0, where = "The Nameless Prophet", targets = { "n13718" }, haveItem = { 17757, 17758 },
              text = "Kill the Nameless Prophet for the Amulet of Spirits - he walks just inside the stone door into the caves",
              tip = "An elite. He only drops the amulet while you have the quest - read the Pariah's Instructions first (right-click the parchment in your bags)." },
            { type = "do", anyOrder = true, cave = "middle", map = 1443, x = 29.6, y = 60.6, where = "Spirit of Kolk", targets = { "n13742" }, haveItem = { 17761, 17758 },
              text = "Spirit of Kolk (the first Khan): straight down the middle passage - no crystals, centaur statues - he stands at the far end, in front of the room for the scepter portal",
              tip = KHAN_TIP },
            { type = "do", anyOrder = true, cave = "purple", map = 1443, x = 28.0, y = 57.5, where = "Spirit of Gelk", targets = { "n13741" }, haveItem = { 17762, 17758 },
              text = "Spirit of Gelk (the second Khan): the passage with purple crystals - among the rock elementals just outside the purple portal",
              tip = KHAN_TIP },
            { type = "do", anyOrder = true, cave = "orange", map = 1443, x = 33.4, y = 66.4, where = "Spirit of Magra", targets = { "n13740" }, haveItem = { 17763, 17758 },
              text = "Spirit of Magra (the third Khan): the passage with orange crystals - by the stairs just before the orange portal",
              tip = KHAN_TIP },
            { type = "do", indoor = true, wing = "purple", targets = { "n13739" }, haveItem = { 17764, 17758 },
              text = "Inside, purple side: Spirit of Maraudos (the fourth Khan) - not far from the entrance",
              tip = KHAN_TIP .. " He starts walking when you come in - be quick, or reset the instance." },
            { type = "do", indoor = true, wing = "orange", targets = { "n13738" }, haveItem = { 17765, 17758 },
              text = "Inside, orange side: Spirit of Veng (the fifth Khan) - he wanders near the end of the orange side, towards Razorlash",
              tip = KHAN_TIP .. " He starts walking when you come in, and can take long to come back." },
            -- (when the last gem drops - wherever that is: after the others)
            { type = "do", last = true, afterBoss = true, text = "Put the five gems together with the Amulet of Spirits: the Amulet of Union",
              tip = "With all five gems: right-click any one of them in your bags." },
        },

        -- Vyletongue Corruption: fill the vial outside first, then the vines
        -- inside (the source data has them the other way round)
        [7041] = {
            { type = "do", cave = "orange", objective = "cerulean vial", map = 1443, x = 33.2, y = 65.7, where = "Orange Crystal Pool",
              text = "Fill the Coated Cerulean Vial at the big pool with orange crystals, on the way to the orange entrance" },
            { type = "do", indoor = true, wing = "orange", objective = "vylestem", targets = { "n13696" },
              text = "Inside, orange side: use the Filled Cerulean Vial on plants with red and orange leaves, kill the Noxxious Scion that comes out - 8 times" },
        },
        [7029] = {
            { type = "do", cave = "orange", objective = "cerulean vial", map = 1443, x = 33.2, y = 65.7, where = "Orange Crystal Pool",
              text = "Fill the Coated Cerulean Vial at the big pool with orange crystals, on the way to the orange entrance" },
            { type = "do", indoor = true, wing = "orange", objective = "vylestem", targets = { "n13696" },
              text = "Inside, orange side: use the Filled Cerulean Vial on plants with red and orange leaves, kill the Noxxious Scion that comes out - 8 times" },
        },
        -- Rot and Regret: the vial inside, then put out the burning tree by
        -- Woodwyrd (not Woodwyrd himself) - Wowhead comments, own words
        [93404] = {
            { type = "do", indoor = true, wing = "falls", afterBoss = "last", objective = "earth song water", text = "Vial of Earth Song Water - after Princess Theradras: jump from the bridge in her room into the pool, the vial is at the round water geyser under the stone bridge, east side",
              tip = "Talk to Zaetar's Spirit first - the jump takes you down out of the Princess's room. Rotgrip swims in the pool - you do not have to kill him." },
            { type = "do", objective = "extinguished", map = 2652, x = 69.7, y = 71.8, where = "Burning tree",
              text = "Back to Woodwyrd: put out the big burning tree to his left - not Woodwyrd himself",
              tip = "Use the vial from your bags with the tree targeted: it does not work on Woodwyrd.", tipNear = true },
        },
        -- Powering the Pylons: the sieve first, then the crystals, then
        -- the two pylons, nearest first (comments on Wowhead, own words)
        [96018] = {
            { type = "do", map = 2652, x = 46.2, y = 78.0, where = "Mana Sieve",
              text = "Get the Mana Sieve - top floor of the big temple. Do this first: the pylons need it",
              tip = "Stairs inside at 48.1, 80.9 - up, then right: the silver bowl of glowing water.", tipNear = { 2652, 47, 79, 250 } },
            { type = "do", map = 2652, x = 37.6, y = 46.3, where = "Unstable Mana Rift",
              itemNeed = { id = 255667, n = 8, orObjectives = { "Western Pylon", "Eastern Pylon" } },
              text = "Catch 8 Coalesced Mana Crystals: run into the blue orbs an Unstable Mana Rift throws out (4 per pylon). Do not attack the rift",
              tip = "No rift here? Others around Shen'dralar: 45.7, 38.7 - 50.7, 36.8 - 48.9, 43.1 - 38.2, 52.6 - 45.8, 54.5 - 43.1, 59.2 - 51.0, 65.9 - 57.4, 78.4." },
            { type = "do", anyOrder = true, map = 2652, x = 43.6, y = 34.8, where = "Western pylon",
              text = "Western pylon: use the Pile of Pylon Parts (4 crystals), then run through the orbs it throws out",
              tip = "2 Pylon Protectors guard it - they are back in 20-30 seconds.", tipNear = true,
              classTip = { ROGUE = "The parts work in stealth: repair it without pulling them.", DRUID = "The parts work in Prowl: repair it without pulling them." } },
            { type = "do", anyOrder = true, map = 2652, x = 73.5, y = 23.0, where = "Eastern pylon",
              text = "Eastern pylon: use the Pile of Pylon Parts (4 crystals), then run through the orbs it throws out",
              tip = "3 Pylon Protectors guard it - they are back in 20-30 seconds.", tipNear = true,
              classTip = { ROGUE = "The parts work in stealth: repair it without pulling them.", DRUID = "The parts work in Prowl: repair it without pulling them." } },
        },
    },
}

-- where a step from the source data is: in the caves (cave =) or on a
-- side inside (wing =) - by quest, step type and words of its text
local WHERE = {
    MARA = {
        { quest = 7044, type = "accept", cave = "orange", text = "Legends of Maraudon from Cavindra - she stands in a pool on the orange way" },
        { quest = 7070, type = "do", cave = "purple" }, { quest = 7068, type = "do", cave = "purple" },
        { quest = 7044, words = "Celebrian Diamond", wing = "purple" },
        { quest = 7044, words = "Celebrian Rod", wing = "orange" },
        { quest = 7044, type = "turnin", wing = "falls" }, { quest = 7046, wing = "falls" },
        { quest = 7064, type = "do", wing = "falls" }, { quest = 7065, type = "do", wing = "falls" },
        -- (Zaetar's Spirit only comes when Princess Theradras is dead)
        { quest = 7066, type = "accept", wing = "falls", afterBoss = true, text = "Zaetar's Spirit appears when Princess Theradras is dead" }, { quest = 96776, type = "do", wing = "falls" },
    },
}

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
        -- stood by him in game (Bartur, December 2026)
        n13717 = { id = 13717, name = "Centaur Pariah", map = 1443, x = 48.9, y = 87.1 },
        -- The Pariah's Instructions: found by name too (the Target button)
        n13718 = { id = 13718, name = "The Nameless Prophet" },
        n13742 = { id = 13742, name = "Spirit of Kolk" }, n13741 = { id = 13741, name = "Spirit of Gelk" },
        n13740 = { id = 13740, name = "Spirit of Magra" }, n13739 = { id = 13739, name = "Spirit of Maraudos" },
        n13738 = { id = 13738, name = "Spirit of Veng" },
        n12225 = { id = 12225, name = "Celebras the Cursed" },
        -- Timbermaw Hold (the extra)
        n11554 = { id = 11554, name = "Grazle", map = 1448, x = 51.0, y = 85.0 },
        n15395 = { id = 15395, name = "Nafien", map = 1448, x = 64.8, y = 8.2 },
        n11556 = { id = 11556, name = "Salfa", map = 1452, x = 27.8, y = 34.6 },
        n7153 = { id = 7153, name = "Deadwood Warrior" }, n7155 = { id = 7155, name = "Deadwood Pathfinder" },
        n7154 = { id = 7154, name = "Deadwood Gardener" }, n7156 = { id = 7156, name = "Deadwood Den Watcher" },
        n7157 = { id = 7157, name = "Deadwood Avenger" }, n7158 = { id = 7158, name = "Deadwood Shaman" },
        n7439 = { id = 7439, name = "Winterfall Shaman" }, n7440 = { id = 7440, name = "Winterfall Den Watcher" },
        n7438 = { id = 7438, name = "Winterfall Ursa" },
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
        -- Shadowshard Fragments needs nothing first (not missed again)
        [7070] = {}, [7068] = {},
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
        -- Legends of Maraudon: Celebras the Redeemed only comes when Celebras
        -- the Cursed is dead (the data had no step for it)
        MARA = {
            steps = {
                { quest = 7044, type = "do", indoor = true, wing = "falls", beforeTurnin = true, untilTurnin = true,
                  targets = { "n12225" },
                  text = "Kill Celebras the Cursed - Celebras the Redeemed appears where he falls: talk to him",
                  tip = "With both the Celebrian Rod and the Celebrian Diamond in your bags. He has adds, roots and casts Wrath." },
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
    for key, quests in pairs(REDO) do
        for _, d in ipairs(ns.DUNGEON_LIST or {}) do
            if d.key == key and not d._redone then
                d._redone = true
                for q, list in pairs(quests) do
                    local keep, at, faction = {}, nil, nil
                    for _, o in ipairs(d.steps) do
                        if o.quest == q then faction = faction or o.faction end
                        if not (o.quest == q and o.type == "do") then
                            if o.quest == q and o.type == "turnin" and not at then at = #keep + 1 end
                            keep[#keep + 1] = o
                        end
                    end
                    at = at or #keep + 1
                    for i, s0 in ipairs(list) do
                        local s = {}
                        for k, v in pairs(s0) do s[k] = v end
                        s.quest = q
                        s.faction = s.faction or faction -- (the quest's own side)
                        table.insert(keep, at + i - 1, s)
                    end
                    d.steps = keep
                end
            end
        end
    end
    for key, a in pairs(FIX.add) do
        for _, d in ipairs(ns.DUNGEON_LIST or {}) do
            if d.key == key and not d._extraAdded then
                d._extraAdded = true
                d.titles = d.titles or {}
                for q, t in pairs(a.titles or {}) do
                    d.titles[q] = t
                    if ns.QUEST_NAMES then ns.QUEST_NAMES[q] = ns.QUEST_NAMES[q] or t end
                end
                for _, s in ipairs(a.steps) do
                    -- (a missing part of a quest we have: before its hand-in)
                    local at
                    if s.beforeTurnin then
                        for i, o in ipairs(d.steps) do
                            if o.quest == s.quest and o.type == "turnin" then at = i break end
                        end
                    end
                    if at then table.insert(d.steps, at, s) else table.insert(d.steps, s) end
                end
            end
        end
    end
end

function ns.ApplyOverrides()
    for k, n in pairs(FIX.npcs) do ns.NPCS[k] = n end
    -- (and the steps at those NPCs stand where they now stand)
    for _, d in pairs(ns.dungeons) do
        for _, st in ipairs(d.steps or {}) do
            local n = st.npcKey and FIX.npcs[st.npcKey]
            if n then st.map, st.x, st.y = n.map, n.x, n.y end
        end
    end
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
    for key, list in pairs(WHERE) do
        local d = ns.dungeons[key]
        for _, st in ipairs(d and d.steps or {}) do
            for _, w in ipairs(list) do
                if st.quest == w.quest and (not w.type or st.type == w.type)
                    and (not w.words or (st.text or ""):find(w.words, 1, true)) then
                    st.cave = w.cave or st.cave
                    st.wing = w.wing or st.wing
                    if w.afterBoss then st.afterBoss = true end
                    if w.text then st.text = w.text end
                end
            end
        end
    end
    for key, list in pairs(BY_PLACE) do
        local d = ns.dungeons[key]
        for _, st in ipairs(d and d.steps or {}) do
            local f = st.quest and st.x and list[("%d:%s:%s"):format(st.quest, st.x, st.y)]
            if f then for k, v in pairs(f) do st[k] = v end end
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
