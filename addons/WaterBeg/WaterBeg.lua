-- WaterBeg: whisper a mage for water when you open trade with them and are low.
-- Settings (message, threshold, thanks, cooldown) are edited on its ForeverHub page.
local DEFAULTS = {
  enabled  = true,
  msg      = "Hey can I get some water please",
  thanks   = "Thanks for the water!", -- empty = don't thank
  min      = 20,                      -- beg when you have fewer conjured waters than this
  cooldown = 5,                       -- minutes before asking the same mage again
}

-- Every rank of mage water (item IDs, so it works on any client language).
local WATER_IDS = {
  [5350] = true, -- Conjured Water
  [2288] = true, -- Conjured Fresh Water
  [2136] = true, -- Conjured Purified Water
  [3772] = true, -- Conjured Spring Water
  [8077] = true, -- Conjured Mineral Water
  [8078] = true, -- Conjured Sparkling Water
  [8079] = true, -- Conjured Crystal Water
}

local send  = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
local count = (C_Item and C_Item.GetItemCount) or GetItemCount

local db
local asked = {} -- mage name -> GetTime() of the last whisper (this session)

local function waterCount()
  local n = 0
  for id in pairs(WATER_IDS) do n = n + (count(id) or 0) end
  return n
end

local function itemID(link) return link and tonumber(link:match("item:(%d+)")) end

-- On-screen toggle button (drag to move; position is remembered by the game)
local b = CreateFrame("Button", "WaterBegToggle", UIParent, "UIPanelButtonTemplate")
b:SetSize(110, 24)
b:SetPoint("CENTER", 0, 200)
b:SetMovable(true)
b:RegisterForDrag("LeftButton")
b:SetScript("OnDragStart", b.StartMoving)
b:SetScript("OnDragStop", b.StopMovingOrSizing)

local function refresh()
  b:SetText(db.enabled and "|cff00ff00Water: ON|r" or "|cffff0000Water: OFF|r")
end

b:SetScript("OnClick", function()
  db.enabled = not db.enabled
  refresh()
end)

local partner, gotWater

local function offeredWater()
  for i = 1, 6 do  -- slot 7 is "will not be traded"
    if WATER_IDS[itemID(GetTradeTargetItemLink(i))] then return true end
  end
end

-- true if we may whisper this mage now (not asked within the cooldown)
local function mayAsk(name, now)
  local last = asked[name]
  return not last or now - last >= (tonumber(db.cooldown) or 0) * 60
end

b:RegisterEvent("PLAYER_LOGIN")
b:RegisterEvent("TRADE_SHOW")
b:RegisterEvent("TRADE_ACCEPT_UPDATE")
b:RegisterEvent("UI_INFO_MESSAGE")
b:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "PLAYER_LOGIN" then
    WaterBegDB = WaterBegDB or {}
    db = WaterBegDB
    for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
    refresh()
    b:SetShown(not db.hideButton)
  elseif event == "TRADE_SHOW" then
    partner, gotWater = GetUnitName("NPC", true), false  -- "NPC" = your trade partner
    if db.enabled and partner and select(2, UnitClass("NPC")) == "MAGE"
        and waterCount() < (tonumber(db.min) or DEFAULTS.min) and mayAsk(partner, GetTime())
        and db.msg ~= "" then
      asked[partner] = GetTime()
      send(db.msg, "WHISPER", nil, partner)
    end
  elseif event == "TRADE_ACCEPT_UPDATE" then
    gotWater = offeredWater()
  elseif (a1 == ERR_TRADE_COMPLETE or a2 == ERR_TRADE_COMPLETE) and gotWater and db.enabled then
    if db.thanks ~= "" then send(db.thanks, "WHISPER", nil, partner) end
    gotWater = false
  end
end)

SLASH_WATERBEG1 = "/water"
SlashCmdList.WATERBEG = function(msg)
  if msg == "button" then  -- show/hide the on-screen button (ForeverHub has the same switch)
    db.hideButton = not db.hideButton or nil
    b:SetShown(not db.hideButton)
  else
    b:Click()
  end
end
