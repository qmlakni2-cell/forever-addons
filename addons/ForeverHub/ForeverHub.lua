-- ForeverHub: one window + minimap icon for all my addons.
-- Enable/disable uses the game's own addon switches (takes effect after /reload).
-- "Download" ticks are saved for Sync.bat, which runs outside the game (WoW can't download).
local A = C_AddOns or {}
local GetInfo = A.GetAddOnInfo or GetAddOnInfo
local GetMeta = A.GetAddOnMetadata or GetAddOnMetadata
local IsLoaded = A.IsAddOnLoaded or IsAddOnLoaded
local EnableFn = A.EnableAddOn or EnableAddOn
local DisableFn = A.DisableAddOn or DisableAddOn
local Save = A.SaveAddOns or SaveAddOns
-- This client keys per-character addon state by GUID (same as BigWigs/EllesmereUI).
-- Set both the all-characters and this-character state so neither overrides the other.
local function SetEnabled(n, on)
  local fn, me = on and EnableFn or DisableFn, UnitGUID("player")
  fn(n); fn(n, me)
  if Save then Save() end
end
local function IsEnabled(n)
  return (A.GetAddOnEnableState or GetAddOnEnableState)(n, UnitGUID("player")) > 0
end
local function Installed(n)
  local ok, _, _, _, _, reason = pcall(GetInfo, n)
  return ok and reason ~= "MISSING"
end

local db
local addons = {} -- { name, title, notes, version, reg }
local updates = {} -- name -> newer version seen on another player

-- "1.10.2" > "1.9" ; non-numeric parts count as 0
local function Newer(a, b)
  local x, y = {}, {}
  for n in tostring(a):gmatch("%d+") do x[#x + 1] = tonumber(n) end
  for n in tostring(b):gmatch("%d+") do y[#y + 1] = tonumber(n) end
  if #x == 0 then return false end
  for i = 1, math.max(#x, #y) do
    local p, q = x[i] or 0, y[i] or 0
    if p ~= q then return p > q end
  end
  return false
end
local function UpdateText(name)
  return updates[name] and ("|cff00ff00v" .. updates[name] .. " available|r") or ""
end

local function BuildList()
  wipe(addons)
  local byName, man = {}, {}
  for _, m in ipairs(ForeverHubManifest or {}) do man[m.name] = m end
  local function add(name, reg)
    if byName[name] or name == "ForeverHub" then return end
    local m = man[name] or {}
    local inst = Installed(name)
    local a = {
      name = name, reg = reg or {}, installed = inst,
      title = (inst and GetMeta(name, "Title")) or m.title or name,
      notes = (inst and GetMeta(name, "Notes")) or m.notes or "",
      version = (inst and GetMeta(name, "Version")) or m.version or "?",
    }
    byName[name] = a
    addons[#addons + 1] = a
  end
  for _, r in ipairs(ForeverHubRegistry) do add(r.name, r) end
  for _, m in ipairs(ForeverHubManifest or {}) do add(m.name) end
  table.sort(addons, function(x, y) return x.name < y.name end)
end

---------------------------------------------------------------- window

local f = CreateFrame("Frame", "ForeverHubFrame", UIParent, "BasicFrameTemplateWithInset")
f:SetSize(640, 440); f:SetPoint("CENTER"); f:SetFrameStrata("HIGH")
f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:Hide(); tinsert(UISpecialFrames, "ForeverHubFrame")
f.TitleText:SetText("|cff33ccffForever|r Hub")

local reload = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
reload:SetSize(140, 24); reload:SetPoint("BOTTOMRIGHT", -12, 10)
reload:SetText("Reload UI to apply"); reload:SetScript("OnClick", ReloadUI); reload:Hide()
local function CheckReload()
  local need = false
  for _, a in ipairs(addons) do
    if a.installed and IsEnabled(a.name) ~= (IsLoaded(a.name) and true or false) then need = true end
  end
  reload:SetShown(need)
end

local footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
footer:SetPoint("BOTTOMLEFT", 160, 16); footer:SetWidth(320); footer:SetJustifyH("LEFT")
footer:SetText("Download ticks are used by Sync.bat (outside the game).")
local function UpdateFooter()
  local n = 0
  for _ in pairs(updates) do n = n + 1 end
  footer:SetText(n > 0 and ("|cff00ff00" .. n .. " update(s) available - close the game, run Sync.bat.|r")
    or "Download ticks are used by Sync.bat (outside the game).")
end

-- A font string that re-reads its text whenever its page is refreshed.
local function LiveText(parent, font, fn)
  local t = parent:CreateFontString(nil, "OVERLAY", font)
  t.Refresh = function() t:SetText(fn()) end
  return t
end

local content = CreateFrame("Frame", nil, f)
content:SetPoint("TOPLEFT", 160, -32); content:SetPoint("BOTTOMRIGHT", -12, 40)

local function Check(parent, label, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0); cb.label:SetText(label)
  cb.Refresh = function() cb:SetChecked(get() and true or false) end
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); self.Refresh(); CheckReload() end)
  return cb
end

-- Label + text box. Saves on Enter or when you click away; Escape undoes.
local function Edit(parent, label, get, set, numeric)
  local fr = CreateFrame("Frame", nil, parent); fr:SetSize(460, 24)
  local t = fr:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  t:SetPoint("LEFT", 4, 0); t:SetWidth(180); t:SetJustifyH("LEFT"); t:SetText(label)
  local e = CreateFrame("EditBox", nil, fr, "InputBoxTemplate")
  e:SetSize(numeric and 50 or 250, 20); e:SetPoint("LEFT", 196, 0)
  e:SetAutoFocus(false); e:SetMaxLetters(255); e:SetNumeric(numeric and true or false)
  local function show() e:SetText(tostring(get() or "")); e:SetCursorPosition(0) end
  local function commit()
    local v = e:GetText()
    if numeric then v = tonumber(v) end
    if v ~= nil then set(v) end
    show()
  end
  e:SetScript("OnEnterPressed", function() e:ClearFocus() end) -- focus loss commits
  e:SetScript("OnEditFocusLost", commit)
  e:SetScript("OnEscapePressed", function() show(); e:ClearFocus() end)
  fr.Refresh = function() if not e:HasFocus() then show() end end
  return fr
end

local function Button(parent, label, run)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetText(label); b:SetSize(math.max(110, b:GetFontString():GetStringWidth() + 24), 22)
  b:SetScript("OnClick", run)
  return b
end

local function EnableCheck(parent, a, label)
  return Check(parent, label or "Enabled",
    function() return a.installed and IsEnabled(a.name) end,
    function(v)
      if not a.installed then return print("|cff33ccffForever|r: " .. a.title .. " isn't installed yet - tick Download and run Sync.bat.") end
      SetEnabled(a.name, v)
    end)
end
local function DownloadCheck(parent, a, label)
  return Check(parent, label or "Download / keep updated with Sync.bat",
    function() return db.selected[a.name] end,
    function(v) db.selected[a.name] = v or nil end)
end

local pages, current = {}, nil
local function Refresh(page)
  for _, w in ipairs(page.widgets) do if w.Refresh then w.Refresh() end end
end

local function OverviewPage()
  local p = CreateFrame("Frame", nil, content); p:SetAllPoints(); p.widgets = {}
  local h = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  h:SetPoint("TOPLEFT", 4, -4); h:SetText("All addons")
  local col1 = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  col1:SetPoint("TOPLEFT", 4, -30); col1:SetText("Enabled")
  local col2 = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  col2:SetPoint("TOPLEFT", 300, -30); col2:SetText("Download")
  for i, a in ipairs(addons) do
    local y = -44 - (i - 1) * 26
    local e = EnableCheck(p, a, a.title .. " |cff888888v" .. a.version .. (a.installed and "" or " (not installed)") .. "|r")
    e:SetPoint("TOPLEFT", 4, y)
    local d = DownloadCheck(p, a, "")
    d:SetPoint("TOPLEFT", 306, y)
    local u = LiveText(p, "GameFontNormalSmall", function() return UpdateText(a.name) end)
    u:SetPoint("LEFT", d, "RIGHT", 8, 0)
    p.widgets[#p.widgets + 1] = e; p.widgets[#p.widgets + 1] = d; p.widgets[#p.widgets + 1] = u
  end
  return p
end

local function AddonPage(a)
  local p = CreateFrame("Frame", nil, content); p:SetAllPoints(); p.widgets = {}
  local h = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  h:SetPoint("TOPLEFT", 4, -4); h:SetText(a.title .. " |cff888888v" .. a.version .. "|r")
  local n = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  n:SetPoint("TOPLEFT", 4, -28); n:SetWidth(450); n:SetJustifyH("LEFT"); n:SetText(a.notes)
  local y = -32 - n:GetStringHeight() - 10
  local e = EnableCheck(p, a); e:SetPoint("TOPLEFT", 4, y)
  local d = DownloadCheck(p, a); d:SetPoint("TOPLEFT", 4, y - 26)
  local u = LiveText(p, "GameFontNormal", function() return UpdateText(a.name) end)
  u:SetPoint("LEFT", h, "RIGHT", 10, 0)
  p.widgets = { e, d, u }
  y = y - 64
  if not IsLoaded(a.name) then
    local t = p:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    t:SetPoint("TOPLEFT", 8, y); t:SetWidth(450); t:SetJustifyH("LEFT")
    t:SetText(a.installed and "Not loaded. Enable it and reload to open its window and options."
      or "Not installed. Tick Download, then run Sync.bat and reload.")
    return p
  end
  if a.reg.open then
    local b = Button(p, a.reg.openLabel or ("Open " .. a.title), a.reg.open)
    b:SetPoint("TOPLEFT", 8, y); y = y - 34
  end
  local oh = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  oh:SetPoint("TOPLEFT", 4, y); oh:SetText("Options"); y = y - 20
  local bx = 8
  for _, o in ipairs(a.reg.options or {}) do
    if o[1] == "check" then
      local c = Check(p, o[2], o[3], o[4]); c:SetPoint("TOPLEFT", 4, y); y = y - 26
      p.widgets[#p.widgets + 1] = c
    elseif o[1] == "edit" or o[1] == "number" then
      local e = Edit(p, o[2], o[3], o[4], o[1] == "number"); e:SetPoint("TOPLEFT", 4, y); y = y - 28
      p.widgets[#p.widgets + 1] = e
    end
  end
  for _, o in ipairs(a.reg.options or {}) do
    if o[1] == "button" or o[1] == "macro" then
      local b
      if o[1] == "macro" then -- secure: needed for protected actions like world markers
        b = CreateFrame("Button", nil, p, "SecureActionButtonTemplate,UIPanelButtonTemplate")
        b:SetText(o[2]); b:SetSize(math.max(110, b:GetFontString():GetStringWidth() + 24), 22)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "macro"); b:SetAttribute("macrotext", o[3])
      else
        b = Button(p, o[2], function() o[3](); C_Timer.After(0.1, function() Refresh(p) end) end)
      end
      if bx + b:GetWidth() > 460 then bx, y = 8, y - 28 end
      b:SetPoint("TOPLEFT", bx, y - 4); bx = bx + b:GetWidth() + 6
    end
  end
  return p
end

local nav = {}
local function Show(key)
  for k, p in pairs(pages) do p:Hide() end
  pages[key]:Show(); Refresh(pages[key]); current = key
  for k, b in pairs(nav) do if k == key then b:LockHighlight() else b:UnlockHighlight() end end
  CheckReload()
end

local function Build()
  BuildList()
  pages.overview = OverviewPage()
  local function navButton(key, label, i)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(140, 24); b:SetPoint("TOPLEFT", 12, -32 - (i - 1) * 28)
    b:SetText(label); b:SetScript("OnClick", function() Show(key) end)
    nav[key] = b
  end
  navButton("overview", "All addons", 1)
  for i, a in ipairs(addons) do
    pages[a.name] = AddonPage(a)
    navButton(a.name, a.title, i + 1)
  end
  for _, p in pairs(pages) do p:Hide() end
end

local function Toggle()
  if f:IsShown() then return f:Hide() end
  f:Show(); Show(current or "overview")
end

---------------------------------------------------------------- minimap icon

local function MinimapButton()
  local b = CreateFrame("Button", "ForeverHubMinimapButton", Minimap)
  b:SetSize(31, 31); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(8)
  b:RegisterForClicks("AnyUp"); b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20); bg:SetPoint("TOPLEFT", 7, -5); bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(20, 20); icon:SetPoint("TOPLEFT", 6, -5); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53); border:SetPoint("TOPLEFT"); border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  local function Place()
    local a, r = math.rad(db.minimapAngle or 225), Minimap:GetWidth() / 2 + 5
    b:ClearAllPoints(); b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
  end
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      db.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx)); Place()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnClick", Toggle)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine("|cff33ccffForever|r Hub")
    for name, v in pairs(updates) do GameTooltip:AddDoubleLine(name, "v" .. v .. " available", 1, 1, 1, 0, 1, 0) end
    if next(updates) then GameTooltip:AddLine("Close the game and run Sync.bat to update.", 0, 1, 0) end
    GameTooltip:AddLine("|cff888888Click to open, drag to move|r"); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  Place(); b:SetShown(not db.hideMinimap)
end

---------------------------------------------------------------- version check
-- WoW can't reach the internet, so hubs tell each other their versions over hidden
-- addon messages (guild / party / raid). Anyone newer than you -> "update available".
local PREFIX = "ForeverHub"
local lastSent, lastReply = {}, {}

local function MyVersions()
  local t = { ForeverHub = GetMeta("ForeverHub", "Version") }
  for _, a in ipairs(addons) do
    if a.installed and a.version ~= "?" then t[a.name] = a.version end
  end
  return t
end

local function Payload()
  local parts = {}
  for name, v in pairs(MyVersions()) do parts[#parts + 1] = name .. "=" .. v end
  return "V1;" .. table.concat(parts, ",")
end

local function Send(chatType, target)
  local key = target or chatType
  if lastSent[key] and GetTime() - lastSent[key] < 60 then return end
  lastSent[key] = GetTime()
  pcall(C_ChatInfo.SendAddonMessage, PREFIX, Payload(), chatType, target)
end

local function Broadcast()
  if IsInGuild() then Send("GUILD") end
  if IsInRaid() then Send("RAID") elseif IsInGroup() then Send("PARTY") end
end

local function OnVersions(msg, sender)
  local body = msg:match("^V1;(.*)$")
  if not body then return end
  local mine, behind = MyVersions(), false
  for name, v in body:gmatch("([%w_]+)=([^,]+)") do
    if mine[name] and Newer(v, mine[name]) and (not updates[name] or Newer(v, updates[name])) then
      updates[name] = v
      print("|cff33ccffForever|r: " .. name .. " v" .. v .. " is out (you have v" .. mine[name] .. "). Close the game and run Sync.bat.")
    elseif mine[name] and Newer(mine[name], v) then
      behind = true
    end
  end
  -- They're behind us on something: whisper our versions back so they find out too.
  if behind and (not lastReply[sender] or GetTime() - lastReply[sender] > 300) then
    lastReply[sender] = GetTime()
    Send("WHISPER", sender)
  end
  UpdateFooter()
  if f:IsShown() and current then Refresh(pages[current]) end
end

---------------------------------------------------------------- startup

local comm = CreateFrame("Frame")
comm:RegisterEvent("CHAT_MSG_ADDON")
comm:RegisterEvent("GROUP_ROSTER_UPDATE")
comm:SetScript("OnEvent", function(_, event, prefix, msg, _, sender)
  if not db then return end
  if event == "GROUP_ROSTER_UPDATE" then return Broadcast() end
  if prefix ~= PREFIX or not sender or Ambiguate(sender, "none") == UnitName("player") then return end
  OnVersions(msg, sender)
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  C_Timer.After(15, Broadcast) -- let the guild roster load first
  ForeverHubDB = ForeverHubDB or {}
  db = ForeverHubDB
  if not db.selected then -- first run: keep everything Sync.bat installed
    db.selected = {}
    for _, m in ipairs(ForeverHubManifest or {}) do db.selected[m.name] = true end
  end
  -- New addons in the repo start ticked for download. "seen" = addons the hub has shown you;
  -- the first time this runs, everything you already had or chose counts as seen.
  if not db.seen then
    db.seen = {}
    for name in pairs(db.selected) do db.seen[name] = true end
    for _, m in ipairs(ForeverHubManifest or {}) do if m.installed then db.seen[m.name] = true end end
  end
  for _, m in ipairs(ForeverHubManifest or {}) do
    if not db.seen[m.name] then db.seen[m.name] = true; db.selected[m.name] = true end
  end
  Build()
  MinimapButton()
end)

SLASH_FOREVERHUB1, SLASH_FOREVERHUB2 = "/forever", "/fh"
SlashCmdList.FOREVERHUB = function(msg)
  if msg == "minimap" then
    db.hideMinimap = not db.hideMinimap or nil
    ForeverHubMinimapButton:SetShown(not db.hideMinimap)
  else Toggle() end
end
