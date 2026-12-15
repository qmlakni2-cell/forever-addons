local addonName, ns = ...

local Send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
local Invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit

local DEFAULTS = {
  enabled = true,
  ad = "{link} LF customers! I can do: {recipes}. Your mats - /w me!",
  whisper = "Hi! I can do {enchant}. Sent you an invite - bring the mats!",
  channels = { "General", "Trade", "LookingForGroup" },
  recipes = {
    { name = "Crusader", keys = { "crusader" } },
    { name = "Fiery Weapon", keys = { "fiery" } },
    { name = "Lifestealing", keys = { "lifesteal" } },
    { name = "Icy Chill", keys = { "icy chill" } },
    { name = "Agility", keys = { "agility", "+agi", " agi" } },
    { name = "Minor Speed", keys = { "run speed", "minor speed", "boots speed" } },
    { name = "Stats Chest", keys = { "stats chest", "greater stats", "major stats" } },
    { name = "Healing Power", keys = { "healing power", "healing weapon" } },
    { name = "Spell Power", keys = { "spell power", "spellpower" } },
  },
}

local db
local P = "|cff9b59ffForeverEnchanter|r: "
local function say(...) print(P .. strjoin(" ", tostringall(...))) end

-- Advertising ---------------------------------------------------------------

-- Short ad name: your own, or the effect without " Weapon" ("Weapon - Fiery Weapon" -> "Fiery").
local function DefaultShort(name)
  return ((name:match(" %- (.+)$") or name):gsub(" Weapon$", ""))
end
local function Short(r) return r.short or DefaultShort(r.name) end

local function BuildAd()
  -- Group by slot like "WEAPON Fiery, Crusader / BRACER Spirit +9"; hand-added (no slot) go first.
  local groups, order = {}, {}
  for _, r in ipairs(db.recipes) do
    local slot = (r.name:match("^(.-) %- ") or ""):upper()
    if not groups[slot] then groups[slot] = {}; order[#order + 1] = slot end
    table.insert(groups[slot], Short(r))
  end
  table.sort(order, function(a, b) return a == "" and b ~= "" end)
  local parts = {}
  for _, slot in ipairs(order) do
    local list = table.concat(groups[slot], ", ")
    parts[#parts + 1] = slot ~= "" and (slot .. " " .. list) or list
  end
  local s = db.ad:gsub("{recipes}", function() return table.concat(parts, " / ") end)
  s = strtrim((s:gsub("{link}", function() return db.profLink or "" end)))
  return #s > 255 and (s:sub(1, 252) .. "...") or s, #s
end

-- Your profession link, grabbed whenever you open Enchanting.
local function CaptureLink()
  local T = C_TradeSkillUI
  if not (T and T.GetTradeSkillListLink) then
    if not ns.warned then ns.warned = true; say("This client has no profession-link API, so {link} stays empty.") end
    return
  end
  if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild()) then return end
  local ok, link = pcall(T.GetTradeSkillListLink)
  if not ok then link = nil end
  if link and link:lower():find("enchant", 1, true) then ns.linkFresh = true end
  if link and link:lower():find("enchant", 1, true) and link ~= db.profLink then
    db.profLink = link
    say("Grabbed your Enchanting link for the ad:", link)
  end
end

-- Finds a joined channel by number or by the start of its name ("trade" -> "Trade - City").
local function ChannelId(want)
  local n = tonumber(want)
  if n then return n end
  want = want:lower()
  for i = 1, 20 do
    local id, name = GetChannelName(i) -- full names like "General - Stormwind City"
    if id and id > 0 and name and name:lower():find(want, 1, true) == 1 then return id end
  end
  local list = { GetChannelList() } -- id, name, disabled, ...
  for i = 1, #list, 3 do
    if type(list[i + 1]) == "string" and list[i + 1]:lower():find(want, 1, true) == 1 then return list[i] end
  end
end

-- Sends the ad to one channel (name/number, or say/yell/guild). Returns true if sent.
local function PostTo(name, ad)
  local special = ({ say = "SAY", yell = "YELL", guild = "GUILD" })[name:lower()]
  if special then
    Send(ad, special) -- no channel argument for say/yell/guild
    return true
  end
  local id = ChannelId(name)
  if id then
    Send(ad, "CHANNEL", nil, id)
    return true
  end
end

-- A saved link from an earlier session can do nothing when clicked until you've
-- opened Enchanting this session, so open it (and close it again) once before
-- the first post. Runs inside the Post click, which OpenTradeSkill needs.
-- ponytail: theory from "nothing happens on click"; drop it if links still die.
local ENCHANTING = 333
local function FreshenLink()
  local T = C_TradeSkillUI
  if ns.linkFresh or not db.profLink or not (T and T.OpenTradeSkill) then return end
  local wasOpen = ProfessionsFrame and ProfessionsFrame:IsShown()
  if not pcall(T.OpenTradeSkill, ENCHANTING) then return end
  CaptureLink()
  if not wasOpen and T.CloseTradeSkill then pcall(T.CloseTradeSkill) end
end

-- Posts in every channel on your list with one click (Blizzard requires a real click/keypress).
function ns.PostAd()
  FreshenLink()
  local ad, posted, missing = BuildAd(), {}, {}
  for _, name in ipairs(db.channels) do
    table.insert(PostTo(name, ad) and posted or missing, name)
  end
  if #posted > 0 then say("Posted in:", table.concat(posted, ", ")) end
  if #missing > 0 then say("Not joined, skipped:", table.concat(missing, ", ")) end
end

function ns.PostOne(name)
  FreshenLink()
  say(PostTo(name, (BuildAd())) and ("Posted in " .. name) or ("You're not in " .. name))
end

-- Shows the ad only to you, so you can click the link and check it before posting.
function ns.Preview()
  if not db.profLink then say("No Enchanting link yet - open your Enchanting window once.") end
  say("Preview:", (BuildAd()))
end

local btn = CreateFrame("Button", "ForeverEnchanterAdButton", UIParent, "UIPanelButtonTemplate")
btn:SetSize(120, 24)
btn:SetText("Post Ench Ad")
btn:SetMovable(true)
btn:RegisterForDrag("LeftButton")
btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
btn:SetScript("OnClick", function(_, mouse)
  if mouse == "RightButton" then ns.ToggleUI() else ns.PostAd() end
end)
-- Side buttons: post once in a single channel.
local prev = btn
for _, ch in ipairs({ "General", "Trade", "Yell", "Say" }) do
  local b = CreateFrame("Button", nil, btn, "UIPanelButtonTemplate")
  b:SetSize(64, 24)
  b:SetPoint("LEFT", prev, "RIGHT", 2, 0)
  b:SetText(ch)
  b:SetScript("OnClick", function() ns.PostOne(ch) end)
  prev = b
end

-- Star: star icon on you + yellow star world marker.
-- The game only places world markers at the mouse cursor (not "at your feet"), so for an
-- instant drop, bind a key to /click ForeverEnchanterStarButton and point the mouse at your feet.
local star = CreateFrame("Button", "ForeverEnchanterStarButton", btn, "SecureActionButtonTemplate,UIPanelButtonTemplate")
star:SetSize(50, 24)
star:SetPoint("LEFT", prev, "RIGHT", 2, 0)
star:SetText("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14|t Star")
star:RegisterForClicks("AnyUp", "AnyDown")
star:SetAttribute("type", "macro")
-- "!1" = add the star, never toggle it off; 5 = yellow star world marker
star:SetAttribute("macrotext", "/tm [@player] !1\n/wm [@cursor] 5")
star:HookScript("OnClick", function(_, _, down)
  if not down and not IsInGroup() then say("World markers only work in a group.") end
end)

btn:SetScript("OnDragStart", btn.StartMoving)
btn:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, rel, x, y = self:GetPoint()
  db.pos = { point, rel, x, y }
end)

-- Detecting requests ----------------------------------------------------------

-- The whisper, with {enchant} filled in ("your enchant" when no enchant was named).
local function Whisper(recipe)
  return (db.whisper:gsub("{enchant}", function() return recipe == ns.ANY and "your enchant" or recipe end))
end

StaticPopupDialogs["FOREVER_ENCHANTER_REQ"] = {
  text = "|cffffd200%s|r is looking for |cff00ff00%s|r",
  button1 = "Invite",
  button2 = "Whisper",
  button3 = "Ignore",
  timeout = 30,
  hideOnEscape = true,
  whileDead = true,
  OnAccept = function(_, d)
    Invite(d.sender)
    Send(Whisper(d.recipe), "WHISPER", nil, d.sender)
  end,
  OnCancel = function(_, d, reason)
    if reason == "clicked" then
      Send(Whisper(d.recipe), "WHISPER", nil, d.sender)
    end
  end,
}

-- Only ticked enchants you actually know (the scan only records learned enchants).
local function KnownRecipes()
  local known, list = {}, {}
  for _, r in ipairs(db.scan or {}) do known[r.name:lower()] = true end
  for _, r in ipairs(db.recipes) do
    if known[r.name:lower()] then list[#list + 1] = r end
  end
  return list
end

local seen = {}
local function OnChat(msg, sender)
  if not db.enabled then return end
  -- Midnight can hide chat contents from addons (e.g. in instances); skip those.
  if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
  local short = Ambiguate(sender, "short")
  if short == UnitName("player") then return end
  -- Blocked: no popup, whisper, invite or chat line for anything mentioning Fiery.
  if db.blockFiery and msg:lower():find("fiery", 1, true) then return end
  local recipe = ns.Match(msg, KnownRecipes())
  if not recipe then return end
  local now = GetTime()
  if seen[sender] and now - seen[sender] < 120 then return end
  seen[sender] = now
  local city = ns.OtherCity(msg, GetRealZoneText and GetRealZoneText() or GetZoneText())
  if city then
    say("|cff808080skipped|r |Hplayer:" .. sender .. "|h[" .. short .. "]|h |cff808080- wants it in " .. city .. ":|r " .. msg)
    return
  end
  PlaySound(SOUNDKIT.TELL_MESSAGE)
  say("|Hplayer:" .. sender .. "|h[" .. short .. "]|h wants " .. recipe .. ": " .. msg)
  -- ponytail: one popup at a time, newest request replaces the old one; queue if that bites.
  if db.autoInvite then
    Invite(sender)
    Send(Whisper(recipe), "WHISPER", nil, sender)
    say("Auto-invited", short, "for", recipe)
    return
  end
  StaticPopup_Show("FOREVER_ENCHANTER_REQ", short, recipe, { sender = sender, recipe = recipe })
end

-- Events ----------------------------------------------------------------------

local AddProfessionButton -- defined below; the event handler needs it before then

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("TRADE_SKILL_SHOW")
f:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_WHISPER" }) do
  f:RegisterEvent(e)
end
f:SetScript("OnEvent", function(_, event, a1, a2)
  if event:find("^TRADE_SKILL") then
    if db then CaptureLink() end
    AddProfessionButton()
    return
  elseif event ~= "ADDON_LOADED" then
    if db then OnChat(a1, a2) end
    return
  end
  if a1 ~= addonName then return end
  ForeverEnchanterDB = ForeverEnchanterDB or {}
  db = ForeverEnchanterDB
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then db[k] = type(v) == "table" and CopyTable(v) or v end
  end
  if not db.linkAdded then -- one-time: put the link in ads saved before this version
    if not db.ad:find("{link}", 1, true) then db.ad = "{link} " .. db.ad end
    db.linkAdded = true
  end
  btn:ClearAllPoints()
  if db.pos then
    btn:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
  else
    btn:SetPoint("CENTER", 0, -200)
  end
  btn:SetShown(not db.hideButton)
  if not db.scan or #db.scan == 0 then
    say("Open Enchanting and click Scan (/fe) so I know which enchants you have - until then I only catch plain \"LF enchanter\".")
  end
end)

-- Recipe selection --------------------------------------------------------------

local function split(s)
  local t = {}
  for part in s:gmatch("[^,]+") do
    part = strtrim(part):lower()
    if part ~= "" then t[#t + 1] = part end
  end
  return t
end

local function Find(name)
  for i, r in ipairs(db.recipes) do
    if r.name:lower() == name:lower() then return i end
  end
end

local function SetSelected(name, on)
  local i = Find(name)
  if on and not i then
    local short, key = DefaultShort(name), DefaultShort(name):lower()
    for _, sr in ipairs(db.scan or {}) do
      if sr.name == name and sr.stat then short, key = sr.stat .. " +" .. sr.amount, sr.stat:lower() end
    end
    table.insert(db.recipes, { name = name, short = short, keys = { key } })
  elseif not on and i then
    table.remove(db.recipes, i)
  end
end

-- Scanning your known recipes -------------------------------------------------
-- "Valuable" = expensive mats (via Auctionator prices): high-end enchants people tip for.
-- ponytail: mats cost is a proxy for value; real demand would need counting chat requests.

local Refresh -- defined with the UI below

local function Price(itemID)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  return api and api.GetAuctionPriceByItemID(addonName, itemID)
end

local function Scan()
  if not (C_TradeSkillUI and C_TradeSkillUI.IsTradeSkillReady and C_TradeSkillUI.IsTradeSkillReady()) then
    return say("Open your Enchanting window first, then scan.")
  end
  local list = {}
  for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    -- Only real enchants ("Enchant Boots - ..."): skips rods, wands, oils, essences.
    if info and info.learned and info.name:find("^Enchant ") then
      local cost, missing, mats = 0, false, {}
      local s = C_TradeSkillUI.GetRecipeSchematic(id, false)
      for _, slot in ipairs(s and s.reagentSlotSchematics or {}) do
        local r = slot.required ~= false and slot.reagents and slot.reagents[1]
        if r and r.itemID then
          mats[#mats + 1] = { r.itemID, slot.quantityRequired or 1 }
          local p = Price(r.itemID)
          if p then cost = cost + p * (slot.quantityRequired or 1) else missing = true end
        end
      end
      -- "...increase Spirit by 9." -> stat "Spirit", amount "9" (used for the short ad name)
      local ok, desc = pcall(C_TradeSkillUI.GetRecipeDescription, id)
      local stat, amount = (ok and type(desc) == "string" and desc or ""):match("[Ii]ncrease ([%a ]-) by (%d+)")
      list[#list + 1] = {
        name = info.name:gsub("^Enchant ", ""), cost = cost, missing = missing, id = id, mats = mats,
        stat = stat and strtrim((stat:gsub("^your ", ""))), amount = amount,
      }
    end
  end
  table.sort(list, function(a, b) return a.cost > b.cost end)
  db.scan = list
  CaptureLink()
  say(#list .. " enchants found.")
  if not (Auctionator and Auctionator.API) then
    say("Auctionator not found - no prices. Install it and do a full AH scan to rank by value.")
  end
  Refresh()
end

local function SelectTop(n)
  if not db.scan or #db.scan == 0 then return say("Scan first (with Enchanting open).") end
  for i = 1, math.min(n, #db.scan) do SetSelected(db.scan[i].name, true) end
  Refresh()
end

-- Link a recipe + its mats to party/raid -------------------------------------------

local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function SendMats(mats, chat)
  local msgs, cur = {}, "Mats:"
  for _, m in ipairs(mats) do
    local _, link = GetInfo(m[1])
    local part = " " .. m[2] .. "x " .. (link or ("item:" .. m[1]))
    if #cur + #part + 1 > 255 then
      msgs[#msgs + 1] = cur
      cur = "Mats:" .. part -- continue in a new message
    else
      cur = cur .. (cur == "Mats:" and "" or ",") .. part
    end
  end
  msgs[#msgs + 1] = cur
  for _, msg in ipairs(msgs) do Send(msg, chat) end
end

local function LinkToGroup(it)
  local chat = IsInRaid() and "RAID" or IsInGroup() and "PARTY"
  if not chat then return say("You're not in a group.") end
  local T = C_TradeSkillUI
  local link = (T.GetRecipeLink and T.GetRecipeLink(it.id))
    or (C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(it.id)) or it.name
  Send(link, chat)
  local mats = it.mats or {}
  -- Items not cached yet have no link: ask the game to load them, send a moment later.
  local missing = false
  for _, m in ipairs(mats) do
    if not select(2, GetInfo(m[1])) then
      missing = true
      if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(m[1]) end
    end
  end
  if missing then
    C_Timer.After(1, function() SendMats(mats, chat) end)
  else
    SendMats(mats, chat)
  end
end

-- "Link to Party" button on the profession window: links whatever recipe is selected there.
local function MatsFor(id)
  local mats = {}
  local s = C_TradeSkillUI.GetRecipeSchematic(id, false)
  for _, slot in ipairs(s and s.reagentSlotSchematics or {}) do
    local r = slot.required ~= false and slot.reagents and slot.reagents[1]
    if r and r.itemID then mats[#mats + 1] = { r.itemID, slot.quantityRequired or 1 } end
  end
  return mats
end

local function SelectedRecipe()
  local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
  local ok, info = pcall(function() return form:GetRecipeInfo() end)
  return ok and info and info.recipeID and info
end

function AddProfessionButton()
  if ns.profButton or not ProfessionsFrame then return end
  local b = CreateFrame("Button", nil, ProfessionsFrame, "UIPanelButtonTemplate")
  b:SetSize(110, 22)
  b:SetPoint("TOPRIGHT", ProfessionsFrame, "TOPRIGHT", -60, -30)
  b:SetText("Link to Party")
  b:SetScript("OnClick", function()
    local info = SelectedRecipe()
    if not info then return say("Select a recipe first.") end
    LinkToGroup({ id = info.recipeID, name = info.name, mats = MatsFor(info.recipeID) })
  end)
  ns.profButton = b
end

-- Window -------------------------------------------------------------------------

local ui

local function BuildUI()
  ui = CreateFrame("Frame", "ForeverEnchanterFrame", UIParent, "BasicFrameTemplateWithInset")
  ui:SetSize(430, 570)
  ui:SetPoint("CENTER")
  ui:SetClampedToScreen(true)
  ui:SetMovable(true)
  ui:EnableMouse(true)
  ui:RegisterForDrag("LeftButton")
  ui:SetScript("OnDragStart", ui.StartMoving)
  ui:SetScript("OnDragStop", ui.StopMovingOrSizing)
  ui:SetScript("OnShow", function() Refresh() end)
  if ui.TitleText then ui.TitleText:SetText("Forever Enchanter") end
  tinsert(UISpecialFrames, "ForeverEnchanterFrame") -- Esc closes it

  local x = 12
  local function Button(text, w, onClick)
    local b = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", x, -30)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    x = x + w + 4
  end
  Button("Post Ad", 64, function() ns.PostAd() end)
  Button("Preview", 64, function() ns.Preview() end)
  Button("Scan Enchanting", 112, Scan)
  Button("Select Top 10", 98, function() SelectTop(10) end)
  Button("Clear", 58, function() wipe(db.recipes); Refresh() end)

  local function Field(label, y, key)
    local fs = ui:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", 14, y)
    fs:SetText(label)
    local e = CreateFrame("EditBox", nil, ui, "InputBoxTemplate")
    e:SetSize(330, 20)
    e:SetPoint("TOPLEFT", 84, y + 5)
    e:SetAutoFocus(false)
    local function save(self)
      local v = strtrim(self:GetText())
      if key == "channels" then
        db.channels = split(v)
      elseif v ~= "" then
        db[key] = v
      end
      Refresh()
    end
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end) -- focus lost saves
    e:SetScript("OnEditFocusLost", save)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    ui[key] = e
  end
  Field("Ad text", -64, "ad")
  Field("Whisper", -90, "whisper")
  Field("Channels", -116, "channels")

  local det = CreateFrame("CheckButton", nil, ui, "UICheckButtonTemplate")
  det:SetPoint("TOPLEFT", 10, -134)
  det:SetScript("OnClick", function(self) db.enabled = self:GetChecked() end)
  local dl = ui:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  dl:SetPoint("LEFT", det, "RIGHT", 2, 0)
  dl:SetText("Watch chat")
  ui.det = det

  local auto = CreateFrame("CheckButton", nil, ui, "UICheckButtonTemplate")
  auto:SetPoint("LEFT", dl, "RIGHT", 16, 0)
  auto:SetScript("OnClick", function(self) db.autoInvite = self:GetChecked() end)
  local al = ui:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  al:SetPoint("LEFT", auto, "RIGHT", 2, 0)
  al:SetText("Auto-invite")
  ui.auto = auto

  local fiery = CreateFrame("CheckButton", nil, ui, "UICheckButtonTemplate")
  fiery:SetPoint("TOPLEFT", 10, -158)
  fiery:SetScript("OnClick", function(self) db.blockFiery = self:GetChecked() end)
  local fl = ui:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fl:SetPoint("LEFT", fiery, "RIGHT", 2, 0)
  fl:SetText("Block Fiery (ignore all Fiery requests)")
  ui.fiery = fiery

  ui.len = ui:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ui.len:SetPoint("TOPRIGHT", -16, -142)

  local sl = ui:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  sl:SetPoint("TOPLEFT", 14, -194)
  sl:SetText("Search")
  ui.search = CreateFrame("EditBox", nil, ui, "SearchBoxTemplate")
  ui.search:SetSize(330, 20)
  ui.search:SetPoint("TOPLEFT", 84, -189)
  ui.search:SetAutoFocus(false)
  ui.search:HookScript("OnTextChanged", function() Refresh() end)

  local hdr = ui:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  hdr:SetPoint("TOPLEFT", 14, -218)
  hdr:SetText("Tick to advertise | short name in ad | mats cost | link to group")

  local sf = CreateFrame("ScrollFrame", nil, ui, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 10, -236)
  sf:SetPoint("BOTTOMRIGHT", -32, 12)
  ui.content = CreateFrame("Frame", nil, sf)
  ui.content:SetSize(380, 1)
  sf:SetScrollChild(ui.content)
  ui.rows = {}
end

local function Row(i)
  local row = ui.rows[i]
  if row then return row end
  row = CreateFrame("CheckButton", nil, ui.content, "UICheckButtonTemplate")
  row:SetSize(22, 22)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
  row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.label:SetPoint("LEFT", row, "RIGHT", 2, 0)
  row.label:SetWidth(150)
  row.label:SetJustifyH("LEFT")
  row.cost = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.cost:SetPoint("LEFT", row, "RIGHT", 256, 0)
  row.party = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  row.party:SetSize(44, 18)
  row.party:SetPoint("LEFT", row, "RIGHT", 312, 0)
  row.party:SetText("Party")
  row.party:SetScript("OnClick", function() LinkToGroup(row.item) end)
  -- Short name used in the ad (only for ticked enchants).
  row.short = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
  row.short:SetSize(90, 18)
  row.short:SetPoint("LEFT", row, "RIGHT", 160, 0)
  row.short:SetAutoFocus(false)
  row.short:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  row.short:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  row.short:SetScript("OnEditFocusLost", function(self)
    local r = db.recipes[Find(row.name) or 0]
    local v = strtrim(self:GetText())
    if r and v ~= "" and v ~= Short(r) then
      -- If the keyword was just the old short name, follow the rename.
      if #r.keys == 1 and r.keys[1] == Short(r):lower() then r.keys[1] = v:lower() end
      r.short = v
    end
    Refresh()
  end)
  row:SetScript("OnClick", function(self)
    SetSelected(self.name, self:GetChecked())
    Refresh()
  end)
  row:SetScript("OnEnter", function(self)
    local idx = Find(self.name)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.name)
    GameTooltip:AddLine(idx and ("Keywords: " .. table.concat(db.recipes[idx].keys, ", ")) or "Tick to advertise", 1, 1, 1)
    GameTooltip:AddLine("Change keywords: /fe add " .. self.name .. " = kw1, kw2", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  ui.rows[i] = row
  return row
end

function Refresh()
  if not (ui and ui:IsShown()) then return end
  if not ui.ad:HasFocus() then ui.ad:SetText(db.ad) end
  if not ui.whisper:HasFocus() then ui.whisper:SetText(db.whisper) end
  if not ui.channels:HasFocus() then ui.channels:SetText(table.concat(db.channels, ", ")) end
  ui.det:SetChecked(db.enabled)
  ui.auto:SetChecked(db.autoInvite)
  ui.fiery:SetChecked(db.blockFiery)
  local _, len = BuildAd()
  ui.len:SetText(("Link: %s  Ad: %s%d|r/255"):format(db.profLink and "|cff40ff40yes|r" or "|cffff4040open Enchanting|r",
    len > 255 and "|cffff4040" or "|cff40ff40", len))

  -- Scanned enchants first, then anything you added by hand.
  local items, listed = {}, {}
  for _, r in ipairs(db.scan or {}) do
    items[#items + 1] = r
    listed[r.name:lower()] = true
  end
  for _, r in ipairs(db.recipes) do
    if not listed[r.name:lower()] then items[#items + 1] = { name = r.name, unlearned = true } end
  end

  local q = strtrim(ui.search:GetText()):lower()
  local shown = {}
  for _, it in ipairs(items) do
    local idx = Find(it.name)
    local short = idx and Short(db.recipes[idx]) or ""
    if q == "" or it.name:lower():find(q, 1, true) or short:lower():find(q, 1, true) then
      shown[#shown + 1] = it
    end
  end
  items = shown

  for i, it in ipairs(items) do
    local row = Row(i)
    row.name = it.name
    row.label:SetText(it.unlearned and ("|cff888888" .. it.name .. " (not learned)|r") or it.name)
    row.item = it
    row.party:SetShown(it.id ~= nil) -- only scanned enchants know their mats
    row.cost:SetText((it.cost and it.cost > 0) and (("%dg"):format(math.floor(it.cost / 10000 + 0.5)) .. (it.missing and "+" or "")) or "")
    local idx = Find(it.name)
    row:SetChecked(idx ~= nil)
    row.short:SetShown(idx ~= nil)
    if idx and not row.short:HasFocus() then row.short:SetText(Short(db.recipes[idx])) end
    row:Show()
  end
  for i = #items + 1, #ui.rows do ui.rows[i]:Hide() end
  ui.content:SetHeight(math.max(1, #items * 22))
end

function ns.ToggleUI()
  if not ui then BuildUI() end
  ui:SetShown(not ui:IsShown())
end

-- Slash commands ----------------------------------------------------------------

local HELP = [[commands (/fe or /fench):
  /fe - open the window (or right-click the ad button)
  /fe post - post ad in all your channels (same as the button)
  /fe preview - show the ad only to you
  /fe ad <text> - set ad text, {link} = your Enchanting link, {recipes} = short names
  /fe whisper <text> - set reply text, {enchant} = what they asked for
  /fe channels General, Trade, 4, say - where to post (names, numbers, say/yell/guild)
  /fe add Crusader = crusader, crus - add/replace a recipe + its keywords
  /fe del Crusader - remove a recipe
  /fe scan - scan known enchants (Enchanting window open, Auctionator for prices)
  /fe list - show settings
  /fe on | off - toggle request detection
  /fe auto - toggle auto-invite (no popup, invite + whisper instantly)
  /fe fiery - toggle Block Fiery (ignore every request mentioning Fiery)
  /fe button - show/hide the ad button
  /fe test <message> - check if a message would trigger]]

SLASH_FOREVERENCHANTER1, SLASH_FOREVERENCHANTER2 = "/fe", "/fench"
SlashCmdList.FOREVERENCHANTER = function(input)
  local cmd, rest = input:match("^(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd == "" then
    return ns.ToggleUI()
  elseif cmd == "preview" then
    ns.Preview()
  elseif cmd == "post" then
    ns.PostAd()
  elseif cmd == "ad" and rest ~= "" then
    db.ad = rest
    say("Ad preview:", (BuildAd()))
  elseif cmd == "whisper" and rest ~= "" then
    db.whisper = rest
    say("Whisper set.")
  elseif cmd == "channels" and rest ~= "" then
    db.channels = split(rest)
    say("Channels:", table.concat(db.channels, ", "))
  elseif cmd == "add" then
    local name, keys = rest:match("^(.-)%s*=%s*(.+)$")
    if not name or name == "" then return say("Usage: /fe add Crusader = crusader, crus") end
    local i = Find(name)
    if i then table.remove(db.recipes, i) end
    table.insert(db.recipes, i or #db.recipes + 1, { name = name, keys = split(keys) })
    say("Set", name, "->", table.concat(split(keys), ", "))
  elseif cmd == "del" then
    local i = Find(rest)
    if i then table.remove(db.recipes, i) end
    say(i and "Removed" or "No recipe named", rest)
  elseif cmd == "scan" then
    Scan()
    if not (ui and ui:IsShown()) then ns.ToggleUI() end
  elseif cmd == "list" then
    say("Detection:", db.enabled and "ON" or "OFF", "| Channels:", table.concat(db.channels, ", "))
    for _, r in ipairs(db.recipes) do say("  " .. r.name .. " = " .. table.concat(r.keys, ", ")) end
    say("Ad:", (BuildAd()))
    say("Whisper:", db.whisper)
  elseif cmd == "auto" then
    db.autoInvite = not db.autoInvite
    say("Auto-invite", db.autoInvite and "ON" or "OFF")
  elseif cmd == "fiery" then
    db.blockFiery = not db.blockFiery
    say("Block Fiery", db.blockFiery and "ON - Fiery requests are ignored" or "OFF")
  elseif cmd == "on" or cmd == "off" then
    db.enabled = cmd == "on"
    say("Detection", cmd:upper())
  elseif cmd == "button" then
    db.hideButton = not db.hideButton
    btn:SetShown(not db.hideButton)
  elseif cmd == "test" and rest ~= "" then
    say("->", ns.Match(rest, KnownRecipes()) or "no match (only ticked enchants you've learned count)")
  else
    say(HELP)
  end
  Refresh()
end

-- For ForeverHub's page (same actions as the on-screen bar).
ForeverEnchanter = {
  PostAd = function() ns.PostAd() end,
  PostOne = function(ch) ns.PostOne(ch) end,
  ToggleUI = function() ns.ToggleUI() end,
}
