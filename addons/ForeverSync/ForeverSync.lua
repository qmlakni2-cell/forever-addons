-- WoW's Lua sandbox can't touch the network or disk. This UI only records your
-- choices in SavedVariables; Sync.bat (outside the game) reads them and downloads.
local f = CreateFrame("Frame", "ForeverSyncFrame", UIParent, "BasicFrameTemplateWithInset")
f:SetSize(380, 80); f:SetPoint("CENTER"); f:SetMovable(true); f:EnableMouse(true)
f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:Hide(); tinsert(UISpecialFrames, "ForeverSyncFrame")
f.TitleText:SetText("ForeverSync")

local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
hint:SetPoint("BOTTOMLEFT", 14, 12); hint:SetWidth(350); hint:SetJustifyH("LEFT")
hint:SetText("Tick what you want, /reload, then run Sync.bat and /reload again.")

local rows = {}
local function build()
  ForeverSyncDB = ForeverSyncDB or {}
  ForeverSyncDB.selected = ForeverSyncDB.selected or {}
  for i, a in ipairs(ForeverSyncManifest) do
    local cb = rows[i]
    if not cb then
      cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
      cb:SetPoint("TOPLEFT", 16, -30 - (i - 1) * 24)
      cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      cb.text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
      cb:SetScript("OnClick", function(self) ForeverSyncDB.selected[self.addon] = self:GetChecked() and true or nil end)
      cb:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.notes or "", 1, 1, 1, 1, true); GameTooltip:Show() end)
      cb:SetScript("OnLeave", GameTooltip_Hide)
      rows[i] = cb
    end
    cb.addon, cb.notes = a.name, a.notes
    cb:SetChecked(ForeverSyncDB.selected[a.name])
    cb.text:SetText(a.title .. " |cff888888v" .. a.version .. (a.installed and "  (installed)" or "") .. "|r")
  end
  f:SetHeight(80 + #ForeverSyncManifest * 24)
end

SLASH_FSYNC1 = "/fsync"
SlashCmdList.FSYNC = function() if f:IsShown() then f:Hide() else build(); f:Show() end end
