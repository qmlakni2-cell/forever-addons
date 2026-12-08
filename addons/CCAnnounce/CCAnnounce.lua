-- CC Announce: when your hostile target is crowd-controlled (Sap, Polymorph,
-- Fear, ...) by anyone, say so in group chat.
-- WoW Forever hides the combat log and, in combat, which debuffs a mob has.
-- The game's CROWD_CONTROL aura filter still tells us THAT the target is
-- CC'd, so we announce on target change / aura change. The spell's name is
-- added when the game lets us read it (usually out of combat, e.g. a sap
-- before the pull); %t is filled in by the game, so a hidden name still works.

local ADDON = ...
local P = "|cffff8040CC Announce|r "
local FILTER = "HARMFUL|CROWD_CONTROL"
local DEFAULTS = { enabled = true, group = true }
local db = DEFAULTS

local function plain(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end

-- (present, spellName-or-nil). A hidden aura still counts as present.
local function targetCC()
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", 1, FILTER)
    if not ok then return false end
    if issecretvalue and issecretvalue(a) then return true end
    if a == nil then return false end
    local name = plain(a.name)
    return true, type(name) == "string" and name or nil
end

local function hostileTarget()
    local ok, yes = pcall(function() return UnitExists("target") and UnitCanAttack("player", "target") end)
    if not ok then return false end
    if issecretvalue and issecretvalue(yes) then return true end
    return yes and true or false
end

local function groupChannel()
    if IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

local Send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
local function announce(name)
    local msg = (name or "CC") .. " on %t"
    local ch = db.group and groupChannel()
    if ch and pcall(Send, msg, ch) then return end
    -- solo, group chat off, or the game refused: tell only yourself
    local who = plain(UnitName("target"))
    print(P .. msg:gsub("%%t", type(who) == "string" and who or "target"))
end

-- One announcement per CC, re-armed when it drops off. Remembered per mob
-- (GUID) so tabbing back to a sapped mob stays quiet; when the GUID is hidden,
-- retargeting re-arms it.
local announced, current = {}, nil
local function update(retarget)
    if retarget then
        local guid = plain(UnitGUID("target"))
        current = guid or {}
    end
    if not db.enabled or not current or not hostileTarget() then return end
    local cc, name = targetCC()
    if not cc then announced[current] = nil; return end
    if announced[current] then return end
    announced[current] = true
    announce(name)
end

local function safe(retarget)
    local ok, err = pcall(update, retarget)
    if not ok then print(P .. "error: " .. tostring(err)) end
end

SLASH_CCANNOUNCE1 = "/cca"
SlashCmdList.CCANNOUNCE = function(msg)
    msg = (msg or ""):lower()
    if msg == "group" then
        db.group = not db.group
        print(P .. "group chat " .. (db.group and "on" or "off (only you see it)"))
    elseif msg == "test" then
        local cc, name = targetCC()
        print(P .. "target hostile: " .. tostring(hostileTarget()) .. ", CC: " .. tostring(cc)
            .. ", spell: " .. tostring(name or (cc and "hidden by the game" or "-")))
    else
        db.enabled = not db.enabled
        print(P .. (db.enabled and "on" or "off") .. ". /cca group = group chat on/off, /cca test = check your target")
    end
end

CCAnnounce = {
    Get = function(k) return db[k] end,
    Set = function(k, v) db[k] = v and true or false end,
}

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterUnitEvent("UNIT_AURA", "target")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        CCAnnounceDB = CCAnnounceDB or {}
        for k, v in pairs(DEFAULTS) do if CCAnnounceDB[k] == nil then CCAnnounceDB[k] = v end end
        db = CCAnnounceDB
    elseif event == "PLAYER_TARGET_CHANGED" then
        safe(true)
    else
        safe(false)
    end
end)
