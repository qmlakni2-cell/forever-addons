-- Forever BiS: the window.
--   Top: class / set / compare dropdowns, new / rename / delete, stat weights.
--   Left: the set's slots - click one to pick an item for it.
--   Middle: total stats (with a compare set), or the stat-weight editor.
--   Right: search AtlasLoot items; click a result to put it in the set.
local _, ns = ...

local class = select(2, UnitClass("player")) -- class whose sets are shown
local compareIndex = nil                       -- set index to compare with (nil = none)
local targetSlot = nil                         -- slot clicked on the left (search fills it)
local P = "|cff33ccffForever BiS|r: "
local filter = { slot = nil, cat = nil, inst = nil, sort = "score", usable = true }

---------------------------------------------------------------------------
-- small widget helpers
---------------------------------------------------------------------------
local function Text(parent, font, x, y, w, justify)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", x, y)
    if w then t:SetWidth(w) end
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function Button(parent, label, w, x, y, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22); b:SetPoint("TOPLEFT", x, y); b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function Edit(parent, w, x, y)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 20); e:SetPoint("TOPLEFT", x + 6, y); e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    return e
end

local function Tooltip(owner, id)
    if not id then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. id)
    GameTooltip:Show()
end

local function Colored(name, quality)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    return c and c.hex and (c.hex .. name .. "|r") or name
end

local function fmt(v) return (v == math.floor(v)) and tostring(v) or string.format("%.1f", v) end
local function short(s, n) s = tostring(s or "") return #s > n and (s:sub(1, n - 2) .. "..") or s end

local function LinkItem(id)
    local _, link = ns.Info(id)
    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
end

---------------------------------------------------------------------------
-- dropdown (own widget: works the same on every client)
---------------------------------------------------------------------------
local MENU_ROWS, MENU_ROW_H = 18, 18
local blocker = CreateFrame("Frame", nil, UIParent) -- click anywhere else closes the menu
blocker:SetAllPoints(UIParent); blocker:SetFrameStrata("FULLSCREEN"); blocker:EnableMouse(true); blocker:Hide()
local menu = CreateFrame("Frame", "ForeverBiSMenu", UIParent)
menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:EnableMouse(true); menu:EnableMouseWheel(true); menu:Hide()
local menuBg = menu:CreateTexture(nil, "BACKGROUND"); menuBg:SetAllPoints(); menuBg:SetColorTexture(0.05, 0.05, 0.08, 0.96)
local menuEdge = menu:CreateTexture(nil, "BORDER"); menuEdge:SetPoint("TOPLEFT", -1, 1); menuEdge:SetPoint("BOTTOMRIGHT", 1, -1)
menuEdge:SetColorTexture(0.6, 0.5, 0.2, 0.9)
menuBg:SetDrawLayer("BACKGROUND", 1); menuEdge:SetDrawLayer("BACKGROUND", 0)
local menuRows, menuState = {}, { items = {}, offset = 0 }

local function CloseMenu() menu:Hide(); blocker:Hide() end
blocker:SetScript("OnMouseDown", CloseMenu)

local function FillMenu()
    local items = menuState.items
    for i = 1, MENU_ROWS do
        local r, it = menuRows[i], items[menuState.offset + i]
        if it then
            local mark = (it.text == menuState.current) and "|cff40ff40> |r" or "  "
            r.text:SetText(it.header and ("|cffffd100" .. it.text .. "|r") or (mark .. it.text))
            r.item = it
            r:Show()
        else
            r.item = nil; r:Hide()
        end
    end
end

for i = 1, MENU_ROWS do
    local r = CreateFrame("Button", nil, menu)
    r:SetHeight(MENU_ROW_H); r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * MENU_ROW_H); r:SetPoint("RIGHT", -4, 0)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.text = Text(r, "GameFontHighlightSmall", 2, -3, nil)
    r.text:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnClick", function(self)
        local it = self.item
        if not it or it.header then return end
        CloseMenu()
        menuState.onSelect(it.value, it)
    end)
    menuRows[i] = r
end
menu:SetScript("OnMouseWheel", function(_, delta)
    menuState.offset = math.max(0, math.min(#menuState.items - MENU_ROWS, menuState.offset - delta * 3))
    FillMenu()
end)

-- items: array of { text, value } (or { text, header = true }); current = text of the selected item
local function OpenMenu(owner, items, current, onSelect)
    if menu:IsShown() and menuState.owner == owner then return CloseMenu() end
    menuState = { items = items, offset = 0, current = current, onSelect = onSelect, owner = owner }
    for i, it in ipairs(items) do -- scroll so the selected item is visible
        if it.text == current and i > MENU_ROWS then menuState.offset = math.min(i - 1, #items - MENU_ROWS) end
    end
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    menu:SetWidth(math.max(owner:GetWidth(), 180))
    menu:SetHeight(math.min(#items, MENU_ROWS) * MENU_ROW_H + 8)
    FillMenu()
    blocker:Show(); menu:Show()
end

-- A button showing the current choice; click opens the list.
local function Dropdown(parent, w, x, y, getItems, getCurrent, onSelect)
    local b = Button(parent, "", w, x, y)
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(14, 14); arrow:SetPoint("RIGHT", -5, 0)
    arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    b.Refresh = function() b:SetText(short(getCurrent(), math.floor(w / 7))) end
    b:SetScript("OnClick", function(self)
        OpenMenu(self, getItems(), getCurrent(), function(v, it) onSelect(v, it); self.Refresh() end)
    end)
    return b
end

---------------------------------------------------------------------------
-- main window
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "ForeverBiSFrame", UIParent, "BasicFrameTemplateWithInset")
f:SetSize(920, 590); f:SetPoint("CENTER"); f:SetFrameStrata("HIGH")
f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:Hide(); tinsert(UISpecialFrames, "ForeverBiSFrame")
if f.TitleText then f.TitleText:SetText("Forever BiS") end

local Refresh, runSearch -- defined below

---------------------------------------------------------------------------
-- top bar
---------------------------------------------------------------------------
local classDD = Dropdown(f, 130, 12, -30,
    function()
        local t = {}
        for _, c in ipairs(ns.CLASSES) do t[#t + 1] = { text = ns.ClassName(c), value = c } end
        return t
    end,
    function() return ns.ClassName(class) end,
    function(c) class = c; compareIndex = nil; targetSlot = nil; Refresh(); runSearch() end)

local setDD = Dropdown(f, 170, 148, -30,
    function()
        local t = {}
        for i, s in ipairs(ns.Sets(class)) do t[#t + 1] = { text = s.name, value = i } end
        return t
    end,
    function() return ns.Current(class).name end,
    function(i) ns.DB().current[class] = i; if compareIndex == i then compareIndex = nil end; Refresh() end)

Button(f, "New set", 70, 324, -30, function() ns.NewSet(class); compareIndex = nil; Refresh() end)

local nameBox = Edit(f, 110, 400, -31)
nameBox:SetScript("OnEnterPressed", function(self)
    local t = self:GetText()
    if t ~= "" then ns.Current(class).name = t end
    self:ClearFocus(); Refresh()
end)
local nameHint = Text(f, "GameFontDisableSmall", 406, -52, 110); nameHint:SetText("rename: type + Enter")

local delBtn, delArmed
delBtn = Button(f, "Delete", 60, 522, -30, function()
    if not delArmed then -- two clicks to delete
        delArmed = true; delBtn:SetText("Sure?")
        C_Timer.After(3, function() delArmed = false; delBtn:SetText("Delete") end)
        return
    end
    delArmed = false; delBtn:SetText("Delete")
    ns.DeleteSet(class); compareIndex = nil; Refresh()
end)

local compareDD = Dropdown(f, 190, 588, -30,
    function()
        local t, cur = { { text = "Compare: none", value = false } }, ns.CurrentIndex(class)
        for i, s in ipairs(ns.Sets(class)) do
            if i ~= cur then t[#t + 1] = { text = "Compare: " .. s.name, value = i } end
        end
        return t
    end,
    function()
        local s = compareIndex and ns.Sets(class)[compareIndex]
        return "Compare: " .. (s and s.name or "none")
    end,
    function(i) compareIndex = i or nil; Refresh() end)

local weightsBtn -- toggles the middle column between totals and weights

---------------------------------------------------------------------------
-- left: slots of the current set
---------------------------------------------------------------------------
local slotRows = {}
local slotsHead = Text(f, "GameFontNormal", 12, -62, 270)
for i, s in ipairs(ns.SLOTS) do
    local r = CreateFrame("Button", nil, f)
    r:SetSize(270, 22); r:SetPoint("TOPLEFT", 12, -80 - (i - 1) * 23)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.sel = r:CreateTexture(nil, "BACKGROUND"); r.sel:SetAllPoints(); r.sel:SetColorTexture(0.2, 0.6, 1, 0.25); r.sel:Hide()
    r.label = Text(r, "GameFontNormalSmall", 2, -5, 62); r.label:SetText(s[2])
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("TOPLEFT", 66, -1)
    r.name = Text(r, "GameFontHighlightSmall", 90, -5, 178)
    r.slot = s[1]
    r:SetScript("OnEnter", function(self)
        local id = ns.Current(class).items[self.slot]
        if id then Tooltip(self, id) else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Click to pick an item for this slot"); GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", function(self, mouse)
        local id = ns.Current(class).items[self.slot]
        if mouse == "RightButton" then
            ns.Current(class).items[self.slot] = nil; Refresh()
        elseif id and IsShiftKeyDown() then
            LinkItem(id)
        else -- pick for this slot: the search switches to it (click again to stop)
            targetSlot = (targetSlot ~= self.slot) and self.slot or nil
            filter.slot = targetSlot
            Refresh(); runSearch()
        end
    end)
    slotRows[i] = r
end
local slotHint = Text(f, "GameFontDisableSmall", 12, -474, 270)
slotHint:SetText("Click: pick for slot. Right-click: empty. Shift-click: link.")

local addLabel = Text(f, "GameFontNormalSmall", 12, -494, 270); addLabel:SetText("Add by item link (shift-click into box) or ID:")
local addBox = Edit(f, 190, 12, -510)
local function AddFromBox()
    local t = addBox:GetText()
    local id = tonumber(t:match("item:(%d+)") or t:match("^%s*(%d+)%s*$"))
    if id and ns.AddToSet(ns.Current(class), id, targetSlot) then addBox:SetText("")
    else print(P .. "that isn't an item that can be equipped.") end
    addBox:ClearFocus(); Refresh()
end
addBox:SetScript("OnEnterPressed", AddFromBox)
Button(f, "Add", 56, 218, -509, AddFromBox)
if hooksecurefunc and ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
        if addBox:HasFocus() and link then addBox:SetText(link) end
    end)
end

---------------------------------------------------------------------------
-- middle: totals pane
---------------------------------------------------------------------------
local MX = 296
local totalsPane = CreateFrame("Frame", nil, f)
totalsPane:SetPoint("TOPLEFT", MX, -62); totalsPane:SetSize(226, 500)
local totalsHead = Text(totalsPane, "GameFontNormal", 0, 0, 226)
local colStat = Text(totalsPane, "GameFontDisableSmall", 0, -20, 92); colStat:SetText("Stat")
local colA = Text(totalsPane, "GameFontDisableSmall", 92, -20, 44, "RIGHT")
local colB = Text(totalsPane, "GameFontDisableSmall", 138, -20, 44, "RIGHT")
local colD = Text(totalsPane, "GameFontDisableSmall", 182, -20, 44, "RIGHT")
local totalLines = {}
for i = 1, #ns.STATS + 1 do
    local y = -36 - (i - 1) * 17
    totalLines[i] = {
        name = Text(totalsPane, "GameFontHighlightSmall", 0, y, 92),
        a = Text(totalsPane, "GameFontHighlightSmall", 92, y, 44, "RIGHT"),
        b = Text(totalsPane, "GameFontHighlightSmall", 138, y, 44, "RIGHT"),
        d = Text(totalsPane, "GameFontHighlightSmall", 182, y, 44, "RIGHT"),
    }
end

---------------------------------------------------------------------------
-- middle: stat weights pane (per class, saved)
---------------------------------------------------------------------------
local weightsPane = CreateFrame("Frame", nil, f)
weightsPane:SetPoint("TOPLEFT", MX, -62); weightsPane:SetSize(226, 500); weightsPane:Hide()
local weightsHead = Text(weightsPane, "GameFontNormal", 0, 0, 226)
local weightsInfo = Text(weightsPane, "GameFontDisableSmall", 0, -18, 226)
weightsInfo:SetText("Score = sum of stat x weight. Enter to save.")
local weightBoxes = {}
for i, k in ipairs(ns.STATS) do
    local y = -36 - (i - 1) * 21
    local l = Text(weightsPane, "GameFontHighlightSmall", 0, y - 4, 150); l:SetText(ns.StatName(k))
    local e = Edit(weightsPane, 54, 156, y)
    e.stat = k
    local function save(self)
        local v = tonumber(self:GetText())
        ns.Weights(class)[self.stat] = (v and v ~= 0) and v or nil
        self:SetText(fmt(ns.Weights(class)[self.stat] or 0))
        Refresh(); runSearch(true)
    end
    e:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
    e:SetScript("OnEditFocusLost", save)
    weightBoxes[i] = e
end
Button(weightsPane, "Reset to defaults", 140, 0, -36 - #ns.STATS * 21 - 4, function()
    ns.ResetWeights(class); Refresh(); runSearch(true)
end)

weightsBtn = Button(f, "Stat weights", 110, 786, -30, function()
    weightsPane:SetShown(not weightsPane:IsShown())
    totalsPane:SetShown(not weightsPane:IsShown())
    Refresh()
end)

---------------------------------------------------------------------------
-- right: search
---------------------------------------------------------------------------
local X, W = 532, 376
local searchHead = Text(f, "GameFontNormal", X, -62, W)
local targetText = Text(f, "GameFontHighlightSmall", X, -80, W)
local searchBox = Edit(f, 190, X, -96)
local searchHint = Text(f, "GameFontDisableSmall", X + 8, -116, 190); searchHint:SetText("item name (part of it is enough)")
local usableCB = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
usableCB:SetSize(22, 22); usableCB:SetPoint("TOPLEFT", X + 206, -95); usableCB:SetChecked(true)
local usableText = Text(f, "GameFontHighlightSmall", X + 230, -100, 146); usableText:SetText("Only usable by class")
usableCB:SetScript("OnClick", function(self) filter.usable = self:GetChecked() and true or false; runSearch() end)

local function slotName(key) for _, s in ipairs(ns.SLOTS) do if s[1] == key then return s[2] end end return "Any slot" end

local slotDD = Dropdown(f, 120, X, -134,
    function()
        local t = { { text = "Any slot", value = false } }
        for _, s in ipairs(ns.SLOTS) do t[#t + 1] = { text = s[2], value = s[1] } end
        return t
    end,
    function() return slotName(targetSlot or filter.slot) end,
    function(v) filter.slot = v or nil; targetSlot = v or nil; Refresh(); runSearch() end)

local sourceDD = Dropdown(f, 130, X + 124, -134,
    function()
        local t = { { text = "All sources", value = false } }
        for _, c in ipairs(ns.CATEGORIES) do t[#t + 1] = { text = "All " .. c, value = { cat = c } } end
        for _, c in ipairs(ns.CATEGORIES) do
            local insts = {}
            for _, inst in ipairs(ns.instances) do if inst.cat == c then insts[#insts + 1] = inst.name end end
            table.sort(insts)
            if #insts > 0 then
                t[#t + 1] = { text = c, header = true }
                for _, n in ipairs(insts) do t[#t + 1] = { text = n, value = { inst = n } } end
            end
        end
        return t
    end,
    function() return filter.inst or (filter.cat and ("All " .. filter.cat)) or "All sources" end,
    function(v) filter.cat = v and v.cat or nil; filter.inst = v and v.inst or nil; runSearch() end)

local SORTS = { { text = "Sort: Score", value = "score" }, { text = "Sort: Item level", value = "ilvl" } }
for _, k in ipairs(ns.STATS) do SORTS[#SORTS + 1] = { text = "Sort: " .. ns.StatName(k), value = k } end
local sortDD = Dropdown(f, 118, X + 258, -134,
    function() return SORTS end,
    function() for _, s in ipairs(SORTS) do if s.value == filter.sort then return s.text end end return "Sort" end,
    function(v) filter.sort = v; runSearch() end)

local status = Text(f, "GameFontDisableSmall", X, -162, W)

local ROWS, ROW_H = 11, 36
local offset, results = 0, {}
local list = CreateFrame("Frame", nil, f)
list:SetPoint("TOPLEFT", X, -178); list:SetSize(W, ROWS * ROW_H)
list:EnableMouseWheel(true)
local resultRows = {}
local function showRows()
    for i = 1, ROWS do
        local r, res = resultRows[i], results[offset + i]
        if res then
            local id = res.e.id
            local name, _, quality, ilvl = ns.Info(id)
            local _, _, _, icon = ns.Instant(id)
            local st = ns.Stats(id)
            r.id = id
            r.icon:SetTexture(icon)
            r.name:SetText(Colored(name or ("item " .. id), quality) .. (ilvl and ("  |cff888888ilvl " .. ilvl .. "|r") or ""))
            r.stats:SetText(st and ns.StatLine(st) or "")
            r.src:SetText(res.e.src or "")
            r.value:SetText(filter.sort == "ilvl" and "" or fmt(res.value))
            r:Show()
        else
            r.id = nil; r:Hide()
        end
    end
end
for i = 1, ROWS do
    local r = CreateFrame("Button", nil, list)
    r:SetSize(W, ROW_H - 2); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(30, 30); r.icon:SetPoint("TOPLEFT", 0, -2)
    r.name = Text(r, "GameFontHighlightSmall", 34, -1, W - 84)
    r.stats = Text(r, "GameFontHighlightSmall", 34, -12, W - 84)
    r.src = Text(r, "GameFontDisableSmall", 34, -23, W - 84)
    r.value = Text(r, "GameFontNormal", W - 48, -10, 46, "RIGHT")
    r:SetScript("OnEnter", function(self) Tooltip(self, self.id) end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", function(self)
        if not self.id then return end
        if IsShiftKeyDown() then return LinkItem(self.id) end
        if ns.AddToSet(ns.Current(class), self.id, targetSlot) then Refresh() end
    end)
    resultRows[i] = r
end
list:SetScript("OnMouseWheel", function(_, delta)
    offset = math.max(0, math.min(#results - ROWS, offset - delta * 3))
    showRows()
end)

local lastStatus, showStatus = ""
runSearch = function(keepOffset)
    if not ns.BuildIndex() then
        status:SetText("|cffff6060AtlasLoot isn't installed or enabled - search needs it.|r")
        results = {}; offset = 0; showRows(); return
    end
    results = ns.Search({
        text = searchBox:GetText(), slot = targetSlot or filter.slot, cat = filter.cat, inst = filter.inst,
        class = class, usable = filter.usable, sort = filter.sort,
    })
    offset = keepOffset and math.max(0, math.min(offset, #results - ROWS)) or 0
    showStatus()
    showRows()
end
showStatus = function()
    local loaded = ns.LoadedCount()
    local shown = #results == 0 and "no items" or ("%d-%d of %d"):format(offset + 1, math.min(offset + ROWS, #results), #results)
    lastStatus = shown .. " (scroll the list)" ..
        (loaded < #ns.list and ("  |cffffcc00loading items %d/%d|r"):format(loaded, #ns.list) or "")
    status:SetText(lastStatus)
    return loaded >= #ns.list
end
searchBox:SetScript("OnTextChanged", function(_, user) if user then runSearch() end end)
searchBox:SetScript("OnEnterPressed", searchBox.ClearFocus)

---------------------------------------------------------------------------
-- refresh everything
---------------------------------------------------------------------------
Refresh = function()
    local sets = ns.Sets(class)
    local set = ns.Current(class)
    local other = compareIndex and sets[compareIndex]
    classDD.Refresh(); setDD.Refresh(); compareDD.Refresh(); slotDD.Refresh(); sourceDD.Refresh(); sortDD.Refresh()
    if not nameBox:HasFocus() then nameBox:SetText(set.name) end
    slotsHead:SetText(ns.ClassName(class) .. " - " .. set.name)

    for _, r in ipairs(slotRows) do
        local id = set.items[r.slot]
        r.sel:SetShown(r.slot == targetSlot)
        if id then
            local name, _, quality = ns.Info(id)
            local _, _, _, icon = ns.Instant(id)
            r.icon:SetTexture(icon); r.icon:Show()
            r.name:SetText(name and Colored(name, quality) or ("item " .. id .. " (loading)"))
        else
            r.icon:Hide(); r.name:SetText("|cff666666empty - click to pick|r")
        end
    end
    searchHead:SetText("Search AtlasLoot items")
    targetText:SetText(targetSlot and ("Picking for |cff40c0ff" .. slotName(targetSlot) .. "|r - click a result (click the slot again to stop)")
        or "Click a slot on the left to pick for it, or click any result.")

    -- totals
    local a, missA = ns.Totals(set)
    local b, missB = {}, 0
    if other then b, missB = ns.Totals(other) end
    totalsHead:SetText("Total stats" .. ((missA + missB) > 0 and " |cffffcc00(loading)|r" or ""))
    colA:SetText(short(set.name, 7))
    colB:SetText(other and short(other.name, 7) or "")
    colD:SetText(other and "Diff" or "")
    local line = 1
    local function put(label, va, vb)
        local l = totalLines[line]; line = line + 1
        l.name:SetText(label); l.a:SetText(fmt(va))
        if other then
            local d = va - vb
            l.b:SetText(fmt(vb))
            l.d:SetText(d > 0 and ("|cff40ff40+" .. fmt(d) .. "|r") or d < 0 and ("|cffff4040" .. fmt(d) .. "|r") or "0")
        else
            l.b:SetText(""); l.d:SetText("")
        end
    end
    for _, k in ipairs(ns.STATS) do
        if (a[k] or 0) ~= 0 or (b[k] or 0) ~= 0 then put(ns.StatName(k), a[k] or 0, b[k] or 0) end
    end
    put("|cffffd100Score|r", ns.ScoreStats(a, class), ns.ScoreStats(b, class))
    for i = line, #totalLines do
        local l = totalLines[i]; l.name:SetText(""); l.a:SetText(""); l.b:SetText(""); l.d:SetText("")
    end

    -- weights
    weightsHead:SetText("Stat weights - " .. ns.ClassName(class))
    local w = ns.Weights(class)
    for _, e in ipairs(weightBoxes) do
        if not e:HasFocus() then e:SetText(fmt(w[e.stat] or 0)) end
    end
    weightsBtn:SetText(weightsPane:IsShown() and "Show totals" or "Stat weights")
end

---------------------------------------------------------------------------
-- loading items in the background while the window is open
---------------------------------------------------------------------------
-- Items arrive in bursts while loading. Re-sorting on every burst made the rows
-- swap places constantly, so a full page is left alone (only the counter ticks)
-- and gets re-sorted once when loading finishes.
local elapsedSince, warmDone, dirty, resorted = 0, false, false, false
f:SetScript("OnUpdate", function(_, elapsed)
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < 0.5 then return end
    elapsedSince = 0
    if ns.indexed and not warmDone then warmDone = ns.WarmStep(40) end
    if not dirty then return end
    dirty = false; Refresh()
    if #results < ROWS then runSearch(true); return end   -- page still filling up
    local done = showStatus()
    if done and not resorted then resorted = true; runSearch(true) else showRows() end
end)
local ev = CreateFrame("Frame")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:SetScript("OnEvent", function(_, _, id, ok)
    -- grab it into our cache right away, before the game's small cache drops it again
    if ok ~= false and id and ns.items[id] then ns.Info(id) end
    if f:IsShown() then dirty = true end
end)

f:SetScript("OnShow", function() Refresh(); runSearch() end)
f:SetScript("OnHide", CloseMenu)

local function Toggle() f:SetShown(not f:IsShown()) end
ForeverBiS = { Toggle = Toggle }

SLASH_FOREVERBIS1 = "/bis"
SlashCmdList.FOREVERBIS = Toggle
