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

-- Backup when the game's CC flag doesn't answer: CC known by name (readable
-- out of combat).
local NAMES = {}
for _, n in ipairs({ "Polymorph", "Sap", "Gouge", "Blind", "Hibernate", "Freezing Trap Effect", "Freezing Trap",
    "Scatter Shot", "Wyvern Sting", "Shackle Undead", "Seduction", "Banish", "Fear", "Psychic Scream",
    "Howl of Terror", "Intimidating Shout", "Death Coil", "Scare Beast", "Turn Undead", "Hammer of Justice",
    "Cheap Shot", "Kidney Shot", "Bash", "Charge Stun", "Intercept Stun", "Concussion Blow", "War Stomp",
    "Pounce", "Repentance", "Mind Control", "Sleep" }) do NAMES[n] = true end

-- The target's debuffs: { name-or-nil, auraInstanceID-or-nil, raw } each.
local function debuffs()
    local list = {}
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
        if not ok or a == nil then break end
        local name, id
        if not (issecretvalue and issecretvalue(a)) then name, id = plain(a.name), plain(a.auraInstanceID) end
        list[#list + 1] = { name = type(name) == "string" and name or nil, id = id }
    end
    return list
end

-- false / true / nil (unknown): does this debuff pass the game's CC filter?
local function isCC(id)
    if not (id and C_UnitAuras.IsAuraFilteredOutByInstanceID) then return nil end
    local ok, out = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, "target", id, FILTER)
    if not ok or plain(out) == nil then return nil end
    return not out
end

-- (present, spellName-or-nil). Three ways, as oUF/ElvUI do it first:
-- 1. ask the game per debuff whether it passes HARMFUL|CROWD_CONTROL
-- 2. the CC-filtered debuff list (a hidden entry still counts)
-- 3. a known CC name, when names are readable
local function targetCC()
    for _, d in ipairs(debuffs()) do
        if isCC(d.id) or (d.name and NAMES[d.name]) then return true, d.name end
    end
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", 1, FILTER)
    if ok and issecretvalue and issecretvalue(a) then return true end
    if ok and a ~= nil then
        local name = plain(a.name)
        return true, type(name) == "string" and name or nil
    end
    return false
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
            .. ", spell: " .. tostring(name or (cc and "hidden by the game" or "-"))
            .. ", in combat: " .. tostring(InCombatLockdown and InCombatLockdown()) .. ", group: " .. tostring(groupChannel()))
        local list = debuffs()
        print(P .. #list .. " debuff(s) on target:")
        for i, d in ipairs(list) do
            print(P .. "  " .. i .. ". " .. tostring(d.name or "<hidden>") .. "  id=" .. tostring(d.id)
                .. "  game says CC=" .. tostring(isCC(d.id)))
        end
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", 1, FILTER)
        print(P .. "CC-filtered list: " .. (not ok and ("error " .. tostring(a))
            or (issecretvalue and issecretvalue(a)) and "hidden entry" or a and tostring(plain(a.name)) or "empty"))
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
