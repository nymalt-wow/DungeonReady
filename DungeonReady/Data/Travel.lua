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
    tram_if          = { name = "Deeprun Tram (Ironforge)",              map = 1455, x = 76.6, y = 51.2 },  -- Tinker Town
    auberdine_sw     = { name = "Auberdine dock (boat to Stormwind)",    map = 1439, x = 30.5, y = 40.9 },
    auberdine_men    = { name = "Auberdine dock (boat to Menethil)",     map = 1439, x = 32.3, y = 44.1 },
    auberdine_rut    = { name = "Auberdine dock (boat to Rut'theran)",   map = 1439, x = 33.2, y = 40.0 },
    ruttheran        = { name = "Rut'theran Village dock",               map = 1438, x = 54.9, y = 96.7 },
    -- the pink tree portal between Darnassus and Rut'theran Village (Wowhead
    -- comment: Darnassus 30,41 on the west side of the Temple Gardens,
    -- Rut'theran 55,89 on the hill) - the only way down for the flight master
    darn_portal      = { name = "the portal to Rut'theran Village (west side of the Temple Gardens)", map = 1457, x = 30.0, y = 41.0, short = "Rut'theran Village" },
    rut_portal       = { name = "Rut'theran Village (the portal up to Darnassus)", map = 1438, x = 55.9, y = 89.7, short = "Darnassus" }, -- (Bartur stood in it)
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
    { a = 1429, b = 1433, map = 1429, x = 94.2, y = 72.3, name = "Three Corners" },   -- Elwynn Forest - Redridge (walked: the road east)
    { a = 1433, b = 1428, map = 1433, x = 41.5, y = 6.5, name = "the pass to Burning Steppes" }, -- Redridge - Burning Steppes (walked, December 2026)
    { a = 1443, b = 2652, map = 1443, x = 58.4, y = 88.4, name = "the way south out of Desolace" }, -- Desolace - the zone south of it (walked by Bartur)
    -- Searing Gorge - Burning Steppes: mountains all round, the only way on
    -- foot is through Blackrock Mountain
    -- (the border inside the mountain, learned by Bartur; mouthA: the way
    -- in on the Burning Steppes side - you go in there, not at the rock.
    -- On the Searing Gorge side the arrow found the way out by itself)
    -- learned by Bartur (December 2026)
    { a = 1446, b = 1441, map = 1446, x = 51.3, y = 20.9, name = "the road north out of Tanaris" },
    { a = 1440, b = 1448, map = 1440, x = 55.7, y = 28.8, name = "the road from Ashenvale into Felwood" },
    { a = 1419, b = 1435, map = 1419, x = 52.1, y = 4.6, name = "the road north out of the Blasted Lands" },
    { a = 1428, b = 1427, map = 1428, x = 28.47, y = 18.88, name = "through Blackrock Mountain",
      mouthA = { map = 1428, x = 29.4, y = 38.3 }, mouthName = "Blackrock Mountain" },
    -- learned in game (Bartur, December 2026)
    { a = 1429, b = 1431, map = 1429, x = 76.6, y = 87.6 },   -- Elwynn Forest - Duskwood
    { a = 1424, b = 1416, map = 1424, x = 30.2, y = 26.5 },   -- Hillsbrad Foothills - Alterac Mountains
    { a = 1424, b = 1416, map = 1424, x = 46.3, y = 24.9 },   -- Hillsbrad Foothills - Alterac Mountains, east road (walked by Bartur)
    { a = 1416, b = 1422, map = 1416, x = 80.0, y = 34.0 },   -- Alterac Mountains - Western Plaguelands (walked by Bartur)
    { a = 1440, b = 1447, map = 1440, x = 97.4, y = 50.7 },   -- Ashenvale - Azshara (walked by Bartur)
    { a = 1424, b = 1425, map = 1424, x = 89.7, y = 25.2 },   -- Hillsbrad Foothills - The Hinterlands
    { a = 1413, b = 1442, map = 1413, x = 34.4, y = 27.2 },   -- The Barrens - Stonetalon Mountains (the road)
    { a = 1432, b = 1418, map = 1432, x = 47.10, y = 82.07 },  -- Loch Modan - Badlands
    { a = 1431, b = 1434, map = 1431, x = 44.56, y = 87.73 },  -- Duskwood - Stranglethorn Vale
    { a = 1453, b = 1429, map = 1453, x = 74.55, y = 93.47, gate = "Stormwind" },  -- Stormwind (the gate) - Elwynn Forest
    { a = 1455, b = 1426, map = 1455, x = 15.07, y = 85.87, gate = "Ironforge" },  -- Ironforge (the gate) - Dun Morogh
    { a = 1429, b = 1436, map = 1429, x = 24.4, y = 80.2 },    -- Elwynn Forest - Westfall (the bridge)
    { a = 1426, b = 1432, map = 1426, x = 86.24, y = 51.28 },  -- Dun Morogh - Loch Modan (the tunnel)
    { a = 1432, b = 1437, map = 1432, x = 25.0, y = 10.7, name = "North Gate Pass" }, -- Loch Modan - Wetlands
    { a = 1417, b = 1424, map = 1417, x = 20.0, y = 29.5, name = "the gap in Thoradin's Wall" }, -- Arathi - Hillsbrad
    -- rough: the way through, to be walked and recorded (December 2026)
    -- (walked and recorded 19 December 2026: the way into the tunnel; the way
    -- through it is in ns.VIAS below)
    { a = 1448, b = 1450, map = 1448, x = 65.0, y = 8.3, name = "Timbermaw Hold (the tunnel)", -- Felwood - Moonglade
      rep = { id = 576, need = 3, name = "Timbermaw", advice = "Do the Timbermaw extra first?" } },
    -- the same tunnel goes on to Winterspring (its third way out; walked by
    -- Bartur, December 2026); from
    -- Moonglade you go back in through it (Bartur: Moonglade looked like a
    -- short ride to Everlook)
    { a = 1448, b = 1452, map = 1448, x = 68.4, y = 5.9, name = "Timbermaw Hold (the tunnel to Winterspring)", -- Felwood - Winterspring
      rep = { id = 576, need = 3, name = "Timbermaw", advice = "Do the Timbermaw extra first?" } },
}
-- zones next to each other with no way over the border on foot (mountains
-- all along): go round, or fly to the zone itself. Key: low:high uiMap.
ns.NO_WALK = {
    ["1417:1425"] = true, -- Arathi Highlands - The Hinterlands (Bartur: from Refuge Pointe there is no way)
    ["1450:1452"] = true, -- Moonglade - Winterspring: only through Timbermaw Hold (from Felwood's side)
}
-- places that look like a pass but are not (a fall off a cliff): a pass
-- learned near one of these is dropped
ns.PASS_BAD = {
    { a = 1432, b = 1437, map = 1432, x = 48.7, y = 10.4, r = 200 }, -- off the Stonewrought Dam
    { a = 1436, b = 1434, map = 1436, x = 45.0, y = 98.5, r = 400 }, -- swimming along the coast to Booty Bay (that is the swim, not a pass)
}

-- Cave entrances written by hand (used until you have walked in yourself)
-- (Blackrock Mountain counts as a cave: BRD and Blackrock Spire are inside it)
-- where you really walk into a dungeon, when the written entrance is the
-- mouth of a cave (cave = true: the way in is under ground)
ns.PORTALS = {
    ULDA = { map = 1418, x = 35.2, y = 10.3, cave = true }, -- deep in the dig cave, Badlands
    THANES = { map = 1455, x = 27.48, y = 48.01 },            -- in the tunnel under Ironforge
    ZF = { map = 1446, x = 38.7, y = 19.9 },                  -- walked in (Bartur, December 2026)
    -- the door of the temple out in the Pool of Tears (Bartur: 69.9, 54.3);
    -- the portal itself is deep under it - see ns.ENTER_WAY
    ST = { map = 1435, x = 69.9, y = 54.3, door = true },
}

-- Way points to places you cannot walk straight to (down in a tunnel under a
-- city, say), in order. Key: "map:x:y" of the target, as GD.ViaKey makes it.
-- Learned in game with /dr via, and put here for everyone.
-- ways in open country: you may join them anywhere along the way (in
-- tunnels and caves only at their start: a point below you is not near)
ns.VIA_OPEN = {
    ["1436:44.4:92.4"] = true, ["1434:27.6:76.7"] = true,
    ["1442:40.6:52.4"] = true, ["1442:39.6:49.8"] = true, ["1442:36.4:7.2"] = true,
    ["1432:49.4:12.9"] = true, ["1417:45.8:46.2"] = true, ["1417:25.0:21.3"] = true,
    ["1426:77.6:61.3"] = true, ["1426:64.9:58.5"] = true, ["1426:64.9:58.5#2"] = true,
    ["1426:64.9:58.5#3"] = true, ["1417:22.5:24.1#2"] = true, ["1417:22.5:24.1#3"] = true,
}
-- what a way is, for the arrow ("Around Gol'Bolar Quarry to Earthseer Farsen")
-- swims (for the fatigue box)
ns.VIA_SWIM = { ["1434:27.6:76.7"] = true }

-- a way that is one of several to the same place (Southshore to the bag,
-- besides the one by Refuge Pointe): followed when you are on it, never
-- the way you are sent to first
ns.VIA_ALT = { ["1417:22.5:24.1#2"] = true, ["1417:22.5:24.1#3"] = true }
-- ways only for a level and up
ns.VIA_MINLEVEL = { ["1417:22.5:24.1#3"] = 24 }

-- ways you walk either way (a ring round a hill, a path up and down)
ns.VIA_BOTH = { ["1426:64.9:58.5#3"] = true, ["1426:64.9:58.5#4"] = true }
ns.VIA_LABEL = {
    ["1426:77.6:61.3"] = "Around Gol'Bolar Quarry", ["1426:64.9:58.5"] = "Around Gol'Bolar Quarry",
    ["1426:64.9:58.5#2"] = "Around Gol'Bolar Quarry",
    ["1426:64.9:58.5#3"] = "Round the hill to the path up to %s",
    ["1426:64.9:58.5#4"] = "Up the path to %s",
}
-- how long a way takes on foot (recorded, pauses taken out), seconds
ns.VIA_SECS = {
    ["1442:40.6:52.4"] = 1054, ["1442:39.6:49.8"] = 38, ["1442:36.4:7.2"] = 301,
    ["1432:49.4:12.9"] = 163, ["1417:45.8:46.2"] = 338, ["1417:25.0:21.3"] = 246, ["1417:22.5:24.1"] = 99, ["1417:22.5:24.1#2"] = 290,
}

-- ways deep below the ground you walk on (by the start of their key): only
-- followed when you came in along them, never when you walk over them
ns.VIA_DEEP = { "1455:", "1434:27.5:77.8" } -- (Booty Bay: the way up goes round over itself)

ns.VIAS = {
    -- Timbermaw Hold: through the tunnel from Felwood to Moonglade (walked
    -- and recorded 19 December 2026). Inside the tunnel there is no zone
    -- map, so those points are on the Kalimdor map.
    ["1414:52.4:22.1"] = {
        { map = 1448, x = 65.0, y = 8.3, note = "Into the tunnel" },
        { map = 1448, x = 65.4, y = 6.9, note = "Then left" },
        { map = 1448, x = 64.9, y = 6.0, note = "Then right" },
        { map = 1448, x = 64.6, y = 3.3, note = "Then right" },
        { map = 1448, x = 65.2, y = 3.2, note = "Jump down on the right side of the bridge, then left under it" },
        { map = 1448, x = 65.4, y = 2.1 },
        { map = 1448, x = 65.4, y = 1.1, note = "Then right" },
        { map = 1448, x = 65.9, y = 0.8, note = "Then left" },
        { map = 1414, x = 52.3, y = 23.0 },
        { map = 1414, x = 52.3, y = 22.6, note = "Then left" },
        { map = 1414, x = 52.2, y = 22.5, note = "Then right" },
        { map = 1414, x = 52.2, y = 22.4, note = "Then right" },
        { map = 1414, x = 52.4, y = 22.3 },
        { map = 1414, x = 52.3, y = 22.3, note = "Then left" },
        { map = 1414, x = 52.4, y = 22.1, note = "Out of the tunnel - Moonglade" },
    },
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
    -- Barrens -> Stonetalon for low levels: north along the road, over the
    -- hills west of the Crossroads (away from the Horde guards), into
    -- Stonetalon and up to the abandoned camp (recorded on foot, Cherita)
    ["1442:40.6:52.4"] = {
        { map = 1413, x = 46.37, y = 73.8 },
        { map = 1413, x = 46.21, y = 72.49 },
        { map = 1413, x = 46.11, y = 70.93 },
        { map = 1413, x = 46.07, y = 69.36 },
        { map = 1413, x = 46.01, y = 67.8 },
        { map = 1413, x = 45.5, y = 66.52 },
        { map = 1413, x = 45.43, y = 64.99 },
        { map = 1413, x = 45.01, y = 63.55 },
        { map = 1413, x = 44.72, y = 62.04 },
        { map = 1413, x = 44.39, y = 60.55 },
        { map = 1413, x = 44.08, y = 59.08 },
        { map = 1413, x = 43.94, y = 57.52 },
        { map = 1413, x = 43.77, y = 56.13 },
        { map = 1413, x = 43.92, y = 54.71 },
        { map = 1413, x = 44.11, y = 53.72 },
        { map = 1413, x = 43.97, y = 52.25 },
        { map = 1413, x = 43.79, y = 50.77 },
        { map = 1413, x = 43.8, y = 49.2 },
        { map = 1413, x = 44.09, y = 47.74 },
        { map = 1413, x = 44.14, y = 46.17 },
        { map = 1413, x = 44.28, y = 44.69 },
        { map = 1413, x = 43.84, y = 43.4 },
        { map = 1413, x = 43.78, y = 41.85 },
        { map = 1413, x = 43.58, y = 40.34 },
        { map = 1413, x = 43.23, y = 38.9 },
        { map = 1413, x = 43.13, y = 38.65 },
        { map = 1413, x = 43.13, y = 37.69 },
        { map = 1413, x = 42.75, y = 36.31 },
        { map = 1413, x = 42.42, y = 35.26, note = "Climb starts here - avoids the lvl 40 Horde guards" },
        { map = 1413, x = 41.11, y = 35.73, note = "Up the slope - away from the Horde guards" },
        { map = 1413, x = 40.4, y = 35.8, note = "Up onto the first plateau" },
        { map = 1413, x = 39.77, y = 34.92 },
        { map = 1413, x = 39.23, y = 33.82, note = "Jump down here" },
        { map = 1413, x = 38.72, y = 32.89 },
        { map = 1413, x = 38.61, y = 32.73, note = "A bit up again" },
        { map = 1413, x = 37.77, y = 31.7, note = "Keep to the left ledge" },
        { map = 1413, x = 37.8, y = 30.62, note = "Down here" },
        { map = 1413, x = 38.17, y = 30.47, note = "Keep left" },
        { map = 1413, x = 38.25, y = 29.99, note = "Down here - the hard part is done" },
        { map = 1413, x = 38.09, y = 28.92 },
        { map = 1413, x = 38.01, y = 28.69 },
        { map = 1413, x = 37.22, y = 28.11 },
        { map = 1413, x = 36.24, y = 27.6 },
        { map = 1413, x = 35.34, y = 27.1 },
        { map = 1442, x = 83.94, y = 96.55 },
        { map = 1442, x = 81.86, y = 96.19 },
        { map = 1442, x = 80.08, y = 94.34 },
        { map = 1442, x = 78.15, y = 93.52 },
        { map = 1442, x = 76.1, y = 92.5 },
        { map = 1442, x = 74.21, y = 90.93 },
        { map = 1442, x = 72.19, y = 89.94 },
        { map = 1442, x = 70.24, y = 88.7 },
        { map = 1442, x = 68.43, y = 86.92 },
        { map = 1442, x = 66.45, y = 85.58 },
        { map = 1442, x = 64.4, y = 84.47 },
        { map = 1442, x = 62.36, y = 83.4 },
        { map = 1442, x = 60.6, y = 81.53 },
        { map = 1442, x = 59.99, y = 78.4 },
        { map = 1442, x = 59.44, y = 75.26 },
        { map = 1442, x = 59.22, y = 72.05 },
        { map = 1442, x = 58.66, y = 68.88 },
        { map = 1442, x = 57.5, y = 66.18 },
        { map = 1442, x = 55.86, y = 64.1 },
        { map = 1442, x = 53.95, y = 62.59 },
        { map = 1442, x = 53.2, y = 59.66 },
        { map = 1442, x = 52.63, y = 56.58 },
        { map = 1442, x = 52.65, y = 53.43 },
        { map = 1442, x = 51.49, y = 52.6 },
        { map = 1442, x = 49.24, y = 54.15 },
        { map = 1442, x = 47.09, y = 53.86 },
        { map = 1442, x = 44.96, y = 53.62 },
        { map = 1442, x = 42.83, y = 53.91 },
        { map = 1442, x = 40.87, y = 52.62 },
    },
    -- the abandoned camp -> the Mound of Dirt
    ["1442:39.6:49.8"] = {
        { map = 1442, x = 40.76, y = 52.54 },
        { map = 1442, x = 40.25, y = 50.91, note = "Keep right, down the ledge" },
        { map = 1442, x = 39.6, y = 50.65, note = "Still keep right" },
    },
    -- the Mound of Dirt -> Stonetalon Peak flight master (Teloren)
    ["1442:36.4:7.2"] = {
        { map = 1442, x = 39.6, y = 49.84 },
        { map = 1442, x = 37.76, y = 47.94 },
        { map = 1442, x = 37.53, y = 46.11 },
        { map = 1442, x = 38.13, y = 43.23 },
        { map = 1442, x = 39.95, y = 42.63 },
        { map = 1442, x = 42.76, y = 42.19 },
        { map = 1442, x = 43.35, y = 41.74, note = "Watch out: Pridewing Patriarch (rare, level 25) roams here - keep your distance" },
        { map = 1442, x = 45.4, y = 38.91 },
        { map = 1442, x = 46.29, y = 36.04 },
        { map = 1442, x = 46.68, y = 32.86 },
        { map = 1442, x = 46.96, y = 29.74 },
        { map = 1442, x = 46.48, y = 26.59 },
        { map = 1442, x = 45.72, y = 23.56 },
        { map = 1442, x = 44.95, y = 20.52 },
        { map = 1442, x = 44.09, y = 17.51 },
        { map = 1442, x = 42.4, y = 16 },
        { map = 1442, x = 40.25, y = 15.63 },
        { map = 1442, x = 38.34, y = 14.14 },
        { map = 1442, x = 37.55, y = 11.13 },
        { map = 1442, x = 36.65, y = 8.19 },
    },
    -- Thelsamar flight master -> the Eagle Figurine on the dam (on foot, Cherita)
    ["1432:49.4:12.9"] = {
        { map = 1432, x = 33.88, y = 50.84 },
        { map = 1432, x = 36.94, y = 49.74 },
        { map = 1432, x = 39.41, y = 45.57 },
        { map = 1432, x = 38.86, y = 39.9 },
        { map = 1432, x = 39.34, y = 34.16 },
        { map = 1432, x = 39.99, y = 28.42 },
        { map = 1432, x = 40.39, y = 22.69 },
        { map = 1432, x = 40.29, y = 16.94 },
        { map = 1432, x = 40.7, y = 13.33, note = "Go up onto the dam here" },
        { map = 1432, x = 43.15, y = 10.92, note = "Right, along the top of the dam" },
        { map = 1432, x = 44.81, y = 12.82 },
        { map = 1432, x = 48.19, y = 14.17 },
        { map = 1432, x = 49.08, y = 13.7, note = "Jump down onto the carved heads here" },
    },
    -- Wetlands graveyard (spirit healer) -> Refuge Pointe flight master (on foot, Cherita)
    ["1417:45.8:46.2"] = {
        { map = 1437, x = 49.37, y = 41.75 },
        { map = 1437, x = 49.97, y = 38.61 },
        { map = 1437, x = 49.52, y = 34.31 },
        { map = 1437, x = 49.23, y = 31.5, note = "Crocodiles in the river here - cross quickly (not while weak from Resurrection Sickness)" },
        { map = 1437, x = 49.38, y = 28.56 },
        { map = 1437, x = 50.44, y = 25.06 },
        { map = 1437, x = 50.87, y = 21.28 },
        { map = 1437, x = 50.86, y = 17.42 },
        { map = 1437, x = 50.9, y = 13.57 },
        { map = 1437, x = 51.04, y = 9.73 },
        { map = 1417, x = 45.39, y = 90.73 },
        { map = 1417, x = 45.42, y = 89.26, note = "Turn left" },
        { map = 1417, x = 44.11, y = 87.24 },
        { map = 1417, x = 44.01, y = 84.97, note = "Stay on the road to keep safe" },
        { map = 1417, x = 44.02, y = 82.82 },
        { map = 1417, x = 44.48, y = 78.49 },
        { map = 1417, x = 43.82, y = 74.37 },
        { map = 1417, x = 42.83, y = 70.23 },
        { map = 1417, x = 43.8, y = 66.16 },
        { map = 1417, x = 44.5, y = 63.97 },
        { map = 1417, x = 44.89, y = 59.7 },
        { map = 1417, x = 44.2, y = 55.4 },
        { map = 1417, x = 44.01, y = 50.97 },
        { map = 1417, x = 44.91, y = 46.85 },
    },
    -- Refuge Pointe -> the cart below Thoradin's Wall (on foot, Cherita)
    ["1417:25.0:21.3"] = {
        { map = 1417, x = 45.69, y = 46.18 },
        { map = 1417, x = 44.18, y = 49.4 },
        { map = 1417, x = 43.11, y = 53.07 },
        { map = 1417, x = 41.6, y = 54.75, note = "Stay on the road - spiders and raptors on both sides" },
        { map = 1417, x = 37.8, y = 53.42 },
        { map = 1417, x = 34.93, y = 52.26, note = "Watch out: the Forsaken Courier and four bodyguards (level 35) walk this road - get well off it and let them pass" },
        { map = 1417, x = 31.98, y = 51.91 },
        { map = 1417, x = 29.15, y = 50.66 },
        { map = 1417, x = 26.47, y = 48.88 },
        { map = 1417, x = 24.77, y = 45.29 },
        { map = 1417, x = 23.28, y = 41.52 },
        { map = 1417, x = 22.8, y = 39.46, note = "Stay on the road - spiders on the left, elementals on the right" },
        { map = 1417, x = 22.79, y = 37.24 },
        { map = 1417, x = 22.38, y = 32.88 },
        { map = 1417, x = 22.17, y = 31.43, note = "Leave the road to the right here" },
        { map = 1417, x = 22.72, y = 28.77 },
        { map = 1417, x = 23.16, y = 27.58, note = "Careful: elementals on the right" },
        { map = 1417, x = 24.13, y = 24.89 },
    },
    -- the cart -> up on Thoradin's Wall to the Messenger Bag
    ["1417:22.5:24.1"] = {
        { map = 1417, x = 25.0, y = 21.32, note = "Jump onto the barrel by the cart, then the right side rail of the cart - up it and left to the wooden ladder" },
        { map = 1417, x = 23.2, y = 23.11, note = "Some jumping from here: up and along the wall" },
    },
    -- Southshore (Darla Harris) to the cart by Thoradin's Wall, Alliance:
    -- along the road past Tarren Mill, through the gap in the wall, then
    -- on the right side of it (a level 26 bear on the left side). Ends on
    -- the way up to the bag.
    ["1417:22.5:24.1#2"] = { joins = true,
        { map = 1424, x = 49.36, y = 52.36 },
        { map = 1424, x = 51.01, y = 47.6 },
        { map = 1424, x = 51.07, y = 43.94, note = "Stay on the road - lvl 24 bears and spiders off it" },
        { map = 1424, x = 51.77, y = 39.3, note = "Turn right here, east along the road" },
        { map = 1424, x = 53.76, y = 38.18 },
        { map = 1424, x = 56.98, y = 36.7 },
        { map = 1424, x = 57.61, y = 36.68, note = "Crossroads: the Tarren Mill patrol comes out here" },
        { map = 1424, x = 59.83, y = 38.84, note = "Keep moving - the Tarren Mill patrol walks the road" },
        { map = 1424, x = 62.52, y = 41.44 },
        { map = 1424, x = 65.7, y = 42.9 },
        { map = 1424, x = 68.39, y = 45.67, note = "The Tarren Mill patrol may be on the road" },
        { map = 1424, x = 71.48, y = 47.58 },
        { map = 1424, x = 74.39, y = 49.99 },
        { map = 1424, x = 76.87, y = 53.22 },
        { map = 1424, x = 79.94, y = 55.09 },
        { map = 1424, x = 81.6, y = 55.8, note = "Off the road here - to the gap in the wall" },
        { map = 1417, x = 20.23, y = 29.38, note = "Through the gap, then right side of the wall" },
        { map = 1417, x = 21.52, y = 28.94, note = "Right side of the wall - lvl 26 bear on the left" },
        { map = 1417, x = 23.23, y = 25.39 },
        { map = 1417, x = 25.0, y = 21.32 },
    },
    -- the same, level 24 and up: from where you leave the road straight up
    -- the left side of the wall to the cart (a level 26 bear there - too
    -- much below that)
    ["1417:22.5:24.1#3"] = { joins = true,
        { map = 1424, x = 81.6, y = 55.8, note = "Off the road here - up the left side of the wall" },
        { map = 1424, x = 82.53, y = 54.09, note = "Left side of the wall - a lvl 26 bear about" },
        { map = 1424, x = 84.37, y = 52.01 },
        { map = 1417, x = 25.0, y = 21.32 },
    },
    -- Hall of the Thanes: around Gol'Bolar Quarry on the north side to the Dark Iron spies (no way past on the south side)
    ["1426:77.6:61.3"] = {
        { map = 1426, x = 66.34, y = 57.45 },
        { map = 1426, x = 66.75, y = 57.16 },
        { map = 1426, x = 67.09, y = 55.99 },
        { map = 1426, x = 67.38, y = 54.84 },
        { map = 1426, x = 67.72, y = 53.81 },
        { map = 1426, x = 68.19, y = 53.35 },
        { map = 1426, x = 68.62, y = 52.92 },
        { map = 1426, x = 68.99, y = 52.79 },
        { map = 1426, x = 69.57, y = 53.23 },
        { map = 1426, x = 69.93, y = 53.43 },
        { map = 1426, x = 70.25, y = 53.87 },
        { map = 1426, x = 70.58, y = 54.39 },
        { map = 1426, x = 70.92, y = 54.92 },
        { map = 1426, x = 71.26, y = 55.41 },
        { map = 1426, x = 71.6, y = 55.91 },
        { map = 1426, x = 71.9, y = 56.58 },
        { map = 1426, x = 71.98, y = 57.45 },
        { map = 1426, x = 72.1, y = 58.67 },
        { map = 1426, x = 74.5, y = 59.6 },
    },
    -- ... and back around the quarry to turn in
    -- (from the south-east corner of the quarry, where the south side is
    -- blocked: up to the way round - a second way to the same place)
    ["1426:64.9:58.5#2"] = { joins = true,
        { map = 1426, x = 70.11, y = 60.98 },
        { map = 1426, x = 71.06, y = 60.47 },
        { map = 1426, x = 71.72, y = 60.11 },
        { map = 1426, x = 72.1, y = 58.67 },
    },
    ["1426:64.9:58.5"] = { joins = true, -- (ends on the ring round Farsen's hill)
        { map = 1426, x = 77.6, y = 61.3 },
        { map = 1426, x = 74.5, y = 59.6 },
        { map = 1426, x = 72.1, y = 58.67 },
        { map = 1426, x = 71.98, y = 57.45 },
        { map = 1426, x = 71.9, y = 56.58 },
        { map = 1426, x = 71.6, y = 55.91 },
        { map = 1426, x = 71.26, y = 55.41 },
        { map = 1426, x = 70.92, y = 54.92 },
        { map = 1426, x = 70.58, y = 54.39 },
        { map = 1426, x = 70.25, y = 53.87 },
        { map = 1426, x = 69.93, y = 53.43 },
        { map = 1426, x = 69.57, y = 53.23 },
        { map = 1426, x = 68.99, y = 52.79 },
        { map = 1426, x = 68.62, y = 52.92 },
        { map = 1426, x = 68.19, y = 53.35 },
        { map = 1426, x = 67.72, y = 53.81 },
        { map = 1426, x = 67.38, y = 54.84 },
        { map = 1426, x = 67.09, y = 55.99 },
        { map = 1426, x = 66.75, y = 57.16 },
        { map = 1426, x = 66.34, y = 57.45 },
    },
    -- the ring round the foot of Earthseer Farsen's hill (walked both ways;
    -- the arrow takes the shorter side to the path up)
    ["1426:64.9:58.5#3"] = { joins = true,
        { map = 1426, x = 66.64, y = 54.8 },
        { map = 1426, x = 66.22, y = 54.71 },
        { map = 1426, x = 65.87, y = 54.65 },
        { map = 1426, x = 65.46, y = 54.64 },
        { map = 1426, x = 65.01, y = 54.75 },
        { map = 1426, x = 64.6, y = 55.01 },
        { map = 1426, x = 64.29, y = 55.44 },
        { map = 1426, x = 63.82, y = 56.13 },
        { map = 1426, x = 63.59, y = 56.54 },
        { map = 1426, x = 63.44, y = 57.07 },
        { map = 1426, x = 63.38, y = 57.63 },
        { map = 1426, x = 63.33, y = 58.18 },
        { map = 1426, x = 63.31, y = 58.48 },
        { map = 1426, x = 63.34, y = 58.74 },
        { map = 1426, x = 63.44, y = 59.01 },
        { map = 1426, x = 63.6, y = 59.09 },
        { map = 1426, x = 63.83, y = 59.2 },
        { map = 1426, x = 63.94, y = 59.25 },
        { map = 1426, x = 64.17, y = 59.34 },
        { map = 1426, x = 64.39, y = 59.55 },
        { map = 1426, x = 64.94, y = 59.39 },
        { map = 1426, x = 65.2, y = 59.23 },
        { map = 1426, x = 65.37, y = 59.08 },
        { map = 1426, x = 65.6, y = 58.81 },
        { map = 1426, x = 65.73, y = 58.61 },
        { map = 1426, x = 66.09, y = 58.13 },
        { map = 1426, x = 66.25, y = 57.86 },
        { map = 1426, x = 66.34, y = 57.45 },
        { map = 1426, x = 66.52, y = 56.76 },
        { map = 1426, x = 66.57, y = 56.37 },
        { map = 1426, x = 66.58, y = 55.56 },
        { map = 1426, x = 66.58, y = 55.01 },
        { map = 1426, x = 66.64, y = 54.8 },
    },
    -- the one path up the hill to Farsen
    ["1426:64.9:58.5#4"] = {
        { map = 1426, x = 63.94, y = 59.25, note = "The path up to Earthseer Farsen starts here" },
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
    ["12>45"] = 97, ["14>6"] = 206, ["16>43"] = 73, ["19>45"] = 266, ["26>65"] = 190, ["27>26"] = 85, ["28>52"] = 326, ["2>14"] = 444, ["2>16"] = 450,
    ["2>19"] = 245, ["2>4"] = 79, ["2>45"] = 177, ["2>5"] = 114, ["2>71"] = 157, ["3276>2"] = 244, ["3276>45"] = 278, ["3276>6"] = 282,
    ["32>31"] = 163, ["32>64"] = 235, ["37>28"] = 273, ["39>27"] = 772, ["39>31"] = 176, ["39>32"] = 154, ["39>80"] = 262, ["43>14"] = 68,
    ["43>6"] = 256, ["45>2"] = 189, ["45>3276"] = 281, ["45>5"] = 150, ["4>2"] = 82, ["4>6"] = 325, ["52>65"] = 122, ["5>2"] = 113, ["5>71"] = 61,
    ["64>27"] = 384, ["64>65"] = 285, ["66>6"] = 260, ["6>14"] = 265, ["6>2"] = 210, ["6>43"] = 298, ["6>7"] = 128, ["6>71"] = 172, ["6>8"] = 102,
    ["71>12"] = 122, ["71>5"] = 63, ["71>74"] = 103, ["74>6"] = 94, ["7>14"] = 108, ["7>2"] = 260, ["7>43"] = 177, ["7>6"] = 89, ["80>37"] = 438,
    ["8>6"] = 109, ["8>7"] = 153,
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
    { a = "darn_portal",      b = "rut_portal",   kind = "portal",  minutes = 0.1, wait = 0 },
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

----------------------------------------------------------------------
-- Dungeons with more than one way in (Maraudon): the caves outside with
-- their paths, the sides inside (found by the subzone you are in), and
-- what the run is for - that decides the portal you take first.
-- Steps carry cave = "<path>" (outside) or wing = "<side>" (inside).
----------------------------------------------------------------------
ns.WINGS = {
    MARA = {
        sides = {
            orange = "the orange side (Foulspore Cavern)",
            purple = "the purple side (Wicked Grotto)",
            falls  = "Poison Falls and Earth Song Falls",
        },
        portal = {
            orange = "the orange portal (Foulspore Cavern) - the right-hand path, with orange crystals",
            purple = "the purple portal (Wicked Grotto) - the left-hand path, with purple crystals: keep to the upper level",
        },
        subzones = { ["foulspore"] = "orange", ["wicked grotto"] = "purple", ["poison falls"] = "falls", ["earth song"] = "falls" },
        caves = {
            door   = "by the stone door",
            middle = "the middle path, between the statues",
            purple = "the purple way (left - keep to the upper level), to the Wicked Grotto",
            orange = "the orange way (right), to Foulspore Cavern",
        },
        goals = {
            quests   = { first = "orange", name = "The quests",
                         text = "Everything in the caves, then the orange portal (Foulspore Cavern). The purple side after." },
            princess = { first = "purple", skip = "orange", name = "Fastest to Princess",
                         text = "Only what is on the purple way, then the purple portal (Wicked Grotto). The orange side is left out." },
        },
        goalDefault = "quests",
        goalAsk = "All pre-quests are done. What is this run for? It decides what you do in the caves and which portal you take.",
    },
}

----------------------------------------------------------------------
-- Hand-ins after a dungeon in this order (the way through the zone, so
-- you end where you fly from) - unless you stand by a later one already
----------------------------------------------------------------------
ns.AFTER_ORDER = {
    -- Maraudon: south to north through Desolace, Nijel's Point (flight
    -- master) last: the Pariah, Woodwyrd in Shen'dralar, Twisted Evils,
    -- Vyletongue Corruption, Corruption of Earth and Seed - then what is
    -- handed in elsewhere (Seed of Life in Moonglade, Shadowshard Fragments)
    MARA = { 7067, 93404, 7028, 7041, 7029, 7065, 7064, { 7066, 7070, 7068 } },
}

-- Inns (innkeepers), for "make this inn your home?". Places are about right
-- (from memory of the classic maps - not checked one by one); the exact place
-- is learned when you talk to an innkeeper (ns.db.inns).
-- { faction ("A", "H" or "N"), innkeeper, town, uiMap, x, y }
ns.INNS = {
    { "A", "Innkeeper Allison", "Stormwind", 1453, 52.6, 65.7 },
    { "A", "Innkeeper Firebrew", "Ironforge", 1455, 18.1, 51.4 },
    { "A", "Innkeeper Saelienne", "Darnassus", 1457, 67.4, 15.6 },
    { "A", "Innkeeper Farley", "Goldshire", 1429, 43.8, 65.8 },
    { "A", "Innkeeper Belm", "Kharanos", 1426, 47.4, 52.4 },
    { "A", "Innkeeper Keldamyr", "Dolanaar", 1438, 55.6, 59.8 },
    { "A", "Innkeeper Brianna", "Lakeshire", 1433, 26.9, 44.6 },
    { "A", "Innkeeper Trelayne", "Darkshire", 1431, 74.0, 44.6 }, -- (Bartur talked to her)
    { "A", "Innkeeper Heather", "Sentinel Hill", 1436, 52.8, 53.6 },
    { "A", "Innkeeper Hearthstove", "Thelsamar", 1432, 35.5, 48.4 },
    { "A", "Innkeeper Helbrek", "Menethil Harbor", 1437, 10.7, 60.9 },
    { "A", "Innkeeper Anderson", "Southshore", 1424, 51.2, 58.9 },
    { "A", "Innkeeper Thulfram", "Aerie Peak", 1425, 13.9, 41.6 },
    { "A", "Innkeeper Shaussiy", "Auberdine", 1439, 37.0, 44.1 },
    { "A", "Innkeeper Kimlya", "Astranaar", 1440, 37.0, 49.2 },
    { "A", "Innkeeper Faralia", "Stonetalon Peak", 1442, 35.6, 5.8 },
    { "A", "Innkeeper Lyshaerya", "Nijel's Point", 1443, 66.3, 6.6 },
    { "A", "Innkeeper Janene", "Theramore", 1445, 66.6, 45.2 },
    { "A", "Innkeeper Shyria", "Feathermoon", 1444, 31.0, 43.4 },
    { "N", "Innkeeper Skindle", "Booty Bay", 1434, 27.0, 77.3 },
    { "N", "Innkeeper Fizzgrimble", "Gadgetzan", 1446, 52.5, 27.9 },
    { "N", "Innkeeper Wiley", "Ratchet", 1413, 62.0, 39.4 },
    { "N", "Innkeeper Vizzie", "Everlook", 1452, 61.3, 38.9 },
    { "N", "Calandrath", "Cenarion Hold", 1451, 51.8, 39.0 },
    { "N", "Jessica Chambers", "Light's Hope Chapel", 1423, 81.6, 58.1 },
    { "H", "Innkeeper Gryshka", "Orgrimmar", 1454, 54.0, 68.6 },
    { "H", "Innkeeper Norman", "Undercity", 1458, 67.7, 37.9 },
    { "H", "Innkeeper Pala", "Thunder Bluff", 1456, 45.8, 64.6 },
    { "H", "Innkeeper Boorand Plainswind", "The Crossroads", 1413, 52.0, 29.9 },
    { "H", "Innkeeper Renfrew", "Brill", 1420, 61.7, 52.0 },
    { "H", "Innkeeper Grosk", "Razor Hill", 1411, 51.5, 41.6 },
    { "H", "Innkeeper Kauth", "Bloodhoof Village", 1412, 46.6, 61.1 },
    { "H", "Innkeeper Shay", "Tarren Mill", 1424, 62.8, 19.0 },
    { "H", "Innkeeper Adegwa", "Hammerfall", 1417, 73.9, 32.5 },
    { "H", "Innkeeper Karakul", "Stonard", 1435, 45.1, 56.7 },
    { "H", "Innkeeper Thulbek", "Grom'gol", 1434, 31.5, 29.8 },
    { "H", "Innkeeper Bates", "The Sepulcher", 1421, 43.2, 41.3 },
    { "H", "Innkeeper Kaylisk", "Splintertree Post", 1440, 73.9, 60.6 },
    { "H", "Innkeeper Jayka", "Sun Rock Retreat", 1442, 47.5, 62.1 },
    { "H", "Innkeeper Sikewa", "Shadowprey Village", 1443, 24.1, 68.2 },
    { "H", "Innkeeper Greul", "Camp Mojache", 1444, 74.8, 45.1 },
    { "H", "Innkeeper Harm", "Brackenwall Village", 1445, 36.4, 32.3 },
    { "H", "Innkeeper Abeqwa", "Freewind Post", 1441, 46.0, 51.6 },
    { "H", "Innkeeper Byula", "Camp Taurajo", 1413, 45.6, 59.0 },
    { "H", "Lard", "Revantusk Village", 1425, 78.1, 81.3 },
}

-- the way from the door to the portal, where it is not just "walk in": shown
-- with the step "Enter ..." (in our own words)
ns.ENTER_WAY = {
    ST = "The door is the temple out in the middle of the Pool of Tears - swim out to it.\n"
      .. "1. Down the stairs to the water, swim over the flooded room and follow the halls in.\n"
      .. "2. At the crossing go left, through the door with the mask (Den of the Caller) - not the one with the stone tablets.\n"
      .. "3. Down the hall to the Hall of Bones, drop one level - the green portal.",
}

-- the way through a dungeon, in the order that works (shown once when you
-- come in, and kept in the step's tip)
ns.RUN_WAY = {
    -- each: a short title (where, what), then a line or two; warn = the
    -- thing that goes wrong if you miss it
    ST = {
        { "Pit of Refuse - Atal'alarion", {
            "Far right hall down from the portal. Clear the ring and the six platforms.",
            "Statues: S, N, SW, SE, NW, NE (north up). Then Atal'alarion in the pit." } },
        { "The balconies - six trolls", {
            "Middle-left hall up from the portal, all the way round.",
            "Gasher, Loro, Hukku, Zolo, Mijan, Zul'Lor - the green wall drops." } },
        { "The middle hall - clear it all", {
            "Kill EVERY dragon and dragonkin here - or they join the Shade later." }, warn = true },
        { "Lair of the Chosen - Jammal'an", {
            "Pull the trolls out. Ogom first, then Jammal'an (stop his heals)." } },
        { "Middle hall - Dreamscythe and Weaver", {
            "Backs to a wall - no one into the hole.",
            "Egg of Hakkar or the scroll: the west hall to the Avatar." } },
        { "South hall - Morphaz, Hazzas, Shade of Eranikus", {
            "No small dragons left? Then the Shade. Essence Font at the back." } },
    },
}

-- where an NPC stands that is hard to find from the map (shown with every
-- step at them)
ns.NPC_TIPS = {
    n332 = "Master Mathias Shaw is upstairs in the SI:7 house in Old Town - up the stairs to the floor above the ground floor.",
}

-- Rides timed in game (Bartur, mount + carrot, about 11.1 yards/s): the way
-- the road goes, not the straight line. Both ways; a start or end within
-- 250 yards counts. Scaled to your own speed.
ns.RIDE_TIMES = {
    -- Talonbranch Glade flight master down to Greta Mosshoof (Emerald
    -- Sanctuary): 6:30 - the Felwood road winds, about 1.9x the straight line
    { a = { map = 1448, x = 62.4, y = 24.2 }, b = { map = 1448, x = 51.1, y = 82.2 }, sec = 390, speed = 11.1 },
    -- Greta to the Ashenvale border on the road: 0:45
    { a = { map = 1448, x = 51.1, y = 82.2 }, b = { map = 1440, x = 55.7, y = 28.8 }, sec = 45, speed = 11.1 },
    -- the border to the Astranaar flight master: 4:43 (east first, then west)
    { a = { map = 1440, x = 55.7, y = 28.8 }, b = { map = 1440, x = 34.4, y = 48.0 }, sec = 283, speed = 11.1 },
}
