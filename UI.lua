-- Rep Reminder: the settings window (/reprem, the minimap button). It looks like Track By Target's window: a dark
-- field with a thin edge, section titles, each group of options in a card with a stripe; here in gold, the color of
-- the reminder window.
local _, ns = ...

local UI = {}
ns.UI = UI

local W = 560
local ACCENT = { 1, 0.82, 0 }
local GRAY = "|cff8c8c8c"
local GREEN = "|cff5ad75a"
local AMBER = "|cffffa31f"
local frame, statusFS
local checks = {} -- every check box: { cb, fs, get, text } (text: a function when the label changes)
local notes = {} -- the gray lines under a label: { fs, text function }

------------------------------------------------------------------------------------------------ fonts
-- The chat font, one size scale for the window: 13 small, 14 body, 16 section, 20 title.
local fonts = {}
local function FontFile()
    local file = ChatFontNormal and ChatFontNormal:GetFont()
    return file or "Fonts\\ARIALN.TTF"
end

local function Font(name, size, r, g, b)
    local fo = fonts[name]
    if fo then return fo end
    fo = CreateFont("RepReminderFont" .. name)
    fo:SetFont(FontFile(), size, "")
    fo:SetTextColor(r, g, b)
    fo:SetShadowColor(0, 0, 0, 1)
    fo:SetShadowOffset(1, -1)
    fonts[name] = fo
    return fo
end

local FONT = {
    Title = function() return Font("Title", 20, ACCENT[1], ACCENT[2], ACCENT[3]) end,
    Section = function() return Font("Section", 16, ACCENT[1], ACCENT[2], ACCENT[3]) end,
    Body = function() return Font("Body", 14, 0.92, 0.92, 0.92) end,
    Small = function() return Font("Small", 13, 0.72, 0.72, 0.72) end,
}

------------------------------------------------------------------------------------------------ parts
local function MakeButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetNormalFontObject(Font("Btn", 13, 1, 0.82, 0))
    b:SetHighlightFontObject(Font("BtnHi", 13, 1, 1, 1))
    b:SetDisabledFontObject(Font("BtnDis", 13, 0.5, 0.5, 0.5))
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Tip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(title, 1, 1, 1)
    if text then GameTooltip:AddLine(text, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
end

-- A check box at x, y (from the window's top left). `get` reads the setting, `set` gets the new state. `text` is the
-- label, or a function giving it (refreshed with the window). `tip`: { title, text }.
local function MakeCheck(x, y, text, tip, get, set)
    local cb = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    local fs = cb.Text or cb.text
    if not fs then fs = cb:CreateFontString(nil, "OVERLAY") end
    fs:SetFontObject(FONT.Body())
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    if tip then
        cb:SetScript("OnEnter", function(self) Tip(self, tip[1], tip[2]) end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    checks[#checks + 1] = { cb = cb, fs = fs, get = get, text = text }
    return cb
end

-- A small gray line under a check box's label. `text`: a function giving it (refreshed with the window).
local function MakeNote(x, y, text)
    local fs = frame:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(FONT.Small())
    fs:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    notes[#notes + 1] = { fs = fs, text = text }
    return fs
end

-- An item's icon, for a label.
local function IconText(id)
    return ("|T%s:16:16:0:0:64:64:5:59:5:59|t"):format(tostring(ns.ItemIcon(id)))
end

-- The state now: where you are and where reminders go; the buff.
local function StatusText()
    local mapID, name = ns.CurrentInstance()
    local here = mapID and ("|cffffffff%s|r"):format(name or "a dungeon") or (GRAY .. "outside|r")
    local where = ns.db.where == "none" and ("|cffff5c5c" .. ns.WhereText() .. "|r")
        or ("|cffffffff" .. ns.WhereText() .. "|r")
    return ("Here: %s   ·   reminders: %s"):format(here, where), "Magical Awareness: " .. ns.AwarenessText()
end

------------------------------------------------------------------------------------------------ window
local function Create()
    if frame then return frame end
    local f = CreateFrame("Frame", "RepReminderSettings", UIParent, "BackdropTemplate")
    frame = f
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(0.047, 0.055, 0.075, 0.97)
    f:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.8)
    tinsert(UISpecialFrames, "RepReminderSettings")

    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(FONT.Title())
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Rep Reminder")
    local sub = f:CreateFontString(nil, "OVERLAY")
    sub:SetFontObject(FONT.Small())
    sub:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 10, 2)
    sub:SetText("reputation items in dungeons")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    -- the state now: two lines of the whole width; each stays one line (cut at the end, never wrapped)
    local y = 50
    statusFS = {}
    for i = 1, 2 do
        local fs = f:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(FONT.Body())
        fs:SetPoint("TOPLEFT", 18, -(y + (i - 1) * 20))
        fs:SetWidth(W - 36)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        statusFS[i] = fs
    end
    y = y + 46

    local function Section(text, subText)
        local fs = f:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(FONT.Section())
        fs:SetPoint("TOPLEFT", 18, -y)
        fs:SetText(text)
        y = y + 20
        local s = f:CreateFontString(nil, "OVERLAY")
        s:SetFontObject(FONT.Small())
        s:SetPoint("TOPLEFT", 18, -y)
        s:SetWidth(W - 36)
        s:SetJustifyH("LEFT")
        s:SetText(subText)
        y = y + s:GetStringHeight() + 6
        local line = f:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.35)
        line:SetPoint("TOPLEFT", 18, -y)
        line:SetSize(W - 36, 1)
        y = y + 10
    end
    -- a card: a light field with the stripe on its left, round the rows between Start and End
    local cardTop
    local function CardStart()
        cardTop = y
        y = y + 8
    end
    local function CardEnd()
        y = y + 8
        local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        bg:SetColorTexture(1, 1, 1, 0.045)
        bg:SetPoint("TOPLEFT", 16, -cardTop)
        bg:SetSize(W - 32, y - cardTop)
        local stripe = f:CreateTexture(nil, "BORDER")
        stripe:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
        stripe:SetPoint("TOPLEFT", 16, -cardTop)
        stripe:SetSize(3, y - cardTop)
        y = y + 16
    end
    local ROW = 28

    Section("WHAT TO REMIND YOU OF", "Only an item in your bags is reminded. When you already did it (the buff is up, "
        .. "the trinket is on), nothing is said. A Dawn trinket worn where it is no use: take it off. The Real: as "
        .. "soon as a boss that has one for you today dies, until you loot it.")
    CardStart()
    for _, r in ipairs(ns.REMINDERS) do
        local icons, names = {}, {}
        for j, id in ipairs(r.items) do
            icons[#icons + 1] = IconText(id)
            names[#names + 1] = r.names[j]
        end
        local what = r.action == "equip" and "Put it on" or r.action == "unequip" and "Take it off" or "Use it"
        local label = r.label or table.concat(names, ", ")
        MakeCheck(28, y, ("%s  |cffffffff%s|r"):format(table.concat(icons, ""), label),
            { label, ("%s in %s.\n\n%s"):format(what, r.place, r.why:format(ns.RepsText(r))) },
            function() return not ns.db.skip[r.key] end, function(v) ns.SetReminder(r.key, v) end)
        y = y + 24
        -- under it: the reputation (of the item you have, when you have one), where, and whether you have it
        MakeNote(56, y, function()
            local state, item = ns.ItemState(r)
            local s = "not in your bags"
            if r.action == "unequip" then
                s = state == "worn" and (AMBER .. "worn|r") or "none worn"
            elseif state == "worn" then
                s = GREEN .. "worn|r"
            elseif state == "bags" then
                s = GREEN .. "in your bags|r"
            end
            local rep = item and ns.RepOf(r, item) or ns.RepsText(r)
            return ("%s   ·   %s   ·   %s"):format(rep, r.place, s)
        end)
        y = y + 26
    end
    -- the Real: no item to carry, a boss to loot
    local REAL = ns.REAL
    MakeCheck(28, y, ("|T%s:16:16:0:0:64:64:5:59:5:59|t  |cffffffff%s|r"):format(tostring(ns.RealIcon()), REAL.name),
        { REAL.name, ("Loot it from the boss.\n\nIn the dungeons from Sunken Temple on, each boss has one for you once "
            .. "a day. As soon as a boss with one dies, you are reminded to loot it, until the Real comes. You trade "
            .. "them in Booty Bay.") },
        function() return not ns.db.skip.reals end, function(v) ns.SetReminder("reals", v) end)
    y = y + 24
    MakeNote(56, y, function()
        return ("Once a day from each boss   ·   Sunken Temple and up   ·   %slooted from %d today|r")
            :format(GREEN, ns.RealsToday())
    end)
    y = y + 16
    CardEnd()

    Section("WHERE TO REMIND YOU", "Each time you come into a dungeon or raid with something to do, after a death, "
        .. "when the buff runs out, and when a boss with a Real for you dies. The Dawn trinket outside too: when you "
        .. "come out of a dungeon, and into or out of the Plaguelands.")
    CardStart()
    local WHERE_TIPS = {
        both = "The window in the middle of the screen, and a line in the chat.",
        screen = "A window in the middle of the screen. Click the item's icon in it to use the item. It goes away "
            .. "once it is done. The X closes it until you come in again.",
        chat = "One line in the chat for each item. No window.",
        none = "No reminder at all. Right-click the minimap button to turn it back on.",
    }
    for _, w in ipairs(ns.WHERE) do
        local key = w.key
        local text = w.text:sub(1, 1):upper() .. w.text:sub(2)
        -- one choice of four: a click always picks this one (the window then checks only it)
        MakeCheck(28, y, text, { text, WHERE_TIPS[key] },
            function() return ns.db.where == key end, function() ns.SetWhere(key) end)
        y = y + ROW
    end
    MakeCheck(28, y + 4, "Sound with the reminder", { "Sound", "The raid warning sound when a reminder comes." },
        function() return ns.db.sound end, function(v) ns.Set("sound", v) end)
    y = y + 4 + ROW
    MakeCheck(28, y, "Minimap button",
        { "Minimap button", "Left-click: this window. Right-click: reminders off or back on. Drag: move it round "
            .. "the map." },
        function() return not ns.db.minimapHide end, function(v) ns.MinimapButton.SetShown(v) end)
    y = y + 24
    CardEnd()

    -- the foot: the chat commands on the left, the buttons on the right
    local foot = f:CreateFontString(nil, "OVERLAY")
    foot:SetFontObject(FONT.Small())
    foot:SetPoint("TOPLEFT", 18, -(y + 1))
    foot:SetText("|cffffffff/reprem help|r: all chat commands")
    local testBtn = MakeButton(f, "Test", 90, function() ns.Test() end)
    testBtn:SetPoint("TOPRIGHT", -16, -(y - 4))
    testBtn:SetScript("OnEnter", function(self)
        Tip(self, "Test", "Shows a reminder now, as set above, with everything turned on (the Real: from Magmus). "
            .. "Click again to hide the window.")
    end)
    testBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local resetBtn = MakeButton(f, "Window to the middle", 170, function() ns.ResetPosition() end)
    resetBtn:SetPoint("RIGHT", testBtn, "LEFT", -8, 0)
    resetBtn:SetScript("OnEnter", function(self)
        Tip(self, "Window to the middle", "Puts the reminder window back in the middle of the screen. You can drag "
            .. "it anywhere.")
    end)
    resetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    y = y + 20 + 14

    f:SetSize(W, y)
    f:SetScript("OnShow", function() UI.Refresh() end)
    f:Hide()
    return f
end

------------------------------------------------------------------------------------------------ refresh
function UI.Refresh()
    if not frame or not frame:IsShown() then return end
    local line1, line2 = StatusText()
    statusFS[1]:SetText(line1)
    statusFS[2]:SetText(line2)
    for _, c in ipairs(checks) do
        c.cb:SetChecked(c.get() and true or false)
        c.fs:SetText(type(c.text) == "function" and c.text() or c.text)
        -- the label is part of the box: a click on the text checks it too
        c.cb:SetHitRectInsets(0, -(math.ceil(c.fs:GetStringWidth() or 0) + 4), 0, 0)
    end
    for _, n in ipairs(notes) do n.fs:SetText(n.text()) end
end

function UI.Show()
    Create()
    frame:Show()
    UI.Refresh()
end

function UI.Toggle()
    if frame and frame:IsShown() then frame:Hide() else UI.Show() end
end
