-- Hunter Track Assist (WoW: Forever, interface 16001)
-- 1) In a raid, targeting a boss whose creature type you aren't tracking -> clickable icon that switches tracking.
-- 2) If you know Trueshot Aura and it's not up while in a raid -> clickable icon that casts it.

if select(2, UnitClass("player")) ~= "HUNTER" then return end

-- ponytail: matches enUS/enGB creature type names; add your locale's strings here if you play another client language.
local TRACK_FOR_TYPE = {
    Beast = 1494, Humanoid = 19883, Undead = 19884, Elemental = 19880,
    Demon = 19878, Giant = 19882, Dragonkin = 19879,
}
local TRUESHOT_IDS = { 19506, 20905, 20906 }
local ICON_SIZE = 48

local testMode = false

-- Secret values (Forever/Midnight addon restrictions) can't be compared; treat them as unknown.
local function clean(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return (GetSpellInfo(id))
end

local function trackingInfo(i)
    local a, b, c, d, e, f = C_Minimap.GetTrackingInfo(i)
    if type(a) == "table" then return a end
    return { name = a, texture = b, active = c, type = d, subType = e, spellID = f }
end

local function findTracking(spellID)
    local wanted = spellName(spellID)
    for i = 1, C_Minimap.GetNumTrackingTypes() do
        local info = trackingInfo(i)
        if info.spellID == spellID or (wanted and info.name == wanted) then
            return i, info
        end
    end
end

local function inRaid()
    local _, kind = IsInInstance()
    return kind == "raid"
end

local function everywhere() return HunterTrackAssistDB and HunterTrackAssistDB.everywhere end
local function active() return everywhere() or inRaid() end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
local function makeIcon(name, template, defaultX)
    local b = CreateFrame("Button", name, UIParent, template)
    b:SetSize(ICON_SIZE, ICON_SIZE)
    b:SetPoint("CENTER", UIParent, "CENTER", defaultX, 150)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetPoint("TOP", b, "BOTTOM", 0, -2)

    -- Shift + drag to move (out of combat).
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() and not InCombatLockdown() then self:StartMoving() end
    end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        HunterTrackAssistDB[name] = { p, rp, x, y }
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip or name)
        GameTooltip:AddLine("Click to fix. Shift+drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    return b
end

-- Tracking icon: plain button, so it can show/hide during combat.
local trackBtn = makeIcon("HunterTrackAssist_Tracking", nil, -30)
trackBtn:RegisterForClicks("LeftButtonUp")
trackBtn:SetScript("OnClick", function(self)
    if not self.spellID then return end
    local idx = findTracking(self.spellID)
    if idx then C_Minimap.SetTracking(idx, true) end
end)

-- Trueshot icon: secure button so a click casts the spell. Only shown/hidden out of combat.
local tsBtn = makeIcon("HunterTrackAssist_Trueshot", "SecureActionButtonTemplate", 30)
tsBtn:RegisterForClicks("AnyUp", "AnyDown")
tsBtn:SetAttribute("type", "spell")
tsBtn.tip = "Trueshot Aura is missing"
tsBtn.label:SetText("Trueshot")

---------------------------------------------------------------------------
-- Logic
---------------------------------------------------------------------------
local function updateTracking()
    local want
    if active() and UnitExists("target") and not clean(UnitIsDead("target")) then
        local level = clean(UnitLevel("target"))
        local class = clean(UnitClassification("target"))
        local isBoss = level == -1 or class == "worldboss"
        -- Everywhere mode: any attackable non-player target counts, not just bosses.
        local anyMob = everywhere() and not UnitIsPlayer("target") and clean(UnitCanAttack("player", "target"))
        if isBoss or anyMob then
            local ctype = clean(UnitCreatureType("target"))
            want = ctype and TRACK_FOR_TYPE[ctype]
        end
    end
    if testMode and not want then want = TRACK_FOR_TYPE.Giant end

    local idx, info
    if want then idx, info = findTracking(want) end
    if idx and (testMode or not clean(info.active)) then
        trackBtn.spellID = want
        trackBtn.icon:SetTexture(info.texture)
        trackBtn.tip = "Wrong tracking for this boss: click for " .. (info.name or "?")
        trackBtn.label:SetText(info.name or "")
        trackBtn:Show()
    else
        trackBtn:Hide()
    end
end

local function trueshotName()
    for _, id in ipairs(TRUESHOT_IDS) do
        if IsPlayerSpell(id) then return spellName(id) end
    end
end

local function updateTrueshot()
    if InCombatLockdown() then return end -- secure frame; also aura data may be secret in combat
    local name = trueshotName()
    local show = false
    if name then
        tsBtn:SetAttribute("spell", name)
        tsBtn.icon:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(name) or GetSpellTexture(name))
        local aura
        if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            aura = clean(C_UnitAuras.GetAuraDataBySpellName("player", name, "HELPFUL"))
        else
            aura = AuraUtil.FindAuraByName(name, "player", "HELPFUL")
        end
        show = testMode or (active() and not aura and not UnitIsDeadOrGhost("player"))
    end
    tsBtn:SetShown(show)
end

local function restore(btn)
    local pos = HunterTrackAssistDB[btn:GetName()]
    if pos then
        btn:ClearAllPoints()
        btn:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("MINIMAP_UPDATE_TRACKING")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("SPELLS_CHANGED")
f:RegisterEvent("PLAYER_DEAD")
f:RegisterEvent("PLAYER_ALIVE")
f:RegisterEvent("PLAYER_UNGHOST")
f:RegisterUnitEvent("UNIT_AURA", "player")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= "HunterTrackAssist" then return end
        HunterTrackAssistDB = HunterTrackAssistDB or {}
        restore(trackBtn)
        restore(tsBtn)
        return
    end
    if event ~= "UNIT_AURA" then updateTracking() end
    updateTrueshot()
end)

SLASH_HUNTERTRACKASSIST1 = "/hta"
SlashCmdList.HUNTERTRACKASSIST = function(msg)
    msg = (msg or ""):lower()
    if msg == "reset" then
        if InCombatLockdown() then return print("|cffabd473HTA|r: not in combat.") end
        HunterTrackAssistDB = { everywhere = HunterTrackAssistDB.everywhere }
        for _, b in ipairs({ trackBtn, tsBtn }) do b:ClearAllPoints() end
        trackBtn:SetPoint("CENTER", UIParent, "CENTER", -30, 150)
        tsBtn:SetPoint("CENTER", UIParent, "CENTER", 30, 150)
        print("|cffabd473HTA|r: positions reset.")
    elseif msg == "all" then
        HunterTrackAssistDB.everywhere = not HunterTrackAssistDB.everywhere
        print("|cffabd473HTA|r: " .. (HunterTrackAssistDB.everywhere
            and "active EVERYWHERE (any hostile mob)" or "active in RAIDS only (bosses)"))
    elseif msg == "test" or msg == "" then
        testMode = not testMode
        print("|cffabd473HTA|r: test mode " .. (testMode and "ON (shift+drag icons to move)" or "OFF"))
    end
    updateTracking()
    updateTrueshot()
end
