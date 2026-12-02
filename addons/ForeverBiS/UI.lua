-- Forever BiS: the window. Left: your set's slots. Middle: total stats (and a compare set).
-- Right: search AtlasLoot items; click a result to put it in the set.
local _, ns = ...

local myClass = select(2, UnitClass("player"))
local class = myClass          -- class whose sets are shown
local compareIndex = nil       -- set index to compare with (nil = none)
local P = "|cff33ccffForever BiS|r: "

---------------------------------------------------------------------------
-- small widget helpers
---------------------------------------------------------------------------
local function Text(parent, font, x, y, w)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", x, y)
    if w then t:SetWidth(w); t:SetJustifyH("LEFT") end
    t:SetWordWrap(false)
    return t
end

local function Button(parent, label, w, x, y, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22); b:SetPoint("TOPLEFT", x, y); b:SetText(label)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", onClick)
    return b
end

local function Edit(parent, w, x, y)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 20); e:SetPoint("TOPLEFT", x + 6, y); e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    return e
end

-- Button that steps through a list: left click = next, right click = previous.
local function Cycle(parent, w, x, y, count, getLabel, onChange)
    local b = Button(parent, "", w, x, y)
    b.i = 1
    b.Refresh = function() b:SetText(getLabel(b.i)) end
    b:SetScript("OnClick", function(_, mouse)
        local n = count()
        b.i = ((b.i - 1 + (mouse == "RightButton" and -1 or 1)) % n) + 1
        b.Refresh(); onChange(b.i)
    end)
    return b
end

local function Tooltip(owner, id)
    if not id then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. id)
    GameTooltip:Show()
end

local function Colored(id, name, quality)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    return c and (c.hex .. name .. "|r") or name
end

local function fmt(v) return (v == math.floor(v)) and tostring(v) or string.format("%.1f", v) end

---------------------------------------------------------------------------
-- main window
---------------------------------------------------------------------------
local f = CreateFrame("Frame", "ForeverBiSFrame", UIParent, "BasicFrameTemplateWithInset")
f:SetSize(830, 540); f:SetPoint("CENTER"); f:SetFrameStrata("HIGH")
f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:Hide(); tinsert(UISpecialFrames, "ForeverBiSFrame")
if f.TitleText then f.TitleText:SetText("Forever BiS") end

local Refresh -- defined below

---------------------------------------------------------------------------
-- top bar: class, set picker, new / rename / delete, compare
---------------------------------------------------------------------------
local classBtn = Cycle(f, 120, 12, -30, function() return #ns.CLASSES end,
    function(i) return ns.ClassName(ns.CLASSES[i]) end,
    function(i) class = ns.CLASSES[i]; compareIndex = nil; Refresh() end)

local setBtn = Cycle(f, 170, 136, -30, function() return #ns.Sets(class) end,
    function(i) return "Set: " .. (ns.Sets(class)[i] or {}).name end,
    function(i) ns.DB().current[class] = i; if compareIndex == i then compareIndex = nil end; Refresh() end)

Button(f, "New set", 70, 310, -30, function()
    ns.NewSet(class); compareIndex = nil; Refresh()
end)

local nameBox = Edit(f, 110, 384, -31)
nameBox:SetScript("OnEnterPressed", function(self)
    local t = self:GetText()
    if t ~= "" then ns.Current(class).name = t end
    self:ClearFocus(); Refresh()
end)

local delBtn, delArmed
delBtn = Button(f, "Delete", 60, 506, -30, function()
    if not delArmed then -- two clicks to delete
        delArmed = true; delBtn:SetText("Sure?")
        C_Timer.After(3, function() delArmed = false; delBtn:SetText("Delete") end)
        return
    end
    delArmed = false; delBtn:SetText("Delete")
    ns.DeleteSet(class); compareIndex = nil; Refresh()
end)

local compareBtn = Button(f, "", 190, 570, -30, nil)
compareBtn:SetScript("OnClick", function(_, mouse)
    local sets, cur = ns.Sets(class), ns.CurrentIndex(class)
    local opts = { false } -- false = none
    for i = 1, #sets do if i ~= cur then opts[#opts + 1] = i end end
    local pos = 1
    for k, v in ipairs(opts) do if v == (compareIndex or false) then pos = k end end
    pos = ((pos - 1 + (mouse == "RightButton" and -1 or 1)) % #opts) + 1
    compareIndex = opts[pos] or nil
    Refresh()
end)

---------------------------------------------------------------------------
-- left: slots of the current set
---------------------------------------------------------------------------
local slotRows = {}
for i, s in ipairs(ns.SLOTS) do
    local r = CreateFrame("Button", nil, f)
    r:SetSize(250, 22); r:SetPoint("TOPLEFT", 12, -62 - (i - 1) * 23)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.label = Text(r, "GameFontNormalSmall", 0, -5, 62); r.label:SetText(s[2])
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("TOPLEFT", 64, -1)
    r.name = Text(r, "GameFontHighlightSmall", 88, -5, 160)
    r.slot = s[1]
    r:SetScript("OnEnter", function(self) Tooltip(self, ns.Current(class).items[self.slot]) end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", function(self, mouse)
        local id = ns.Current(class).items[self.slot]
        if mouse == "RightButton" then ns.Current(class).items[self.slot] = nil; Refresh()
        elseif id and IsShiftKeyDown() then
            local _, link = ns.Info(id)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        end
    end)
    slotRows[i] = r
end
local slotHint = Text(f, "GameFontDisableSmall", 12, -456, 250)
slotHint:SetText("Right-click a slot to empty it. Shift-click to link.")

-- add by item link (shift-click an item while the box is focused) or item ID
local addLabel = Text(f, "GameFontNormalSmall", 12, -476, 250); addLabel:SetText("Add item (shift-click a link here, or type an ID):")
local addBox = Edit(f, 180, 12, -492)
local function AddFromBox()
    local t = addBox:GetText()
    local id = tonumber(t:match("item:(%d+)") or t:match("^%s*(%d+)%s*$"))
    if id and ns.AddToSet(ns.Current(class), id) then addBox:SetText("")
    else print(P .. "that isn't an item that can be equipped.") end
    addBox:ClearFocus(); Refresh()
end
addBox:SetScript("OnEnterPressed", AddFromBox)
Button(f, "Add", 50, 204, -491, AddFromBox)
if ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
        if addBox:HasFocus() and link then addBox:SetText(link) end
    end)
end

---------------------------------------------------------------------------
-- middle: totals (and compare)
---------------------------------------------------------------------------
local totalsHead = Text(f, "GameFontNormal", 272, -62, 230)
local colHead = Text(f, "GameFontDisableSmall", 272, -80, 230)
local totalLines = {}
for i = 1, #ns.STATS + 2 do
    local l = {}
    l.name = Text(f, "GameFontHighlightSmall", 272, -96 - (i - 1) * 16, 110)
    l.a = Text(f, "GameFontHighlightSmall", 384, -96 - (i - 1) * 16, 40); l.a:SetJustifyH("RIGHT")
    l.b = Text(f, "GameFontHighlightSmall", 428, -96 - (i - 1) * 16, 40); l.b:SetJustifyH("RIGHT")
    l.d = Text(f, "GameFontHighlightSmall", 472, -96 - (i - 1) * 16, 40); l.d:SetJustifyH("RIGHT")
    totalLines[i] = l
end

---------------------------------------------------------------------------
-- right: search
---------------------------------------------------------------------------
local X = 524
local searchHead = Text(f, "GameFontNormal", X, -62, 290); searchHead:SetText("Search AtlasLoot items")
local searchBox = Edit(f, 140, X, -82)
local filter = { slotI = 1, catI = 1, sortI = 1, usable = true }

local SLOT_FILTER = { { nil, "Any slot" } }
for _, s in ipairs(ns.SLOTS) do
    if s[1] ~= "FINGER2" and s[1] ~= "TRINKET2" then
        SLOT_FILTER[#SLOT_FILTER + 1] = { s[1], (s[2]:gsub(" 1$", "")) }
    end
end
local CAT_FILTER = { { nil, "All sources" } }
for _, c in ipairs(ns.CATEGORIES) do CAT_FILTER[#CAT_FILTER + 1] = { c, c } end
local SORTS = { { "score", "Recommended" }, { "ilvl", "Item level" } }
for _, k in ipairs(ns.STATS) do SORTS[#SORTS + 1] = { k, ns.StatName(k) } end

local runSearch -- defined below
local slotF = Cycle(f, 140, X + 152, -81, function() return #SLOT_FILTER end,
    function(i) return SLOT_FILTER[i][2] end, function(i) filter.slotI = i; runSearch() end)
local catF = Cycle(f, 140, X, -105, function() return #CAT_FILTER end,
    function(i) return CAT_FILTER[i][2] end, function(i) filter.catI = i; runSearch() end)
local sortF = Cycle(f, 140, X + 152, -105, function() return #SORTS end,
    function(i) return "Sort: " .. SORTS[i][2] end, function(i) filter.sortI = i; runSearch() end)

local usableCB = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
usableCB:SetSize(22, 22); usableCB:SetPoint("TOPLEFT", X, -128); usableCB:SetChecked(true)
local usableText = Text(f, "GameFontHighlightSmall", X + 24, -133, 200); usableText:SetText("Only items this class can use")
usableCB:SetScript("OnClick", function(self) filter.usable = self:GetChecked() and true or false; runSearch() end)

local status = Text(f, "GameFontDisableSmall", X, -152, 290)

local ROWS, offset, results = 11, 0, {}
local resultRows = {}
for i = 1, ROWS do
    local r = CreateFrame("Button", nil, f)
    r:SetSize(290, 30); r:SetPoint("TOPLEFT", X, -168 - (i - 1) * 31)
    r:RegisterForClicks("LeftButtonUp")
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(26, 26); r.icon:SetPoint("TOPLEFT", 0, -2)
    r.name = Text(r, "GameFontHighlightSmall", 30, -3, 210)
    r.src = Text(r, "GameFontDisableSmall", 30, -16, 210)
    r.value = Text(r, "GameFontNormalSmall", 244, -9, 44); r.value:SetJustifyH("RIGHT")
    r:SetScript("OnEnter", function(self) Tooltip(self, self.id) end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", function(self)
        if not self.id then return end
        if IsShiftKeyDown() then
            local _, link = ns.Info(self.id)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            return
        end
        local slot = ns.AddToSet(ns.Current(class), self.id)
        if slot then Refresh() end
    end)
    resultRows[i] = r
end
f:EnableMouseWheel(true)
f:SetScript("OnMouseWheel", function(_, delta)
    offset = math.max(0, math.min(#results - ROWS, offset - delta * 3))
    for i = 1, ROWS do
        local r, res = resultRows[i], results[offset + i]
        if res then
            local name, _, quality, ilvl = ns.Info(res.e.id)
            local _, _, _, icon = ns.Instant(res.e.id)
            r.id = res.e.id
            r.icon:SetTexture(icon)
            r.name:SetText(Colored(res.e.id, name or "?", quality) .. (ilvl and ("  |cff888888" .. ilvl .. "|r") or ""))
            r.src:SetText(res.e.src or "")
            r.value:SetText(fmt(res.value))
            r:Show()
        else
            r.id = nil; r:Hide()
        end
    end
end)
local function showRows() f:GetScript("OnMouseWheel")(f, 0) end

local loading = false
runSearch = function(keepOffset)
    if not ns.BuildIndex() then
        status:SetText("|cffff6060AtlasLoot isn't installed or enabled - search needs it.|r")
        results = {}; offset = 0; showRows(); return
    end
    results = ns.Search({
        text = searchBox:GetText(), slot = SLOT_FILTER[filter.slotI][1], cat = CAT_FILTER[filter.catI][1],
        class = class, usable = filter.usable, sort = SORTS[filter.sortI][1],
    })
    offset = keepOffset and math.max(0, math.min(offset, #results - ROWS)) or 0
    local loaded = ns.LoadedCount()
    status:SetText(("%d results (mouse wheel to scroll, click to add)"):format(#results)
        .. (loaded < #ns.list and ("  |cffffcc00loading items %d/%d|r"):format(loaded, #ns.list) or ""))
    showRows()
end
searchBox:SetScript("OnTextChanged", function(_, user) if user then runSearch() end end)
searchBox:SetScript("OnEnterPressed", searchBox.ClearFocus)

---------------------------------------------------------------------------
-- refresh everything
---------------------------------------------------------------------------
Refresh = function()
    local sets, cur = ns.Sets(class), ns.CurrentIndex(class)
    local set = sets[cur]
    for i, c in ipairs(ns.CLASSES) do if c == class then classBtn.i = i end end
    classBtn.Refresh()
    setBtn.i = cur; setBtn.Refresh()
    if not nameBox:HasFocus() then nameBox:SetText(set.name) end
    local other = compareIndex and sets[compareIndex]
    compareBtn:SetText("Compare: " .. (other and other.name or "none"))

    for _, r in ipairs(slotRows) do
        local id = set.items[r.slot]
        if id then
            local name, _, quality = ns.Info(id)
            local _, _, _, icon = ns.Instant(id)
            r.icon:SetTexture(icon); r.icon:Show()
            r.name:SetText(name and Colored(id, name, quality) or ("item " .. id .. " (loading)"))
        else
            r.icon:Hide(); r.name:SetText("|cff666666empty|r")
        end
    end

    local a, missA = ns.Totals(set)
    local b, missB = {}, 0
    if other then b, missB = ns.Totals(other) end
    totalsHead:SetText("Total stats" .. ((missA + missB) > 0 and " |cffffcc00(loading)|r" or ""))
    colHead:SetText(other and ("columns: %s | %s | difference"):format(set.name, other.name) or "")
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
    local function score(t) local w, s = ns.WEIGHTS[class] or {}, 0 for k, v in pairs(t) do s = s + v * (w[k] or 0) end return s end
    put("|cffffd100Score|r", score(a), score(b))
    for i = line, #totalLines do
        local l = totalLines[i]; l.name:SetText(""); l.a:SetText(""); l.b:SetText(""); l.d:SetText("")
    end
end

---------------------------------------------------------------------------
-- loading items in the background while the window is open
---------------------------------------------------------------------------
local elapsedSince, warmDone, dirty = 0, false, false
f:SetScript("OnUpdate", function(_, elapsed)
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < 0.5 then return end
    elapsedSince = 0
    if ns.indexed and not warmDone then warmDone = ns.WarmStep(200) end
    if dirty then dirty = false; Refresh(); runSearch(true) end
end)
local ev = CreateFrame("Frame")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:SetScript("OnEvent", function() if f:IsShown() then dirty = true end end)

f:SetScript("OnShow", function() Refresh(); runSearch() end)

local function Toggle() f:SetShown(not f:IsShown()) end
ForeverBiS = { Toggle = Toggle }

SLASH_FOREVERBIS1 = "/bis"
SlashCmdList.FOREVERBIS = Toggle
