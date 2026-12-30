local _, ns = ...

----------------------------------------------------------------------
-- Extras: quest chains worth doing on the way, not tied to a dungeon.
-- They are chosen in the dungeon list like a dungeon (section "Extras")
-- and planned into the same trip. Not chosen, the guide still points out
-- the next step when you pass it.
--
-- Cozy Sleeping Bag (WoW Forever, level 14): quest IDs and spots from
-- Wowhead's guide (Dec 2026), texts in our own words.
----------------------------------------------------------------------
local A, H = "Alliance", "Horde"
table.insert(ns.DUNGEON_LIST, {
    key = "SLEEPBAG",
    name = "Cozy Sleeping Bag",
    extra = true,
    levels = "14+",
    minLevel = 14,
    maxLevel = 60,
    icon = "Interface\\Icons\\INV_Misc_Bag_10",
    reward = "3% more experience while rested in it, and a 12-slot bag",
    -- the whole chain on foot (Alliance, recorded in game), and with a mount
    -- (est on a step: seconds on foot from the step before, recorded;
    -- trip = plus a journey that depends on how you travel)
    duration = "about 1 h 20 min on foot, less with a mount",
    titles = {
        [79007] = "...and that note you found", [79008] = "...and that note you found",
        [79192] = "Stepping Stones", [79980] = "Scramble", [79974] = "Wet Job",
        [79975] = "Eagle's Fist", [79976] = "This Must Be The Place",
    },
    steps = {
        -- 1: the burned remains in your own land
        { faction = A, quest = 79008, type = "accept", map = 1436, x = 37.4, y = 50.7, where = "Burned-Out Remains",
          text = "Click the Burned-Out Remains in the wrecked cart at Alexston Farmstead" },
        { faction = H, quest = 79007, type = "accept", map = 1413, x = 46.4, y = 73.9, where = "Burned-Out Remains",
          text = "Click the Burned-Out Remains by the burnt tower south of Camp Taurajo" },
        -- 2: the "twin" spot in the other land
        { faction = A, quest = 79008, type = "turnin", map = 1413, x = 46.4, y = 73.9, where = "Burned-Out Remains",
          est = 526, trip = true, estNote = "from Ratchet",
          text = "Hand it in at the Burned-Out Remains by the burnt tower south of Camp Taurajo" },
        { faction = H, quest = 79007, type = "turnin", map = 1436, x = 37.4, y = 50.7, where = "Burned-Out Remains",
          text = "Hand it in at the Burned-Out Remains in the wrecked cart at Alexston Farmstead" },
        { faction = A, quest = 79192, type = "accept", map = 1413, x = 46.4, y = 73.9, where = "Wooden board",
          text = "Click the wooden board on the post right next to the remains (the yellow !)" },
        { faction = H, quest = 79192, type = "accept", map = 1436, x = 37.4, y = 50.7, where = "Wooden board",
          text = "Click the wooden board on the post right next to the remains (the yellow !)" },
        -- 3: Stonetalon, the abandoned camp
        { quest = 79192, type = "turnin", map = 1442, x = 40.6, y = 52.4, where = "Pocket Litter", est = { [A] = 1084 },
          text = "Pocket Litter on top of a box in the abandoned camp (the path starts north-east of Sun Rock Retreat)" },
        { quest = 79980, type = "accept", map = 1442, x = 40.6, y = 52.4, where = "Pocket Litter",
          text = "From the Pocket Litter" },
        -- 4: the mound up the hill
        { quest = 79980, type = "turnin", map = 1442, x = 39.6, y = 49.8, where = "Mound of Dirt", est = 70,
          text = "Climb the hill straight north of the camp and jump over to the Mound of Dirt" },
        { quest = 79974, type = "accept", map = 1442, x = 39.6, y = 49.8, where = "Mound of Dirt",
          text = "From the Mound of Dirt" },
        -- 5: Loch Modan dam
        { quest = 79974, type = "turnin", map = 1432, x = 49.4, y = 12.9, where = "Eagle Figurine",
          est = 504, trip = true, estNote = "to Stonetalon Peak, and from Thelsamar",
          text = "On the dam: get onto the carved heads that face the Wetlands, the Eagle Figurine is there",
          tip = "Do not run off the heads on the Wetlands side: some spots kill you even at full health." },
        { quest = 79975, type = "accept", map = 1432, x = 49.4, y = 12.9, where = "Eagle Figurine",
          text = "From the Eagle Figurine" },
        -- 6: Thoradin's Wall
        { quest = 79975, type = "turnin", map = 1417, x = 22.5, y = 24.1, where = "Messenger Bag", est = 891,
          text = "Up on Thoradin's Wall, at its west end - you climb up from a cart by the wall",
          -- (the how-to when you are there)
          nearText = "Climb up from the cart:\n"
              .. "1. Jump onto the barrel by the cart\n"
              .. "2. Then onto the cart's right side rail - walk up it\n"
              .. "3. Over to the left, to the wooden ladder\n"
              .. "4. Jump up and along the wall to the bag",
          -- (only while you are still by the dam)
          tip = "Down from the dam: walk slowly backwards off the heads onto the ledge, turn and jump into the river (or walk out by the North Gate Pass).\n"
              .. "Died? The Spirit Healer in the Wetlands is quicker than the corpse run - keep away from the crocodiles while weak.",
          tipNear = { 1432, 49.4, 12.9, 500 } },
        { quest = 79976, type = "accept", map = 1417, x = 22.5, y = 24.1, where = "Messenger Bag",
          text = "From the Messenger Bag" },
        { quest = 79976, type = "turnin", map = 1417, x = 22.5, y = 24.1, where = "Hastily Rolled-Up Satchel",
          text = "The Hastily Rolled-Up Satchel just below the bag - your sleeping bag" },
    },
})
for q, t in pairs(ns.DUNGEON_LIST[#ns.DUNGEON_LIST].titles) do
    if ns.QUEST_NAMES then ns.QUEST_NAMES[q] = ns.QUEST_NAMES[q] or t end
    if ns.QUEST_LEVELS then ns.QUEST_LEVELS[q] = ns.QUEST_LEVELS[q] or { 14, 14 } end
end

----------------------------------------------------------------------
-- Onyxia's Lair attunement, Alliance (UNDER DEVELOPMENT): the chain from
-- Wowhead's guide (Dec 2026), texts in our own words. Places of steps
-- inside Blackrock Depths / Upper Blackrock Spire are put at the way into
-- Blackrock Mountain from Burning Steppes. Adjusted as we play it.
----------------------------------------------------------------------
do
local BRM = { map = 1428, x = 29.5, y = 37.6 } -- into Blackrock Mountain
local HELENDIS = { map = 1428, x = 85.6, y = 69.0 }
local MAXWELL = { map = 1428, x = 84.6, y = 68.8 }
local SOLOMON = { map = 1433, x = 24.8, y = 44.2 }
local BOLVAR = { map = 1453, x = 80.0, y = 38.6 }
local GATES = { map = 1453, x = 71.2, y = 89.0 }
local HALEH = { map = 1452, x = 54.6, y = 51.2 }
local function S(q, t, at, where, text, extra)
    local s = { faction = A, quest = q, type = t, map = at.map, x = at.x, y = at.y, where = where, text = text }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
table.insert(ns.DUNGEON_LIST, {
    key = "ONYATTUNE",
    name = "Onyxia attunement",
    dev = true,
    extra = true,
    levels = "48+",
    minLevel = 48,
    maxLevel = 60,
    icon = "Interface\\Icons\\INV_Jewelry_Talisman_11",
    reward = "The Drakefire Amulet - the key to Onyxia's Lair. Through Blackrock Depths and Upper Blackrock Spire (group).",
    duration = "many sessions - two dungeons on the way",
    titles = {
        [4182] = "Dragonkin Menace", [4183] = "The True Masters", [4184] = "The True Masters", [4185] = "The True Masters",
        [4186] = "The True Masters", [4223] = "The True Masters", [4224] = "The True Masters",
        [4241] = "Marshal Windsor", [4242] = "Abandoned Hope", [4264] = "A Crumpled Up Note", [4282] = "A Shred of Hope",
        [4322] = "Jail Break!", [6402] = "Stormwind Rendezvous", [6403] = "The Great Masquerade",
        [6501] = "The Dragon's Eye", [6502] = "Drakefire Amulet",
    },
    steps = {
        -- Burning Steppes: the dragonkin
        S(4182, "accept", HELENDIS, "Helendis Riverhorn", "Helendis Riverhorn at Morgan's Vigil"),
        S(4182, "do", { map = 1428, x = 80.0, y = 45.0 }, "Eastern Burning Steppes",
          "Kill black dragonkin in eastern Burning Steppes: 15 Broodlings, 10 Dragonspawn, 4 Wyrmkin and 1 Black Drake"),
        S(4182, "turnin", HELENDIS, "Helendis Riverhorn", "Back to Helendis Riverhorn"),
        -- The True Masters: letters back and forth
        S(4183, "accept", HELENDIS, "Helendis Riverhorn", "Helendis gives you a letter"),
        S(4183, "turnin", SOLOMON, "Magistrate Solomon", "Magistrate Solomon in Lakeshire"),
        S(4184, "accept", SOLOMON, "Magistrate Solomon", "Solomon's plea for help"),
        S(4184, "turnin", BOLVAR, "Highlord Bolvar Fordragon", "Highlord Bolvar Fordragon in Stormwind Keep"),
        S(4185, "accept", BOLVAR, "Highlord Bolvar Fordragon", "From Bolvar"),
        S(4185, "do", BOLVAR, "Lady Katrana Prestor", "Speak with Lady Katrana Prestor, beside Bolvar"),
        S(4185, "turnin", BOLVAR, "Highlord Bolvar Fordragon", "Then back to Bolvar"),
        S(4186, "accept", BOLVAR, "Highlord Bolvar Fordragon", "Bolvar's decree"),
        S(4186, "turnin", SOLOMON, "Magistrate Solomon", "Bring the decree to Solomon in Lakeshire"),
        S(4223, "accept", SOLOMON, "Magistrate Solomon", "From Solomon"),
        S(4223, "turnin", MAXWELL, "Marshal Maxwell", "Marshal Maxwell at Morgan's Vigil"),
        S(4224, "accept", MAXWELL, "Marshal Maxwell", "From Maxwell"),
        S(4224, "do", { map = 1428, x = 65.0, y = 23.6 }, "Ragged John",
          "Speak with Ragged John in the cave north of the Ruins of Thaurissan"),
        S(4224, "turnin", MAXWELL, "Marshal Maxwell", "Back to Maxwell"),
        -- Blackrock Depths: Marshal Windsor
        S(4241, "accept", MAXWELL, "Marshal Maxwell", "From Maxwell"),
        S(4241, "turnin", BRM, "Marshal Windsor", "Inside Blackrock Depths: Windsor's cell in the Detention Block, to the right soon after you come in", { runOf = "BRD" }),
        S(4242, "accept", BRM, "Marshal Windsor", "From Windsor in his cell", { runOf = "BRD" }),
        S(4242, "turnin", MAXWELL, "Marshal Maxwell", "Tell Maxwell at Morgan's Vigil"),
        S(4264, "accept", BRM, "A Crumpled Up Note", "A Crumpled Up Note drops in Blackrock Depths (or from Quarry Slaves outside) after Abandoned Hope", { runOf = "BRD" }),
        S(4264, "turnin", BRM, "Marshal Windsor", "Bring it to Windsor in his cell (a group)", { runOf = "BRD" }),
        S(4282, "accept", BRM, "Marshal Windsor", "From Windsor", { runOf = "BRD" }),
        S(4282, "do", BRM, "Blackrock Depths",
          "Inside Blackrock Depths: kill General Angerforge and Golem Lord Argelmach for Windsor's lost information", { runOf = "BRD" }),
        S(4282, "turnin", BRM, "Marshal Windsor", "Back to Windsor", { runOf = "BRD" }),
        S(4322, "accept", BRM, "Marshal Windsor", "Jail Break! - from Windsor", { runOf = "BRD" }),
        S(4322, "do", BRM, "Blackrock Depths", "Get Windsor out alive - keep the mobs off him", { runOf = "BRD" }),
        S(4322, "turnin", MAXWELL, "Marshal Maxwell", "Back to Maxwell at Morgan's Vigil"),
        -- Stormwind: the masquerade
        S(6402, "accept", MAXWELL, "Marshal Maxwell", "From Maxwell"),
        S(6402, "turnin", GATES, "Reginald Windsor", "At the gates of Stormwind: speak with Squire Rowe, he calls Reginald Windsor"),
        S(6403, "accept", GATES, "Reginald Windsor", "From Reginald Windsor at the gates"),
        S(6403, "do", BOLVAR, "Stormwind Keep", "Walk with Windsor to Stormwind Keep and fight the dragonkin when Lady Prestor shows who she is"),
        S(6403, "turnin", BOLVAR, "Highlord Bolvar Fordragon", "Bolvar in Stormwind Keep"),
        -- Winterspring and Upper Blackrock Spire
        S(6501, "accept", BOLVAR, "Highlord Bolvar Fordragon", "From Bolvar"),
        S(6501, "turnin", HALEH, "Haleh", "Haleh in Winterspring - through Mazthoril: the rune in the cave takes you up to her",
          { tip = "Or jump down to her from the cliff near 53.7, 52.1, on a mount." }),
        S(6502, "accept", HALEH, "Haleh", "From Haleh"),
        S(6502, "do", BRM, "Upper Blackrock Spire", "Inside Upper Blackrock Spire: kill General Drakkisath, the last boss, and loot him", { runOf = "UBRS" }),
        S(6502, "turnin", HALEH, "Haleh", "Back to Haleh: the Drakefire Amulet"),
    },
})
for q, t in pairs(ns.DUNGEON_LIST[#ns.DUNGEON_LIST].titles) do
    if ns.QUEST_NAMES then ns.QUEST_NAMES[q] = ns.QUEST_NAMES[q] or t end
end
-- (the first one from level 48, as the game shows it; the rest from the game/Questie)
if ns.QUEST_LEVELS then ns.QUEST_LEVELS[4182] = ns.QUEST_LEVELS[4182] or { 54, 48 } end
end

----------------------------------------------------------------------
-- Timbermaw Hold: safe through the tunnel (Felwood - Moonglade and
-- Winterspring). At Unfriendly the furbolgs in the tunnel leave you be.
-- Quests from Wowhead (Forever), texts in our own words. In development.
----------------------------------------------------------------------
do
local GRAZLE = { map = 1448, x = 51.0, y = 85.0 }
local NAFIEN = { map = 1448, x = 64.8, y = 8.2 }
local SALFA = { map = 1452, x = 27.8, y = 34.6 }
local FEATHERS = "Got 5 Deadwood Headdress Feathers? They drop from Deadwood furbolgs - hand them in here for +50 (as often as you like)."
local function S(q, t, at, where, text, extra)
    local s = { quest = q, type = t, map = at.map, x = at.x, y = at.y, where = where, text = text }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
table.insert(ns.DUNGEON_LIST, {
    key = "TIMBERMAW",
    name = "Timbermaw Hold: safe passage",
    dev = true,
    extra = true,
    levels = "45+",
    minLevel = 45,
    maxLevel = 60,
    icon = "Interface\\Icons\\INV_Misc_Head_Centaur_01",
    reward = "Unfriendly with Timbermaw - safe through the tunnel to Moonglade and Winterspring.",
    duration = "about an hour - depends on where you start",
    titles = {
        [8460] = "Timbermaw Ally", [8462] = "Speak to Nafien", [8461] = "Deadwood of the North", [8465] = "Speak to Salfa",
        [8464] = "Winterfall Activity",
    },
    steps = {
        S(8460, "accept", GRAZLE, "Grazle", "Grazle, just south of the Emerald Sanctuary", { npcKey = "n11554" }),
        S(8460, "do", { map = 1448, x = 48.5, y = 88.5 }, "Deadwood camp",
          "Kill 6 Deadwood Warriors, 6 Pathfinders and 6 Gardeners - just southwest of Grazle",
          { targets = { "n7153", "n7155", "n7154" }, tip = "Keep the Deadwood Headdress Feathers they drop." }),
        S(8460, "turnin", GRAZLE, "Grazle", "Back to Grazle", { npcKey = "n11554", tip = FEATHERS }),
        S(8462, "accept", GRAZLE, "Grazle", "Grazle sends you north to Nafien", { npcKey = "n11554" }),
        S(8462, "turnin", NAFIEN, "Nafien", "Nafien, outside the way into Timbermaw Hold in the north of Felwood", { npcKey = "n15395" }),
        S(8461, "accept", NAFIEN, "Nafien", "From Nafien", { npcKey = "n15395" }),
        S(8461, "do", { map = 1448, x = 61.5, y = 10.5 }, "Felpaw Village",
          "Kill 6 Deadwood Den Watchers, 6 Avengers and 6 Shamans in Felpaw Village, just west of Nafien",
          { targets = { "n7156", "n7157", "n7158" }, tip = "Level 55 quest: they hit harder than the ones in the south - a group helps." }),
        S(8461, "turnin", NAFIEN, "Nafien", "Back to Nafien", { npcKey = "n15395", tip = FEATHERS }),
        S(8465, "accept", NAFIEN, "Nafien", "Speak to Salfa - through the tunnel to Winterspring (optional, +25)", { npcKey = "n15395" }),
        S(8465, "do", { map = 1448, x = 61.5, y = 10.5 }, "Felpaw Village",
          "Before the tunnel - Unfriendly with Timbermaw Hold: kill more Deadwood furbolgs (5 reputation each) until you are",
          { needRep = { id = 576, standing = 3 }, tip = "At Unfriendly the furbolgs in the tunnel do not attack you." }),
        S(8465, "turnin", SALFA, "Salfa", "Salfa, outside the tunnel on the Winterspring side", { npcKey = "n11556" }),
        -- more reputation in Winterspring (for later, if you want it)
        S(8464, "accept", SALFA, "Salfa", "Winterfall Activity - from Salfa", { npcKey = "n11556" }),
        S(8464, "do", { map = 1452, x = 67.5, y = 36.0 }, "Winterfall Village",
          "Kill 8 Winterfall Shamans, 8 Den Watchers and 8 Ursas - Winterfall Village, east of Everlook is the best spot",
          { targets = { "n7439", "n7440", "n7438" }, tip = "Keep the Winterfall Spirit Beads they drop: 5 to Salfa for +50, as often as you like." }),
        S(8464, "turnin", SALFA, "Salfa", "Back to Salfa", { npcKey = "n11556" }),
    },
    -- (what "grow reputation" is: left for later when you go straight on)
    later = { 8461, 8465, 8464 },
})
if ns.QUEST_LEVELS then
    for _, q in ipairs({ 8460 }) do ns.QUEST_LEVELS[q] = ns.QUEST_LEVELS[q] or { 48, 45 } end
    for _, q in ipairs({ 8462, 8461, 8465, 8464 }) do ns.QUEST_LEVELS[q] = ns.QUEST_LEVELS[q] or { 55, 45 } end
end
if ns.QUEST_PREREQS then
    ns.QUEST_PREREQS[8462] = ns.QUEST_PREREQS[8462] or { 8460 }
    ns.QUEST_PREREQS[8461] = ns.QUEST_PREREQS[8461] or { 8462 }
    ns.QUEST_PREREQS[8465] = ns.QUEST_PREREQS[8465] or { 8462 }
    ns.QUEST_PREREQS[8464] = ns.QUEST_PREREQS[8464] or { 8465 }
end
end

-- reputation shown in its own small window while you do these quests
-- (/dr rep shows or hides it any time)
ns.REP_TRACK = ns.REP_TRACK or {}
ns.REP_TRACK.TIMBERMAW = {
    dungeonKey = "TIMBERMAW", faction = 576, name = "Timbermaw Hold", perKill = 5, killName = "Deadwood furbolgs",
    notes = { [3] = "Safe through the tunnel", [4] = "Talk and trade in the tunnel, Kernda's totem quests", [5] = "More from the Timbermaw quartermaster" },
    safeAt = 3, safeText = "Safe through the tunnel",
    show = { 3, 4, 5 },
    quests = { { 8460, 150 }, { 8462, 25 }, { 8461, 150 }, { 8465, 25 }, { 8464, 150 } },
    -- what you carry that can be handed in: per so many, so much
    turnIn = { { item = 21377, per = 5, rep = 50, name = "Deadwood Headdress Feathers", short = "Feathers", at = "Grazle or Nafien",
                 places = { { "Grazle", 1448, 51.0, 85.0 }, { "Nafien", 1448, 64.8, 8.2 } } },
               { item = 21383, per = 5, rep = 50, name = "Winterfall Spirit Beads", short = "Beads", at = "Salfa",
                 places = { { "Salfa", 1452, 27.8, 34.6 } } } },
    -- ritual totems (drops): one-time hand-ins to Kernda inside the tunnel,
    -- only from Neutral (Wowhead / classicdb / Forever guides)
    totems = { { item = 20741, quest = 8470, rep = 150, name = "Deadwood Ritual Totem" },
               { item = 20742, quest = 8471, rep = 150, name = "Winterfall Ritual Totem" } },
    totemAt = 4, totemPlace = { "Kernda, in the middle of the tunnel", 1448, 65.6, 3.2 },
    -- where to farm (the Deadwood camps and Winterfall Village, as in the
    -- quests above). Feathers drop most in Felpaw Village (guides)
    farm = { { "Deadwood - Felpaw Village (north Felwood)", 1448, 61.5, 10.5 },
             { "Deadwood - camp south of the Emerald Sanctuary", 1448, 48.5, 88.5 },
             { "Winterfall - Winterfall Village (Winterspring)", 1452, 67.5, 36.0 } },
    -- (kills: guides say they stop at Honored or at Revered - not tested on
    -- Forever. The measured pace shows it: no rep from kills, no time)
    killCapNote = { at = 6, text = "Kills may stop giving rep at Honored or Revered (not confirmed on Forever) - feathers and beads always count." },
}

----------------------------------------------------------------------
-- Jintha'Alor (Horde): the Revantusk Village quests, all taken in the
-- village and done in one climb up Jintha'Alor - with the Ancient Egg
-- for the Sunken Temple on the same trip. Wowhead and the wiki, own words.
-- In development: places in Jintha'Alor are rough.
----------------------------------------------------------------------
do
local H = "Horde"
local PRIMAL = { map = 1425, x = 78.2, y = 81.2 }
local MARKHOR = { map = 1425, x = 79.4, y = 79.1 }
local BOARD = { map = 1425, x = 78.0, y = 80.6 }
local ALTAR = { map = 1425, x = 59.4, y = 77.4 }
local CAVE = { map = 1425, x = 57.6, y = 86.8 }
local function S(q, t, at, where, text, extra)
    local s = { quest = q, type = t, faction = H, map = at.map, x = at.x, y = at.y, where = where, text = text }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
table.insert(ns.DUNGEON_LIST, {
    key = "JINTHA_H",
    name = "Jintha'Alor (Horde)",
    dev = true,
    extra = true,
    levels = "46+",
    minLevel = 46,
    maxLevel = 60,
    icon = "Interface\\Icons\\INV_Misc_Head_Troll_01",
    reward = "Six Revantusk Village quests in one climb up Jintha'Alor - and the Ancient Egg for the Sunken Temple on the way. Elites all the way: bring a group.",
    duration = "a long evening - 80 elites for the Guard Captain alone",
    titles = {
        [7845] = "Kidnapped Elder Torntusk!", [7846] = "Recover the Key!", [7847] = "Return to Primal Torntusk",
        [7850] = "Dark Vessels", [7849] = "Separation Anxiety", [7861] = "Wanted: Vile Priestess Hexx and Her Minions",
        [7862] = "Job Opening: Guard Captain of Revantusk Village",
    },
    steps = {
        -- in Revantusk Village: take everything
        S(7845, "accept", PRIMAL, "Primal Torntusk", "Kidnapped Elder Torntusk! - from Primal Torntusk"),
        S(7850, "accept", PRIMAL, "Primal Torntusk", "Dark Vessels - from Primal Torntusk too"),
        S(7861, "accept", BOARD, "Wanted poster", "Wanted: Vile Priestess Hexx and Her Minions - from the poster in the village"),
        S(7862, "accept", BOARD, "Call to Arms!", "Job Opening: Guard Captain - from the Call to Arms! board"),
        S(7849, "accept", MARKHOR, "Huntsman Markhor", "Separation Anxiety - from Huntsman Markhor"),
        -- up Jintha'Alor: kill on every tier on the way
        S(7862, "do", { map = 1425, x = 62.0, y = 73.0 }, "Jintha'Alor",
          "On the way up: 20 Vilebranch Berserkers, Shadow Hunters, Blood Drinkers and Soul Eaters each",
          { tip = "All of them elite - kill what you meet on every tier, and it is done by the time you reach the top. The Shadow Hunters cast Shadow Word: Pain." }),
        S(7850, "do", { map = 1425, x = 62.0, y = 73.0 }, "Jintha'Alor",
          "Vessels of Tainted Blood - they stand on the tiers all the way up: take them as you pass",
          { tip = "The number asked has changed between versions - look at your quest log." }),
        S(7849, "do", { map = 1425, x = 60.5, y = 76.0 }, "Jintha'Alor",
          "Huntsman Malkhor's Skull and Bones - on the upper tiers",
          { tip = "Two separate things: both must be found." }),
        S(7861, "do", ALTAR, "Vile Priestess Hexx",
          "Top of Jintha'Alor: Vile Priestess Hexx, and the Aman'zasi Guards around her",
          { tip = "|cffe8b04aBefore you pull:|r bring a healer - she hexes and polymorphs, and a hexed healer hurts: stand so you can break her line of sight when she casts. She walks between the altar and the cave." }),
        S(7845, "turnin", ALTAR, "Elder Torntusk", "Elder Torntusk - bound on the altar at the top"),
        S(7846, "accept", ALTAR, "Elder Torntusk", "Recover the Key! - from Elder Torntusk"),
        S(7846, "do", CAVE, "Hitah'ya the Keeper",
          "In the cave behind the altar: kill Hitah'ya the Keeper for the Shackle Key",
          { tip = "An elite who walks a round by the Ancient Egg with two guards. Have the Sunken Temple quest The Ancient Egg? Take the egg now - same cave." }),
        S(7846, "turnin", ALTAR, "Elder Torntusk", "Back to Elder Torntusk with the key"),
        S(7847, "accept", ALTAR, "Elder Torntusk", "Return to Primal Torntusk - from Elder Torntusk"),
        -- home: hand everything in
        S(7847, "turnin", PRIMAL, "Primal Torntusk", "Back to Primal Torntusk in Revantusk Village"),
        S(7850, "turnin", PRIMAL, "Primal Torntusk", "Dark Vessels to Primal Torntusk"),
        S(7861, "turnin", PRIMAL, "Primal Torntusk", "Wanted: Hexx - to Primal Torntusk"),
        S(7862, "turnin", PRIMAL, "Primal Torntusk", "Job Opening - to Primal Torntusk"),
        S(7849, "turnin", MARKHOR, "Huntsman Markhor", "Separation Anxiety - to Huntsman Markhor"),
    },
})
if ns.QUEST_LEVELS then
    for q, l in pairs({ [7845] = { 51, 46 }, [7846] = { 51, 46 }, [7847] = { 51, 46 }, [7850] = { 50, 46 },
                        [7849] = { 50, 46 }, [7861] = { 51, 46 }, [7862] = { 51, 44 } }) do
        ns.QUEST_LEVELS[q] = ns.QUEST_LEVELS[q] or l
    end
end
if ns.QUEST_PREREQS then
    ns.QUEST_PREREQS[7846] = ns.QUEST_PREREQS[7846] or { 7845 }
    ns.QUEST_PREREQS[7847] = ns.QUEST_PREREQS[7847] or { 7846 }
end
end

----------------------------------------------------------------------
-- The key to Scholomance (both factions): the Skeleton Key. Quest IDs and
-- places from Wowhead (Classic/Forever) and its comments, texts in our own
-- words. In development: places checked as we play it.
-- Alliance: Commander Ashlam Valorfist and Alchemist Arbington at
-- Chillwind Camp. Horde: Apothecary Dithers at the Bulwark.
----------------------------------------------------------------------
do
local ASHLAM = { map = 1422, x = 42.7, y = 84.0 }   -- Chillwind Camp (comments: 42,84)
local ARBINGTON = { map = 1422, x = 42.8, y = 83.6 } -- next to him (comments: 42,83 / 42,85)
local DITHERS = { map = 1420, x = 83.2, y = 69.2 }  -- the Bulwark, Tirisfal Glades (Wowhead, Bartur checked)
local KRINKLE = { map = 1446, x = 51.4, y = 28.7 }  -- Gadgetzan, by the auction house stairs
local SORROW = { map = 1422, x = 48.5, y = 78.0 }   -- Sorrow Hill
local TOWERS = { map = 1422, x = 43.2, y = 67.6 }   -- Andorhal, in the middle of the four towers
local ANDORHAL = { map = 1422, x = 44.5, y = 67.5 }
local PLUME = { map = 1449, x = 48.0, y = 48.0 }    -- top of Fire Plume Ridge, north shore of the lava
local ARAJ = { map = 1422, x = 45.4, y = 69.0 }     -- Andorhal, east of the big town hall
-- auction houses and the mailbox for the Thorium Bars. ROUGH places (not
-- checked in game): the addon learns the real spot when you open the
-- auction house or a mailbox there (ns.db.auctions / ns.db.mailboxes)
local AH_GADGETZAN = { map = 1446, x = 51.6, y = 27.6 }
local AH_IF = { map = 1455, x = 24.2, y = 74.5 }
local AH_SW = { map = 1453, x = 61.0, y = 71.0 }
local AH_ORG = { map = 1454, x = 55.5, y = 62.5 }
local MAIL_GADGETZAN = { map = 1446, x = 52.4, y = 28.4 }
local THORIUM = { id = 12359, n = 2 }
local function S(fac, q, t, at, where, text, extra)
    local s = { faction = fac, quest = q, type = t, map = at.map, x = at.x, y = at.y, where = where, text = text }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
local function Buy(fac, opt, at, where, text, q)
    return S(fac, q, "do", at, where, text, { buyOpt = opt, buyFor = q, itemNeed = THORIUM, rough = true,
        tip = "Done by itself when you have 2 Thorium Bars. The place is rough - the addon learns it when you open the auction house / mailbox." })
end
table.insert(ns.DUNGEON_LIST, {
    key = "SCHOLOKEY",
    name = "Scholomance key",
    dev = true,
    extra = true,
    levels = "50+",
    minLevel = 50,
    maxLevel = 60,
    icon = "Interface\\Icons\\INV_Misc_Key_11",
    reward = "The Skeleton Key - it opens Scholomance. Araj the Summoner at the end is elite: bring a group.",
    duration = "two or three sessions - Western Plaguelands, Gadgetzan and Un'Goro",
    titles = {
        [5066] = "A Call to Arms: The Plaguelands!", [5090] = "A Call to Arms: The Plaguelands!", [5091] = "A Call to Arms: The Plaguelands!",
        [5092] = "Clear the Way", [5097] = "All Along the Watchtowers", [5533] = "Scholomance", [5537] = "Skeletal Fragments",
        [5538] = "Mold Rhymes With...", [5801] = "Fire Plume Forged", [5803] = "Araj's Scarab", [5505] = "The Key to Scholomance",
        [838] = "Scholomance", [964] = "Skeletal Fragments", [5514] = "Mold Rhymes With...", [5802] = "Fire Plume Forged",
        [5804] = "Araj's Scarab", [5511] = "The Key to Scholomance",
    },
    steps = {
        -- Alliance: the call to arms (taken in the capitals) ends at Chillwind Camp
        S(A, 5066, "turnin", ASHLAM, "Commander Ashlam Valorfist", "Commander Ashlam Valorfist at Chillwind Camp", { onlyIfStarted = true }),
        S(A, 5090, "turnin", ASHLAM, "Commander Ashlam Valorfist", "Commander Ashlam Valorfist at Chillwind Camp", { onlyIfStarted = true }),
        S(A, 5091, "turnin", ASHLAM, "Commander Ashlam Valorfist", "Commander Ashlam Valorfist at Chillwind Camp", { onlyIfStarted = true }),
        S(A, 5092, "accept", ASHLAM, "Commander Ashlam Valorfist", "From Ashlam Valorfist"),
        S(A, 5092, "do", SORROW, "Sorrow Hill", "Kill 10 Skeletal Flayers and 10 Slavering Ghouls on Sorrow Hill"),
        S(A, 5092, "turnin", ASHLAM, "Commander Ashlam Valorfist", "Back to Ashlam Valorfist"),
        S(A, 5097, "accept", ASHLAM, "Commander Ashlam Valorfist", "From Ashlam - you get the Beacon Torch"),
        S(A, 5097, "do", TOWERS, "Andorhal towers", "Use the Beacon Torch in the doorway of each of the four towers in Andorhal",
          { tip = "The four towers: 40, 71 - 42, 66 - 44, 63 - 47, 71. Stand in or right by the door. The arrow takes you to the nearest one you have not been to.",
            spots = { { 40, 71, obj = 1 }, { 42, 66, obj = 2 }, { 44, 63, obj = 3 }, { 47, 71, obj = 4 } } }),
        S(A, 5097, "turnin", ASHLAM, "Commander Ashlam Valorfist", "Back to Ashlam with the torch"),
        S(A, 5533, "accept", ASHLAM, "Commander Ashlam Valorfist", "Scholomance - from Ashlam"),
        S(A, 5533, "turnin", ARBINGTON, "Alchemist Arbington", "Alchemist Arbington, right by him"),
        S(A, 5537, "accept", ARBINGTON, "Alchemist Arbington", "From Arbington"),
        S(A, 5537, "do", ANDORHAL, "Andorhal", "Collect 15 Skeletal Fragments from the skeletons in Western Plaguelands - Andorhal has plenty"),
        S(A, 5537, "turnin", ARBINGTON, "Alchemist Arbington", "Back to Arbington"),
        S(A, 5538, "accept", ARBINGTON, "Alchemist Arbington", "From Arbington - he gives you the Imbued Skeletal Fragments"),
        -- (2 Thorium Bars for Fire Plume Forged: where you chose to get them)
        Buy(A, "if", AH_IF, "Ironforge auction house", "Buy 2 Thorium Bars at the auction house in Ironforge", 5801),
        Buy(A, "sw", AH_SW, "Stormwind auction house", "Buy 2 Thorium Bars at the auction house in Stormwind", 5801),
        S(A, 5538, "turnin", KRINKLE, "Krinkle Goodsteel", "Krinkle Goodsteel in Gadgetzan - bring the fragments and 15 gold", { gold = 15 }),
        S(A, 5801, "accept", KRINKLE, "Krinkle Goodsteel", "From Krinkle - the Skeleton Key Mold"),
        Buy(A, "gadgetzan", AH_GADGETZAN, "Gadgetzan auction house", "Buy 2 Thorium Bars at the auction house in Gadgetzan (next to Krinkle)", 5801),
        Buy(A, "mail", MAIL_GADGETZAN, "Gadgetzan mailbox", "Pick up the 2 Thorium Bars your alt sent - the mailbox in Gadgetzan", 5801),
        S(A, 5801, "do", PLUME, "Fire Plume Ridge", "Up on Fire Plume Ridge: use the mold at the north shore of the lava lake (with 2 Thorium Bars) - the Unfinished Skeleton Key",
          { tip = "The way up is the bridge on the north side, about 52, 42. Mind the elite Blazerunner by the lake.", needItem = THORIUM, noFight = true }),
        S(A, 5801, "turnin", ARBINGTON, "Alchemist Arbington", "Back to Arbington at Chillwind Camp"),
        S(A, 5803, "accept", ARBINGTON, "Alchemist Arbington", "From Arbington"),
        S(A, 5803, "do", ARAJ, "Araj the Summoner", "Kill Araj the Summoner in Andorhal and take Araj's Scarab - elite, bring a group"),
        S(A, 5803, "turnin", ARBINGTON, "Alchemist Arbington", "Back to Arbington"),
        S(A, 5505, "accept", ARBINGTON, "Alchemist Arbington", "From Arbington"),
        S(A, 5505, "turnin", ARBINGTON, "Alchemist Arbington", "Hand it in - the Skeleton Key"),
        -- Horde: all at the Bulwark with Apothecary Dithers
        S(H, 838, "accept", DITHERS, "Apothecary Dithers", "Apothecary Dithers at the Bulwark"),
        S(H, 838, "turnin", DITHERS, "Apothecary Dithers", "Talk to Dithers again"),
        S(H, 964, "accept", DITHERS, "Apothecary Dithers", "From Dithers"),
        S(H, 964, "do", ANDORHAL, "Andorhal", "Collect 15 Skeletal Fragments from the skeletons in Western Plaguelands - Andorhal has plenty"),
        S(H, 964, "turnin", DITHERS, "Apothecary Dithers", "Back to Dithers"),
        S(H, 5514, "accept", DITHERS, "Apothecary Dithers", "From Dithers - the Imbued Skeletal Fragments"),
        Buy(H, "org", AH_ORG, "Orgrimmar auction house", "Buy 2 Thorium Bars at the auction house in Orgrimmar", 5802),
        S(H, 5514, "turnin", KRINKLE, "Krinkle Goodsteel", "Krinkle Goodsteel in Gadgetzan - bring the fragments and 15 gold", { gold = 15 }),
        S(H, 5802, "accept", KRINKLE, "Krinkle Goodsteel", "From Krinkle - the Skeleton Key Mold"),
        Buy(H, "gadgetzan", AH_GADGETZAN, "Gadgetzan auction house", "Buy 2 Thorium Bars at the auction house in Gadgetzan (next to Krinkle)", 5802),
        Buy(H, "mail", MAIL_GADGETZAN, "Gadgetzan mailbox", "Pick up the 2 Thorium Bars your alt sent - the mailbox in Gadgetzan", 5802),
        S(H, 5802, "do", PLUME, "Fire Plume Ridge", "Up on Fire Plume Ridge: use the mold at the north shore of the lava lake (with 2 Thorium Bars) - the Unfinished Skeleton Key",
          { tip = "The way up is the bridge on the north side, about 52, 42. Mind the elite Blazerunner by the lake.", needItem = THORIUM, noFight = true }),
        S(H, 5802, "turnin", DITHERS, "Apothecary Dithers", "Back to Dithers at the Bulwark"),
        S(H, 5804, "accept", DITHERS, "Apothecary Dithers", "From Dithers"),
        S(H, 5804, "do", ARAJ, "Araj the Summoner", "Kill Araj the Summoner in Andorhal and take Araj's Scarab - elite, bring a group"),
        S(H, 5804, "turnin", DITHERS, "Apothecary Dithers", "Back to Dithers"),
        S(H, 5511, "accept", DITHERS, "Apothecary Dithers", "From Dithers"),
        S(H, 5511, "turnin", DITHERS, "Apothecary Dithers", "Hand it in - the Skeleton Key"),
    },
})
for q, t in pairs(ns.DUNGEON_LIST[#ns.DUNGEON_LIST].titles) do
    if ns.QUEST_NAMES then ns.QUEST_NAMES[q] = ns.QUEST_NAMES[q] or t end
end
-- things to buy for a quest: asked once you have the quest before it
-- (Mold Rhymes With...), how you get them - the steps above follow it
ns.BUY_NEEDS = ns.BUY_NEEDS or {}
ns.BUY_NEEDS[5801] = { item = 12359, count = 2, name = "Thorium Bar", after = 5538, forName = "Fire Plume Forged", faction = A,
    options = { { "gadgetzan", AH_GADGETZAN, "Buy them in Gadgetzan (on the way)", "Neutral auction house next to Krinkle - often fewer and dearer, but no detour" },
                { "if", AH_IF, "Buy them in Ironforge first", "Bigger auction house - a stop before you fly south" },
                { "sw", AH_SW, "Buy them in Stormwind first", "Bigger auction house - a stop before you fly south" },
                { "mail", MAIL_GADGETZAN, "An alt sends them", "Pick them up at the mailbox in Gadgetzan before Un'Goro" },
                { "have", nil, "I have them / I mine them myself", "No stop" } } }
ns.BUY_NEEDS[5802] = { item = 12359, count = 2, name = "Thorium Bar", after = 5514, forName = "Fire Plume Forged", faction = H,
    options = { { "gadgetzan", AH_GADGETZAN, "Buy them in Gadgetzan (on the way)", "Neutral auction house next to Krinkle - often fewer and dearer, but no detour" },
                { "org", AH_ORG, "Buy them in Orgrimmar first", "Bigger auction house - a stop before you fly south" },
                { "mail", MAIL_GADGETZAN, "An alt sends them", "Pick them up at the mailbox in Gadgetzan before Un'Goro" },
                { "have", nil, "I have them / I mine them myself", "No stop" } } }
if ns.QUEST_PREREQS then
    local P = ns.QUEST_PREREQS
    P[5097] = P[5097] or { 5092 }; P[5533] = P[5533] or { 5097 }; P[5537] = P[5537] or { 5533 }
    P[5538] = P[5538] or { 5537 }; P[5801] = P[5801] or { 5538 }; P[5803] = P[5803] or { 5801 }; P[5505] = P[5505] or { 5803 }
    P[964] = P[964] or { 838 }; P[5514] = P[5514] or { 964 }; P[5802] = P[5802] or { 5514 }
    P[5804] = P[5804] or { 5802 }; P[5511] = P[5511] or { 5804 }
end
-- (levels: Wowhead and comments - Araj is 60 elite; the rest from 50 up)
if ns.QUEST_LEVELS then
    local L = ns.QUEST_LEVELS
    -- (Bartur, from the quest pages: Clear the Way 52, needs 50; All Along
    -- the Watchtowers 56, needs 50)
    L[5092] = { 52, 50 }; L[5097] = { 56, 50 }
    -- (Scholomance needs 55: at 54 Ashlam gives you Alas, Andorhal instead
    -- - Bartur; Wowhead says the same)
    L[5533] = { 55, 55 }; L[838] = L[838] or { 55, 55 }
    for _, q in ipairs({ 5537, 964 }) do L[q] = L[q] or { 58, 55 } end
    for _, q in ipairs({ 5538, 5801, 5803, 5505, 5514, 5802, 5804, 5511 }) do L[q] = L[q] or { 60, 55 } end
end
-- the Alliance line starts at 55 (or late 54): Scholomance needs 55, and
-- Clear the Way + the towers come before it (Bartur)
ns.START_GATE = ns.START_GATE or {}
ns.START_GATE[5092] = { level = 55, chain = { 5092, 5097 } }
ns.QUEST_XP = ns.QUEST_XP or {}
-- (the towers: 5974 at 54, Bartur. Clear the Way: a guess, not measured -
-- the real number is learned at the hand-in)
ns.QUEST_XP[5097] = ns.QUEST_XP[5097] or 5974
ns.QUEST_XP[5092] = ns.QUEST_XP[5092] or 4800
ns.ELITE_WORLD = ns.ELITE_WORLD or {}
ns.ELITE_WORLD[5803], ns.ELITE_WORLD[5804] = true, true
-- the people of the chain, for the Target button (by name)
if ns.NPCS then
    local function N(key, id, name, at) ns.NPCS[key] = ns.NPCS[key] or { id = id, name = name, map = at.map, x = at.x, y = at.y } end
    N("n10838", 10838, "Commander Ashlam Valorfist", ASHLAM)
    N("n11056", 11056, "Alchemist Arbington", ARBINGTON)
    N("n11057", 11057, "Apothecary Dithers", DITHERS)
    N("n5411", 5411, "Krinkle Goodsteel", KRINKLE)
    N("n1852", 1852, "Araj the Summoner", ARAJ)
end
end
