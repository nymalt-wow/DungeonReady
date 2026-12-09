local _, ns = ...

----------------------------------------------------------------------
-- Fixed transport (boats, zeppelins, skyships, tram) of WoW Forever.
-- Routes and dock coordinates: Warcraft Wiki "WoW Forever - Transport
-- connections", Wowhead / Warcraft Tavern dock positions (Dec 2026).
-- Dock positions are uiMapID + x, y. To fix one: stand on the dock,
-- type /dr here, and put the numbers below.
--
-- faction: "Alliance" | "Horde" | nil (both)
-- oneway : true when the ship only sails from a to b
----------------------------------------------------------------------
ns.PORTS = {
    -- a swim, not a boat: along the coast from Westfall to Booty Bay (safe at
    -- a low level, where Stranglethorn on foot is not; recorded in game)
    westfall_shore   = { name = "Westfall south shore (swim to Booty Bay)", map = 1436, x = 44.4, y = 92.4 },
    bb_landing       = { name = "Booty Bay, lower level (swim to Westfall)", map = 1434, x = 27.6, y = 76.7 },
    stormwind_harbor = { name = "Stormwind Harbor (boat to Auberdine)",  map = 1453, x = 21.8, y = 56.9 },
    tram_sw          = { name = "Deeprun Tram (Stormwind)",              map = 1453, x = 69.6, y = 30.3 },
    tram_if          = { name = "Deeprun Tram (Ironforge)",              map = 1455, x = 63.6, y = 29.3 },
    auberdine_sw     = { name = "Auberdine dock (boat to Stormwind)",    map = 1439, x = 30.5, y = 40.9 },
    auberdine_men    = { name = "Auberdine dock (boat to Menethil)",     map = 1439, x = 32.3, y = 44.1 },
    auberdine_rut    = { name = "Auberdine dock (boat to Rut'theran)",   map = 1439, x = 33.2, y = 40.0 },
    ruttheran        = { name = "Rut'theran Village dock",               map = 1438, x = 54.9, y = 96.7 },
    menethil         = { name = "Menethil Harbor docks",                 map = 1437, x = 4.9,  y = 57.0 },
    menethil_south   = { name = "Menethil Harbor south pier (Theramore)", map = 1437, x = 5.0, y = 63.4 },
    theramore        = { name = "Theramore docks",                       map = 1445, x = 71.5, y = 56.3 },
    southshore       = { name = "Southshore dock",                       map = 1424, x = 50.7, y = 70.4 },
    feralas_coast    = { name = "Forgotten Coast dock (Feralas)",        map = 1444, x = 31.0, y = 39.8 },
    feathermoon      = { name = "Feathermoon Stronghold dock",           map = 1444, x = 29.5, y = 43.0 },
    booty_bay        = { name = "Booty Bay docks",                       map = 1434, x = 25.8, y = 73.1 },
    ratchet          = { name = "Ratchet docks",                         map = 1413, x = 63.7, y = 38.6 },
    zep_org_uc       = { name = "Orgrimmar zeppelin (to Undercity)",     map = 1411, x = 50.8, y = 13.8 },
    zep_org_gg       = { name = "Orgrimmar zeppelin (to Grom'gol)",      map = 1411, x = 50.6, y = 12.6 },
    zep_uc           = { name = "Undercity zeppelin tower",              map = 1420, x = 60.7, y = 58.8 },
    zep_gg           = { name = "Grom'gol zeppelin tower",               map = 1434, x = 31.6, y = 29.2 },
    steamwheedle     = { name = "Steamwheedle Port dock (Tanaris)",      map = 1446, x = 68.6, y = 23.0 },
    powderfuse       = { name = "Powderfuse Port dock (Riverglades)",    map = 2548, x = 80.6, y = 54.6 },
    valanaar_dal     = { name = "Valanaar Skydocks (to Dalaran)",        map = 2521, x = 65.8, y = 83.8 },
    valanaar_mul     = { name = "Valanaar Skydocks (to Mulgore)",        map = 2521, x = 57.7, y = 81.0 },
    dalaran_dock     = { name = "Dalaran skydock",                       map = 1416, x = 12.8, y = 51.2 },
    skywatcher       = { name = "Skywatcher Plateau (Mulgore)",          map = 1412, x = 34.3, y = 26.1 },
}

-- kind: boat | zeppelin | tram | airship ; minutes = rough wait + crossing
-- Passes between zones that have mountains between them: the arrow goes
-- through these instead of straight at the wall. Only a few are written
-- here (approximate); the rest are learned as you ride from zone to zone,
-- or marked with /dr pass, and those replace these.
--   a, b = the two zones (uiMap), map/x/y = the pass on zone a's map
ns.PASSES = {
    { a = 1437, b = 1417, map = 1437, x = 51.0, y = 8.5, name = "Thandol Span" },     -- Wetlands - Arathi Highlands
    { a = 1433, b = 1429, map = 1433, x = 15.5, y = 71.0, name = "Three Corners" },   -- Redridge - Elwynn Forest
    -- learned in game (Bartur, December 2026)
    { a = 1432, b = 1418, map = 1432, x = 47.10, y = 82.07 },  -- Loch Modan - Badlands
    { a = 1431, b = 1434, map = 1431, x = 44.56, y = 87.73 },  -- Duskwood - Stranglethorn Vale
    { a = 1453, b = 1429, map = 1453, x = 74.55, y = 93.47 },  -- Stormwind (the gate) - Elwynn Forest
    { a = 1455, b = 1426, map = 1455, x = 15.07, y = 85.87 },  -- Ironforge (the gate) - Dun Morogh
    { a = 1429, b = 1436, map = 1429, x = 24.4, y = 80.2 },    -- Elwynn Forest - Westfall (the bridge)
    { a = 1426, b = 1432, map = 1426, x = 86.24, y = 51.28 },  -- Dun Morogh - Loch Modan (the tunnel)
}

-- Cave entrances written by hand (used until you have walked in yourself)
-- (Blackrock Mountain counts as a cave: BRD and Blackrock Spire are inside it)
-- where you really walk into a dungeon, when the written entrance is the
-- mouth of a cave (cave = true: the way in is under ground)
ns.PORTALS = {
    ULDA = { map = 1418, x = 35.2, y = 10.3, cave = true }, -- deep in the dig cave, Badlands
    THANES = { map = 1455, x = 27.48, y = 48.01 },            -- in the tunnel under Ironforge
}

-- Way points to places you cannot walk straight to (down in a tunnel under a
-- city, say), in order. Key: "map:x:y" of the target, as GD.ViaKey makes it.
-- Learned in game with /dr via, and put here for everyone.
ns.VIAS = {
    -- Ironforge: the tunnel under the city to the Hall of Thanes quest givers
    ["1455:33.0:48.2"] = { -- Afadra Dunwall, from the top
        { map = 1455, x = 44.13, y = 51.91 }, { map = 1455, x = 39.46, y = 51.67 },
        { map = 1455, x = 38.11, y = 52.99 }, { map = 1455, x = 36.22, y = 53.22 },
    },
    ["1455:32.2:44.5"] = { -- Thom Filch, from the top
        { map = 1455, x = 44.13, y = 51.93 }, { map = 1455, x = 37.09, y = 50.50 },
        { map = 1455, x = 35.76, y = 48.46 },
    },
    ["1455:27.6:47.8"] = { -- The Hall of Thanes entrance, from the top (passes Thom Filch)
        { map = 1455, x = 44.08, y = 51.93 }, { map = 1455, x = 40.38, y = 47.37 },
        { map = 1455, x = 37.17, y = 50.64 }, { map = 1455, x = 35.86, y = 48.33 },
        { map = 1455, x = 32.17, y = 45.26 }, { map = 1455, x = 27.91, y = 47.82 },
    },
    ["1455:33.0:48.2#2"] = { -- Afadra Dunwall, from Thom Filch (up the long ramp; the way down is a drop)
        { map = 1455, x = 32.21, y = 44.73 }, { map = 1455, x = 33.99, y = 44.45 },
        { map = 1455, x = 35.59, y = 48.03 }, { map = 1455, x = 33.95, y = 50.87 },
        { map = 1455, x = 33.98, y = 52.60 }, { map = 1455, x = 34.93, y = 52.49 },
        { map = 1455, x = 36.12, y = 50.89 }, { map = 1455, x = 39.48, y = 51.02 },
        { map = 1455, x = 36.81, y = 53.54 }, { map = 1455, x = 33.79, y = 48.74 },
    },
    -- down to the south shore of Westfall (from Alexston Farmstead, recorded)
    ["1436:44.4:92.4"] = {
        { map = 1436, x = 35.24, y = 51.03 }, { map = 1436, x = 33.13, y = 54.11 },
        { map = 1436, x = 31.38, y = 57.57 }, { map = 1436, x = 31.57, y = 62.09 },
        { map = 1436, x = 32.94, y = 66.12 }, { map = 1436, x = 34.22, y = 70.19 },
        { map = 1436, x = 35.14, y = 74.53 }, { map = 1436, x = 35.83, y = 78.73 },
        { map = 1436, x = 38.50, y = 80.57 }, { map = 1436, x = 38.98, y = 84.98 },
        { map = 1436, x = 41.16, y = 88.02 }, { map = 1436, x = 43.79, y = 90.09 },
    },
    -- the swim along the coast, Westfall south shore -> Booty Bay landing
    ["1434:27.6:76.7"] = {
        { map = 1436, x = 44.42, y = 92.45 }, { map = 1436, x = 45.00, y = 98.52 },
        { map = 1434, x = 13.34, y = 17.17 }, { map = 1434, x = 14.54, y = 21.91 },
        { map = 1434, x = 15.60, y = 26.73 }, { map = 1434, x = 16.48, y = 31.63 },
        { map = 1434, x = 17.36, y = 36.53 }, { map = 1434, x = 18.32, y = 39.54 },
        { map = 1434, x = 19.29, y = 44.34 }, { map = 1434, x = 20.31, y = 49.17 },
        { map = 1434, x = 21.27, y = 53.72 }, { map = 1434, x = 22.25, y = 58.40 },
        { map = 1434, x = 22.84, y = 61.76 }, { map = 1434, x = 22.97, y = 64.67 },
        { map = 1434, x = 24.56, y = 69.08 }, { map = 1434, x = 25.81, y = 71.85 },
        { map = 1434, x = 27.07, y = 74.63 },
    },
    -- Booty Bay: from the swim landing up to the flight master (Gyll)
    ["1434:27.5:77.8"] = {
        { map = 1434, x = 27.61, y = 76.73 }, { map = 1434, x = 27.81, y = 76.75 },
        { map = 1434, x = 28.01, y = 76.39 }, { map = 1434, x = 27.83, y = 76.74 },
        { map = 1434, x = 28.11, y = 76.54 }, { map = 1434, x = 28.30, y = 77.04 },
        { map = 1434, x = 27.48, y = 77.88 }, { map = 1434, x = 27.34, y = 77.88 },
        { map = 1434, x = 27.42, y = 77.94 },
    },
    ["1455:39.1:56.2"] = { -- King Magni Bronzebeard, from Afadra Dunwall (up out of the tunnel)
        { map = 1455, x = 33.61, y = 48.55 }, { map = 1455, x = 36.99, y = 53.58 },
        { map = 1455, x = 41.58, y = 46.66 }, { map = 1455, x = 47.70, y = 48.91 },
        { map = 1455, x = 46.80, y = 59.52 }, { map = 1455, x = 46.25, y = 52.88 },
        { map = 1455, x = 43.85, y = 51.92 }, { map = 1455, x = 39.51, y = 55.61 },
    },
    ["1455:32.2:44.5#2"] = { -- Thom Filch, from Afadra Dunwall
        { map = 1455, x = 33.79, y = 48.85 }, { map = 1455, x = 36.85, y = 50.61 },
        { map = 1455, x = 35.55, y = 48.03 },
    },
}

-- Flight master names (Wowhead "Flight points, zeppelins and ships" for
-- WoW Forever, Dec 2026). Matched to a flight node by position (nearest within
-- 150 yd), else by place name. A name learned in game (the NPC you talk to when
-- the flight map opens) wins over these.
--   { faction ("A" | "H" | nil = both), npc, place, uiMap, x, y }
ns.FLIGHT_NPCS = {
    -- Eastern Kingdoms, Alliance
    { "A", "Cedrik Prose",            "Refuge Pointe",       1417, 45.8, 46.2 },
    { "A", "Alexandra Constantine",   "Nethergarde Keep",    1419, 65.6, 24.4 },
    { "A", "Borgus Stoutarm",         "Morgan's Vigil",      1428, 84.4, 68.2 },
    { "A", "Gryth Thurden",           "Ironforge",           1455, 55.6, 47.8 },
    { "A", "Felicia Maline",          "Darkshire",           1431, 77.6, 44.4 },
    { "A", "Khaelyn Steelwing",       "Light's Hope Chapel", 1423, 81.6, 59.2 },
    { "A", "Dungar Longdrink",        "Stormwind",           1453, 71.0, 72.6 },
    { "A", "Darla Harris",            "Southshore",          1424, 49.4, 52.4 },
    { "A", "Guthrum Thunderfist",     "Aerie Peak",          1425, 11.0, 46.2 },
    { "A", "Thorgrum Borrelson",      "Thelsamar",           1432, 33.8, 50.8 },
    { "A", "Ariena Stormfeather",     "Lakeshire",           1433, 30.6, 59.4 },
    { "A", "Gretchen Mayberry",       "Farholde Keep",       2548, 60.6, 81.6 },
    { "A", "Lanie Reed",              "Thorium Point",       1427, 37.8, 30.6 },
    { "A", "Gyll",                    "Booty Bay",           1434, 27.6, 77.6 },
    { "A", "Bibilfaz Featherwhistle", "Chillwind Camp",      1422, 42.8, 85.2 },
    { "A", "Thor",                    "Sentinel Hill",       1436, 56.6, 52.6 },
    { "A", "Shellei Brondir",         "Menethil Harbor",     1437, 9.6,  59.6 },
    -- Kalimdor, Alliance
    { "A", "Daelyshia",               "Astranaar",           1440, 34.4, 48.0 },
    { "A", "Jarrodenus",              "Talrendis Point",     1447, 11.8, 77.6 },
    { "A", "Caylais Moonfeather",     "Auberdine",           1439, 36.4, 45.6 },
    { "A", "Baritanas Skyriver",      "Nijel's Point",       1443, 64.6, 10.6 },
    { "A", "Baldruc",                 "Theramore",           1445, 67.4, 51.4 },
    { "A", "Mishellena",              "Talonbranch Glade",   1448, 62.4, 24.2 },
    { "A", "Fyldren Moonfeather",     "Feathermoon",         1444, 30.2, 43.2 },
    { "A", "Thyssiana",               "Thalanaar",           1444, 89.4, 45.8 },
    { "A", "Sindrayl",                "Moonglade",           1450, 48.2, 67.2 },
    { "A", "Cloud Skydancer",         "Cenarion Hold",       1451, 50.6, 34.4 },
    { "A", "Teloren",                 "Stonetalon Peak",     1442, 36.4, 7.2 },
    { "A", "Bera Stonehammer",        "Gadgetzan",           1446, 51.0, 29.2 },
    { "A", "Vesprystus",              "Rut'theran Village",  1438, 58.4, 94.0 },
    { "A", "Maethrya",                "Everlook",            1452, 62.2, 36.6 },
    -- both factions
    { nil, "Bragok",                  "Ratchet",             1413, 63.0, 37.2 },
    { nil, "Gryfe",                   "Marshal's Refuge",    1449, 45.2, 5.8 },
    -- Eastern Kingdoms, Horde
    { "H", "Urda",                    "Hammerfall",          1417, 73.4, 36.8 },
    { "H", "Gorrik",                  "Kargath",             1418, 4.0,  44.8 },
    { "H", "Vahgruk",                 "Flame Crest",         1428, 65.6, 24.2 },
    { "H", "Georgia",                 "Light's Hope Chapel", 1423, 80.2, 57.0 },
    { "H", "Zarise",                  "Tarren Mill",         1424, 60.2, 18.6 },
    { "H", "Gorkas",                  "Revantusk Village",   1425, 81.6, 81.8 },
    { "H", "Grakna",                  "Rog'mar",             2548, 59.6, 45.0 },
    { "H", "Grisha",                  "Thorium Point",       1427, 34.8, 30.8 },
    { "H", "Karos Razok",             "The Sepulcher",       1421, 45.6, 42.6 },
    { "H", "Thysta",                  "Grom'gol",            1434, 32.6, 28.4 },
    { "H", "Gringer",                 "Booty Bay",           1434, 26.8, 77.2 },
    { "H", "Breyk",                   "Stonard",             1435, 46.0, 54.6 },
    { "H", "Michael Garrett",         "Undercity",           1458, 63.6, 48.6 },
    -- Kalimdor, Horde
    { "H", "Vhulgra",                 "Splintertree Post",   1440, 73.2, 61.6 },
    { "H", "Andruk",                  "Zoram'gar",           1440, 12.2, 33.8 },
    { "H", "Kroum",                   "Valormok",            1447, 22.0, 49.6 },
    { "H", "Thalon",                  "Shadowprey Village",  1443, 21.6, 74.0 },
    { "H", "Doras",                   "Orgrimmar",           1454, 45.2, 63.8 },
    { "H", "Shardi",                  "Brackenwall Village", 1445, 35.6, 31.8 },
    { "H", "Brakkar",                 "Bloodvenom Post",     1448, 34.4, 53.8 },
    { "H", "Shyn",                    "Camp Mojache",        1444, 75.4, 44.2 },
    { "H", "Faustron",                "Moonglade",           1450, 32.2, 66.4 },
    { "H", "Tal",                     "Thunder Bluff",       1456, 46.8, 50.0 },
    { "H", "Runk Windtamer",          "Cenarion Hold",       1451, 48.8, 36.6 },
    { "H", "Tharm",                   "Sun Rock Retreat",    1442, 45.2, 59.8 },
    { "H", "Bulkrek Ragefist",        "Gadgetzan",           1446, 51.6, 25.4 },
    { "H", "Devrak",                  "Crossroads",          1413, 51.6, 30.4 },
    { "H", "Omusa Thunderhorn",       "Camp Taurajo",        1413, 44.4, 59.2 },
    { "H", "Nyse",                    "Freewind Post",       1441, 45.2, 49.2 },
    { "H", "Yugrek",                  "Everlook",            1452, 60.4, 36.4 },
}

-- Flight times measured in game ("from>to" flight node IDs = seconds);
-- your own measurements replace these
ns.FLIGHT_TIMES = {
    ["8>6"] = 109, -- Thelsamar -> Ironforge
}

ns.CAVES = {
    { map = 1418, x = 44.5, y = 12.1, name = "the dig site cave by Uldaman" },          -- Badlands
    { map = 1428, x = 29.4, y = 38.3, name = "the way into Blackrock Mountain" },       -- Burning Steppes
    { map = 1427, x = 34.8, y = 85.3, name = "the way into Blackrock Mountain" },       -- Searing Gorge
    { map = 1436, x = 42.5, y = 71.7, name = "the house in Moonbrook (the mine below leads to the Deadmines)" }, -- Westfall
}

ns.TRANSPORTS = {
    { a = "westfall_shore",   b = "bb_landing",   kind = "swim",    minutes = 11.5 }, -- both factions, recorded 11:20
    { a = "stormwind_harbor", b = "auberdine_sw", kind = "boat",    faction = "Alliance", minutes = 4 },
    { a = "tram_sw",          b = "tram_if",      kind = "tram",    faction = "Alliance", minutes = 2 },
    { a = "auberdine_rut",    b = "ruttheran",    kind = "boat",    faction = "Alliance", minutes = 3 },
    -- the three-stop boat sails one way: Auberdine -> Menethil -> Southshore -> Auberdine
    { a = "auberdine_men",    b = "menethil",     kind = "boat",    faction = "Alliance", minutes = 4, oneway = true },
    { a = "menethil",         b = "southshore",   kind = "boat",    faction = "Alliance", minutes = 4, oneway = true },
    { a = "southshore",       b = "auberdine_men", kind = "boat",   faction = "Alliance", minutes = 4, oneway = true },
    { a = "menethil_south",   b = "theramore",    kind = "boat",    faction = "Alliance", minutes = 4 },
    { a = "feralas_coast",    b = "feathermoon",  kind = "boat",    faction = "Alliance", minutes = 2 },
    { a = "zep_org_uc",       b = "zep_uc",       kind = "zeppelin", faction = "Horde",   minutes = 4 },
    { a = "zep_org_gg",       b = "zep_gg",       kind = "zeppelin", faction = "Horde",   minutes = 4 },
    { a = "zep_uc",           b = "zep_gg",       kind = "zeppelin", faction = "Horde",   minutes = 4 },
    { a = "valanaar_mul",     b = "skywatcher",   kind = "airship", faction = "Horde",    minutes = 4 },
    { a = "valanaar_dal",     b = "dalaran_dock", kind = "airship",                       minutes = 4 },
    { a = "booty_bay",        b = "ratchet",      kind = "boat",                          minutes = 4 },
    { a = "steamwheedle",     b = "powderfuse",   kind = "boat",                          minutes = 4 },
}

-- Bosses in the order you meet them on the usual way through (NPC keys as
-- in the quest data; only the ones a quest needs); the last one is the end
-- boss. Steps inside a dungeon follow this order. Classic dungeons: the
-- usual path (written from memory, Dec 2026); new Forever dungeons: from play.
ns.BOSS_ORDER = {
    RFC     = { "n11520", "n11518", "n11519" },           -- Taragaman, Jergosh, Bazzalan
    DM      = { "n642", "n639" },                         -- Sneed's Shredder, VanCleef
    WC      = { "n3671", "n3669", "n5791", "n3670", "n3673" }, -- Anacondra, Cobrahn, Pythas, Serpentis
    SFK     = { "n4275", "n10000" },                      -- Arugal
    BFD     = { "n12902", "n4832" },                      -- Lorgus Jett, Twilight Lord Kelris
    STOCKS  = { "n1696", "n1666", "n1663", "n1716" },     -- Targorr, Kam Deepfury, Dextren Ward, Bazil Thredd
    RFK     = { "n4424", "n4420", "n4425", "n4421" },     -- Aggem, Ramtusk, Blind Hunter, Charlga
    GNOMER  = { "n7800" },                                -- Thermaplugg
    SM      = { "n3974", "n3975", "n3976", "n3977" },     -- Loksey, Herod, Mograine, Whitemane
    RFD     = { "n7358" },                                -- Amnennar
    ULDA    = { "n4854", "n7172", "n2748" },              -- Grimlok, Lore Keeper of Norgannon, Archaedas
    ZF      = { "n7272", "n7791", "n7271", "n220076", "n7795", "n7273", "n7604", "n7796" },
    MARA    = { "n13696", "n13282", "n12236", "n12201" }, -- Noxxion's side, Vyletongue, Theradras
    ST      = { "n5710" },                                -- Jammal'an
    BRD     = { "n9020", "n9021", "n9017", "n9056", "n9016", "n9033", "n8983",
                "n9537", "n9543", "n9938", "n9019" },     -- prison .. Emperor Dagran Thaurissan
    LBRS    = { "n9196", "n10220", "n10584", "n9237", "n9568" }, -- Omokk, Halycon, Urok, Voone, Wyrmthalak
    UBRS    = { "n9196", "n9237", "n9568", "n10429", "n10899", "n16042", "n10363" }, -- .. Rend, Goraluk, Drakkisath
    DIREMAUL = { "n14354", "n14327", "n11496", "n11486" }, -- East (Pusillin, Lethtendris), West (Immol'thar, Tortheldrin)
    SCHOLO  = { "n10506", "n10503", "n10508", "n10432", "n11261" }, -- Kirtonos, Jandice, Ras, Vectus, Krastinov
    STRAT   = { "n11122", "n10811", "n11058", "n10439", "n16031", "n10440" }, -- .. Ramstein, Ysida, Baron Rivendare
    -- WoW Forever dungeons (learned in game)
    THANES  = { "n261306", "n261319" },                   -- Faldrim Anvilmar, Durgen Dirgehammer (end boss)
}
