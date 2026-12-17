-- Runs the addon (every .lua file of the .toc, in its order) against a fake WoW API. The game does not load this
-- file: it is not in the .toc.
-- Usage: luajit tests/test_repreminder.lua [path to the addon's folder]
local testDir = (arg[0] or ""):match("^(.*)[/\\]") or "."
local addonDir = arg[1] or (testDir .. "/..")
local realPrint = print
---@diagnostic disable-next-line: undefined-global
local loadfile, exit, openFile = loadfile, os.exit, io.open

local printed = {}
print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
    printed[#printed + 1] = table.concat(parts, " ")
end
local function logHas(text)
    for _, line in ipairs(printed) do if line:find(text, 1, true) then return true end end
    return false
end

strlower = string.lower
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
SlashCmdList = {}

------------------------------------------------------------------------------------------------ the game state
local S = {}
local function resetState()
    S.time = 1000            -- GetTime
    S.server = 5000000       -- GetServerTime
    S.inside, S.kind, S.mapID = false, "none", 0
    S.bags = {}              -- itemID -> count
    S.worn = {}              -- itemID -> true
    S.slots = {}             -- inventory slot -> itemID (the trinket slots: 13, 14)
    S.free = { [0] = 16 }    -- bag -> free slots
    S.cursor, S.putIn = nil, nil
    S.zone = nil             -- outside: the zone's map ID (C_Map); nil, the game doesn't tell it
    S.mapParents = {}        -- map ID -> the map it is in
    S.auras = {}             -- spellID -> { expirationTime = }
    S.aurasSecret = false
    S.cooldowns = {}         -- itemID -> { start, duration }
    S.dead = false
    S.combat = false
    S.secretSpellIDs = false
    S.sounds = 0
    S.reals, S.realCap = 0, 165 -- Tarnished Undermine Reals: how many you have, the most you may
    S.realsSecret = false
    S.resetAt = S.server + 36000 -- a daily reset (and one each 24 h from it)
end
resetState()

local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
issecretvalue = function(v) return v == SECRET end

GetTime = function() return S.time end
GetServerTime = function() return S.server end
time = function() return S.server end
IsInInstance = function() return S.inside, S.kind end
GetInstanceInfo = function() return "Dungeon", S.kind, 1, "Normal", 5, 0, false, S.mapID end
UnitIsDeadOrGhost = function() return S.dead end
InCombatLockdown = function() return S.combat end
PlaySound = function() S.sounds = S.sounds + 1 end
SOUNDKIT = { RAID_WARNING = 8959 }

local ITEM_SPELL = { [281371] = 98477, [275730] = 98478 }
C_Item = {
    GetItemCount = function(id) return S.bags[id] or 0 end,
    IsEquippedItem = function(id) return S.worn[id] == true end,
    GetItemSpell = function(id) if ITEM_SPELL[id] then return "Unstable Magic", ITEM_SPELL[id] end end,
    GetItemNameByID = function() return nil end, -- not cached: the addon's own names are used
    GetItemIconByID = function() return 134400 end,
}
C_Container = {
    GetItemCooldown = function(id)
        local c = S.cooldowns[id]
        if c then return c[1], c[2], 1 end
        return 0, 0, 1
    end,
    GetContainerNumFreeSlots = function(bag) return S.free[bag] or 0, 0 end,
    ContainerIDToInventoryID = function(bag) return 30 + bag end,
}
GetInventoryItemID = function(_, slot) return S.slots[slot] end
C_Map = {
    GetBestMapForUnit = function() return S.zone end,
    GetMapInfo = function(id) return { mapID = id, parentMapID = S.mapParents[id] or 0 } end,
}
PickupInventoryItem = function(slot) S.cursor, S.cursorFrom = S.slots[slot], slot end
-- The item on the cursor, taken from its slot, into a bag (0: the backpack, else the bag's inventory slot).
local function putAway(where)
    local id = S.cursor
    if not id then return end
    S.slots[S.cursorFrom], S.worn[id] = nil, nil
    S.bags[id] = (S.bags[id] or 0) + 1
    S.cursor, S.putIn = nil, where
end
PutItemInBackpack = function() putAway(0) end
PutItemInBag = function(inv) putAway(inv) end
CursorHasItem = function() return S.cursor ~= nil end
ClearCursor = function() S.cursor = nil end
C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id)
        if S.aurasSecret then return SECRET end
        local a = S.auras[id]
        if a and a.expirationTime <= S.time then return nil end -- run out
        return a
    end,
}
C_Secrets = { ShouldAurasBeSecret = function() return S.aurasSecret end }
C_CurrencyInfo = {
    GetCurrencyInfo = function(id)
        if id ~= 3469 then return nil end
        if S.realsSecret then return SECRET end
        return { quantity = S.reals, maxQuantity = S.realCap }
    end,
}
C_DateAndTime = {
    GetSecondsUntilDailyReset = function()
        local left = (S.resetAt - S.server) % 86400
        return left == 0 and 86400 or left
    end,
}
LOOT_ITEM_SELF = "You receive loot: %s."

local timers = {}
C_Timer = { After = function(sec, fn) timers[#timers + 1] = { at = S.time + sec, fn = fn } end }
-- Moves both clocks on and runs the timers that came due, in order.
local function advance(sec)
    local target = S.time + sec
    while true do
        local best, bi
        for i, t in ipairs(timers) do
            if t.at <= target and (not best or t.at < best.at) then best, bi = t, i end
        end
        if not best then break end
        table.remove(timers, bi)
        local step = best.at - S.time
        if step > 0 then S.time, S.server = best.at, S.server + step end
        best.fn()
    end
    S.server = S.server + (target - S.time)
    S.time = target
end

------------------------------------------------------------------------------------------------ fake widgets
local frames = {}
local Obj = {}
Obj.__index = function(_, key)
    local m = rawget(Obj, key)
    if m ~= nil then return m end
    return function() end
end
local blocked = {}
local objects = {} -- every widget, font strings and textures too
local function newObj(parent, protected)
    local o = setmetatable({ parent = parent or false, scripts = {}, events = {}, shown = true, alpha = 1,
        attrs = {}, protected = protected or false, template = false }, Obj)
    objects[#objects + 1] = o
    -- A frame with a secure child is protected too.
    if protected then
        local p = parent
        while p do p.protected = true; p = p.parent end
    end
    return o
end
local function guard(self, what)
    if self.protected and S.combat then blocked[#blocked + 1] = what end
end
function Obj:RegisterEvent(e) self.events[e] = true end
function Obj:RegisterUnitEvent(e) self.events[e] = true end
function Obj:UnregisterEvent(e) self.events[e] = nil end
function Obj:SetScript(name, fn) self.scripts[name] = fn end
function Obj:Show() guard(self, "Show"); self.shown = true end
function Obj:Hide() guard(self, "Hide"); self.shown = false end
function Obj:IsShown() return self.shown end
function Obj:SetAttribute(k, v) guard(self, "SetAttribute"); self.attrs[k] = v end
function Obj:SetAlpha(a) self.alpha = a end
function Obj:SetText(t) self.text = t end
function Obj:GetText() return self.text end
function Obj:GetPoint() return "CENTER", UIParent, "CENTER", 0, 120 end
function Obj:CreateFontString() return newObj(self) end
function Obj:CreateTexture() return newObj(self) end
function Obj:CreateAnimationGroup() return newObj(self) end
function Obj:CreateAnimation() return newObj(self) end
function Obj:GetParent() return self.parent end
function Obj:GetWidth() return 140 end
function Obj:GetHeight() return 140 end
function Obj:GetCenter() return 500, 400 end
function Obj:GetEffectiveScale() return 1 end
function Obj:GetStringHeight() return 14 end
function Obj:GetStringWidth() return 120 end
function Obj:SetChecked(v) self.checked = v and true or false end
function Obj:GetChecked() return self.checked end
function Obj:SetDesaturated(v) self.desaturated = v and true or false end

UIParent = newObj(nil)
GameTooltip = newObj(UIParent)
Minimap = newObj(UIParent)
UISpecialFrames = {}
tinsert = table.insert
GetCursorPosition = function() return 600, 400 end
CreateFont = function() return newObj(nil) end
CreateFrame = function(_, name, parent, template)
    local f = newObj(parent, template == "SecureActionButtonTemplate")
    f.name, f.template = name, template
    if template == "UICheckButtonTemplate" then f.Text = newObj(f) end
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end

local function fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

------------------------------------------------------------------------------------------------ load the addon
local ns = {}
do
    local toc = assert(openFile(addonDir .. "/RepReminder.toc", "r"))
    for line in toc:lines() do
        line = line:gsub("\r", "")
        if line:match("%.lua$") then
            local chunk = assert(loadfile(addonDir .. "/" .. line))
            chunk("RepReminder", ns)
        end
    end
    toc:close()
end
-- Settings from the first test build ("enabled", "chat"): turned into "where".
RepReminderDB = { enabled = true, chat = false, sound = true }
fire("ADDON_LOADED", "RepReminder")

------------------------------------------------------------------------------------------------ the checks
local failures, checks = 0, 0
local function check(cond, what)
    checks = checks + 1
    if not cond then
        failures = failures + 1
        realPrint("FAIL: " .. what)
    end
end

local function window() return _G["RepReminderFrame"] end
local function shown() return window() ~= nil and window():IsShown() end
local function button(i) return _G["RepReminderButton" .. i] end
local function rowsShown()
    local n = 0
    for i = 1, 5 do
        local b = button(i)
        if b and b.shown then n = n + 1 end
    end
    return n
end

local function enter(mapID, kind)
    S.inside, S.kind, S.mapID = true, kind or "party", mapID
    S.aurasSecret = true -- the game hides auras in dungeons
    fire("PLAYER_ENTERING_WORLD", false, false)
    advance(3)
end
local function leave()
    S.inside, S.kind, S.mapID = false, "none", 0
    S.aurasSecret = false
    fire("PLAYER_ENTERING_WORLD", false, false)
    advance(3)
end

local ATTRACTOR, CENSER, SEAL, RUNE, COMMISSION = 281371, 275730, 13209, 19812, 12846
local BUFF = 1297774

-- The item used: the buff is on (the game may hide it), and the cast is told.
local function useItem(castID, spellID)
    S.auras[BUFF] = { expirationTime = S.time + 7200 }
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", castID, spellID or BUFF)
end
local function die()
    S.dead = true
    S.auras = {}
    fire("PLAYER_DEAD")
end

-- 0. The old settings carried over; the minimap button is there.
check(RepReminderDB.where == "screen" and RepReminderDB.enabled == nil, "old settings: no chat line -> screen")
check(_G["RepReminderMinimapButton"] ~= nil, "minimap button made")
ns.SetWhere("both")

-- 1. Outside: nothing.
S.bags[ATTRACTOR] = 1
fire("PLAYER_ENTERING_WORLD", true, false)
advance(3)
check(not shown(), "no window outside a dungeon")

-- 2. Into a dungeon with the attractor and no buff: the window, its button, a sound and a chat line.
printed = {}
enter(429)
check(shown(), "window in a dungeon with the attractor, buff off")
check(rowsShown() == 1, "one row (the Seal of the Dawn counts only in Scourge dungeons)")
check(button(1) and button(1).attrs.item == "item:" .. ATTRACTOR, "the button uses the attractor")
check(button(1) and button(1).attrs.type == "item", "the button is an item button")
check(S.sounds == 1, "one sound")
check(logHas("use Elemental Attractor"), "chat line names the item")

-- 3. Used (its spell cast seen): the window goes.
useItem("cast-1")
advance(1)
check(not shown(), "window gone once the buff is up")

-- 4. Still up when entering again: no window. Also where auras show inside, but not yet after the loading screen.
leave()
enter(429)
check(not shown(), "no window with the buff kept from before")
leave()
local kept = S.auras[BUFF]
S.auras[BUFF] = nil
S.inside, S.kind, S.mapID = true, "party", 429
fire("PLAYER_ENTERING_WORLD", false, false)
advance(3)
check(not shown(), "no window when the aura is not there yet inside")
S.auras[BUFF] = kept

-- 5. A death takes it off: back once alive, inside.
die()
advance(1)
check(not shown(), "no window while dead")
S.dead = false
fire("PLAYER_ALIVE")
advance(1)
check(shown(), "window again after a death")

-- 6. The X closes it until the next entry.
useItem("cast-2")
advance(1)
die()
S.dead = false
fire("PLAYER_UNGHOST")
advance(1)
check(shown(), "shown before the X")
local closeX
for _, f in ipairs(frames) do
    if f.template == "UIPanelCloseButton" then closeX = f end
end
closeX.scripts.OnClick(closeX)
advance(1)
check(not shown(), "the X closes it")
fire("BAG_UPDATE_DELAYED")
advance(1)
check(not shown(), "it stays closed on later checks")
leave()
enter(429)
check(shown(), "back on the next entry")

-- 7. The buff running out inside brings it back, even closed.
useItem("cast-3")
advance(1)
check(not shown(), "hidden with the buff up")
closeX.scripts.OnClick(closeX)
advance(7200)
check(shown(), "back when the 2 hours are over")

-- 8. Secret spell IDs are not compared; the item's cooldown tells it was used.
S.secretSpellIDs = true
useItem("cast-4", SECRET)
advance(1)
check(shown(), "a secret spell ID changes nothing")
S.cooldowns[ATTRACTOR] = { S.time - 5, 30 }
fire("BAG_UPDATE_DELAYED")
advance(1)
check(not shown(), "the item's cooldown counts as used")
S.cooldowns[ATTRACTOR] = nil

-- 9. Outside, the aura read keeps its end: 10 minutes left, then inside it runs out on time.
die()
S.dead = false
fire("PLAYER_ALIVE")
leave()
check(RepReminderCharDB.buffUntil.awareness == 0, "outside, no aura: off")
S.auras[BUFF] = { expirationTime = S.time + 600 }
fire("UNIT_AURA", "player")
advance(1)
enter(429)
check(not shown(), "no window: 10 minutes left, read outside")
advance(600)
check(shown(), "window when those 10 minutes are over")

-- 10. Stratholme with the Seal of the Dawn in the bags: two rows. Put on: one row left.
leave()
S.bags[SEAL] = 1
S.bags[COMMISSION] = 1
enter(329)
check(shown() and rowsShown() == 2, "two rows in Stratholme")
check(button(2) and button(2).attrs.item == "item:" .. SEAL, "the seal comes before the commission")
S.worn[SEAL] = true
fire("PLAYER_EQUIPMENT_CHANGED", 13, true)
advance(1)
check(shown() and rowsShown() == 1, "one row once the seal is on")
S.worn[SEAL], S.worn[COMMISSION] = nil, true
fire("PLAYER_EQUIPMENT_CHANGED", 13, true)
advance(1)
check(rowsShown() == 1, "the commission worn counts too")

-- 11. Not in other dungeons: the seal row only where the Scourge are.
S.worn[COMMISSION] = nil
leave()
enter(230) -- Blackrock Depths
check(rowsShown() == 1 and button(1).attrs.item == "item:" .. ATTRACTOR, "no seal row outside Scourge dungeons")
leave()
S.bags[SEAL], S.bags[RUNE] = 0, 1
enter(289) -- Scholomance
check(button(2).attrs.item == "item:" .. RUNE, "the Rune of the Dawn offered when it is the one carried")
S.bags[SEAL], S.bags[RUNE] = 1, 0

-- 12. In a fight nothing protected changes; it waits for the fight's end.
leave()
S.bags[ATTRACTOR] = 0
S.bags[CENSER] = 1
blocked = {}
S.combat = true
enter(329)
check(not shown(), "not shown in a fight")
check(#blocked == 0, "nothing protected touched in a fight: " .. table.concat(blocked, ", "))
S.combat = false
fire("PLAYER_REGEN_ENABLED")
check(shown() and rowsShown() == 2, "shown after the fight")
check(button(1).attrs.item == "item:" .. CENSER, "the Alliance's censer offered")
S.combat = true
fire("PLAYER_REGEN_DISABLED")
check(window().alpha < 1, "faded in a fight")
S.worn[SEAL] = true
useItem("cast-5")
advance(1)
check(#blocked == 0, "still nothing protected touched")
check(window().alpha == 0, "done in a fight: invisible at once")
S.combat = false
fire("PLAYER_REGEN_ENABLED")
check(not shown(), "hidden after the fight")

-- 13. Raids count; nothing carried: nothing.
leave()
S.bags[CENSER] = 0
S.worn[SEAL] = nil
S.bags[SEAL] = 0
S.bags[COMMISSION] = 0
enter(409, "raid")
check(not shown(), "nothing carried: no window")

-- 14. /reprem test, where, status, and no error from any command.
local sounds = S.sounds
printed = {}
SlashCmdList.REPREMINDER("test")
check(shown() and rowsShown() == 4, "test shows every reminder: two items, the trinket off, and a Real")
check(S.sounds == sounds + 1 and logHas("put on Seal of the Dawn"), "test: the sound and the chat lines")
SlashCmdList.REPREMINDER("test")
check(not shown(), "test again hides it")
S.bags[ATTRACTOR] = 1
advance(7201) -- the buff from the fight above runs out
check(shown(), "shown when the buff ran out")
SlashCmdList.REPREMINDER("none")
fire("BAG_UPDATE_DELAYED")
advance(1)
check(not shown(), "none: nothing")
SlashCmdList.REPREMINDER("both")
advance(1)
check(shown(), "both again: shown")
printed = {}
SlashCmdList.REPREMINDER("status")
check(logHas("Magical Awareness") and logHas("off, or not known"), "status tells the buff")
for _, cmd in ipairs({ "", "", "help", "sound", "sound", "minimap", "minimap", "reset" }) do
    SlashCmdList.REPREMINDER(cmd)
end
check(RepReminderDB.sound == true and RepReminderDB.minimapHide == false, "settings toggled back")

-- 15. Where it goes: chat only, screen only, nowhere.
local function reenter(mapID, kind)
    leave()
    printed = {}
    sounds = S.sounds
    enter(mapID, kind)
end
ns.SetWhere("chat")
check(not shown(), "chat only: the window goes")
reenter(429)
check(not shown(), "chat only: no window inside")
check(logHas("use Elemental Attractor") and S.sounds == sounds + 1, "chat only: a line and the sound")
fire("BAG_UPDATE_DELAYED")
advance(1)
printed = {}
fire("BAG_UPDATE_DELAYED")
advance(1)
check(not logHas("Elemental Attractor"), "chat only: told once, not on each check")
ns.SetWhere("screen")
reenter(429)
check(shown(), "screen only: the window")
check(not logHas("Elemental Attractor") and S.sounds == sounds + 1, "screen only: the sound, no chat line")
ns.SetWhere("none")
check(not shown(), "none: the window goes at once")
reenter(429)
check(not shown() and #printed == 0 and S.sounds == sounds, "none: nothing at all")
ns.SetWhere("both")

-- 16. A reminder turned off.
ns.SetReminder("awareness", false)
check(not shown(), "the attractor turned off: its window goes")
S.bags[SEAL] = 1
reenter(329)
check(shown() and rowsShown() == 1 and button(1).attrs.item == "item:" .. SEAL, "only the seal in Stratholme")
SlashCmdList.REPREMINDER("test")
check(rowsShown() == 3, "the test leaves out what is turned off")
SlashCmdList.REPREMINDER("test")
ns.SetReminder("awareness", true)
check(rowsShown() == 2, "turned back on: two rows")
check(RepReminderDB.skip.awareness == nil, "nothing left in skip")

-- 17. The minimap button: right-click off (gray), again back to where it went before.
local mm = _G["RepReminderMinimapButton"]
ns.SetWhere("chat")
mm.scripts.OnClick(mm, "RightButton")
check(RepReminderDB.where == "none" and mm.icon.desaturated, "right-click: off, gray icon")
mm.scripts.OnClick(mm, "RightButton")
check(RepReminderDB.where == "chat" and not mm.icon.desaturated, "right-click again: back to chat only")
mm.scripts.OnEnter(mm)
mm.scripts.OnClick(mm, "LeftButton")
check(_G["RepReminderSettings"] and _G["RepReminderSettings"]:IsShown(), "left-click: the settings")
RepReminder_OnCompartmentEnter(nil, mm)
RepReminder_OnCompartmentClick(nil, "LeftButton")
check(not _G["RepReminderSettings"]:IsShown(), "the game's addon menu toggles it too")

-- 18. The settings window: its check boxes change the settings.
ns.UI.Show()
local boxes = {}
for _, f in ipairs(frames) do
    if f.template == "UICheckButtonTemplate" then boxes[#boxes + 1] = f end
end
check(#boxes == 10, "10 check boxes (2 items, the trinket off, the Real, 4 places, sound, minimap): " .. #boxes)
local function click(i)
    local cb = boxes[i]
    cb:SetChecked(not cb:GetChecked())
    cb.scripts.OnClick(cb)
end
check(boxes[1]:GetChecked() and boxes[2]:GetChecked() and boxes[3]:GetChecked() and boxes[4]:GetChecked(),
    "both items, the trinket off and the Real on")
check(boxes[7]:GetChecked() and not boxes[5]:GetChecked(), "chat only checked")
click(2)
check(RepReminderDB.skip.dawn == true and not boxes[2]:GetChecked(), "the seal's box turns it off")
click(2)
check(RepReminderDB.skip.dawn == nil, "and on")
click(3)
check(RepReminderDB.skip.dawnOff == true, "the trinket-off box turns it off")
click(3)
check(RepReminderDB.skip.dawnOff == nil, "and on")
click(4)
check(RepReminderDB.skip.reals == true, "the Real's box turns it off")
click(4)
check(RepReminderDB.skip.reals == nil, "and on")
click(5)
check(RepReminderDB.where == "both" and boxes[5]:GetChecked() and not boxes[7]:GetChecked(), "a place picked")
click(8)
check(RepReminderDB.where == "none" and not shown(), "nowhere picked: off")
click(5)
click(9)
check(RepReminderDB.sound == false, "the sound box")
click(9)
click(10)
check(RepReminderDB.minimapHide == true and not mm:IsShown(), "the minimap box hides the button")
click(10)
check(mm:IsShown(), "and shows it")
check(boxes[1].Text.text and boxes[1].Text.text:find("Elemental Attractor", 1, true), "the attractor's label")
check(boxes[3].Text.text and boxes[3].Text.text:find("Take the Dawn trinket off elsewhere", 1, true),
    "the trinket-off label")

-- 19. Each item names its own faction; no trinket reminder in Naxxramas (the Scourgestones are not there).
S.bags[ATTRACTOR], S.bags[CENSER] = 0, 1
S.bags[SEAL], S.worn[SEAL], S.worn[COMMISSION] = 1, nil, nil
ns.SetWhere("both")
die()
S.dead = false
fire("PLAYER_ALIVE")
reenter(533, "raid")
check(shown() and rowsShown() == 1 and button(1).attrs.item == "item:" .. CENSER, "Naxxramas: the censer only")
check(logHas("use Arcane Censer|r (Kirin Tor)"), "the censer's chat line names the Kirin Tor")
local whyText
for _, o in ipairs(objects) do
    if o.shown and type(o.text) == "string" and o.text:find("Motes of Unstable Magic", 1, true) then
        whyText = o.text
    end
end
check(whyText and whyText:find("Kirin Tor", 1, true), "the censer's window row names the Kirin Tor")
S.bags[ATTRACTOR], S.bags[CENSER] = 1, 0
reenter(329)
check(logHas("use Elemental Attractor|r (Earthen Ring)") and logHas("put on Seal of the Dawn|r (Argent Dawn)"),
    "the attractor names the Earthen Ring, the seal the Argent Dawn")

-- 20. The Real: a boss that has one dies: a reminder at once. Looted: it goes, not again that day.
local MAGMUS, ROCCOR, INCENDIUS, RATTLEGORE, GANDLING = 244, 228, 232, 2811, 2801
local function bossDies(id, success)
    fire("ENCOUNTER_END", id, "Boss", 1, 5, success == nil and 1 or success)
end
local function lootReal()
    S.reals = S.reals + 1
    fire("CURRENCY_DISPLAY_UPDATE", 3469, S.reals, 1)
end
local function rowText(text)
    if not shown() then return false end
    for _, o in ipairs(objects) do
        if o.shown and type(o.text) == "string" and o.text:find(text, 1, true) then return true end
    end
    return false
end
local function toReset() advance((S.resetAt - S.server) % 86400 + 1) end
S.bags, S.worn = {}, {}
ns.SetWhere("both")
reenter(230) -- Blackrock Depths
check(not shown(), "nothing carried, no boss down: no window")
bossDies(MAGMUS)
advance(1)
check(shown() and rowsShown() == 1 and rowText("Loot the Real from Magmus"), "a reminder as soon as Magmus died")
check(button(1).attrs.type == nil and button(1).attrs.item == nil, "the Real's icon uses no item")
check(logHas("loot the Real from Magmus") and S.sounds == sounds + 1, "a chat line and the sound")
lootReal()
advance(1)
check(not shown(), "looted: the reminder goes")
check(RepReminderCharDB.reals.Magmus ~= nil, "Magmus kept as looted today")
bossDies(MAGMUS)
advance(25)
check(not shown(), "Magmus again the same day: no Real there, no reminder")

-- 21. No Real: a boss without one, a fight lost, an encounter ID the game hides.
bossDies(ROCCOR)
bossDies(INCENDIUS, 0)
bossDies(SECRET)
fire("ENCOUNTER_END", INCENDIUS, "Lord Incendius", 1, 5, SECRET)
advance(25)
check(not shown(), "nothing for those")

-- 22. Looted right away: shown, then gone. Two bosses down, the second looted: the first is still reminded.
bossDies(INCENDIUS)
advance(1)
check(shown() and rowText("Loot the Real from Lord Incendius"), "shown at once after Lord Incendius died")
lootReal()
advance(1)
check(not shown(), "looted right away: gone")
toReset() -- the next day
bossDies(INCENDIUS)
advance(2)
bossDies(MAGMUS)
advance(2)
check(rowsShown() == 2, "two bosses down: two rows")
lootReal()
advance(1)
check(shown() and rowsShown() == 1 and rowText("Loot the Real from Lord Incendius"),
    "the next day: Magmus looted, Lord Incendius reminded")

-- 23. The X closes it; it stays closed. Gone REAL_KEEP (10 min) after the kill anyway.
closeX.scripts.OnClick(closeX)
advance(1)
check(not shown(), "the X closes the Real reminder")
fire("BAG_UPDATE_DELAYED")
advance(1)
check(not shown(), "it stays closed")
toReset()
bossDies(INCENDIUS)
advance(21)
check(shown(), "shown again for a new kill")
advance(600)
check(not shown(), "gone 10 minutes after the kill")

-- 24. Turned off; at the most you may have; in a fight; another dungeon.
toReset()
ns.SetReminder("reals", false)
bossDies(MAGMUS)
advance(21)
check(not shown(), "turned off: nothing")
ns.SetReminder("reals", true)
check(shown() and rowText("Loot the Real from Magmus"), "turned back on: the boss is reminded")
S.reals = S.realCap
fire("CURRENCY_DISPLAY_UPDATE", 3469, S.reals, 0)
advance(1)
check(not shown(), "at the most you may have: no reminder")
S.reals = 10
toReset()
blocked = {}
S.combat = true
bossDies(INCENDIUS)
advance(21)
check(not shown() and #blocked == 0, "in a fight: waits, nothing protected touched")
S.combat = false
fire("PLAYER_REGEN_ENABLED")
check(shown() and rowText("Loot the Real from Lord Incendius"), "after the fight: shown")
leave()
enter(289) -- Scholomance
advance(21)
check(not shown(), "another dungeon: the bosses of the last one are not reminded")

-- 25. Where the game hides the count: your own loot line tells it, another player's doesn't.
S.realsSecret = true
bossDies(RATTLEGORE)
advance(21)
check(shown() and rowText("Loot the Real from Rattlegore"), "count hidden: reminded")
fire("CHAT_MSG_LOOT", "Bob receives loot: |cffffffff|Hitem:226404::::|h[Tarnished Undermine Real]|h|r.")
advance(1)
check(shown(), "another player's Real changes nothing")
fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:226404::::|h[Tarnished Undermine Real]|h|r.")
advance(1)
check(not shown(), "your loot line: looted")
bossDies(GANDLING)
advance(21)
check(shown(), "Gandling reminded")
fire("CHAT_MSG_CURRENCY", "You receive currency: |cffffffff|Hcurrency:3469:1|h[Tarnished Undermine Real]|h|r x1.")
advance(1)
check(not shown(), "the currency line: looted")
S.realsSecret = false

-- 26. /reprem status tells the Reals today.
printed = {}
SlashCmdList.REPREMINDER("status")
check(logHas("Tarnished Undermine Real: looted from 2 boss(es) today"), "status counts the bosses looted today")

-- 27. A Dawn trinket worn where no Argent Dawn reputation comes: take it off. The last trinket you wore that is in your
-- bags goes back on in its place; with none, the click takes it off into the bags.
local HOJ, TALISMAN, MARK = 11815, 18820, 23206 -- Hand of Justice, Talisman of Ephemeral Power, Mark of the Champion
local function wear(slot, id)
    local old = S.slots[slot]
    if old then S.worn[old], S.bags[old] = nil, (S.bags[old] or 0) + 1 end
    S.slots[slot] = id
    if id then S.worn[id], S.bags[id] = true, math.max(0, (S.bags[id] or 0) - 1) end
    fire("PLAYER_EQUIPMENT_CHANGED", slot, id ~= nil)
end
S.bags = {}
leave()
S.slots[13], S.slots[14] = HOJ, TALISMAN
S.worn[HOJ], S.worn[TALISMAN] = true, true
fire("PLAYER_ENTERING_WORLD", false, false) -- the trinkets seen
advance(5)
check(RepReminderCharDB.trinketWorn[HOJ] and RepReminderCharDB.trinketWorn[TALISMAN], "the trinkets worn are kept")
S.bags[SEAL] = 1
wear(13, SEAL)
check(RepReminderCharDB.trinketWorn[SEAL] == nil, "a Dawn trinket is not kept")
reenter(329)
check(not shown(), "Stratholme: the Seal stays on")
reenter(533, "raid")
check(not shown(), "Naxxramas: the Seal stays on")
reenter(230)
check(shown() and rowsShown() == 1 and rowText("Take off Seal of the Dawn"), "Blackrock Depths: take it off")
check(rowText("Click to put item 11815 back on."), "it names the trinket that goes back")
check(button(1).attrs.type == "macro" and button(1).attrs.macrotext == "/equipslot 13 item:" .. HOJ,
    "the icon puts the Hand of Justice back in the Seal's slot")
check(logHas("take off Seal of the Dawn|r (no Argent Dawn reputation here)"), "the chat line")
wear(13, HOJ) -- what the icon does
advance(1)
check(not shown(), "the Hand of Justice back on: the reminder goes")

-- Not only the one it took the place of: the Talisman taken off, and later the Commission put in the empty slot.
wear(14, nil)
advance(60)
S.bags[COMMISSION] = 1
wear(14, COMMISSION)
advance(1)
check(rowText("Take off Argent Dawn Commission") and rowText("Click to put item 18820 back on."),
    "put on in an empty slot: the Talisman, worn last, goes back")
check(button(1).attrs.macrotext == "/equipslot 14 item:" .. TALISMAN, "into the Commission's slot")

-- Two in the bags: the one worn last. That one in the bank: the one before it.
wear(14, TALISMAN)
advance(5)
S.bags[MARK] = 1
wear(13, MARK) -- the Hand of Justice off
advance(5)
wear(14, COMMISSION) -- the Talisman off, later
advance(1)
check(button(1).attrs.macrotext == "/equipslot 14 item:" .. TALISMAN, "two in the bags: the one worn last")
S.bags[TALISMAN] = 0
fire("BAG_UPDATE_DELAYED")
advance(1)
check(button(1).attrs.macrotext == "/equipslot 14 item:" .. HOJ, "that one in the bank: the one worn before it")

-- None in the bags: the click takes it off, as the mouse button comes up, out of a fight.
S.bags[HOJ] = 0
fire("BAG_UPDATE_DELAYED")
advance(1)
check(shown() and rowText("Take off Argent Dawn Commission") and rowText("Click to take it off."),
    "none in the bags: take it off")
check(button(1).attrs.type == nil and button(1).attrs.macrotext == nil, "the icon uses nothing")
local b1 = button(1)
S.free = { [0] = 0, [1] = 3 }
S.combat = true
printed = {}
b1.scripts.PostClick(b1, "LeftButton", false)
check(S.slots[14] == COMMISSION and logHas("only out of a fight"), "in a fight: it stays on, and says so")
S.combat = false
b1.scripts.PostClick(b1, "LeftButton", true)
check(S.slots[14] == COMMISSION, "the mouse button going down: nothing yet")
b1.scripts.PostClick(b1, "LeftButton", false)
check(S.slots[14] == nil and S.putIn == 31 and S.bags[COMMISSION] == 1, "taken off into the first bag with room")
fire("PLAYER_EQUIPMENT_CHANGED", 14, false)
advance(3)
check(not shown(), "off: the reminder goes")
wear(14, COMMISSION)
advance(1)
S.free = { [0] = 0 }
printed = {}
b1.scripts.PostClick(b1, "LeftButton", false)
check(S.slots[14] == COMMISSION and S.cursor == nil and logHas("no room in your bags"),
    "bags full: it stays on, and says so")

-- Off in the settings; a dungeon the game doesn't name; /reprem status.
ns.SetReminder("dawnOff", false)
check(not shown(), "turned off: nothing")
ns.SetReminder("dawnOff", true)
check(shown(), "turned back on: shown")
reenter(0)
check(not shown(), "a dungeon the game doesn't name: nothing")
printed = {}
SlashCmdList.REPREMINDER("status")
check(logHas("Take the Dawn trinket off elsewhere: on; Argent Dawn Commission is worn."), "status tells it")

-- Only the last 10 trinkets are kept.
for i = 1, 12 do
    S.bags[60000 + i] = 1
    wear(13, 60000 + i)
    advance(1)
end
local kept = 0
for _ in pairs(RepReminderCharDB.trinketWorn) do kept = kept + 1 end
check(kept == 10 and RepReminderCharDB.trinketWorn[60012] and not RepReminderCharDB.trinketWorn[HOJ],
    "the last 10 trinkets kept: " .. kept)

-- 28. Outside: in the Plaguelands put the Dawn trinket on; in any other zone take it off. Nothing else outside, and
-- nothing where the game doesn't tell the zone or in a battleground.
local EPL, WPL, ELWYNN, DUN_MOROGH, STEPPES, LIGHTS_HOPE = 1423, 1422, 1429, 1426, 1428, 99001
S.mapParents[LIGHTS_HOPE] = EPL
local function goZone(z)
    S.zone = z
    fire("ZONE_CHANGED_NEW_AREA")
    advance(1)
end
wear(13, nil) -- the last trinket worn, into the bags
wear(14, nil) -- the Commission too
S.bags = { [COMMISSION] = 1, [60012] = 1, [ATTRACTOR] = 1 }
S.zone = ELWYNN
leave()
check(not shown(), "outside, no Dawn trinket worn: nothing (the attractor counts only in dungeons)")
goZone(EPL)
check(shown() and rowsShown() == 1 and rowText("Put on Argent Dawn Commission"), "Eastern Plaguelands: put it on")
check(button(1).attrs.type == "item" and button(1).attrs.item == "item:" .. COMMISSION, "its icon puts it on")
wear(14, COMMISSION)
advance(1)
check(not shown(), "on: the reminder goes")
goZone(WPL)
check(not shown(), "Western Plaguelands: it stays on")
goZone(LIGHTS_HOPE)
check(not shown(), "a smaller map in the Plaguelands counts as them")
printed = {}
goZone(ELWYNN)
check(shown() and rowText("Take off Argent Dawn Commission") and rowText("Click to put item 60012 back on."),
    "out of the Plaguelands: take it off, the last trinket back on")
check(logHas("take off Argent Dawn Commission"), "the chat line outside")
closeX.scripts.OnClick(closeX)
advance(1)
goZone(DUN_MOROGH)
check(not shown(), "closed with the X: it stays closed out in the world")
goZone(EPL)
goZone(ELWYNN)
check(shown(), "back from the Plaguelands: shown again")

-- Out of a dungeon: out of Stratholme into the Plaguelands it stays on; out of Blackrock Depths into the world, off.
-- A Real left in Blackrock Depths is not reminded outside.
S.bags[ATTRACTOR] = 0 -- it would count in the dungeons
S.zone = EPL
enter(329)
check(not shown(), "Stratholme: it stays on")
leave()
check(not shown(), "out into the Eastern Plaguelands: it stays on")
enter(230)
toReset()
bossDies(MAGMUS)
advance(1)
check(rowsShown() == 2 and rowText("Take off Argent Dawn Commission") and rowText("Loot the Real from Magmus"),
    "Blackrock Depths: take it off, and the Real")
S.zone = STEPPES
leave()
check(shown() and rowsShown() == 1 and rowText("Take off Argent Dawn Commission"),
    "out into Burning Steppes: take it off; no Real outside")
goZone(nil)
check(not shown(), "the game doesn't tell the zone: nothing")
S.zone = ELWYNN
S.inside, S.kind = true, "pvp"
fire("PLAYER_ENTERING_WORLD", false, false)
advance(3)
check(not shown(), "a battleground: nothing")
leave()
check(shown(), "back outside: shown")

realPrint(("%d checks, %d failed"):format(checks, failures))
exit(failures == 0 and 0 or 1)
