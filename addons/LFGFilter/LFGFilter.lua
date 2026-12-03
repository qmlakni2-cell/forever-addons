-- LFG Filter: adds Role and Class filters to the Group Finder's Browse tab.
-- Pick a dungeon and search as normal; rows that don't match the ticked
-- roles/classes are removed from Blizzard's own result list.
-- Optional: show each listing's zone (the leader's location) on its row.

local ADDON = ...
local P = "|cffffd200LFG Filter|r "
local ROLES   = { { "TANK", "Tank" }, { "HEALER", "Healer" }, { "DAMAGER", "DPS" } }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local MAX_LEVEL = 60
-- Sent when you invite someone while "Whisper dungeon on invite" is ticked and you have a listing up.
local WHISPER_TEXT = "Hi! Invited you for %s."

local db = { roles = {}, classes = {}, opts = {} }
local installed, panel, zoneCheck

---------------------------------------------------------------- filtering

local function anySet(t) return next(t) ~= nil end

-- In instances/PvP (e.g. Alterac Valley) the client hands out "secret" values
-- that can't be compared or used as numbers. Treat them as unknown.
local function plain(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

-- Modern clients return a table from GetSearchResultPlayerInfo;
-- Classic-style clients return values from GetSearchResultMemberInfo.
local function memberInfo(id, i, numMembers)
    local role, class, level, soloT, soloH, soloD
    if C_LFGList.GetSearchResultPlayerInfo then
        local p = C_LFGList.GetSearchResultPlayerInfo(id, i) or {}
        role, class, level = p.assignedRole, p.classFilename, p.level
        if p.lfgRoles then soloT, soloH, soloD = p.lfgRoles.tank, p.lfgRoles.healer, p.lfgRoles.dps end
    else
        local _
        role, class, _, _, _, level, _, soloT, soloH, soloD = C_LFGList.GetSearchResultMemberInfo(id, i)
    end
    role, class, level = plain(role), plain(class), plain(level)
    soloT, soloH, soloD = plain(soloT), plain(soloH), plain(soloD)
    local roles = {}
    if numMembers == 1 and (soloT or soloH or soloD) then
        roles.TANK, roles.HEALER, roles.DAMAGER = soloT, soloH, soloD
    elseif role then
        roles[role] = true
    end
    return roles, class, type(level) == "number" and level or nil
end

local function memberMatches(roles, class)
    if anySet(db.classes) and not (class and db.classes[class]) then return false end
    if not anySet(db.roles) then return true end
    for r in pairs(db.roles) do
        if roles[r] then return true end
    end
    return false
end

local function filtersActive()
    return anySet(db.roles) or anySet(db.classes) or db.opts.max60
end

-- A listing stays if at least one member matches the class AND role filters,
-- and (with "Level 60 only") every member whose level is known is MAX_LEVEL.
local function resultMatches(id)
    local info = C_LFGList.GetSearchResultInfo(id)
    local n = plain(info and info.numMembers)
    if type(n) ~= "number" then return true end -- data locked right now: leave the row alone
    local match = false
    for i = 1, n do
        local roles, class, level = memberInfo(id, i, n)
        if db.opts.max60 and level and level < MAX_LEVEL then return false end
        if memberMatches(roles, class) then match = true end
    end
    return match
end

local debug, filtering = false, false

local function rowResultID(node)
    local data = node.GetData and node:GetData() or node
    if type(data) == "number" then return data end
    if type(data) == "table" then return data.resultID or data.searchResultID or data.id end
end

local function DoFilter()
    local provider = LFGBrowseFrameScrollBox and LFGBrowseFrameScrollBox:GetDataProvider()
    if debug then print(P .. "filter ran; provider=" .. tostring(provider ~= nil)) end
    if not provider or not filtersActive() then return end
    local drop, nodes, ids, sample = {}, 0, 0, nil
    -- Forever uses a tree data provider; its ForEach requires excludeCollapsed.
    provider:ForEach(function(node)
        nodes = nodes + 1
        local id = plain(rowResultID(node))
        if id then
            ids = ids + 1
            if not resultMatches(id) then drop[#drop + 1] = node end
        elseif not sample then
            local data = node.GetData and node:GetData() or node
            if type(data) == "table" then
                local keys = {}
                for k, v in pairs(data) do keys[#keys + 1] = tostring(k) .. "=" .. type(v) end
                sample = table.concat(keys, " ")
            else
                sample = type(data)
            end
        end
    end, false)
    -- ponytail: empty section headers stay; remove them too if it looks odd
    for _, node in ipairs(drop) do provider:Remove(node) end
    if debug then
        print(P .. string.format("rows=%d with resultID=%d removed=%d", nodes, ids, #drop))
        if sample then print(P .. "row without resultID has: " .. sample) end
    end
end

-- Guard against re-entry (removing rows can trigger the hooks again), and
-- always release the guard + report errors, so one failure can't silence the filter.
local function FilterBrowseList()
    if filtering then return end
    filtering = true
    local ok, err = pcall(DoFilter)
    filtering = false
    if not ok then print(P .. "error: " .. tostring(err)) end
end

local function Reapply()
    if not (LFGBrowseFrame and LFGBrowseFrame:IsShown()) then
        if debug then print(P .. "open the Group Finder Browse tab, then tick a filter.") end
        return
    end
    LFGBrowseFrame:UpdateResultList()
    FilterBrowseList() -- in case UpdateResultList doesn't rebuild the list itself
end

---------------------------------------------------------------- player zones on result rows

-- WoW Forever sends the leader's zone with each listing (areaName) but the
-- row never shows it. For a solo listing that's the player's own zone.
local zoneText = setmetatable({}, { __mode = "k" })

local function ListingZone(id)
    if not (id and C_LFGList.GetSearchResultLeaderInfo) then return nil end
    local leader = plain(C_LFGList.GetSearchResultLeaderInfo(id))
    if type(leader) ~= "table" then return nil end
    local z = plain(leader.areaName)
    return type(z) == "string" and z ~= "" and z or nil
end

local function UpdateRowZone(row)
    local fs = zoneText[row]
    local zone = db.opts.zones and ListingZone(plain(row.resultID))
    if not zone then
        if fs then fs:Hide() end
        return
    end
    if not fs then
        fs = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmallLeft")
        fs:SetWordWrap(false)
        zoneText[row] = fs
    end
    -- on the playstyle line if the row has one, else after the name
    local after = row.PlaystyleLabel or row.Level or row.Name
    fs:ClearAllPoints()
    if after then fs:SetPoint("LEFT", after, "RIGHT", 8, 0) else fs:SetPoint("BOTTOMRIGHT", -8, 4) end
    fs:SetText("|cff9fd0ff" .. zone .. "|r")
    fs:Show()
end

local function SafeRowZone(row)
    local ok, err = pcall(UpdateRowZone, row)
    if not ok and debug then print(P .. "zone error: " .. tostring(err)) end
end

local function PaintZones()
    local sb = LFGBrowseFrameScrollBox
    if sb and sb.ForEachFrame then sb:ForEachFrame(function(row) if row.resultID then SafeRowZone(row) end end) end
end

---------------------------------------------------------------- filter panel (docked to the Browse tab)

local function BuildPanel()
    panel = CreateFrame("Frame", "LFGFilterPanel", LFGBrowseFrame)
    panel:SetSize(190, 10)
    panel:SetPoint("TOPLEFT", LFGParentFrame or LFGBrowseFrame, "TOPRIGHT", 0, -20)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.08, 0.92)

    -- Title bar: always visible. The body (all checkboxes) folds away.
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -6)
    local function UpdateTitle()
        title:SetText(filtersActive() and "Filters |cff3fff3f(on)|r" or "Filters")
    end

    local body = CreateFrame("Frame", nil, panel)
    body:SetPoint("TOPLEFT")
    body:SetPoint("BOTTOMRIGHT")

    local checks, y = {}, -28
    local function Header(text)
        local fs = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("TOPLEFT", 10, y)
        fs:SetText(text)
        y = y - 18
    end
    local function Check(label, set, key)
        local cb = CreateFrame("CheckButton", nil, body, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        cb:SetPoint("TOPLEFT", 8, y)
        local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", cb, "RIGHT", 2, 1)
        fs:SetText(label)
        cb:SetChecked(db[set][key])
        cb.set, cb.key = set, key
        cb:SetScript("OnClick", function(self)
            db[set][key] = self:GetChecked() or nil
            UpdateTitle()
            Reapply()
            PaintZones()
        end)
        checks[#checks + 1] = cb
        y = y - 20
    end

    Header("Role")
    for _, r in ipairs(ROLES) do Check(r[2], "roles", r[1]) end
    y = y - 6
    Header("Class")
    for _, c in ipairs(CLASSES) do
        local col = RAID_CLASS_COLORS[c]
        local name = LOCALIZED_CLASS_NAMES_MALE[c] or c
        Check(col and string.format("|cff%02x%02x%02x%s|r", col.r * 255, col.g * 255, col.b * 255, name) or name, "classes", c)
    end
    y = y - 6
    Header("Options")
    Check("Level " .. MAX_LEVEL .. " only", "opts", "max60")
    Check("Whisper dungeon on invite", "opts", "whisper")
    Check("Show player zone", "opts", "zones")
    zoneCheck = checks[#checks]

    local clear = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    clear:SetSize(100, 20)
    clear:SetPoint("TOPLEFT", 10, y - 6)
    clear:SetText("Clear")
    clear:SetScript("OnClick", function()
        wipe(db.roles); wipe(db.classes); db.opts.max60 = nil -- whisper toggle is a setting, not a filter: keep it
        for _, cb in ipairs(checks) do cb:SetChecked(db[cb.set][cb.key]) end
        UpdateTitle()
        Reapply()
    end)
    local fullHeight = -y + 40

    local toggle = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    toggle:SetSize(22, 18)
    toggle:SetPoint("TOPRIGHT", -6, -4)
    local function ApplyCollapse()
        local c = db.opts.collapsed
        body:SetShown(not c)
        panel:SetHeight(c and 26 or fullHeight)
        toggle:SetText(c and "+" or "-")
    end
    toggle:SetScript("OnClick", function()
        db.opts.collapsed = not db.opts.collapsed or nil
        ApplyCollapse()
    end)

    UpdateTitle()
    ApplyCollapse()
end

local function Install()
    if installed or not (LFGBrowseFrame and LFGBrowseFrame.UpdateResultList and LFGBrowseFrameScrollBox) then return end
    installed = true
    -- Hook every place the list can be rebuilt; FilterBrowseList is idempotent.
    hooksecurefunc(LFGBrowseFrame, "UpdateResultList", FilterBrowseList)
    if LFGBrowseFrame.UpdateResults then hooksecurefunc(LFGBrowseFrame, "UpdateResults", FilterBrowseList) end
    hooksecurefunc(LFGBrowseFrameScrollBox, "SetDataProvider", FilterBrowseList)
    if LFGBrowseSearchEntry_Update then hooksecurefunc("LFGBrowseSearchEntry_Update", SafeRowZone) end
    BuildPanel()
    print(P .. "attached to the Group Finder Browse tab.")
    Reapply()
end

---------------------------------------------------------------- whisper dungeon on invite

-- Only fires when the toggle is on AND you have an active LFG listing.
local lastWhisper = {}
local function WhisperDungeon(name)
    name = plain(name)
    if not db.opts.whisper or type(name) ~= "string" or name == "" then return end
    if not (C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo()) then return end
    local entry = C_LFGList.GetActiveEntryInfo()
    local names = {}
    for _, aid in ipairs(entry and (entry.activityIDs or { entry.activityID }) or {}) do
        local a = C_LFGList.GetActivityInfoTable(aid)
        if a and a.fullName then names[#names + 1] = a.fullName end
    end
    if #names == 0 then return end
    -- one invite can pass through several of the hooked functions: whisper once
    local now = GetTime()
    if lastWhisper[name] and now - lastWhisper[name] < 5 then return end
    lastWhisper[name] = now
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    send(WHISPER_TEXT:format(table.concat(names, ", ")), "WHISPER", nil, name)
end

local function SafeWhisper(name)
    local ok, err = pcall(WhisperDungeon, name)
    if not ok then print(P .. "whisper error: " .. tostring(err)) end
end

if InviteUnit then hooksecurefunc("InviteUnit", SafeWhisper) end
if C_PartyInfo then
    for _, fn in ipairs({ "InviteUnit", "ConfirmInviteUnit" }) do
        if C_PartyInfo[fn] then hooksecurefunc(C_PartyInfo, fn, SafeWhisper) end
    end
end

---------------------------------------------------------------- diagnostics: /lfgf

-- If the Browse tab isn't found, list LFG-ish frames so the right names can be wired in.
local function Diagnose()
    print(P .. "client interface " .. select(4, GetBuildInfo()) .. ", attached: " .. tostring(installed))
    print(P .. "LFGBrowseFrame=" .. tostring(LFGBrowseFrame ~= nil)
        .. " UpdateResultList=" .. tostring(LFGBrowseFrame and LFGBrowseFrame.UpdateResultList ~= nil)
        .. " ScrollBox=" .. tostring(LFGBrowseFrameScrollBox ~= nil))
    local names = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "table" and v.GetObjectType
            and (k:find("LFG") or k:find("GroupFinder")) and not k:find("[%._]") then
            names[#names + 1] = k
        end
    end
    table.sort(names)
    print(P .. "frames found: " .. (#names > 0 and table.concat(names, ", ", 1, math.min(#names, 30)) or "none"))
end

SLASH_LFGFILTER1 = "/lfgf"
SlashCmdList.LFGFILTER = function(msg)
    if msg == "debug" then
        debug = not debug
        print(P .. "debug " .. (debug and "on - tick a filter and watch chat" or "off"))
        if debug then Diagnose(); Reapply() end
    elseif msg == "zones" then
        db.opts.zones = not db.opts.zones or nil
        if zoneCheck then zoneCheck:SetChecked(db.opts.zones) end
        PaintZones()
        print(P .. "player zones " .. (db.opts.zones and "on" or "off"))
    elseif installed then
        panel:SetShown(not panel:IsShown())
    else
        Diagnose()
    end
end

---------------------------------------------------------------- events

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        LFGFilterDB = LFGFilterDB or {}
        LFGFilterDB.roles, LFGFilterDB.classes = LFGFilterDB.roles or {}, LFGFilterDB.classes or {}
        LFGFilterDB.opts = LFGFilterDB.opts or {}
        db = LFGFilterDB
    elseif event == "PLAYER_LOGIN" then
        print(P .. "loaded. Open the Group Finder Browse tab; type /lfgf if the filter box doesn't appear.")
    end
    Install() -- the Group Finder is load-on-demand, so retry as addons load
end)
