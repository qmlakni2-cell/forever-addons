-- AltBank: remembers every character's bags and bank slot by slot, viewable from any character.
local charKey, bankOpen, scanPending
local ALL = "*all*" -- selectedChar value for the combined "All characters" view
local selectedChar, selectedTab = nil, "bags"

-- API compatibility (classic-style globals vs modern C_Container / C_Item)
local GetNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local QualityColor = (C_Item and C_Item.GetItemQualityColor) or GetItemQualityColor

local function ItemAt(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.hyperlink, info.stackCount end
    else
        local _, count, _, _, _, _, link = GetContainerItemInfo(bag, slot)
        return link, count
    end
end

local function BankTab1()
    return Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1
end

local function BagIDs()
    local ids = {}
    for b = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do ids[#ids + 1] = b end -- includes reagent bag on newer clients
    return ids
end

local function BankIDs()
    local ids = {}
    if BankTab1() then -- newer clients: bank tabs instead of bank bags
        for i = 1, 6 do
            local id = Enum.BagIndex["CharacterBankTab_" .. i]
            if id then ids[#ids + 1] = id end
        end
    else
        ids[1] = BANK_CONTAINER or -1
        local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
        for b = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do ids[#ids + 1] = b end
    end
    if REAGENTBANK_CONTAINER and (not IsReagentBankUnlocked or IsReagentBankUnlocked()) then
        ids[#ids + 1] = REAGENTBANK_CONTAINER
    end
    return ids
end

local function ContainerName(where, bag, index)
    if where == "bags" then
        if bag == 0 then return "Backpack" end
        if NUM_TOTAL_EQUIPPED_BAG_SLOTS and bag == NUM_TOTAL_EQUIPPED_BAG_SLOTS then return "Reagent Bag" end
        return "Bag " .. bag
    end
    if bag == (BANK_CONTAINER or -1) then return "Bank" end
    if REAGENTBANK_CONTAINER and bag == REAGENTBANK_CONTAINER then return "Reagent Bank" end
    if BankTab1() then return "Bank Tab " .. (bag - BankTab1() + 1) end
    return "Bank Bag " .. (index - 1)
end

-- Returns item totals {[itemID]=count} and the exact layout {{bag, size, slots={[slot]={link, count}}}}
local function ScanContainers(ids)
    local counts, layout = {}, {}
    for _, bag in ipairs(ids) do
        local size = GetNumSlots(bag) or 0
        if size > 0 then
            local slots = {}
            for slot = 1, size do
                local link, count = ItemAt(bag, slot)
                local id = link and tonumber(link:match("item:(%d+)"))
                if id then
                    count = count or 1
                    slots[slot] = { link, count }
                    counts[id] = (counts[id] or 0) + count
                    AltBankDB.links[id] = AltBankDB.links[id] or link
                end
            end
            layout[#layout + 1] = { bag = bag, size = size, slots = slots }
        end
    end
    return counts, layout
end

local function Scan()
    scanPending = false
    local c = AltBankDB.chars[charKey]
    c.bags, c.bagLayout = ScanContainers(BagIDs())
    for i, cont in ipairs(c.bagLayout) do cont.name = ContainerName("bags", cont.bag, i) end
    if bankOpen then
        c.bank, c.bankLayout = ScanContainers(BankIDs())
        for i, cont in ipairs(c.bankLayout) do cont.name = ContainerName("bank", cont.bag, i) end
        c.bankSeen = time()
    end
    c.gold = GetMoney()
    c.updated = time()
    if AltBankFrame and AltBankFrame:IsShown() then AltBankFrame:Refresh() end
end

local function QueueScan()
    if scanPending then return end
    scanPending = true
    C_Timer.After(0.5, Scan) -- bag events fire in bursts; scan once per burst
end

local function ColoredName(key, c)
    local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class or ""]
    return col and col.colorStr and ("|c%s%s|r"):format(col.colorStr, key) or key
end

-- AH price per item from TSM (falls back to Auctionator). nil = no price / can't be auctioned.
local TSM_SOURCE = "first(dbmarket, dbminbuyout)" -- any TSM custom price string works here
local function PriceSourceName()
    if TSM_API then return "TSM" elseif Auctionator and Auctionator.API then return "Auctionator" end
end

local function AHPrice(id)
    local bind = select(14, GetInfo(id))
    if bind == 1 or bind == 4 then return nil end -- soulbound on pickup / quest item
    local link = AltBankDB.links[id] or ("item:" .. id)
    if TSM_API then
        local ok, itemString = pcall(TSM_API.ToItemString, link)
        local ok2, price = pcall(TSM_API.GetCustomPriceValue, TSM_SOURCE, ok and itemString or ("i:" .. id))
        if ok2 and price then return price end
        return nil
    end
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api then return nil end
    local ok, price = pcall(api.GetAuctionPriceByItemLink, "AltBank", link)
    if not (ok and price) then ok, price = pcall(api.GetAuctionPriceByItemID, "AltBank", id) end
    return ok and price or nil
end

local function ValueOf(counts)
    local total = 0
    for id, n in pairs(counts or {}) do total = total + (AHPrice(id) or 0) * n end
    return total
end

local function TotalGold()
    local g = 0
    for _, c in pairs(AltBankDB.chars) do g = g + (c.gold or 0) end
    return g
end

local function Money(copper)
    return GetCoinTextureString and GetCoinTextureString(math.floor(copper)) or ("%.2fg"):format(copper / 10000)
end

-- Tooltip: show what every character holds
local function AddTooltipLines(tt, itemID)
    if not itemID or not AltBankDB then return end
    local lines, total = {}, 0
    for key, c in pairs(AltBankDB.chars) do
        local b, k = c.bags[itemID] or 0, c.bank[itemID] or 0
        if b + k > 0 then
            total = total + b + k
            lines[#lines + 1] = { key, ColoredName(key, c), ("%d  (Bags %d, Bank %d)"):format(b + k, b, k) }
        end
    end
    if #lines == 0 then return end
    table.sort(lines, function(a, b) return a[1] < b[1] end)
    tt:AddLine(" ")
    for _, l in ipairs(lines) do tt:AddDoubleLine(l[2], l[3], 1, 1, 1, 1, 1, 1) end
    if #lines > 1 then tt:AddDoubleLine("Total", total, 1, 0.82, 0, 1, 0.82, 0) end
    local price = AHPrice(itemID)
    if price then tt:AddDoubleLine("AH value (all chars)", Money(price * total), 1, 0.82, 0, 1, 1, 1) end
    tt:Show()
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
        if tt == GameTooltip or tt == ItemRefTooltip then AddTooltipLines(tt, data and data.id) end
    end)
else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        tt:HookScript("OnTooltipSetItem", function(self)
            local _, link = self:GetItem()
            AddTooltipLines(self, link and tonumber(link:match("item:(%d+)")))
        end)
    end
end

-- Window
local SLOT, GAP, COLS, LEFT = 36, 3, 14, 170

local function CreateWindow()
    local f = CreateFrame("Frame", "AltBankFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(LEFT + COLS * (SLOT + GAP) + 50, 580)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("HIGH")
    tinsert(UISpecialFrames, "AltBankFrame") -- Esc closes it
    f.TitleText = f.TitleText or f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.TitleText:SetPoint("TOP", 0, -5)
    f.TitleText:SetText("AltBank")

    -- tabs
    f.tabs = {}
    local tabDefs = { { "bags", "Bags" }, { "bank", "Bank" } }
    for i, def in ipairs(tabDefs) do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(70, 22)
        if i == 1 then b:SetPoint("TOPLEFT", LEFT, -30) else b:SetPoint("TOPLEFT", f.tabs[i - 1], "TOPRIGHT", 4, 0) end
        b:SetText(def[2])
        b:SetScript("OnClick", function() selectedTab = def[1]; f:Refresh() end)
        b.key = def[1]
        f.tabs[i] = b
    end

    local combine = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    combine:SetSize(24, 24)
    combine:SetPoint("LEFT", f.tabs[2], "RIGHT", 10, 0)
    combine:SetChecked(AltBankDB.combine)
    combine:SetScript("OnClick", function(self) AltBankDB.combine = self:GetChecked() and true or nil; f:Refresh() end)
    local combineText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    combineText:SetPoint("LEFT", combine, "RIGHT", 2, 0)
    combineText:SetText("Combine bags")
    f.combine = combine

    local sort = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    sort:SetSize(24, 24)
    sort:SetPoint("LEFT", combineText, "RIGHT", 10, 0)
    sort:SetChecked(AltBankDB.sort)
    sort:SetScript("OnClick", function(self) AltBankDB.sort = self:GetChecked() and true or nil; f:Refresh() end)
    local sortText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sortText:SetPoint("LEFT", sort, "RIGHT", 2, 0)
    sortText:SetText("Sort")

    local stack = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    stack:SetSize(24, 24)
    stack:SetPoint("LEFT", sortText, "RIGHT", 10, 0)
    stack:SetChecked(AltBankDB.stack)
    stack:SetScript("OnClick", function(self) AltBankDB.stack = self:GetChecked() and true or nil; f:Refresh() end)
    local stackText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stackText:SetPoint("LEFT", stack, "RIGHT", 2, 0)
    stackText:SetText("Stack items")

    local coin = f:CreateTexture(nil, "OVERLAY")
    coin:SetSize(30, 30)
    coin:SetPoint("BOTTOMLEFT", 14, 14)
    coin:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    coin:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local goldLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    goldLabel:SetPoint("BOTTOMLEFT", coin, "TOPLEFT", 0, 4)
    goldLabel:SetText("Total gold")
    local goldText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    goldText:SetPoint("LEFT", coin, "RIGHT", 6, 0)
    goldText:SetWidth(LEFT - 50)
    goldText:SetJustifyH("LEFT")

    local search = CreateFrame("EditBox", nil, f, "SearchBoxTemplate") -- has "Search" placeholder + clear button
    search:SetSize(150, 20)
    search:SetPoint("TOPRIGHT", -20, -31)
    search:SetAutoFocus(false)
    search:HookScript("OnTextChanged", function() f:Refresh() end)
    f.search = search

    -- grid view (scrollable)
    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", LEFT, -62)
    scroll:SetPoint("BOTTOMRIGHT", -14, 12)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(COLS * (SLOT + GAP), 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, d)
        local v = math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 60))
        self:SetVerticalScroll(v)
    end)

    -- pools
    local charButtons, slotButtons, labels = {}, {}, {}

    local function CharButton(i)
        local b = charButtons[i]
        if not b then
            b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(LEFT - 22, 22)
            b:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 24) -- ponytail: no scrolling, fits ~20 characters
            b:SetScript("OnEnter", function(self)
                local c = AltBankDB.chars[self.key]
                if not c then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(ColoredName(self.key, c))
                GameTooltip:AddDoubleLine("Gold", Money(c.gold or 0), 1, 1, 1, 1, 1, 1)
                if PriceSourceName() then
                    GameTooltip:AddDoubleLine("Bags value", Money(ValueOf(c.bags)), 1, 1, 1, 1, 1, 1)
                    GameTooltip:AddDoubleLine("Bank value", Money(ValueOf(c.bank)), 1, 1, 1, 1, 1, 1)
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            charButtons[i] = b
        end
        return b
    end

    local function SlotButton(i)
        local b = slotButtons[i]
        if not b then
            b = CreateFrame("Button", nil, content)
            b:SetSize(SLOT, SLOT)
            b.border = b:CreateTexture(nil, "BACKGROUND")
            b.border:SetAllPoints()
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetPoint("TOPLEFT", 2, -2)
            b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            b.count:SetPoint("BOTTOMRIGHT", -2, 2)
            b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            b:SetScript("OnEnter", function(self)
                f.hovered = self
                if not self.link then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.link)
                if IsShiftKeyDown() then
                    local id = tonumber(self.link:match("item:(%d+)"))
                    local price = AHPrice(id)
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddDoubleLine("This stack", "x" .. self.stack, 0.4, 0.8, 1, 1, 1, 1)
                    if price then
                        GameTooltip:AddDoubleLine("Stack value", Money(price * self.stack), 0.4, 0.8, 1, 1, 1, 1)
                    end
                else
                    GameTooltip:AddLine("|cff888888Hold Shift for stack info|r")
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() f.hovered = nil; GameTooltip:Hide() end)
            b:SetScript("OnClick", function(self) if self.link then HandleModifiedItemClick(self.link) end end) -- shift-click links in chat
            slotButtons[i] = b
        end
        return b
    end

    local function Label(i)
        local l = labels[i]
        if not l then
            l = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            l:SetJustifyH("LEFT")
            labels[i] = l
        end
        return l
    end

    -- everything from every character merged: one slot per item with the total count
    local function AllChars()
        local c = { bags = {}, bank = {}, gold = TotalGold() }
        for _, ch in pairs(AltBankDB.chars) do
            for _, where in ipairs({ "bags", "bank" }) do
                for id, n in pairs(ch[where]) do c[where][id] = (c[where][id] or 0) + n end
            end
        end
        for _, where in ipairs({ "bags", "bank" }) do
            local slots = {}
            for id, n in pairs(c[where]) do slots[#slots + 1] = { AltBankDB.links[id] or ("item:" .. id), n } end
            table.sort(slots, function(a, b) return (a[1]:match("%[(.-)%]") or a[1]) < (b[1]:match("%[(.-)%]") or b[1]) end)
            c[where == "bags" and "bagLayout" or "bankLayout"] =
                { { name = where == "bags" and "All bags" or "All banks", size = #slots, slots = slots } }
        end
        return c
    end

    local function DrawGrid(c, filter)
        local layout = c[selectedTab == "bags" and "bagLayout" or "bankLayout"]
        local nb, nl, y = 0, 0, 0
        local function AddLabel(text)
            nl = nl + 1
            local l = Label(nl)
            l:ClearAllPoints()
            l:SetPoint("TOPLEFT", 0, -y)
            l:SetText(text)
            l:Show()
            y = y + 18
        end

        local value = PriceSourceName() and ("   Value: " .. Money(ValueOf(selectedTab == "bags" and c.bags or c.bank))) or ""
        if selectedChar == ALL then
            AddLabel("Gold on all characters: " .. Money(c.gold) .. value)
        elseif selectedTab == "bank" then
            AddLabel((c.bankSeen and ("|cff888888Last seen %s|r"):format(date("%Y-%m-%d %H:%M", c.bankSeen))
                or "|cff888888Not seen yet - open the bank on this character.|r") .. value)
        else
            AddLabel("Gold: " .. Money(c.gold or 0) .. value)
        end
        if not layout then
            if selectedTab == "bags" then AddLabel("|cff888888Log in on this character to record its bags.|r") end
            layout = {}
        end
        if AltBankDB.combine and #layout > 0 then -- merge all containers into one big grid
            local merged = { name = selectedTab == "bags" and "Inventory" or "Bank", size = 0, slots = {} }
            for _, cont in ipairs(layout) do
                for slot = 1, cont.size do merged.slots[merged.size + slot] = cont.slots[slot] end
                merged.size = merged.size + cont.size
            end
            layout = { merged }
        end
        if AltBankDB.stack then -- display-only: merge all stacks of the same item into one slot with the total
            local stacked = {}
            for i, cont in ipairs(layout) do
                local slots, index = {}, {}
                for slot = 1, cont.size do
                    local item = cont.slots[slot]
                    if item then
                        local j = index[item[1]]
                        if j then
                            slots[j][2] = slots[j][2] + item[2]
                        else
                            slots[#slots + 1] = { item[1], item[2] } -- copy: never touch saved data
                            index[item[1]] = #slots
                        end
                    end
                end
                stacked[i] = { name = cont.name, size = cont.size, slots = slots }
            end
            layout = stacked
        end
        if AltBankDB.sort then -- display-only sort: type, quality (high first), name, stack size
            local sorted = {}
            for i, cont in ipairs(layout) do
                local list = {}
                for slot = 1, cont.size do
                    local item = cont.slots[slot]
                    if item then
                        local id = tonumber(item[1]:match("item:(%d+)"))
                        local name, _, q = GetInfo(item[1])
                        list[#list + 1] = { item = item, class = select(6, GetInstant(id)) or 99, q = q or 0,
                            name = name or item[1]:match("%[(.-)%]") or "", link = item[1] }
                    end
                end
                table.sort(list, function(a, b)
                    if a.class ~= b.class then return a.class < b.class end
                    if a.q ~= b.q then return a.q > b.q end
                    if a.name ~= b.name then return a.name < b.name end
                    if a.item[2] ~= b.item[2] then return a.item[2] > b.item[2] end
                    return a.link < b.link
                end)
                local slots = {}
                for j, e in ipairs(list) do slots[j] = e.item end
                sorted[i] = { name = cont.name, size = cont.size, slots = slots }
            end
            layout = sorted
        end

        for _, cont in ipairs(layout) do
            AddLabel(cont.name)
            for slot = 1, cont.size do
                nb = nb + 1
                local b = SlotButton(nb)
                local col, row = (slot - 1) % COLS, math.floor((slot - 1) / COLS)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", col * (SLOT + GAP), -(y + row * (SLOT + GAP)))
                local item = cont.slots[slot]
                b.link = item and item[1]
                b.stack = item and item[2] or 0
                if item then
                    local id = tonumber(item[1]:match("item:(%d+)"))
                    b.icon:SetTexture(select(5, GetInstant(id)))
                    b.count:SetText(item[2] > 1 and item[2] or "")
                    local q = select(3, GetInfo(item[1]))
                    if q and q > 1 then local r, g, bl = QualityColor(q); b.border:SetColorTexture(r, g, bl, 1) else b.border:SetColorTexture(0.3, 0.3, 0.3, 1) end
                    local name = item[1]:match("%[(.-)%]") or ""
                    b:SetAlpha((filter == "" or name:lower():find(filter, 1, true)) and 1 or 0.2)
                else
                    b.icon:SetColorTexture(0.05, 0.05, 0.05, 0.9)
                    b.count:SetText("")
                    b.border:SetColorTexture(0.2, 0.2, 0.2, 1)
                    b:SetAlpha(filter == "" and 1 or 0.2)
                end
                b:Show()
            end
            y = y + math.ceil(cont.size / COLS) * (SLOT + GAP) + 8
        end

        for i = nb + 1, #slotButtons do slotButtons[i]:Hide() end
        for i = nl + 1, #labels do labels[i]:Hide() end
        content:SetHeight(math.max(y, 1))
    end

    function f:Refresh()
        local filter = search:GetText():lower()
        if selectedChar ~= ALL and not AltBankDB.chars[selectedChar or ""] then selectedChar = charKey end

        local keys = { ALL }
        local names = {}
        for key in pairs(AltBankDB.chars) do names[#names + 1] = key end
        table.sort(names)
        for _, key in ipairs(names) do keys[#keys + 1] = key end
        for i, key in ipairs(keys) do
            local b = CharButton(i)
            b.key = key
            if key == ALL then
                b:SetText("|cffffd100All characters|r")
            else
                b:SetText(ColoredName(key:match("^(.-) %- ") or key, AltBankDB.chars[key]))
            end
            b:SetScript("OnClick", function() selectedChar = key; f:Refresh() end)
            if key == selectedChar then b:LockHighlight() else b:UnlockHighlight() end
            b:Show()
        end
        for i = #keys + 1, #charButtons do charButtons[i]:Hide() end
        local g = math.floor(TotalGold() / 10000)
        goldText:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) -- whole gold; exact amount in the All characters view

        for _, t in ipairs(f.tabs) do
            if t.key == selectedTab then t:LockHighlight() else t:UnlockHighlight() end
        end
        f.TitleText:SetText("AltBank - " .. (selectedChar == ALL and "All characters" or selectedChar))
        DrawGrid(selectedChar == ALL and AllChars() or AltBankDB.chars[selectedChar], filter)
    end

    f:SetScript("OnShow", f.Refresh)
    f:RegisterEvent("MODIFIER_STATE_CHANGED")
    f:SetScript("OnEvent", function()
        if f.hovered and f.hovered:IsMouseOver() then f.hovered:GetScript("OnEnter")(f.hovered) end
    end)
    f:Hide()
    return f
end

-- Minimap button (goblin + coin), drag to move around the minimap
local function CreateMinimapButton()
    local b = CreateFrame("Button", "AltBankMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 6, -5)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Pack Hobgoblin (goblin bank) icon from game data if this client has it, else the classic gold coin icon
    local GetSpellTex = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
    local tex = GetSpellTex and GetSpellTex(69046)
    icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_Coin_01")
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local function Place()
        local a = math.rad(AltBankDB.minimapAngle or 200)
        local r = Minimap:GetWidth() / 2 + 5
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            AltBankDB.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            Place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function() SlashCmdList.ALTBANK("") end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("AltBank")
        GameTooltip:AddDoubleLine("Gold on all characters", Money(TotalGold()), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddLine("|cff888888Click to open, drag to move|r")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Place()
    b:SetShown(not AltBankDB.hideMinimap)
end

-- Events
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        AltBankDB = AltBankDB or {}
        AltBankDB.chars = AltBankDB.chars or {}
        AltBankDB.links = AltBankDB.links or {}
        charKey = UnitName("player") .. " - " .. GetRealmName()
        local c = AltBankDB.chars[charKey] or { bags = {}, bank = {} }
        c.class = select(2, UnitClass("player"))
        AltBankDB.chars[charKey] = c
        selectedChar = charKey
        c.gold = GetMoney()
        CreateWindow()
        CreateMinimapButton()
        QueueScan()
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        QueueScan()
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
    elseif charKey then
        QueueScan()
    end
end)
for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED", "PLAYER_MONEY" }) do
    pcall(ev.RegisterEvent, ev, e) -- some events don't exist on every client
end

-- Slash commands
SLASH_ALTBANK1, SLASH_ALTBANK2 = "/altbank", "/ab"
SlashCmdList.ALTBANK = function(msg)
    msg = strtrim(msg or "")
    if msg == "minimap" then
        AltBankDB.hideMinimap = not AltBankDB.hideMinimap or nil
        AltBankMinimapButton:SetShown(not AltBankDB.hideMinimap)
        return
    end
    local del = msg:match("^delete%s+(.+)$")
    if del then
        if AltBankDB.chars[del] then
            AltBankDB.chars[del] = nil
            print("AltBank: deleted " .. del)
        else
            print("AltBank: no character named '" .. del .. "'. Use 'Name - Realm', e.g. /ab delete Bob - Stormrage")
        end
        return
    end
    if msg == "" and AltBankFrame:IsShown() then AltBankFrame:Hide() return end
    if msg ~= "" then selectedChar = ALL end
    AltBankFrame.search:SetText(msg)
    AltBankFrame:Show()
    AltBankFrame:Refresh()
end
