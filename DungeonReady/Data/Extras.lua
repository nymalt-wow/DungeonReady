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
          text = "Hand it in at the Burned-Out Remains by the burnt tower south of Camp Taurajo" },
        { faction = H, quest = 79007, type = "turnin", map = 1436, x = 37.4, y = 50.7, where = "Burned-Out Remains",
          text = "Hand it in at the Burned-Out Remains in the wrecked cart at Alexston Farmstead" },
        { faction = A, quest = 79192, type = "accept", map = 1413, x = 46.4, y = 73.9, where = "Wooden board",
          text = "Click the wooden board on the post right next to the remains (the yellow !)" },
        { faction = H, quest = 79192, type = "accept", map = 1436, x = 37.4, y = 50.7, where = "Wooden board",
          text = "Click the wooden board on the post right next to the remains (the yellow !)" },
        -- 3: Stonetalon, the abandoned camp
        { quest = 79192, type = "turnin", map = 1442, x = 40.6, y = 52.4, where = "Pocket Litter",
          text = "Pocket Litter on top of a box in the abandoned camp (the path starts north-east of Sun Rock Retreat)" },
        { quest = 79980, type = "accept", map = 1442, x = 40.6, y = 52.4, where = "Pocket Litter",
          text = "From the Pocket Litter" },
        -- 4: the mound up the hill
        { quest = 79980, type = "turnin", map = 1442, x = 39.6, y = 49.8, where = "Mound of Dirt",
          text = "Climb the hill straight north of the camp and jump over to the Mound of Dirt" },
        { quest = 79974, type = "accept", map = 1442, x = 39.6, y = 49.8, where = "Mound of Dirt",
          text = "From the Mound of Dirt" },
        -- 5: Loch Modan dam
        { quest = 79974, type = "turnin", map = 1432, x = 49.4, y = 12.9, where = "Eagle Figurine",
          text = "On the dam: get onto the carved heads that face the Wetlands, the Eagle Figurine is there",
          tip = "Do not run off the heads on the Wetlands side: some spots kill you even at full health." },
        { quest = 79975, type = "accept", map = 1432, x = 49.4, y = 12.9, where = "Eagle Figurine",
          text = "From the Eagle Figurine" },
        -- 6: Thoradin's Wall
        { quest = 79975, type = "turnin", map = 1417, x = 22.5, y = 24.1, where = "Messenger Bag",
          text = "Up on Thoradin's Wall: jump onto the barrel by the cart, then onto the right side rail of the cart. "
              .. "Walk up it and over to the left, to the wooden ladder - then some jumping up and along the wall",
          tip = "Quick way down from the dam (low level): walk slowly backwards off the heads onto the ledge, turn "
              .. "and jump into the middle of the river. If a later drop kills you, the Spirit Healer at the Wetlands "
              .. "graveyard is quicker than the corpse run - but stay away from the crocodiles while you are weak "
              .. "from Resurrection Sickness. Or walk out through the North Gate Pass." },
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
