local _, ns = ...

-- quests of another dungeon done on the same mobs, in the same place, as a
-- quest in your plan: offered to come along even if that dungeon is not
-- chosen (Bartur: Broodling Essence for UBRS while killing for Dragonkin
-- Menace). with = the planned quest; dungeon, quests = what to offer
ns.PAIR_AREA = {
    { with = 4182, dungeon = "UBRS", quests = { 4726 },
      text = "Tinkee Steamboil at Flame Crest gives Broodling Essence - you catch the essence of the Black Broodlings with her Draco-Incarcinatrix 900, out where you kill drakes and wyrmkin for Dragonkin Menace." },
}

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
        -- the class quests of the Sunken Temple (Wowhead Forever guide)
        n9619 = { id = 9619, name = "Torwa Pathfinder", map = 1449, x = 71.6, y = 76.0 },
        n8405 = { id = 8405, name = "Ogtinc", map = 1447, x = 42.4, y = 42.6 },
        n8379 = { id = 8379, name = "Archmage Xylem", map = 1447, x = 29.0, y = 40.0 },
        n8395 = { id = 8395, name = "Sanath Lim-yo", map = 1447, x = 28.1, y = 50.1 },
        n10838 = { id = 10838, name = "Commander Ashlam Valorfist", map = 1422, x = 42.7, y = 84.0 },
        n1854 = { id = 1854, name = "High Priest Thel'danis", map = 1422, x = 52.1, y = 83.3 },
        n10922 = { id = 10922, name = "Greta Mosshoof", map = 1448, x = 51.2, y = 82.1 },
        n6768 = { id = 6768, name = "Lord Jorach Ravenholdt", map = 1416, x = 86.0, y = 78.9 },
        n6176 = { id = 6176, name = "Bath'rah the Windwatcher", map = 1416, x = 80.5, y = 66.9 },
        n14470 = { id = 14470, name = "Impsy", map = 1448, x = 41.4, y = 45.0 },
        n7572 = { id = 7572, name = "Fallen Hero of the Horde", map = 1435, x = 34.3, y = 66.1 },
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
        [8257] = { 52, 50 }, [8253] = { 52, 50 }, [8232] = { 52, 50 }, [8236] = { 52, 50 }, [9053] = { 52, 50 },
        [8418] = { 52, 50 }, [8413] = { 52, 50 }, [8422] = { 52, 50 }, [8425] = { 52, 50 },
        -- the Nekrum chain on (Wowhead: 47 and 51, elite; required not given)
        [2993] = { 47, 45 }, [2994] = { 51, 45 },
        -- Shaw Needs To Know (warcraft.wiki.gg: 53, needs 48)
        [95264] = { 53, 48 },
        [98423] = { 16, 9 }, [96392] = { 15, 13 },
        [2439] = { 47, 40 }, [2440] = { 47, 40 },
        [2963] = { 50, 45 }, [2965] = { 50, 45 },
    },
    -- quests that need another first (not in the source data)
    prereqs = {
        [9051] = { 9052 }, [9053] = { 9051 }, [8231] = { 8153 }, [8232] = { 8231 },
        [8252] = { 8251 }, [8253] = { 8252 }, [8416] = { 8414 }, [8418] = { 8416 },
        [8256] = { 8255 }, [8257] = { 8256 }, [8235] = { 8234 }, [8236] = { 8235 },
        [8413] = { 8412 }, [8422] = { 8421 }, [8424] = { 8423 }, [8425] = { 8424 },
        [2439] = { 2279 }, [2440] = { 2280 },
        [2963] = { 2439 }, [2965] = { 2440 },
        [96392] = { 96391 },
        [95264] = { 95263 }, -- (after Somber News)
        -- Shadowshard Fragments needs nothing first (not missed again)
        [7070] = {}, [7068] = {},
        [2992] = { 2991 }, [2993] = { 2992 }, [2994] = { 2993 },
    },
    -- steps you wait at: the quest giver does something first.
    -- wait = { on = "turnin" of quest `after` | "accept" of this quest,
    --          secs = about how long, npc = who talks, ready = what they say when done }
    waits = {
        -- after Rhapsody's Kalimdor Kocktail (1452) Rhapsody Shindigger mixes
        -- and tastes it (about 30 s, Bartur) before he gives Rhapsody's Tale
        ST = {
            { quest = 1469, type = "accept", wait = { on = "turnin", after = 1452, secs = 30,
                npc = "Rhapsody Shindigger",
                text = "Rhapsody mixes and tastes the kocktail - about 30 seconds. Stay here, then take Rhapsody's Tale from him." } },
        },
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
        -- A Bit of Wet Work (Alcaz Prison): the data has only "take it" and
        -- "hand it in" (Destructoid, own words: 15 Strashaz Soldiers, 8
        -- Strashaz Enchantresses, and Ca'zass's Head from Tidemistress
        -- Ca'zass, the first boss). Where the naga are is not said: the
        -- dungeon's first part (the arrow stays at the island).
        ALCAZ = {
            titles = { [95264] = "Shaw Needs To Know" },
            steps = {
                -- Shaw Needs To Know (warcraft.wiki.gg, ID 95264): from Sully
                -- after Somber News, to Master Mathias Shaw in Stormwind
                { quest = 95264, faction = "Alliance", type = "accept", map = 1445, x = 63.5, y = 42.3, npcKey = "n260271" },
                { quest = 95264, faction = "Alliance", type = "turnin", map = 1453, x = 78.3, y = 70.7, npcKey = "n332" },
                { quest = 96381, faction = "Alliance", type = "do", indoor = true, beforeTurnin = true,
                  text = "Kill 15 Strashaz Soldiers and 8 Strashaz Enchantresses - naga, in Alcaz Prison",
                  tip = "Naga on their way into the prison - kill them as you go." },
                { quest = 96381, faction = "Alliance", type = "do", indoor = true, beforeTurnin = true,
                  text = "Ca'zass's Head - from Tidemistress Ca'zass, the first boss of Alcaz Prison" },
            },
        },
        -- The God Hakkar: the data has only "take it" and "hand it in" - the
        -- egg is filled in the temple (own words, from wowclassicdb/classicdb)
        ST = {
            titles = {
                [9063] = "Torwa Pathfinder", [9052] = "Bloodpetal Poison", [9051] = "Toxic Test", [9053] = "A Better Ingredient",
                [8151] = "The Hunter's Charm", [8153] = "Courser Antlers", [8231] = "Wavethrashing", [8232] = "The Green Drake",
                [8250] = "Magecraft", [8251] = "Magic Dust", [8252] = "The Siren's Coral", [8253] = "Destroy Morphaz",
                [8415] = "Chillwind Point", [8414] = "Dispelling Evil", [8416] = "Inert Scourgestones", [8418] = "Forging the Mightstone",
                [8254] = "Cenarion Aid", [8255] = "Of Coursers We Know", [8256] = "The Ichor of Undeath", [8257] = "Blood of Morphaz",
                [8233] = "A Simple Request", [8234] = "Sealed Azure Bag", [8235] = "Encoded Fragments", [8236] = "The Azure Key",
                [8410] = "Elemental Mastery", [8411] = "Mastering the Elements", [8412] = "Spirit Totem", [8413] = "Da Voodoo",
                [8419] = "An Imp's Request", [8421] = "The Wrong Stuff", [8422] = "Trolls of a Feather",
                [8417] = "A Troubled Spirit", [8423] = "Warrior Kinship", [8424] = "War on the Shadowsworn", [8425] = "Voodoo Feathers",
            },
            steps = {
                -- class quests (level 50, all end in the temple) - Wowhead Forever guide, own words
                { class = "DRUID", quest = 9063, type = "turnin", map = 1449, x = 71.6, y = 76.0, npcKey = "n9619", onlyIfStarted = true },
                { class = "DRUID", quest = 9052, type = "accept", map = 1449, x = 71.6, y = 76.0, npcKey = "n9619" },
                { class = "DRUID", quest = 9052, type = "do", map = 1449, x = 50.0, y = 76.0, text = "8 Gorishi Stings from the wasps at the Gorishi hive, and 8 Bloodcaps from Bloodpetal Sprouts around the crater" },
                { class = "DRUID", quest = 9052, type = "turnin", map = 1449, x = 71.6, y = 76.0, npcKey = "n9619" },
                { class = "DRUID", quest = 9051, type = "accept", map = 1449, x = 71.6, y = 76.0, npcKey = "n9619" },
                { class = "DRUID", quest = 9051, type = "do", map = 1449, x = 38.0, y = 50.0, text = "Use the Devilsaur Barb on a living Devilsaur - no need to kill it, run", tip = "Devilsaurs roam the whole crater, no fixed place - the point is just a start (west side). Hibernate it first." },
                { class = "DRUID", quest = 9051, type = "turnin", map = 1449, x = 71.6, y = 76.0, npcKey = "n9619" },
                { class = "DRUID", quest = 9053, type = "accept", map = 1449, x = 71.6, y = 76.0, npcKey = "n9619" },
                { class = "DRUID", quest = 9053, type = "do", indoor = true, text = "Light the six statues, then kill Atal'alarion and take the Putrid Vine" },
                { class = "DRUID", quest = 9053, type = "turnin", map = 1449, x = 71.6, y = 76.0, npcKey = "n9619" },
                { class = "HUNTER", quest = 8151, type = "turnin", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405", onlyIfStarted = true },
                { class = "HUNTER", quest = 8153, type = "accept", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "HUNTER", quest = 8153, type = "do", map = 1447, x = 51.0, y = 29.0, text = "2 Perfect Courser Antlers from Mosshoof Coursers (a low drop)" },
                { class = "HUNTER", quest = 8153, type = "turnin", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "HUNTER", quest = 8231, type = "accept", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "HUNTER", quest = 8231, type = "do", map = 1447, x = 86.0, y = 32.0, text = "6 Wavethrasher Scales from the Wavethrashers along the east coast" },
                { class = "HUNTER", quest = 8231, type = "turnin", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "HUNTER", quest = 8232, type = "accept", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "HUNTER", quest = 8232, type = "do", indoor = true, text = "Kill Morphaz (after Jammal'an) and take the Tooth of Morphaz" },
                { class = "HUNTER", quest = 8232, type = "turnin", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "MAGE", quest = 8250, type = "turnin", map = 1447, x = 28.1, y = 50.1, npcKey = "n8395", onlyIfStarted = true, tip = "Ask Sanath Lim-yo to send you up to Archmage Xylem - dismount first." },
                { class = "MAGE", quest = 8251, type = "accept", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "MAGE", quest = 8251, type = "do", map = 1447, x = 55.0, y = 28.0, text = "10 Glittering Dust from the Blood Elf Surveyors and Reclaimers east of Xylem" },
                { class = "MAGE", quest = 8251, type = "turnin", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "MAGE", quest = 8252, type = "accept", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "MAGE", quest = 8252, type = "do", map = 1447, x = 38.0, y = 52.0, text = "6 Enchanted Coral from the Spitelash Sirens at the Ruins of Eldarath" },
                { class = "MAGE", quest = 8252, type = "turnin", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "MAGE", quest = 8253, type = "accept", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "MAGE", quest = 8253, type = "do", indoor = true, text = "Kill Morphaz (after Jammal'an) and take the Arcane Shard" },
                { class = "MAGE", quest = 8253, type = "turnin", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "PALADIN", quest = 8415, type = "turnin", map = 1422, x = 42.7, y = 84.0, npcKey = "n10838", onlyIfStarted = true, faction = "Alliance" },
                { class = "PALADIN", quest = 8414, type = "accept", map = 1422, x = 42.7, y = 84.0, npcKey = "n10838", faction = "Alliance" },
                { class = "PALADIN", quest = 8414, type = "do", map = 1422, x = 46.0, y = 52.0, text = "20 Minion's Scourgestones from undead in Western Plaguelands - wear the Argent Dawn Commission. Any undead there will do: the point is one good spot", faction = "Alliance", tip = "No commission? Argent Officer Pureheart next to Ashlam gives one." },
                { class = "PALADIN", quest = 8414, type = "turnin", map = 1422, x = 52.1, y = 83.3, npcKey = "n1854", faction = "Alliance" },
                { class = "PALADIN", quest = 8416, type = "accept", map = 1422, x = 52.1, y = 83.3, npcKey = "n1854", faction = "Alliance" },
                { class = "PALADIN", quest = 8416, type = "turnin", map = 1422, x = 42.7, y = 84.0, npcKey = "n10838", faction = "Alliance" },
                { class = "PALADIN", quest = 8418, type = "accept", map = 1422, x = 42.7, y = 84.0, npcKey = "n10838", faction = "Alliance" },
                { class = "PALADIN", quest = 8418, type = "do", indoor = true, text = "2 of each Voodoo Feather - Amber, Blue and Green - from the six troll minibosses", faction = "Alliance" },
                { class = "PALADIN", quest = 8418, type = "turnin", map = 1422, x = 42.7, y = 84.0, npcKey = "n10838", faction = "Alliance" },
                { class = "PRIEST", quest = 8254, type = "turnin", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405", onlyIfStarted = true },
                { class = "PRIEST", quest = 8255, type = "accept", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "PRIEST", quest = 8255, type = "do", map = 1447, x = 51.0, y = 29.0, text = "4 Healthy Courser Glands from Mosshoof Coursers" },
                { class = "PRIEST", quest = 8255, type = "turnin", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "PRIEST", quest = 8256, type = "accept", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "PRIEST", quest = 8256, type = "do", map = 1422, x = 46.0, y = 52.0, text = "An Ichor of Undeath - from the auction house, or from undead in Western Plaguelands" },
                { class = "PRIEST", quest = 8256, type = "turnin", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "PRIEST", quest = 8257, type = "accept", map = 1447, x = 42.4, y = 42.6, npcKey = "n8405" },
                { class = "PRIEST", quest = 8257, type = "do", indoor = true, text = "Kill Morphaz (after Jammal'an) and take the Blood of Morphaz" },
                { class = "PRIEST", quest = 8257, type = "turnin", map = 1448, x = 51.2, y = 82.1, npcKey = "n10922", text = "Greta Mosshoof at the Emerald Sanctuary in Felwood - not back to Ogtinc" },
                { class = "ROGUE", quest = 8233, type = "turnin", map = 1416, x = 86.0, y = 78.9, npcKey = "n6768", onlyIfStarted = true },
                { class = "ROGUE", quest = 8234, type = "accept", map = 1416, x = 86.0, y = 78.9, npcKey = "n6768" },
                { class = "ROGUE", quest = 8234, type = "do", map = 1447, x = 44.0, y = 22.0, text = "Pick-pocket Timbermaw Shamans until you get the Sealed Azure Bag (killing them costs Timbermaw reputation)" },
                { class = "ROGUE", quest = 8234, type = "turnin", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379", tip = "Sanath Lim-yo sends you up to Xylem." },
                { class = "ROGUE", quest = 8235, type = "accept", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "ROGUE", quest = 8235, type = "do", map = 1447, x = 71.0, y = 27.0, text = "10 Encoded Fragments - pick-pocket the beasts and oozes of north-east Azshara" },
                { class = "ROGUE", quest = 8235, type = "turnin", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "ROGUE", quest = 8236, type = "accept", map = 1447, x = 29.0, y = 40.0, npcKey = "n8379" },
                { class = "ROGUE", quest = 8236, type = "do", indoor = true, text = "Kill Morphaz (after Jammal'an) and take the Azure Key" },
                { class = "ROGUE", quest = 8236, type = "turnin", map = 1416, x = 86.0, y = 78.9, npcKey = "n6768", text = "Lord Jorach Ravenholdt - not Xylem" },
                { class = "SHAMAN", quest = 8410, type = "turnin", map = 1416, x = 80.5, y = 66.9, npcKey = "n6176", onlyIfStarted = true, faction = "Horde" },
                { class = "SHAMAN", quest = 8411, type = "accept", map = 1416, x = 80.5, y = 66.9, npcKey = "n6176", faction = "Alliance" },
                { class = "SHAMAN", quest = 8411, type = "turnin", map = 1416, x = 80.5, y = 66.9, npcKey = "n6176", faction = "Alliance", tip = "Bring Elemental Earth, Fire, Air and Water (the auction house)." },
                { class = "SHAMAN", quest = 8412, type = "accept", map = 1416, x = 80.5, y = 66.9, npcKey = "n6176" },
                { class = "SHAMAN", quest = 8412, type = "do", map = 1422, x = 32.0, y = 62.0, text = "8 Bloodshot Spider Eyes and 8 Thick Black Claws - spiders, black bears and Carrion Vultures" },
                { class = "SHAMAN", quest = 8412, type = "turnin", map = 1416, x = 80.5, y = 66.9, npcKey = "n6176" },
                { class = "SHAMAN", quest = 8413, type = "accept", map = 1416, x = 80.5, y = 66.9, npcKey = "n6176" },
                { class = "SHAMAN", quest = 8413, type = "do", indoor = true, text = "2 of each Voodoo Feather - Amber, Blue and Green - from the six troll minibosses" },
                { class = "SHAMAN", quest = 8413, type = "turnin", map = 1416, x = 80.5, y = 66.9, npcKey = "n6176" },
                { class = "WARLOCK", quest = 8419, type = "turnin", map = 1448, x = 41.4, y = 45.0, npcKey = "n14470", onlyIfStarted = true, tip = "Bring a Felcloth." },
                { class = "WARLOCK", quest = 8421, type = "accept", map = 1448, x = 41.4, y = 45.0, npcKey = "n14470" },
                { class = "WARLOCK", quest = 8421, type = "do", map = 1448, x = 49.0, y = 21.0, text = "10 Rotting Wood from the treants of Irontree Woods, and 4 Bloodvenom Essence from Tainted Oozes near Impsy" },
                { class = "WARLOCK", quest = 8421, type = "turnin", map = 1448, x = 41.4, y = 45.0, npcKey = "n14470" },
                { class = "WARLOCK", quest = 8422, type = "accept", map = 1448, x = 41.4, y = 45.0, npcKey = "n14470" },
                { class = "WARLOCK", quest = 8422, type = "do", indoor = true, text = "2 of each Voodoo Feather - Amber, Blue and Green - from the six troll minibosses" },
                { class = "WARLOCK", quest = 8422, type = "turnin", map = 1448, x = 41.4, y = 45.0, npcKey = "n14470" },
                { class = "WARRIOR", quest = 8417, type = "turnin", map = 1435, x = 34.3, y = 66.1, npcKey = "n7572", onlyIfStarted = true },
                { class = "WARRIOR", quest = 8423, type = "accept", map = 1435, x = 34.3, y = 66.1, npcKey = "n7572" },
                { class = "WARRIOR", quest = 8423, type = "do", map = 1419, x = 51.5, y = 53.2, text = "Kill 7 Helboars" },
                { class = "WARRIOR", quest = 8423, type = "turnin", map = 1435, x = 34.3, y = 66.1, npcKey = "n7572" },
                { class = "WARRIOR", quest = 8424, type = "accept", map = 1435, x = 34.3, y = 66.1, npcKey = "n7572" },
                { class = "WARRIOR", quest = 8424, type = "do", map = 1419, x = 65.0, y = 30.0, text = "Kill 20 Shadowsworn Adepts, 10 Cultists and 20 Thugs at the Shadowsworn cave" },
                { class = "WARRIOR", quest = 8424, type = "turnin", map = 1435, x = 34.3, y = 66.1, npcKey = "n7572" },
                { class = "WARRIOR", quest = 8425, type = "accept", map = 1435, x = 34.3, y = 66.1, npcKey = "n7572" },
                { class = "WARRIOR", quest = 8425, type = "do", indoor = true, text = "2 of each Voodoo Feather - Amber, Blue and Green - from the six troll minibosses" },
                { class = "WARRIOR", quest = 8425, type = "turnin", map = 1435, x = 34.3, y = 66.1, npcKey = "n7572" },
                { quest = 3528, type = "do", indoor = true, beforeTurnin = true, where = "Sanctum of the Fallen God",
                  text = "Fill the Egg of Hakkar: summon the Avatar of Hakkar in the Sanctum of the Fallen God and kill him",
                  tip = "In the middle of the Sanctum, use the Egg of Hakkar to start it. Kill the Hakkari Bloodkeepers and put out the four flames with their Hakkari Blood - then the Avatar comes. After he dies, use the egg again (or the Essence of Hakkar he drops) until it is the Filled Egg of Hakkar - before you leave." },
            },
        },
        -- the Mallet of Zul'Farrak: no quest, an item you make - it summons
        -- Gahz'rilla in Zul'Farrak (the quest Gahz'rilla). Optional, asked
        -- when you choose Zul'Farrak. Done by what is in your bags.
        ZF = {
            titles = { [MALLET] = "Mallet of Zul'Farrak", [2992] = "The Divination", [2993] = "Return to the Hinterlands", [2994] = "Saving Sharpbeak" },
            steps = {
                { map = 1425, x = 48.0, y = 67.0, quest = MALLET, type = "do", where = "Altar of Zul (top)",
                  text = "Kill Qiaga the Keeper at the top of the Altar of Zul - loot the Sacred Mallet",
                  haveItem = { 9241, 9240 },
                  tip = "A level 50 elite with a healer at her side - bring a group." },
                { map = 1425, x = 59.0, y = 77.0, quest = MALLET, type = "do", where = "Altar of Jintha'Alor",
                  text = "Right-click the Sacred Mallet by the Altar of Jintha'Alor, on the top tier of Jintha'Alor",
                  haveItem = { 9240 },
                  tip = "Elites (level 45-51) all the way up. Alone: mount up and run past them, die near the top and resurrect up there." },
                -- Nekrum's Medallion: the follow-up at the same man, after his ritual
                { quest = 2992, faction = "Alliance", type = "accept", map = 1419, x = 66.9, y = 19.5, npcKey = "n8022",
                  text = "The Divination - from Thadius Grimshade, right after Nekrum's Medallion" },
                { quest = 2992, faction = "Alliance", type = "turnin", map = 1419, x = 66.9, y = 19.5, npcKey = "n8022",
                  text = "Wait for Thadius Grimshade's ritual (about 15 seconds), then hand it in to him",
                  tip = "He does the divination on the spot - stay by him." },
                -- then back to the Hinterlands, and Sharpbeak at the top of
                -- Jintha'Alor (Wowhead, own words) - the Ancient Egg for the
                -- Sunken Temple is up there too: one trip
                { quest = 2993, faction = "Alliance", type = "accept", map = 1419, x = 66.9, y = 19.5, npcKey = "n8022",
                  text = "Return to the Hinterlands - from Thadius Grimshade" },
                { quest = 2993, faction = "Alliance", type = "turnin", map = 1425, x = 9.8, y = 44.5, npcKey = "n5636",
                  text = "Gryphon Master Talonaxe, in the cave behind the gryphons at Aerie Peak",
                  -- (with the Sunken Temple chosen too: In Search of The Temple
                  -- and To The Hinterlands first - it ends at Aerie Peak, so the
                  -- one trip up there does both; else you go up twice)
                  afterStep = { quest = 1449, type = "turnin" } },
                { quest = 2994, faction = "Alliance", type = "accept", map = 1425, x = 9.8, y = 44.5, npcKey = "n5636",
                  text = "Saving Sharpbeak - from Gryphon Master Talonaxe (level 51, a group helps)" },
                { quest = 2994, faction = "Alliance", type = "do", map = 1425, x = 59.0, y = 77.0, where = "Vile Priestess Hexx",
                  text = "Top of Jintha'Alor: kill Vile Priestess Hexx for Hexx's Key - she walks between the altar and the cave",
                  tip = "|cffe8b04aBefore you pull:|r bring a healer - she hexes and polymorphs, and a hexed healer hurts: stand so you can break her line of sight when she casts. She walks a round between the altar and the cave, so she can join a fight you are already in. Only one key drops - it opens the cage for the whole group. Then: into the cave behind the altar for the Ancient Egg, if you have that quest.",
                  objective = "key",
                  tipNoItem = { items = { 9240, 9241 }, unlessDone = 2770, text = "|cffe8b04aNo Mallet of Zul'Farrak yet?|r Get the Sacred Mallet from Qiaga the Keeper at the Altar of Zul (west of here, elite) first - it is used at the altar up here, so it fits this trip. It summons Gahz'rilla in Zul'Farrak." }, },
                { quest = 2994, faction = "Alliance", type = "do", map = 1425, x = 53.0, y = 66.5, where = "Sharpbeak's Cage",
                  text = "Open Sharpbeak's Cage - the cave north of the altar (two elite guards at the way in)",
                  tip = "|cffe8b04aBefore you go in:|r two elite guards stand at the way in - pull them one at a time. Whoever has Hexx's Key opens the cage, for the whole group. Then: done at the top - back to Gryphon Master Talonaxe.", objective = "sharpbeak",
                  afterStep = { quest = 4787, type = "do" } },
                { quest = 2994, faction = "Alliance", type = "turnin", map = 1425, x = 9.8, y = 44.5, npcKey = "n5636",
                  text = "Back to Gryphon Master Talonaxe" },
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
    -- the Ancient Egg after Vile Priestess Hexx (Saving Sharpbeak), when you have both
    for _, key in ipairs({ "ST" }) do
        local d = ns.dungeons[key]
        for _, st in ipairs(d and d.steps or {}) do
            if st.quest == 4787 and st.type == "do" then
                st.afterStep = { quest = 2994, type = "do", objective = "key" }
                st.factionTip = { Horde = "Horde: Revantusk Village has six quests up here too (the extra Jintha'Alor (Horde)) - take them first, same climb. Hitah'ya by the egg is the one Recover the Key! asks for." }
                st.tipNoItem = { items = { 9240, 9241 }, unlessDone = 2770, text = "|cffe8b04aNo Mallet of Zul'Farrak yet?|r Get the Sacred Mallet from Qiaga the Keeper at the Altar of Zul (west of here, elite) first - it is used at the altar up here, so it fits this trip. It summons Gahz'rilla in Zul'Farrak." }
                st.text = "Pick up the Ancient Egg - in the cave behind the altar at the top of Jintha'Alor, at the far end"
                st.tip = "Hitah'ya the Keeper, an elite, walks a round by the egg with two guards - pull them before you loot. Then: out again and north to Sharpbeak's cave, if you have Saving Sharpbeak."
            end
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
    -- places given on the Eastern Kingdoms map in Blackrock Mountain (Pyron,
    -- Bodley, the Scarshield Quartermaster): there are no roads on that map,
    -- and the nearest zone came out as Elwynn Forest - the way in from
    -- Burning Steppes instead (one walk through to the Searing Gorge side)
    local function InBRM(t)
        if t.map == 1415 and t.x and t.y and math.abs(t.x - 48) < 3 and math.abs(t.y - 65.5) < 3.5 then
            -- (where it really is: the arrow goes there once you are at the
            -- way in - Overmaster Pyron down in the mountain)
            t.brmReal = { map = 1415, x = t.x, y = t.y }
            t.map, t.x, t.y = 1428, 29.5, 37.6
            t.where = t.where or "Blackrock Mountain"
            return true
        end
    end
    for _, d in ipairs(ns.DUNGEON_LIST) do
        for _, st in ipairs(d.steps or {}) do InBRM(st) end
    end
    -- spread-out objectives: the spots are one camp, the area is all of it -
    -- add the other places too, so the arrow takes you to the nearest
    -- (Chillwind Horns: the chimaeras south of Everlook as well as north)
    for _, d in ipairs(ns.DUNGEON_LIST) do
        for _, st in ipairs(d.steps or {}) do
            if st.spots and st.area and #st.area > 0 then
                for _, a in ipairs(st.area) do
                    local close = false
                    for _, sp in ipairs(st.spots) do
                        if math.abs(sp[1] - a[1]) < 3 and math.abs(sp[2] - a[2]) < 3 then close = true break end
                    end
                    if not close then st.spots[#st.spots + 1] = { a[1], a[2] } end
                end
            end
        end
    end
    for _, n in pairs(ns.NPCS or {}) do InBRM(n) end
    -- Overmaster Pyron walks the corridor in front of the Blackrock Depths
    -- door (Bartur stood there: Burning Steppes 26.2, 23.3 - the data had
    -- him a kilometre off)
    local pyron = { map = 1428, x = 26.2, y = 23.3 }
    for _, st in ipairs(ns.dungeons.BRD and ns.dungeons.BRD.steps or {}) do
        if st.quest == 4262 and st.type == "do" then st.brmReal = pyron end
    end
    if ns.NPCS and ns.NPCS.n9026 then ns.NPCS.n9026.brmReal = pyron end
    -- Watch Yer Back (Alcaz Prison): Sully walks out of the inn after Our Man
    -- in Theramore - the one to talk to is out by the arrow; a Sully shows
    -- up in the inn again, but that is not him (Bartur, December 2026)
    for _, st in ipairs(ns.dungeons.DM and ns.dungeons.DM.steps or {}) do
        -- The Defias Brotherhood: the Defias Traitor is an escort - one at a time
        if st.quest == 155 and st.type == "accept" then
            st.tip = "He waits at Sentinel Hill and walks you to the Defias hideout in Moonbrook - keep him alive on the way.\nNot there? Someone is walking him now. He is back at Sentinel Hill as soon as they are done: about 4 minutes if no one stops them, up to about 10 with fights. Wait by the tower - or ask to join their group: with the quest and close by, you get it too."
        end
        if st.quest == 155 and st.type == "do" then
            st.text = "Walk the Defias Traitor to Moonbrook"
            st.tip = "Keep him alive on the way."
        end
    end
    -- Not this dungeon's to collect: The Challenge (the long Tier 0.5 line,
    -- end-game, needs 58) and A Binding Contract (a Blacksmithing recipe
    -- hand-in). Not on Wowhead's Forever list of BRD dungeon quests, and
    -- not wanted in the guide (Bartur, January 2027)
    -- Also end-game lines (Bartur, January 2027): the Ahn'Qiraj opening in
    -- the Sunken Temple, Lord Valthalak / Anthion (Tier 0.5 - but Dead
    -- Man's Plea stays: Wowhead lists it for Stratholme), the Shen'dralar
    -- class books, Quel'Serrar and the Shen'dralar treasure in Dire Maul
    local VALTH = { 8962, 8970, 8985 }
    local NOT_HERE = {
        -- (Ever After: came with the new Questie export, not on Wowhead's
        -- Forever list for BRD)
        BRD = { 9015, 7604, 82062 },
        ST = { 8301, 8303, 8305, 8519, 8555, 8733 },
        DIREMAUL = { 7462, 7498, 7499, 7500, 7501, 7502, 7503, 7504, 7505, 7506, 7508, 7877,
                     8947, 8948, 8949, 8950, 8967, 8990, unpack(VALTH) },
        SCHOLO = { 8969, 8992, unpack(VALTH) },
        STRAT = { 8968, 8991, unpack(VALTH) },
        UBRS = { 8966, 8989, 8995, unpack(VALTH) },
    }
    for key, qs in pairs(NOT_HERE) do
        local d = ns.dungeons[key]
        if d and d.steps then
            local out = {}
            for _, q in ipairs(qs) do out[q] = true end
            for i = #d.steps, 1, -1 do
                if out[d.steps[i].quest] then table.remove(d.steps, i) end
            end
            local plan = ns.GUIDE_PLAN and ns.GUIDE_PLAN[key]
            if plan then for q in pairs(out) do plan[q] = nil end end
        end
    end
    -- The Restless Souls (first part, from Alen at Light's Hope): only to find
    -- Egan - done as soon as you have it. The second part (same name, from
    -- Egan) is the one with the ghosts in Stratholme (Bartur, January 2027)
    for _, st in ipairs(ns.dungeons.STRAT and ns.dungeons.STRAT.steps or {}) do
        if st.quest == 5281 and st.type == "turnin" then
            st.tip = "Nothing to do first - this part is only to find Egan (his hut in the north-west, near Terrordale). He gives you the second part, with the ghosts in Stratholme."
        end
    end
    for _, st in ipairs(ns.dungeons.ALCAZ and ns.dungeons.ALCAZ.steps or {}) do
        if st.quest == 95196 and (st.type == "do" or st.type == "turnin") then
            st.tip = "Sully walks out of the inn after Our Man in Theramore - meet him out by the graveyard, where the arrow points (63.5, 42.3). A Sully shows up in the inn again, but that one is not for this quest."
        end
        -- (the short answer in the talk is chosen for you: hold Shift to read it all)
        if st.quest == 95196 and st.type == "do" then st.gossip = "just give me my assignment" end
        -- The Return of the King?: Jaina's guard is a Theramore Guard like
        -- all the others - marked by his own ID only, and where he stands
        if st.quest == 95198 and st.type == "do" then
            st.idOnly = true
            st.tip = "The guard to relieve stands at the top of Jaina's tower (66.3, 49.4) - not the Theramore Guards at the gate. Only he gets the mark; up there, Target takes the closest guard: him."
        end
    end
    -- State Secrets: three of them for the one Document Box (Stormwind,
    -- Orgrimmar, Booty Bay) - you hand it in once. Your city's is planned;
    -- the Booty Bay one only if you take it there yourself.
    for _, d in ipairs({ ns.dungeons.ALCAZ }) do
        for _, st in ipairs(d and d.steps or {}) do
            if st.quest == 96379 then st.onlyIfStarted = true end
            if (st.quest == 96377 or st.quest == 96376) and st.type == "turnin" then
                st.tip = "One Document Box, one State Secrets: here, or in Booty Bay instead - not both."
            end
        end
    end
    -- Mason Connery (Alcaz Prison): The Man in the Iron Chains is handed in
    -- to him at the very bottom of the dungeon; then he walks out and waits
    -- by the way out, just before the stairs up - the follow-up More Valuable
    -- Than Gold is taken from him there (Bartur, December 2026)
    for _, st in ipairs(ns.dungeons.ALCAZ and ns.dungeons.ALCAZ.steps or {}) do
        if st.quest == 96335 and st.type == "accept" then
            st.tip = "Mason Connery is at the very bottom of the dungeon, by the last boss - talk to him there. You come back down to him with the key."
        end
        if st.quest == 96335 and st.type == "turnin" then
            st.tip = "Back down to Mason Connery at the very bottom, by the last boss - hand it in before you leave. Then he walks to the way out: talk to him again there."
        end
        if st.quest == 96337 and st.type == "turnin" then
            st.tip = "Connery's Trunk: upstairs in the Moonbrook inn, the middle room (43.4, 67.8)."
        end
        if st.quest == 96337 and st.type == "do" then
            st.tip = "The inn in Moonbrook, Westfall (43.4, 67.8): upstairs, the middle room, in the corner - click the loose floorboard (the piece of wood behind the box). Connery's Trunk is the end of the quest."
        end
        if st.quest == 96337 and st.type == "accept" then
            st.tip = "After the hand-in Mason walks out: he waits by the way out, right before the stairs up and out of the dungeon. Take the follow-up from him there, on your way out. It ends in Westfall: Connery's Trunk upstairs in the Moonbrook inn (43.4, 67.8). In a group: all take it before he leaves."
        end
    end
    -- Franclorn Forgewright: only the dead see him (Dark Iron Legacy). Die in
    -- the lava at the end of the chain, run back as a spirit, then rise on
    -- the platform beside it (Martin's run)
    local FRANCLORN = { map = 1428, x = 28.95, y = 28.79 }
    local DIE = { map = 1428, x = 27.63, y = 24.46, text = "Jump into the lava here, at the end of the chain" }
    local RISE = { map = 1428, x = 27.49, y = 25.52, text = "Resurrect here - on the platform, out of the lava" }
    for _, st in ipairs(ns.dungeons.BRD and ns.dungeons.BRD.steps or {}) do
        if (st.quest == 3801 and (st.type == "accept" or st.type == "turnin")) or (st.quest == 3802 and st.type == "accept") then
            st.map, st.x, st.y = FRANCLORN.map, FRANCLORN.x, FRANCLORN.y
            st.ghost, st.rise = true, RISE
            if st.quest == 3801 and st.type == "accept" then st.dieAt = DIE end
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
