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
    ["1455:32.2:44.5#2"] = { -- Thom Filch, from Afadra Dunwall
        { map = 1455, x = 33.79, y = 48.85 }, { map = 1455, x = 36.85, y = 50.61 },
        { map = 1455, x = 35.55, y = 48.03 },
    },
}

ns.CAVES = {
    { map = 1418, x = 44.5, y = 12.1, name = "the dig site cave by Uldaman" },          -- Badlands
    { map = 1428, x = 29.4, y = 38.3, name = "the way into Blackrock Mountain" },       -- Burning Steppes
    { map = 1427, x = 34.8, y = 85.3, name = "the way into Blackrock Mountain" },       -- Searing Gorge
    { map = 1436, x = 42.5, y = 71.7, name = "the house in Moonbrook (the mine below leads to the Deadmines)" }, -- Westfall
}

ns.TRANSPORTS = {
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
