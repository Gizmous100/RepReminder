-- Rep Reminder: in a dungeon, reminds you to use (or put on) the item that lets you gain reputation there, and to loot
-- the Tarnished Undermine Real from a boss. Outside too: an Argent Dawn trinket on in the Plaguelands, and off where it
-- is no use. As you choose: a window in the middle of the screen, whose icon is a button that does it, a line in the
-- chat, both, or nothing. UI.lua is the settings window, Minimap.lua the button on the minimap.
local ADDON, ns = ...

-- What to remind of.
-- action: "use" (an item that gives a buff), "equip" (a trinket you wear for it) or "unequip" (a trinket to take off
-- where it does nothing for you).
-- items: best first. The first one in your bags is offered. names: shown until the game knows the item.
-- reps: the faction each item is for. why: what it does, %s the faction. label: its name in the settings, when not the
-- items' names.
-- instances: the instance map IDs where it counts. None: every dungeon and raid. notIn: the ones where it doesn't (an
-- instance the game doesn't name is one of them).
-- Outside (the open world, not a battleground): zones, the zones where it counts; notInZones, the ones where it
-- doesn't (it counts in every other one). Neither: it never counts outside. place: where, in words.
-- No other WoW Forever item works like these (searched 2026-12-10: guides on Wowhead, Icy Veins, Method and
-- others list only these two). Items you just turn in (Scourgestones, Blackmaw Pouches...) need no reminder.

-- The Plaguelands, by the game's map IDs (C_Map): Western 1422, Eastern 1423. Their Scourge drop Scourgestones too,
-- while you wear a Dawn trinket.
local PLAGUELANDS = { [1422] = true, [1423] = true }

local REMINDERS = {
    {
        key = "awareness",
        action = "use",
        -- Not used up, and both give the same buff. The motes go to Nuara Tremorhoof in Mulgore (Horde) or
        -- Archmage Celindra in Dalaran (Alliance).
        items = { 281371, 275730 },
        names = { "Elemental Attractor", "Arcane Censer" },
        reps = { "Earthen Ring", "Kirin Tor" },
        buff = 1297774, -- Magical Awareness: 2 hours. Dying takes it off.
        duration = 7200,
        place = "every dungeon and raid",
        why = "Casters and strong enemies drop Motes of Unstable Magic for the %s.",
    },
    {
        key = "dawn",
        action = "equip",
        -- Kills there give Argent Dawn reputation without it; the Scourgestones need it worn.
        items = { 13209, 19812, 12846 },
        names = { "Seal of the Dawn", "Rune of the Dawn", "Argent Dawn Commission" },
        reps = { "Argent Dawn", "Argent Dawn", "Argent Dawn" },
        instances = { [329] = true, [289] = true }, -- Stratholme, Scholomance
        zones = PLAGUELANDS,
        place = "Stratholme, Scholomance and the Plaguelands",
        why = "The Scourge drop Scourgestones for the %s only while you wear it.",
    },
    {
        key = "dawnOff",
        action = "unequip",
        -- The same trinkets, where they are no use: your own trinket back in their place.
        items = { 13209, 19812, 12846 },
        names = { "Seal of the Dawn", "Rune of the Dawn", "Argent Dawn Commission" },
        reps = { "Argent Dawn", "Argent Dawn", "Argent Dawn" },
        label = "Take the Dawn trinket off elsewhere",
        -- Argent Dawn reputation there: Stratholme, Scholomance, and Naxxramas (its kills give it, and the seal and the
        -- rune help against its undead).
        notIn = { [329] = true, [289] = true, [533] = true },
        notInZones = PLAGUELANDS,
        place = "every other dungeon, raid and zone",
        why = "%s reputation comes only in Stratholme, Scholomance, Naxxramas and the Plaguelands. Elsewhere, the "
            .. "window's icon puts back the last trinket you wore, or takes it off.",
    },
}
ns.REMINDERS = REMINDERS

-- The faction an item of the reminder is for.
local function repOf(r, item)
    for i, id in ipairs(r.items) do
        if id == item then return r.reps[i] end
    end
    return r.reps[1]
end
ns.RepOf = repOf

-- The reminder's factions, each once ("Earthen Ring or Kirin Tor").
function ns.RepsText(r)
    local seen, out = {}, {}
    for _, rep in ipairs(r.reps) do
        if not seen[rep] then
            seen[rep] = true
            out[#out + 1] = rep
        end
    end
    return table.concat(out, " or ")
end

-- The Tarnished Undermine Real: each boss below has one for you once a day (until the daily reset), in its corpse.
-- You trade them in Booty Bay. As soon as such a boss dies (after the fight), a reminder says to loot it, until the
-- Real comes.
-- Bosses by encounter ID, as ENCOUNTER_END gives it (in dungeons the game doesn't hide it). Two IDs for a boss: the
-- old encounter and WoW Forever's own. The list follows ForeverDungeonJournal: every boss of the dungeons from Sunken
-- Temple on, but the ones it found give none (most of Blackrock Depths' first half, the guards of Dire Maul North...).
-- The encounter IDs are its own and DBM's. A boss with no encounter (Pusillin, Ezra Grimm) can't be told: none there.
local REAL = { item = 226404, currency = 3469, name = "Tarnished Undermine Real" }
REAL.bosses = {
    -- Sunken Temple (Wowhead puts the Real on Dreamscythe and Morphaz, not on Weaver and Hazzas)
    [3582] = "Atal'alarion", [486] = "Dreamscythe", [3588] = "Dreamscythe", [490] = "Morphaz", [3586] = "Morphaz",
    [488] = "Jammal'an the Prophet", [3589] = "Jammal'an the Prophet", [493] = "Shade of Eranikus",
    [3584] = "Shade of Eranikus", [492] = "Avatar of Hakkar", [3583] = "Avatar of Hakkar",
    -- Blackrock Depths
    [234] = "Fineous Darkvire", [232] = "Lord Incendius", [235] = "Bael'Gar", [236] = "General Angerforge",
    [237] = "Golem Lord Argelmach", [238] = "Hurley Blackbreath", [239] = "Phalanx", [242] = "Ambassador Flamelash",
    [244] = "Magmus", [245] = "Emperor Dagran Thaurissan", [2790] = "Emperor Dagran Thaurissan",
    -- Lower Blackrock Spire
    [267] = "Highlord Omokk", [268] = "Shadow Hunter Vosh'gajin", [269] = "War Master Voone",
    [270] = "Mother Smolderweb", [271] = "Urok Doomhowl", [273] = "Gizrul the Slavener", [274] = "Halycon",
    [275] = "Overlord Wyrmthalak",
    -- Upper Blackrock Spire
    [276] = "Pyroguard Emberseer", [3062] = "Pyroguard Emberseer", [278] = "Warchief Rend Blackhand",
    [3063] = "Warchief Rend Blackhand", [279] = "The Beast", [3068] = "The Beast", [280] = "General Drakkisath",
    [3069] = "General Drakkisath",
    -- Dire Maul: East, West, North
    [343] = "Zevrim Thornhoof", [344] = "Hydrospawn", [345] = "Lethtendris", [346] = "Alzzin the Wildshaper",
    [347] = "Illyanna Ravenoak", [348] = "Magister Kalendris", [349] = "Immol'thar", [350] = "Tendris Warpwood",
    [361] = "Prince Tortheldrin", [368] = "King Gordok",
    -- Scholomance
    [2801] = "Darkmaster Gandling", [2802] = "Doctor Theolen Krastinov", [2803] = "Instructor Malicia",
    [2804] = "Jandice Barov", [2805] = "Kirtonos the Herald", [2806] = "Lady Illucia Barov",
    [2807] = "Lord Alexei Barov", [2808] = "Lorekeeper Polkelt", [2809] = "Marduk Blackpool",
    [2810] = "Ras Frostwhisper", [2811] = "Rattlegore", [2812] = "The Ravenian", [2813] = "Vectus",
    -- Stratholme: Living, Undead
    [472] = "The Unforgiven", [474] = "Timmy the Cruel", [475] = "Cannon Master Willey", [476] = "Malor the Zealous",
    [477] = "Archivist Galford", [478] = "Balnazzar", [2798] = "Postmaster Malown", [1885] = "Postmaster Malown",
    [479] = "Baroness Anastari", [480] = "Nerub'enkan", [481] = "Maleki the Pallid", [482] = "Magistrate Barthilas",
    [483] = "Ramstein the Gorger", [484] = "Baron Rivendare",
    -- Blackmaw Hold and Shaper's Terrace (WoW Forever's own, level 55-60): high enough for ForeverDungeonJournal; no
    -- loot table shows the Real there yet
    [3315] = "Withermaw", [3316] = "Impaan the Imprisoner", [3322] = "Bonesnout the Unbroken",
    [3323] = "Blackmaw Behemoth", [3327] = "Elder Shaman Bloodmane", [3334] = "Varrox Bleakhoof",
    [3336] = "Unbound Spirit",
    [3498] = "Titanosaur", [3499] = "Izha'Rel and Tor'Rel", [3500] = "Thunderhoof", [3501] = "Venomridge",
    [3502] = "Nanaya", [3503] = "Cinder", [3505] = "Bolt", [3507] = "Direhorn Matriarch", [3597] = "Snowtalon",
    [3600] = "Vitrix",
}
ns.REAL = REAL
local REAL_KEEP = 600 -- seconds after which a boss left unlooted is no longer reminded

-- Where a reminder goes (RepReminderDB.where), in the settings' order.
local WHERE = {
    { key = "both", text = "middle of the screen and chat" },
    { key = "screen", text = "middle of the screen" },
    { key = "chat", text = "chat only" },
    { key = "none", text = "nowhere (off)" },
}
ns.WHERE = WHERE
local WHERE_TEXT = {}
for _, w in ipairs(WHERE) do WHERE_TEXT[w.key] = w.text end

-- skip: the reminders turned off (by key). lastWhere: where it went before "none", for the minimap's right-click.
local DEFAULTS = { where = "both", lastWhere = "both", sound = true, minimapHide = false, minimapAngle = 200 }
-- cdb.reals: [boss name] = server time its Real was looted. cdb.trinketWorn: [item] = server time it was last worn.
local db, cdb = DEFAULTS, { buffUntil = {}, reals = {}, trinketWorn = {} } -- the saved tables from ADDON_LOADED on
ns.db = db
-- Reminders closed with the X: not shown again until the next entry, a death, or the buff running out.
local dismissed = {}
-- The reminders due and already told (the sound, the chat line): told again only once they were not due.
local told = {}
local testing = false
local pending = false -- a change waits for the end of the fight
---@type Frame the window, made the first time it is needed
local frame
---@type FontString the line at its foot: what to do
local hint
local rows = {}
local refresh, queueRefresh

-- The C_ API first; the old global only where a client has no C_ one.
---@diagnostic disable: deprecated
local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local isEquipped = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
local getCooldown = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
local getItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
---@diagnostic enable: deprecated
local getFreeSlots = (C_Container and C_Container.GetContainerNumFreeSlots) or _G["GetContainerNumFreeSlots"]
local bagInventorySlot = (C_Container and C_Container.ContainerIDToInventoryID) or _G["ContainerIDToInventoryID"]
local getItemName = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
local getItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

local function say(msg)
    print("|cffffd100Rep Reminder:|r " .. msg)
end
ns.Say = say

-- The game hides some values from addons ("secret values"). Never compare or test one before this says it is plain.
local function plain(v)
    return not (issecretvalue and issecretvalue(v))
end
ns.Plain = plain

local function serverNow()
    return (GetServerTime and GetServerTime()) or time()
end

-- fn(...) in a pcall: its first three results, or nothing when it is missing or fails.
local function call(fn, ...)
    if not fn then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c
end

local function itemCount(id)
    local n = call(getCount, id)
    return (plain(n) and type(n) == "number") and n or 0
end

local function isWorn(id)
    local on = call(isEquipped, id)
    return plain(on) and on == true
end

local function itemName(id, r)
    local n = call(getItemName, id)
    if plain(n) and type(n) == "string" and n ~= "" then return n end
    for i, x in ipairs(r.items) do
        if x == id then return r.names[i] end
    end
    return "item " .. id
end
ns.ItemName = itemName

local function itemIcon(id)
    local t = call(getItemIcon, id)
    if plain(t) and t then return t end
    return 134400 -- question mark
end
ns.ItemIcon = itemIcon

-- The instance map ID while in a dungeon or raid (0 when the game does not tell it), else nil. Then its name.
local function currentInstance()
    if not IsInInstance then return nil end
    local inside, kind = IsInInstance()
    if not (plain(inside) and plain(kind)) or not inside or (kind ~= "party" and kind ~= "raid") then return nil end
    if not GetInstanceInfo then return 0 end
    local name, _, _, _, _, _, _, mapID = GetInstanceInfo()
    return (plain(mapID) and type(mapID) == "number") and mapID or 0,
        (plain(name) and type(name) == "string") and name or nil
end
ns.CurrentInstance = currentInstance

-- Outside, in the open world: the zone's map ID (a smaller map in it, a town or a cave, counts as the zone where it
-- matters: in the Plaguelands), 0 when the game doesn't tell it. Nil in any instance, a battleground too.
local function outdoorZone()
    if IsInInstance then
        local inside = IsInInstance()
        if not plain(inside) or inside then return nil end
    end
    if not (C_Map and C_Map.GetBestMapForUnit) then return 0 end
    local id = call(C_Map.GetBestMapForUnit, "player")
    if not (plain(id) and type(id) == "number") then return 0 end
    local m = id
    for _ = 1, 5 do
        if PLAGUELANDS[m] then return m end
        local info = C_Map.GetMapInfo and call(C_Map.GetMapInfo, m)
        local parent = type(info) == "table" and info.parentMapID
        if not (plain(parent) and type(parent) == "number" and parent > 0) then break end
        m = parent
    end
    return id
end

-- Whether a reminder counts here: in a dungeon or raid (mapID), or outside in a zone.
local function countsHere(r, mapID, zone)
    if mapID then
        return (not r.instances or r.instances[mapID]) and not (r.notIn and (mapID == 0 or r.notIn[mapID]))
    end
    if not zone or zone == 0 then return false end
    if r.zones then return r.zones[zone] == true end
    if r.notInZones then return not r.notInZones[zone] end
    return false
end

-- Where you are, for the X: a dungeon (each way in is a new entry), the Plaguelands, or the rest of the world. A
-- reminder closed with the X comes back in a new one.
local lastArea
local function newArea(entering)
    local mapID = currentInstance()
    local key
    if mapID then
        key = "instance:" .. mapID
    else
        local zone = outdoorZone()
        key = not zone and "other" or zone == 0 and "unknown" or PLAGUELANDS[zone] and "plague" or "world"
    end
    if (entering and mapID) or key ~= lastArea then wipe(dismissed) end
    lastArea = key
end

local function isDead()
    local dead = UnitIsDeadOrGhost("player")
    return plain(dead) and dead and true or false
end

local function onScreen() return db.where == "both" or db.where == "screen" end
local function inChat() return db.where == "both" or db.where == "chat" end

------------------------------------------------------------------------------------------------ the buff
-- In dungeons the game keeps auras secret, so the buff's end is also kept here, per character: read from the aura
-- wherever it can be read, set when the item is used, cleared on a death.

local function aurasReadable()
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return false end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
        if not ok or not plain(secret) or secret then return false end
    end
    return true
end

-- The spell IDs that count for a reminder's buff: the buff's, and the spell each item casts.
local function spellIDs(r)
    if r.ids then return r.ids end
    local ids, complete = { [r.buff] = true }, true
    for _, id in ipairs(r.items) do
        local _, spellID = call(getItemSpell, id)
        if plain(spellID) and type(spellID) == "number" then
            ids[spellID] = true
        else
            complete = false -- the game does not know the item yet: asked again next time
        end
    end
    if complete then r.ids = ids end
    return ids
end

-- The aura read: true (and the seconds left, when known), false, or nil where it cannot be read.
local function readBuff(r)
    if not aurasReadable() then return nil end
    for id in pairs(spellIDs(r)) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if not ok or not plain(aura) then return nil end
        if aura then
            local exp = aura.expirationTime
            if plain(exp) and type(exp) == "number" and exp > 0 then return true, exp - GetTime() end
            return true
        end
    end
    return false
end

-- Seconds since one of the reminder's items was used, from its cooldown. nil when not known.
local function usedAgo(r)
    for _, id in ipairs(r.items) do
        local start, duration = call(getCooldown, id)
        if plain(start) and plain(duration) and type(start) == "number" and type(duration) == "number"
            and start > 0 and duration > 1.5 then
            return GetTime() - start
        end
    end
    return nil
end

-- Whether the buff is up. Not known counts as off: one click too many is better than a run without it.
local function buffUp(r)
    local now = serverNow()
    local up, left = readBuff(r)
    if up == true then
        if left then
            cdb.buffUntil[r.key] = now + math.floor(left)
        else
            cdb.buffUntil[r.key] = math.max(cdb.buffUntil[r.key] or 0, now + 300) -- up, its end not known
        end
        return true
    elseif up == false and not currentInstance() then
        -- Inside, "not there" is not trusted: right after the loading screen the game may not show the auras
        -- yet. There only a death or the time running out ends it.
        cdb.buffUntil[r.key] = 0
        return false
    end
    -- Not readable: the item's cooldown tells when it was used, unless you died since.
    local ago = usedAgo(r)
    if ago and ago < r.duration and now - ago > (cdb.diedAt or 0) + 1 then
        cdb.buffUntil[r.key] = math.max(cdb.buffUntil[r.key] or 0, math.floor(now - ago + r.duration))
    end
    return now < (cdb.buffUntil[r.key] or 0)
end
ns.buffUp = buffUp

------------------------------------------------------------------------------------------------ the Reals

-- The Reals you have (the currency, and any still an item in the bags), and the most you may have (nil: no limit
-- known). nil when the game hides them.
local function realTotal()
    local have, cap = 0, nil
    local getInfo = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
    if getInfo then
        local info = call(getInfo, REAL.currency)
        if not plain(info) then return nil end
        if type(info) == "table" then
            local q, m = info.quantity, info.maxQuantity
            if not plain(q) then return nil end
            if type(q) == "number" then have = q end
            if plain(m) and type(m) == "number" and m > 0 then cap = m end
        end
    end
    local bags = call(getCount, REAL.item)
    if not plain(bags) then return nil end
    if type(bags) == "number" then have = have + bags end
    return have, cap
end

-- At the most you may have: none to loot, nothing to remind.
local function realCapped()
    local have, cap = realTotal()
    return have ~= nil and cap ~= nil and have >= cap
end

-- The server time of the last daily reset: a boss has a Real again from then.
local function dayStart()
    local now = serverNow()
    local left = call(C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset)
    if not (plain(left) and type(left) == "number") then left = call(rawget(_G, "GetQuestResetTime")) end
    if plain(left) and type(left) == "number" and left > 0 and left <= 86400 then return now + left - 86400 end
    return now - now % 86400
end

local function lootedToday(boss)
    return (cdb.reals[boss] or 0) >= dayStart()
end

-- How many bosses gave you their Real today.
local function realsToday()
    local n, since = 0, dayStart()
    for _, at in pairs(cdb.reals) do
        if type(at) == "number" and at >= since then n = n + 1 end
    end
    return n
end
ns.RealsToday = realsToday

function ns.RealIcon()
    local t = call(getItemIcon, REAL.item)
    if plain(t) and t then return t end
    return "Interface\\Icons\\INV_Misc_Coin_16"
end

-- The bosses killed whose Real hasn't come yet, oldest first: { boss, at = GetTime(), key }. Kept through a death
-- and a run back in; gone in another dungeon, once looted, or REAL_KEEP after the kill.
local realKills = {}
local realMap -- the dungeon they are in
local realLast -- the Reals you had at the last look; nil when the game hides them

-- A Real came: it is the last boss killed's (you loot the boss you just killed).
local function realLooted()
    local k = table.remove(realKills)
    if not k then return end
    cdb.reals[k.boss] = serverNow()
    dismissed[k.key] = nil
    queueRefresh()
end

-- Looks at how many Reals you have: more than at the last look is a Real looted.
local function realCheck()
    local total = realTotal()
    if total and realLast and total > realLast then realLooted() end
    realLast = total
end

-- A chat line that you got a Real (the game says it as currency, or as an item you loot).
local SELF_LOOT = { "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF",
    "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }
local function ownRealLine(event, text)
    if not (plain(text) and type(text) == "string") then return false end
    if not (text:find("currency:" .. REAL.currency .. "[:|]") or text:find("item:" .. REAL.item .. "[:|]")) then
        return false
    end
    if event == "CHAT_MSG_CURRENCY" then return true end -- only yours
    for _, key in ipairs(SELF_LOOT) do -- "You receive loot: ...", not another player's
        local f = rawget(_G, key)
        local prefix = type(f) == "string" and f:match("^(.-)%%")
        if prefix and prefix ~= "" and text:sub(1, #prefix) == prefix then return true end
    end
    return false
end

-- ENCOUNTER_END: a boss with a Real for you today died.
local function bossDied(id, success)
    if not (plain(id) and plain(success)) or type(id) ~= "number" then return end
    local boss = REAL.bosses[id]
    if not boss or not (success == 1 or success == true) then return end
    realCheck() -- the count before you loot it
    local mapID = currentInstance()
    if mapID ~= realMap then wipe(realKills) end
    realMap = mapID
    if lootedToday(boss) then return end
    -- a new kill (the next day): reminded again, even if the last one was closed with the X
    for i = #realKills, 1, -1 do
        if realKills[i].boss == boss then table.remove(realKills, i) end
    end
    local key = "real:" .. boss
    dismissed[key] = nil
    realKills[#realKills + 1] = { boss = boss, at = GetTime(), key = key }
    queueRefresh() -- at once (in a fight: when it is over)
    C_Timer.After(REAL_KEEP + 0.1, refresh)
end

-- The Real reminders due now: { real = true, boss, item, key } each.
local function realsDue(list)
    local now = GetTime()
    for i = #realKills, 1, -1 do
        local k = realKills[i]
        if now - k.at > REAL_KEEP or lootedToday(k.boss) then table.remove(realKills, i) end
    end
    if db.skip.reals or realCapped() then return end
    for _, k in ipairs(realKills) do
        if not dismissed[k.key] then
            list[#list + 1] = { real = true, boss = k.boss, item = REAL.item, key = k.key }
        end
    end
end

------------------------------------------------------------------------------------------------ what is due

local function firstInBags(r)
    for _, id in ipairs(r.items) do
        if itemCount(id) > 0 then return id end
    end
    return nil
end

local function anyWorn(r)
    for _, id in ipairs(r.items) do
        if isWorn(id) then return id end
    end
    return nil
end

-- The trinket slots. A Dawn trinket worn where it is no use: the last trinket you wore goes back on in its place, or it
-- goes into the bags. Each trinket you wear (but the Dawn ones) is kept with the time it was last on, per character.
local TRINKET_SLOTS = { 13, 14 }
local TRINKETS_KEPT = 10
local trinketIn = {} -- [slot] = the item seen there last

local function inSlot(slot)
    local id = call(GetInventoryItemID, "player", slot)
    return (plain(id) and type(id) == "number") and id or nil
end

-- One of the trinkets a reminder says to take off.
local function isOffTrinket(id)
    for _, r in ipairs(REMINDERS) do
        if r.action == "unequip" then
            for _, x in ipairs(r.items) do
                if x == id then return true end
            end
        end
    end
    return false
end

-- The trinkets on now, and the ones just taken off: on until now. Only the last few are kept.
local function trinketsChanged()
    local now, worn = serverNow(), cdb.trinketWorn
    for _, s in ipairs(TRINKET_SLOTS) do
        local id, before = inSlot(s), trinketIn[s]
        if before and before ~= id and not isOffTrinket(before) then worn[before] = now end
        if id and not isOffTrinket(id) then worn[id] = now end
        trinketIn[s] = id
    end
    while true do
        local n, oldest = 0, nil
        for id, at in pairs(worn) do
            n = n + 1
            if not oldest or at < worn[oldest] then oldest = id end
        end
        if n <= TRINKETS_KEPT then break end
        worn[oldest] = nil
    end
end

-- A worn trinket to take off: { r, item, slot, back = the last trinket you wore that is in your bags now }.
local function offEntry(r, item)
    local d = { r = r, item = item }
    for _, s in ipairs(TRINKET_SLOTS) do
        if inSlot(s) == item then d.slot = s end
    end
    if not d.slot then return d end
    local last
    for id, at in pairs(cdb.trinketWorn) do
        if (not last or at > cdb.trinketWorn[last]) and itemCount(id) > 0 and not isWorn(id) then last = id end
    end
    d.back = last
    return d
end

-- The icon's click with no trinket to put back, out of a fight: the one in that slot into the first bag with room.
local function takeOff(slot, item)
    if InCombatLockdown() then
        say("trinkets change only out of a fight.")
        return
    end
    if inSlot(slot) ~= item or not (PickupInventoryItem and PutItemInBackpack and PutItemInBag) then return end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local free, family = call(getFreeSlots, bag)
        if plain(free) and plain(family) and type(free) == "number" and free > 0 and (family or 0) == 0 then
            PickupInventoryItem(slot)
            if bag == 0 then
                PutItemInBackpack()
            else
                local inv = call(bagInventorySlot, bag)
                if plain(inv) and type(inv) == "number" then PutItemInBag(inv) end
            end
            local held = call(CursorHasItem)
            if plain(held) and held then ClearCursor() end -- not put away: back in its slot
            return
        end
    end
    say("no room in your bags to take it off.")
end

-- "worn" (equip and unequip reminders), "bags" or nil, and the item.
function ns.ItemState(r)
    if r.action ~= "use" then
        local worn = anyWorn(r)
        if worn then return "worn", worn end
    end
    local item = firstInBags(r)
    if item then return "bags", item end
    return nil, nil
end

-- The reminders due now, each with the item to offer: { r = reminder, item = itemID }.
local function due()
    local list = {}
    local mapID = currentInstance()
    local zone = not mapID and outdoorZone() or nil
    if (not mapID and not zone) or isDead() then return list end
    for _, r in ipairs(REMINDERS) do
        if not db.skip[r.key] and not dismissed[r.key] and countsHere(r, mapID, zone) then
            local item
            if r.action == "equip" then
                if not anyWorn(r) then item = firstInBags(r) end
            elseif r.action == "unequip" then
                item = anyWorn(r)
            else
                item = firstInBags(r)
                if item and buffUp(r) then item = nil end
            end
            if item then list[#list + 1] = r.action == "unequip" and offEntry(r, item) or { r = r, item = item } end
        end
    end
    if mapID then realsDue(list) end
    return list
end
ns.due = due

-- The test: every reminder turned on, with the item you carry (or its first item), and a Real from Magmus.
local function testList()
    local list = {}
    for _, r in ipairs(REMINDERS) do
        if not db.skip[r.key] then
            local worn = r.action == "unequip" and anyWorn(r)
            list[#list + 1] = worn and offEntry(r, worn) or { r = r, item = firstInBags(r) or r.items[1] }
        end
    end
    if not db.skip.reals then
        list[#list + 1] = { real = true, boss = "Magmus", item = REAL.item, key = "real:test" }
    end
    return list
end

-- Outside, the buff's end is kept up to date for when you go in.
local function watchOutside()
    for _, r in ipairs(REMINDERS) do
        if r.action == "use" and firstInBags(r) then buffUp(r) end
    end
end

-- The buff's state in words, for the settings window and the minimap button's tooltip.
function ns.AwarenessText()
    local r = REMINDERS[1]
    if not firstInBags(r) then return "|cff8c8c8cno " .. r.names[1] .. " or " .. r.names[2] .. " in your bags|r" end
    if buffUp(r) then
        local left = cdb.buffUntil[r.key] - serverNow()
        local t = left >= 3600 and ("%d h %d min"):format(math.floor(left / 3600), math.floor(left % 3600 / 60))
            or ("%d min"):format(math.max(1, math.floor(left / 60)))
        return "|cff5ad75aup, " .. t .. " left|r"
    end
    return "|cffffa31foff, or not known|r"
end

-- Inside, a check when the buff runs out: the reminder comes back then, even if it was closed.
local expiryAt
local function scheduleExpiry()
    if not (C_Timer and C_Timer.After) then return end
    local now, soonest = serverNow(), nil
    for _, r in ipairs(REMINDERS) do
        local u = r.action == "use" and cdb.buffUntil[r.key]
        if u and u > now and (not soonest or u < soonest) then soonest = u end
    end
    if not soonest or soonest == expiryAt then return end
    expiryAt = soonest
    C_Timer.After(soonest - now + 1, function()
        if expiryAt ~= soonest then return end
        expiryAt = nil
        for _, r in ipairs(REMINDERS) do
            if r.action == "use" then dismissed[r.key] = nil end
        end
        refresh()
    end)
end

------------------------------------------------------------------------------------------------ telling

local function playSound()
    if db.sound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
end

local function chatLine(d)
    if d.real then
        say(("|cffffffffloot the Real from %s|r (%s)."):format(d.boss, REAL.name))
        return
    end
    if d.r.action == "unequip" then
        say(("|cfffffffftake off %s|r (no %s reputation here)."):format(itemName(d.item, d.r), repOf(d.r, d.item)))
        return
    end
    say(("|cffffffff%s %s|r (%s)."):format(d.r.action == "equip" and "put on" or "use", itemName(d.item, d.r),
        repOf(d.r, d.item)))
end

-- The sound and the chat line, once for each reminder that became due.
local function tell(list)
    local now, fresh = {}, {}
    for _, d in ipairs(list) do
        local key = d.key or d.r.key
        now[key] = true
        if not told[key] then fresh[#fresh + 1] = d end
    end
    told = now
    if #fresh == 0 then return end
    playSound()
    if inChat() then
        for _, d in ipairs(fresh) do chatLine(d) end
    end
end

------------------------------------------------------------------------------------------------ the window

local WIDTH, TOP, ROW_H, ICON, BOTTOM = 390, 36, 54, 40, 24

local function savePosition()
    local point, _, relPoint, x, y = frame:GetPoint()
    db.point = { point, relPoint, x, y }
end

local function placeFrame()
    frame:ClearAllPoints()
    local p = db.point
    if type(p) == "table" and p[1] then
        frame:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    end
end

local function dismissShown()
    if testing then
        testing = false
    else
        for _, row in ipairs(rows) do
            if row.shown and row.key then dismissed[row.key] = true end
        end
    end
    if InCombatLockdown() then frame:SetAlpha(0) end -- hidden for real after the fight
    refresh()
end

local function buttonEnter(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
end

local function buttonLeave()
    GameTooltip:Hide()
end

local function buildFrame()
    local f = CreateFrame("Frame", "RepReminderFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame = f
    f:SetSize(WIDTH, TOP + ROW_H + BOTTOM)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.04, 0.07, 0.92)
        f:SetBackdropBorderColor(1, 0.82, 0, 1)
    end
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Rep Reminder")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", dismissShown)
    hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("BOTTOM", 0, 9)
    placeFrame()
    f:Hide()
end

local function getRow(i)
    if rows[i] then return rows[i] end
    local row = {}
    local b = CreateFrame("Button", "RepReminderButton" .. i, frame, "SecureActionButtonTemplate")
    b:SetSize(ICON, ICON)
    -- The secure template picks the down or up edge itself, following the ActionButtonUseKeyDown setting.
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "item") -- a worn item in the bags is put on, as a right-click does
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local glow = b:CreateTexture(nil, "OVERLAY")
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, 0.82, 0)
    glow:SetPoint("CENTER")
    glow:SetSize(ICON * 1.9, ICON * 1.9)
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.2)
    fade:SetDuration(0.6)
    pulse:Play()
    b:SetScript("OnEnter", buttonEnter)
    b:SetScript("OnLeave", buttonLeave)
    b:SetScript("PostClick", function(self, _, down)
        -- a trinket to take off: once a click, as the mouse button comes up
        if self.offSlot and not down then takeOff(self.offSlot, self.itemID) end
        -- Used or put on: the window checks again (the game's events also tell it).
        C_Timer.After(0.5, queueRefresh)
        C_Timer.After(2, queueRefresh)
    end)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -(TOP + (i - 1) * ROW_H))
    row.button = b
    row.name = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    row.name:SetPoint("TOPLEFT", b, "TOPRIGHT", 10, -1)
    row.name:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    row.name:SetJustifyH("LEFT")
    row.why = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.why:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
    row.why:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    row.why:SetJustifyH("LEFT")
    row.why:SetTextColor(0.75, 0.75, 0.75)
    rows[i] = row
    return row
end

-- Out of combat only: the rows for the list.
local function layout(list)
    local anyItem = false
    for i, d in ipairs(list) do
        local row = getRow(i)
        local b = row.button
        -- What the icon does: uses the item (or puts it on); puts back the last trinket you wore, for a Dawn one; takes
        -- the Dawn one off (PostClick); or nothing (a Real: you loot the boss).
        local kind, macro = "item", nil
        if d.real then
            kind = "none"
        elseif d.r.action == "unequip" then
            if d.back then
                kind, macro = "macro", ("/equipslot %d item:%d"):format(d.slot, d.back)
            else
                kind = "off"
            end
        end
        local how = kind .. ":" .. d.item .. ":" .. (macro or "")
        if b.how ~= how then
            b:SetAttribute("type", (kind == "item" or kind == "macro") and kind or nil)
            b:SetAttribute("item", kind == "item" and ("item:" .. d.item) or nil)
            b:SetAttribute("macrotext", macro)
            b.how = how
        end
        b.itemID = d.item
        b.offSlot = kind == "off" and d.slot or nil
        if d.real then
            b.icon:SetTexture(ns.RealIcon())
            row.name:SetText(("Loot the Real from %s"):format(d.boss))
            row.why:SetText(("%s: once a day from this boss. You trade them in Booty Bay."):format(REAL.name))
        elseif d.r.action == "unequip" then
            anyItem = true
            b.icon:SetTexture(itemIcon(d.item))
            row.name:SetText(("Take off %s"):format(itemName(d.item, d.r)))
            local click = d.back and ("Click to put %s back on."):format(itemName(d.back, d.r))
                or d.slot and "Click to take it off." or "Take it off in the character window."
            row.why:SetText(("No %s reputation here. %s"):format(repOf(d.r, d.item), click))
        else
            anyItem = true
            b.icon:SetTexture(itemIcon(d.item))
            row.name:SetText((d.r.action == "equip" and "Put on %s" or "Use %s"):format(itemName(d.item, d.r)))
            row.why:SetText(d.r.why:format(repOf(d.r, d.item)))
        end
        row.key, row.shown = d.key or d.r.key, true
        b:Show()
        row.name:Show()
        row.why:Show()
    end
    hint:SetText(anyItem and "Click the icon. Drag the window to move it."
        or "Loot the boss. Drag the window to move it.")
    for i = #list + 1, #rows do
        local row = rows[i]
        row.key, row.shown = nil, false
        row.button:Hide()
        row.name:Hide()
        row.why:Hide()
    end
    frame:SetHeight(TOP + #list * ROW_H + BOTTOM)
end

-- Out of combat only: the window shows the list, or hides when it is empty.
local function showWindow(list)
    if #list == 0 then
        if frame then frame:Hide() end
        return
    end
    if not frame then buildFrame() end
    layout(list)
    frame:SetAlpha(1)
    frame:Show()
end

function refresh()
    local mapID = currentInstance()
    if not mapID then watchOutside() end
    local list
    if testing then
        list = testList()
    elseif db.where == "none" then
        list = {}
    else
        list = due() -- outside: only the Dawn trinket
        if mapID then scheduleExpiry() end
    end
    if ns.Changed then ns.Changed() end
    -- In a fight the game does not let addons show or hide a window with a button: it all waits until the fight is
    -- over, the sound and the chat line too, so they come with the window.
    if InCombatLockdown() then
        pending = true
        if #list == 0 and frame and frame:IsShown() then frame:SetAlpha(0) end -- done: hidden for real after it
        return
    end
    pending = false
    if not testing then tell(list) end
    showWindow((testing or onScreen()) and list or {})
end
ns.refresh = refresh

-- Many events come at once (loot, bags): one check for them all.
local queued = false
function queueRefresh()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        refresh()
    end)
end

------------------------------------------------------------------------------------------------ settings

-- The settings window and the minimap button show the new state.
function ns.Changed()
    if ns.UI then ns.UI.Refresh() end
    if ns.MinimapButton then ns.MinimapButton.Update() end
end

function ns.WhereText()
    return WHERE_TEXT[db.where] or db.where
end

function ns.Set(key, value)
    db[key] = value
    refresh()
end

-- A reminder on or off.
function ns.SetReminder(key, on)
    db.skip[key] = (not on) or nil
    refresh()
end

function ns.SetWhere(where)
    if not WHERE_TEXT[where] then return end
    if where ~= "none" then db.lastWhere = where end
    db.where = where
    refresh()
end

-- The minimap button's right-click: off, or back to where it went before.
function ns.ToggleOff()
    if db.where == "none" then
        ns.SetWhere(db.lastWhere ~= "none" and db.lastWhere or "both")
        say("on: " .. ns.WhereText() .. ".")
    else
        ns.SetWhere("none")
        say("off. Right-click the minimap button again to turn it on.")
    end
end

-- What a reminder looks like now, as set: the window (again to hide it), the chat lines, the sound.
function ns.Test()
    if testing then
        testing = false
        refresh()
        return
    end
    if db.where == "none" then
        say("reminders are set to go nowhere. Pick a place in the settings first.")
        return
    end
    local list = testList()
    if #list == 0 then
        say("every reminder is turned off in the settings.")
        return
    end
    playSound()
    if inChat() then
        for _, d in ipairs(list) do chatLine(d) end
    end
    if onScreen() then
        testing = true
        refresh()
    end
end

function ns.ResetPosition()
    db.point = nil
    if frame and not InCombatLockdown() then placeFrame() end
    say("the reminder window is back in the middle of the screen.")
end

------------------------------------------------------------------------------------------------ events

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_DEAD")
events:RegisterEvent("PLAYER_ALIVE")
events:RegisterEvent("PLAYER_UNGHOST")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("ENCOUNTER_END")
events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
events:RegisterEvent("CHAT_MSG_CURRENCY")
events:RegisterEvent("CHAT_MSG_LOOT")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
if events.RegisterUnitEvent then
    events:RegisterUnitEvent("UNIT_AURA", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
else
    events:RegisterEvent("UNIT_AURA")
    events:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end

local function loadSettings()
    RepReminderDB = type(RepReminderDB) == "table" and RepReminderDB or {}
    RepReminderCharDB = type(RepReminderCharDB) == "table" and RepReminderCharDB or {}
    db, cdb = RepReminderDB, RepReminderCharDB
    -- The first test build kept "enabled" and "chat" instead of "where".
    if db.where == nil and db.enabled ~= nil then
        db.where = db.enabled == false and "none" or (db.chat == false and "screen" or "both")
    end
    db.enabled, db.chat = nil, nil
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    if not WHERE_TEXT[db.where] then db.where = DEFAULTS.where end
    if not WHERE_TEXT[db.lastWhere] or db.lastWhere == "none" then db.lastWhere = DEFAULTS.lastWhere end
    if type(db.skip) ~= "table" then db.skip = {} end
    if type(cdb.buffUntil) ~= "table" then cdb.buffUntil = {} end
    if type(cdb.reals) ~= "table" then cdb.reals = {} end
    if type(cdb.trinketWorn) ~= "table" then cdb.trinketWorn = {} end
    for id, at in pairs(cdb.trinketWorn) do
        if type(id) ~= "number" or type(at) ~= "number" then cdb.trinketWorn[id] = nil end
    end
    cdb.trinketBefore = nil -- a test build kept only the one a Dawn trinket took the place of
    -- the Reals from before yesterday matter no more
    local old = dayStart() - 86400
    for boss, at in pairs(cdb.reals) do
        if type(at) ~= "number" or at < old then cdb.reals[boss] = nil end
    end
    ns.db, ns.cdb = db, cdb
end

events:SetScript("OnEvent", function(_, event, ...)
    local arg1, _, arg3 = ...
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        loadSettings()
        if ns.MinimapButton then ns.MinimapButton.Init() end
        events:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Each way into a dungeon is a new entry: closed reminders come back (outside: in another area). Checked now
        -- and again a moment later, when the game has settled after the loading screen.
        testing = false
        local mapID = currentInstance()
        newArea(true)
        -- another dungeon: its bosses are not the ones killed (a run back in after a death keeps them)
        if mapID and mapID ~= realMap then wipe(realKills) end
        realCheck()
        trinketsChanged()
        refresh()
        C_Timer.After(2, refresh)
    elseif event == "PLAYER_DEAD" then
        -- Dying takes the buff off.
        cdb.diedAt = serverNow()
        for _, r in ipairs(REMINDERS) do
            if r.action == "use" then cdb.buffUntil[r.key] = 0 end
        end
        wipe(dismissed)
        refresh()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, spellID = arg1, arg3
        if not (plain(unit) and plain(spellID)) or unit ~= "player" or type(spellID) ~= "number" then return end
        for _, r in ipairs(REMINDERS) do
            if r.action == "use" and spellIDs(r)[spellID] then
                cdb.buffUntil[r.key] = serverNow() + r.duration
                queueRefresh()
            end
        end
    elseif event == "UNIT_AURA" then
        if plain(arg1) and arg1 == "player" then queueRefresh() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if frame and frame:IsShown() then frame:SetAlpha(0.35) end -- out of the way in a fight
    elseif event == "PLAYER_REGEN_ENABLED" then
        if frame and frame:IsShown() then frame:SetAlpha(1) end
        if pending then refresh() end
    elseif event == "ENCOUNTER_END" then
        local id, _, _, _, success = ...
        bossDied(id, success)
    elseif event == "CURRENCY_DISPLAY_UPDATE" then
        realCheck()
    elseif event == "CHAT_MSG_CURRENCY" or event == "CHAT_MSG_LOOT" then
        -- only where the game hides how many you have: else the count tells it
        if ownRealLine(event, arg1) and realTotal() == nil then realLooted() end
    elseif event == "BAG_UPDATE_DELAYED" then
        realCheck()
        queueRefresh()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        newArea(false)
        queueRefresh()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        trinketsChanged()
        queueRefresh()
    else
        queueRefresh()
    end
end)

------------------------------------------------------------------------------------------------ /reprem

local function status()
    say("reminders: " .. ns.WhereText() .. ", sound " .. (db.sound and "on" or "off") .. ".")
    for _, r in ipairs(REMINDERS) do
        local state, item = ns.ItemState(r)
        local name = r.label or (item and itemName(item, r) or r.names[1])
        local text
        if db.skip[r.key] then
            text = "turned off."
        elseif r.action == "unequip" then
            text = state == "worn" and ("on; " .. itemName(item, r) .. " is worn.") or "on."
        elseif r.action == "equip" then
            text = state == "worn" and "worn." or state == "bags" and "in your bags, not worn." or "not carried."
        else
            text = state and ("Magical Awareness " .. ns.AwarenessText() .. ".") or "not carried."
        end
        say(name .. ": " .. text)
    end
    if db.skip.reals then
        say(REAL.name .. ": turned off.")
    else
        local _, cap = realTotal()
        say(("%s: looted from %d boss(es) today%s. Reminded as soon as a boss with one dies.")
            :format(REAL.name, realsToday(),
                realCapped() and (", and you have the most you may (" .. cap .. ")") or ""))
    end
end

local HELP = {
    "/reprem - the settings",
    "/reprem test - what a reminder looks like now (again to hide the window)",
    "/reprem both | screen | chat | none - where reminders go",
    "/reprem sound - sound on or off",
    "/reprem status - what the addon knows now",
    "/reprem minimap - hide or show the minimap button",
    "/reprem reset - reminder window back in the middle of the screen",
}

SLASH_REPREMINDER1 = "/reprem"
SLASH_REPREMINDER2 = "/repreminder"
SlashCmdList.REPREMINDER = function(msg)
    msg = strlower(strtrim(msg or ""))
    if msg == "" then
        ns.UI.Toggle()
    elseif msg == "test" then
        ns.Test()
    elseif WHERE_TEXT[msg] then
        ns.SetWhere(msg)
        say("reminders: " .. ns.WhereText() .. ".")
    elseif msg == "sound" then
        ns.Set("sound", not db.sound)
        say("sound " .. (db.sound and "on." or "off."))
    elseif msg == "minimap" then
        ns.MinimapButton.Toggle()
    elseif msg == "reset" then
        ns.ResetPosition()
    elseif msg == "status" then
        status()
    else
        say("commands:")
        for _, line in ipairs(HELP) do print("  " .. line) end
    end
end
