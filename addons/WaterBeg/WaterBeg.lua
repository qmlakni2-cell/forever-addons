local MSG   = "Hey can I get some water please"
local WATER = "Conjured Crystal Water"
local MIN   = 20

local send  = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
local count = (C_Item and C_Item.GetItemCount) or GetItemCount

-- On-screen toggle button (drag to move; position is remembered by the game)
local b = CreateFrame("Button", "WaterBegToggle", UIParent, "UIPanelButtonTemplate")
b:SetSize(110, 24)
b:SetPoint("CENTER", 0, 200)
b:SetMovable(true)
b:RegisterForDrag("LeftButton")
b:SetScript("OnDragStart", b.StartMoving)
b:SetScript("OnDragStop", b.StopMovingOrSizing)

local function refresh()
  b:SetText(WaterBegDB.enabled and "|cff00ff00Water: ON|r" or "|cffff0000Water: OFF|r")
end

b:SetScript("OnClick", function()
  WaterBegDB.enabled = not WaterBegDB.enabled
  refresh()
end)

local THANKS = "Thanks for the water!"
local partner, gotWater

local function offeredWater()
  for i = 1, 6 do  -- slot 7 is "will not be traded"
    if GetTradeTargetItemInfo(i) == WATER then return true end
  end
end

b:RegisterEvent("PLAYER_LOGIN")
b:RegisterEvent("TRADE_SHOW")
b:RegisterEvent("TRADE_ACCEPT_UPDATE")
b:RegisterEvent("UI_INFO_MESSAGE")
b:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "PLAYER_LOGIN" then
    WaterBegDB = WaterBegDB or { enabled = true }
    refresh()
    b:SetShown(not WaterBegDB.hideButton)
  elseif event == "TRADE_SHOW" then
    partner, gotWater = GetUnitName("NPC", true), false  -- "NPC" = your trade partner
    if WaterBegDB.enabled and select(2, UnitClass("NPC")) == "MAGE" and count(WATER) < MIN then
      send(MSG, "WHISPER", nil, partner)
    end
  elseif event == "TRADE_ACCEPT_UPDATE" then
    gotWater = offeredWater()
  elseif (a1 == ERR_TRADE_COMPLETE or a2 == ERR_TRADE_COMPLETE) and gotWater and WaterBegDB.enabled then
    send(THANKS, "WHISPER", nil, partner)
    gotWater = false
  end
end)

SLASH_WATERBEG1 = "/water"
SlashCmdList.WATERBEG = function(msg)
  if msg == "button" then  -- show/hide the on-screen button (ForeverHub has the same switch)
    WaterBegDB.hideButton = not WaterBegDB.hideButton or nil
    b:SetShown(not WaterBegDB.hideButton)
  else
    b:Click()
  end
end
