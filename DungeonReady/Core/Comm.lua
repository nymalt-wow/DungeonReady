local _, ns = ...
local C = {}
ns.Comm = C
ns:RegisterModule(C)
C._tag = "comm"

----------------------------------------------------------------------
-- Sharing between players who have Dungeon Ready. Hidden addon messages:
-- nothing shows in chat, players without the addon never see them.
--
--  * guild:  learned passes and cave entrances, and the newest version
--  * group:  the same, plus which dungeon quests each member has and has
--            done, so the guide can say who still needs what
--
-- Messages (fields split by ";"):
--   H;version;dataVersion;passes;caves;checksum;reply   hello
--   P;zoneA;zoneB;x10;y10;marked                         a pass
--   C;caveMap;zone;x10;y10;marked                        a cave entrance
--   E;dungeonKey;zone;x10;y10;cave                       where you walk into a dungeon
--                                                        (cave: 0, 1 = under ground, or the cave map)
--   D;dataVersion;mask                                   dungeon quests done
--   L;id:state,id:state,...                              dungeon quests in the log
--   U;name:version:day,...                               guildies known to use it (guild only)
--   V;targetKey;map,x10,y10;map,x10,y10...               way points to a target (/dr via)
----------------------------------------------------------------------
local PREFIX = "DungeonReady"
local OLD_PREFIX = "DungeonPrep" -- the old name: only to tell old versions there is a new one
local SEND_GAP = 1.0 -- seconds between messages (the game throttles addon messages)
local RELEASES = "github.com/nymalt-wow/DungeonReady/releases"
local DOWNLOAD = "https://github.com/nymalt-wow/DungeonReady/releases/latest"

local queue = {}       -- { msg, chan, target }
local trusted = {}     -- [sender] = true: seen on the guild or group channel
local synced = {}      -- [sender] = true: our passes already sent to them this session
local members = {}     -- [shortName] = { ver, log = {[q]=state}, done = {[q]=true}, dv }
local newVersion       -- a newer version seen, told once
local got = {}         -- [shortName] = count of new passes/caves, for one chat line
local versions = {}    -- [shortName] = their Dungeon Ready version

local function Short(name)
    if not name or ns.Secret(name) then return end
    return Ambiguate and Ambiguate(name, "none") or name:match("^[^-]+")
end
local function Me() return UnitName("player") end

local function Send(msg, chan, target, first, prefix)
    local item = { msg, chan, target, prefix }
    if first then table.insert(queue, 1, item) else queue[#queue + 1] = item end
end

local function Flush()
    local item = table.remove(queue, 1)
    if not item then return end
    local fn = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if fn then pcall(fn, item[4] or PREFIX, item[1], item[2], item[3]) end
end

local function GroupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

local function Num(v) return tonumber(v) end
local function X10(v) return math.floor((v or 0) * 10 + 0.5) end

----------------------------------------------------------------------
-- Version
----------------------------------------------------------------------
local function Parts(v)
    local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.?(%d*)")
    return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0
end
function C.Newer(a, b) -- is version a newer than b?
    local a1, a2, a3 = Parts(a)
    local b1, b2, b3 = Parts(b)
    if a1 ~= b1 then return a1 > b1 end
    if a2 ~= b2 then return a2 > b2 end
    return a3 > b3
end
-- a window with the download link, ready to copy (an addon cannot open a browser)
local function UpdatePopup(v)
    if not (StaticPopupDialogs and StaticPopup_Show) then return end
    if InCombatLockdown and InCombatLockdown() then
        C.popupAfterCombat = v
        return
    end
    StaticPopupDialogs.DUNGEONREADY_UPDATE = StaticPopupDialogs.DUNGEONREADY_UPDATE or {
        text = "|cffe8b04aDungeon Ready|r %s is out - you have %s.\n\nPress Ctrl+C to copy the link, and open it in your browser:",
        button1 = OKAY or "OK",
        hasEditBox = true,
        editBoxWidth = 330,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        OnShow = function(self)
            local eb = self.editBox or self.EditBox or (self.GetName and _G[self:GetName() .. "EditBox"])
            if eb then
                eb:SetText(DOWNLOAD)
                eb:HighlightText()
                eb:SetFocus()
                -- keep the link as it is, even if someone types in the box
                eb:SetScript("OnTextChanged", function(box) if box:GetText() ~= DOWNLOAD then box:SetText(DOWNLOAD); box:HighlightText() end end)
            end
        end,
        EditBoxOnEnterPressed = function(box) box:GetParent():Hide() end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    }
    StaticPopup_Show("DUNGEONREADY_UPDATE", v, ns.VERSION)
end

local function SeeVersion(v)
    if not v or not C.Newer(v, ns.VERSION) then return end
    if newVersion and not C.Newer(v, newVersion) then return end
    newVersion = v
    ns.Print("version |cffe8b04a%s|r is out (you have %s). Get it at |cff7fbfff%s|r", v, ns.VERSION, RELEASES)
    -- the window once per new version, not every login
    if ns.db.updatePopup and ns.db.popupSeen ~= v then
        ns.db.popupSeen = v
        UpdatePopup(v)
    end
end

----------------------------------------------------------------------
-- The dungeon quests, in a fixed order (the same data gives the same list)
----------------------------------------------------------------------
local questList, dataVersion
local function Quests()
    if questList then return questList, dataVersion end
    local set = {}
    for _, d in pairs(ns.dungeons) do
        for _, s in ipairs(d.steps) do
            if s.quest and s.quest > 0 then set[s.quest] = true end
        end
    end
    questList = {}
    for q in pairs(set) do questList[#questList + 1] = q end
    table.sort(questList)
    local sum = 0
    for i, q in ipairs(questList) do sum = (sum + q * (i % 97 + 1)) % 999983 end
    dataVersion = #questList .. "x" .. sum
    return questList, dataVersion
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function Encode(bits)
    local out = {}
    for i = 1, #bits, 6 do
        local v = 0
        for k = 0, 5 do if bits[i + k] then v = v + 2 ^ k end end
        out[#out + 1] = B64:sub(v + 1, v + 1)
    end
    return table.concat(out)
end
local function Decode(str, n)
    local bits = {}
    for i = 1, #str do
        local v = (B64:find(str:sub(i, i), 1, true) or 1) - 1
        for k = 0, 5 do
            bits[(i - 1) * 6 + k + 1] = v % 2 == 1
            v = math.floor(v / 2)
        end
    end
    return bits
end

local function DoneMessage()
    local list, dv = Quests()
    local bits = {}
    for i, q in ipairs(list) do bits[i] = ns.Quests.IsCompleted(q) and true or false end
    return "D;" .. dv .. ";" .. Encode(bits)
end
local function LogMessage()
    local list = Quests()
    local parts = {}
    for _, q in ipairs(list) do
        local st = ns.Quests.State(q)
        if st == 1 or st == 2 then parts[#parts + 1] = q .. ":" .. st end
    end
    return "L;" .. table.concat(parts, ",")
end

----------------------------------------------------------------------
-- Passes and caves
----------------------------------------------------------------------
local function Counts()
    local np, nc, sum = 0, 0, 0
    for _, p in ipairs(ns.db.passes or {}) do
        np = np + 1
        sum = (sum + p.a * 7 + p.b * 13 + math.floor(p.x or 0) * 31 + math.floor(p.y or 0) * 37) % 999983
    end
    for cave, c in pairs(ns.db.caves or {}) do
        nc = nc + 1
        sum = (sum + cave * 11 + math.floor(c.x or 0) * 29 + math.floor(c.y or 0) * 41) % 999983
    end
    for key, list in pairs(ns.db.vias or {}) do
        nc = nc + 1
        sum = (sum + #key * 19 + #list * 23) % 999983
    end
    for key, p in pairs(ns.db.portals or {}) do
        nc = nc + 1
        sum = (sum + #key * 17 + math.floor(p.x or 0) * 43 + math.floor(p.y or 0) * 47) % 999983
    end
    return np, nc, sum
end

local function PassMsg(p)
    return ("P;%d;%d;%d;%d;%d"):format(p.a, p.b, X10(p.x), X10(p.y), p.name and 1 or 0)
end
local function CaveMsg(cave, c)
    return ("C;%d;%d;%d;%d;%d"):format(cave, c.map, X10(c.x), X10(c.y), c.marked and 1 or 0)
end

local function PortalMsg(key, p)
    local cave = (p.cave == true and 1) or (type(p.cave) == "number" and p.cave) or 0
    return ("E;%s;%d;%d;%d;%d"):format(key, p.map, X10(p.x), X10(p.y), cave)
end

local function ViaMsg(key, list)
    local parts = { "V", key }
    for _, v in ipairs(list) do parts[#parts + 1] = ("%d,%d,%d"):format(v.map, X10(v.x), X10(v.y)) end
    return table.concat(parts, ";")
end

local function SendAllWays(chan, target)
    for key, list in pairs(ns.db.vias or {}) do
        if #list > 0 then Send(ViaMsg(key, list), chan, target) end
    end
    for key, p in pairs(ns.db.portals or {}) do
        if p.map and p.x then Send(PortalMsg(key, p), chan, target) end
    end
    for _, p in ipairs(ns.db.passes or {}) do
        if p.a and p.b and p.x then Send(PassMsg(p), chan, target) end
    end
    for cave, c in pairs(ns.db.caves or {}) do
        if c.map and c.x then Send(CaveMsg(cave, c), chan, target) end
    end
end

local function Hello(chan, target, reply, prefix)
    local _, dv = Quests()
    local np, nc, sum = Counts()
    Send(("H;%s;%s;%d;%d;%d;%d"):format(ns.VERSION, dv, np, nc, sum, reply and 1 or 0), chan, target, true, prefix)
end

-- a pass or cave this character just learned: tell guild and group
function C.ShareNew(kind, entry, cave)
    if not ns.db then return end
    local msg = (kind == "pass" and PassMsg(entry)) or (kind == "portal" and PortalMsg(cave, entry))
        or (kind == "via" and ViaMsg(cave, entry)) or CaveMsg(cave, entry)
    if ns.db.shareGuild and IsInGuild and IsInGuild() then Send(msg, "GUILD") end
    local g = GroupChannel()
    if ns.db.shareGroup and g then Send(msg, g) end
end

local notifyPending
local function NoteGot(who)
    got[who] = (got[who] or 0) + 1
    if notifyPending then return end
    notifyPending = true
    C_Timer.After(5, function()
        notifyPending = false
        if ns.db.shareNotify then
            for name, n in pairs(got) do
                ns.Print("got %d new way%s (passes, cave and dungeon entrances) from %s.", n, n == 1 and "" or "s", name)
            end
        end
        wipe(got)
        if ns.Guide then ns.Guide.dirtyLegs = true end
        ns.RequestUpdate(0.5)
    end)
end

----------------------------------------------------------------------
-- Group: what each member has
----------------------------------------------------------------------
local function GroupNames()
    local out = {}
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    if n == 0 then return out end
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and n or (n - 1) do
        local name = UnitName(raid and ("raid" .. i) or ("party" .. i))
        local short = name and Short(name)
        if short and short ~= Me() then out[short] = true end
    end
    return out
end

local lastSent = {}  -- what we told the group last: { done, log }
local sentTo = {}    -- [name] = true: members that have our state
local stateTimer
local function SendState(force)
    local g = GroupChannel()
    if not (g and ns.db.shareGroup) then return end
    local done, log = DoneMessage(), LogMessage()
    if force or done ~= lastSent.done then Send(done, g) end
    if force or log ~= lastSent.log then Send(log, g) end
    lastSent.done, lastSent.log = done, log
end
local function ScheduleState(force)
    if stateTimer then stateTimer.force = stateTimer.force or force return end
    stateTimer = { force = force }
    C_Timer.After(2.5, function()
        local f = stateTimer.force
        stateTimer = nil
        SendState(f)
    end)
end

local function OnRoster()
    local now = GroupNames()
    for name in pairs(members) do if not now[name] then members[name] = nil end end
    if not GroupChannel() then wipe(sentTo); wipe(lastSent) return end
    local fresh = false
    for name in pairs(now) do if not sentTo[name] then fresh = true; sentTo[name] = true end end
    for name in pairs(sentTo) do if not now[name] then sentTo[name] = nil end end
    if fresh and ns.db.shareGroup then
        Hello(GroupChannel())
        ScheduleState(true)
    end
    ns.RequestUpdate(0.5)
end

-- members of the group that use Dungeon Ready (and those that do not)
function C.Members()
    local out, without = {}, {}
    for name in pairs(GroupNames()) do
        local m = members[name]
        if m and (m.done or m.log) then out[#out + 1] = { name = name, m = m, ver = versions[name] }
        else without[#without + 1] = name end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    table.sort(without)
    return out, without
end

-- 3 done, 2 ready to turn in, 1 in the log, 0 not taken, nil: not known
function C.MemberState(m, q)
    if not (m and q) then return end
    if m.log and m.log[q] then return m.log[q] end
    if m.done and m.done[q] then return 3 end
    if m.done then return 0 end
end

----------------------------------------------------------------------
-- Guild: who is in it and online (from the guild roster)
----------------------------------------------------------------------
local roster = {}      -- [shortName] = online (true/false)
local function ReadRoster()
    wipe(roster)
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return end
    for i = 1, GetNumGuildMembers() or 0 do
        local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if name then roster[Short(name)] = online and true or false end
    end
end
local function AskRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
end
local function InGuild(name) return roster[Short(name)] ~= nil end

-- guildies who use Dungeon Ready: { name, ver, online }, online first
function C.GuildUsers()
    ReadRoster()
    local out = {}
    for name, u in pairs(ns.db.guildUsers or {}) do
        if roster[name] ~= nil then -- still in the guild
            out[#out + 1] = { name = name, ver = versions[name] or u.ver, online = roster[name],
                              seen = u.seen, me = name == Me() }
        end
    end
    table.sort(out, function(a, b)
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    return out
end
C.AskRoster = AskRoster

-- you count too, while you are in the guild
local function NoteSelf()
    if not (IsInGuild and IsInGuild() and Me()) then return end
    ns.db.guildUsers = ns.db.guildUsers or {}
    ns.db.guildUsers[Me()] = { ver = ns.VERSION, seen = time and time() or 0 }
end

-- the list is shared in the guild, so it grows with what everyone has seen:
-- a guildie you never meet still shows up once someone else has met them
local USERS_DAYS = 90 -- older than this is not passed on
local function Day(t) return math.floor((t or 0) / 86400) end
local function SendUsers()
    if not (ns.db.shareGuild and IsInGuild and IsInGuild()) then return end
    NoteSelf()
    local today, parts, len = Day(time and time() or 0), {}, 0
    local function flush()
        if #parts > 0 then Send("U;" .. table.concat(parts, ","), "GUILD") end
        parts, len = {}, 0
    end
    for name, u in pairs(ns.db.guildUsers or {}) do
        local d = Day(u.seen)
        if today - d <= USERS_DAYS and u.ver then
            local e = ("%s:%s:%d"):format(name, u.ver, d)
            if len + #e > 220 then flush() end
            parts[#parts + 1] = e
            len = len + #e + 1
        end
    end
    flush()
end
C.SendUsers = SendUsers

----------------------------------------------------------------------
-- Receive
----------------------------------------------------------------------
local function Allowed(chan, sender)
    if chan == "GUILD" then return ns.db.shareGuild end
    if chan == "PARTY" or chan == "RAID" or chan == "INSTANCE_CHAT" then return ns.db.shareGroup end
    if chan == "WHISPER" then
        if trusted[sender] then return true end
        -- the answer to our hello in the guild channel comes as a whisper
        if ns.db.shareGuild then
            if not next(roster) then ReadRoster() end
            return InGuild(sender)
        end
    end
end

local handlers = {}
handlers.H = function(f, chan, sender)
    SeeVersion(f[2])
    trusted[sender] = true
    local name = Short(sender)
    versions[name] = f[2]
    if chan == "GUILD" or (chan == "WHISPER" and InGuild(sender)) then
        ns.db.guildUsers = ns.db.guildUsers or {}
        ns.db.guildUsers[name] = { ver = f[2], seen = time and time() or 0 }
    end
    if f[7] ~= "1" then
        -- they just said hello: answer once, so they know us too
        if chan == "GUILD" then Hello("WHISPER", sender, true)
        elseif not sentTo[name] then sentTo[name] = true; ScheduleState(true) end
    end
    -- different ways? send ours (once per player and session)
    local np, nc, sum = Counts()
    local same = Num(f[4]) == np and Num(f[5]) == nc and Num(f[6]) == sum
    if not same and not synced[sender] and (np + nc) > 0 then
        synced[sender] = true
        SendAllWays("WHISPER", sender)
    end
end
handlers.P = function(f, chan, sender)
    local a, b, x, y = Num(f[2]), Num(f[3]), Num(f[4]), Num(f[5])
    if not (a and b and x and y) then return end
    if ns.Travel.AddPass(a, b, x / 10, y / 10, f[6] == "1", Short(sender)) then NoteGot(Short(sender)) end
end
handlers.C = function(f, chan, sender)
    local cave, zone, x, y = Num(f[2]), Num(f[3]), Num(f[4]), Num(f[5])
    if not (cave and zone and x and y) then return end
    if ns.Travel.AddCave(cave, zone, x / 10, y / 10, f[6] == "1" or nil, Short(sender)) then NoteGot(Short(sender)) end
end
handlers.E = function(f, chan, sender)
    local zone, x, y = Num(f[3]), Num(f[4]), Num(f[5])
    if not (f[2] and zone and x and y) then return end
    local cave = Num(f[6])
    cave = (cave == 1 and true) or (cave and cave > 1 and cave) or nil
    if ns.Travel.AddPortal(f[2], zone, x / 10, y / 10, Short(sender), cave) then NoteGot(Short(sender)) end
end
handlers.D = function(f, chan, sender)
    if chan == "GUILD" then return end
    local list, dv = Quests()
    local m = members[Short(sender)] or {}
    members[Short(sender)] = m
    m.dv = f[2]
    m.done = nil -- other quest data (another version): only what is in their log counts
    if f[2] == dv then
        m.done = {}
        local bits = Decode(f[3] or "", #list)
        for i, q in ipairs(list) do if bits[i] then m.done[q] = true end end
    end
    ns.RequestUpdate(0.5)
end
handlers.V = function(f, chan, sender)
    local key = f[2]
    if not (key and key:match("^%d+:[%d%.]+:[%d%.]+$") or key and key:match("^%d+:[%d%.]+:[%d%.]+#%d+$")) then return end
    ns.db.vias = ns.db.vias or {}
    local old = ns.db.vias[key]
    local list = { from = Short(sender) }
    for i = 3, #f do
        local m, x, y = (f[i] or ""):match("^(%d+),(%d+),(%d+)$")
        if m then list[#list + 1] = { map = tonumber(m), x = tonumber(x) / 10, y = tonumber(y) / 10 } end
    end
    -- your own stay; someone else's are replaced by a longer list (more way points set)
    if old and (not old.from or #old >= #list) then return end
    if #list > 0 then
        ns.db.vias[key] = list
        if not old then NoteGot(Short(sender)) end
    end
end
handlers.U = function(f, chan, sender)
    if chan ~= "GUILD" then return end
    if not next(roster) then ReadRoster() end
    ns.db.guildUsers = ns.db.guildUsers or {}
    local changed = false
    for name, ver, day in (f[2] or ""):gmatch("([^:,]+):([^:,]+):(%d+)") do
        day = tonumber(day)
        if name ~= Me() and InGuild(name) and day then
            local u = ns.db.guildUsers[name]
            if not u or Day(u.seen) < day then
                ns.db.guildUsers[name] = { ver = ver, seen = day * 86400 }
                changed = true
            end
        end
    end
    if changed then ns.RequestUpdate(0.5) end
end
handlers.L = function(f, chan, sender)
    if chan == "GUILD" then return end
    local m = members[Short(sender)] or {}
    members[Short(sender)] = m
    m.log = {}
    for q, st in (f[2] or ""):gmatch("(%d+):(%d)") do m.log[tonumber(q)] = tonumber(st) end
    ns.RequestUpdate(0.5)
end

function C.Receive(prefix, msg, chan, sender)
    if prefix == OLD_PREFIX and msg and sender and Short(sender) ~= Me() then
        -- an old Dungeon Prep says hello: answer, so it shows its "new version" window
        if msg:match("^H;") and not msg:match(";1$") and chan == "GUILD" and ns.db.shareGuild then
            Hello("WHISPER", sender, true, OLD_PREFIX)
        end
        return
    end
    if prefix ~= PREFIX or not msg or not sender then return end
    if Short(sender) == Me() then return end
    if not Allowed(chan, sender) then return end
    local f = { strsplit(";", msg) }
    local h = handlers[f[1]]
    if h then h(f, chan, sender) end
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
function C:Init()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
        C_ChatInfo.RegisterAddonMessagePrefix(OLD_PREFIX)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(PREFIX)
        RegisterAddonMessagePrefix(OLD_PREFIX)
    end
    ns:On("CHAT_MSG_ADDON", C.Receive)
    ns:On("GUILD_ROSTER_UPDATE", ReadRoster)
    AskRoster()
    ns:On("PLAYER_REGEN_ENABLED", function()
        local v = C.popupAfterCombat
        if v then C.popupAfterCombat = nil; C_Timer.After(1, function() UpdatePopup(v) end) end
    end)
    ns:On("GROUP_ROSTER_UPDATE", function() C_Timer.After(1, OnRoster) end)
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED" }) do
        ns:On(e, function() if GroupChannel() then ScheduleState(false) end end)
    end
    if C_Timer.NewTicker then C_Timer.NewTicker(SEND_GAP, Flush) end
    -- say hello to the guild a little after login
    C_Timer.After(15, function()
        if ns.db.shareGuild and IsInGuild and IsInGuild() then
            NoteSelf()
            Hello("GUILD")
            C_Timer.After(20, SendUsers) -- after the hellos and their answers
            Hello("GUILD", nil, false, OLD_PREFIX) -- old versions: "there is a new one"
        end
        OnRoster()
    end)
end

-- for /dr guild
function C.PrintGuild()
    if not (IsInGuild and IsInGuild()) then ns.Print("you are not in a guild.") return end
    AskRoster()
    local list, on = C.GuildUsers(), 0
    for _, u in ipairs(list) do if u.online then on = on + 1 end end
    ns.Print("%d characters in your guild use Dungeon Ready (you included), %d online now:", #list, on)
    local today = Day(time and time() or 0)
    for _, u in ipairs(list) do
        local ago = today - Day(u.seen)
        local when = u.online and "online" or (ago <= 0 and "seen today") or (ago == 1 and "seen yesterday")
            or ("seen %d days ago"):format(ago)
        ns.Print("  %s%s|r%s  %s  |cff9d9d9d%s|r", u.online and "|cff73d973" or "|cff9d9d9d", u.name,
            u.me and " (you)" or "", u.ver or "?", when)
    end
end

-- for /dr group
function C.PrintGroup()
    if not GroupChannel() then ns.Print("you are not in a group.") return end
    local with, without = C.Members()
    for _, w in ipairs(with) do ns.Print("  %s - Dungeon Ready %s", w.name, w.ver or "?") end
    for _, n in ipairs(without) do ns.Print("  %s - |cff9d9d9dno Dungeon Ready (or not heard from yet)|r", n) end
end

-- test hooks
C._queue, C._members, C._Flush, C._Decode, C._Encode = queue, members, Flush, Decode, Encode
