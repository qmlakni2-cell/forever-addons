-- Hunter Track Assist (WoW: Forever, interface 16001)
-- Clickable reminders, each toggled on/off in the options window (/hta or the minimap button).
-- Each one works anywhere, on any target, whenever its box is ticked:
-- 1) Your hostile target's creature type isn't what you're tracking -> icon that switches tracking
--    (enemy players always count as Humanoid).
-- 2) Trueshot Aura isn't on you (from you or any hunter) -> icon that casts it.
-- 3) Your hostile target has no Hunter's Mark (from anyone) -> icon that casts it on the target.

if select(2, UnitClass("player")) ~= "HUNTER" then return end

-- ponytail: matches enUS/enGB creature type names; add your locale's strings here if you play another client language.
local TRACK_FOR_TYPE = {
    Beast = 1494, Humanoid = 19883, Undead = 19884, Elemental = 19880,
    Demon = 19878, Giant = 19882, Dragonkin = 19879,
}
local TRUESHOT_IDS = { 20906, 20905, 19506 } -- 20906 = the aura on you when any hunter casts it
local MARK_IDS = { 1130, 14323, 14324, 14325 }
local SERPENT_IDS = { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295 }
local RAPID_ID, RAPID_ICON = 1222087, 236201 -- Rapid Recuperation (Forever talent)
local RAPID_BUFF = 1242512                     -- the buff it puts on you
local RAPID_DURATION, RAPID_WARN = 15, 2       -- buff lasts 15s; warn at 2s or less
local ICON_SIZE = 48
local P = "|cffabd473HTA|r: "

local DEFAULTS = { tracking = true, trueshot = true, mark = true, rapid = true, minimap = true, clickthrough = false }
local OPTIONS = { -- order shown in the window and the hub
    { "tracking", "Tracking reminder (wrong tracking for your target)" },
    { "trueshot", "Trueshot Aura reminder" },
    { "mark",     "Hunter's Mark reminder" },
    { "rapid",    "Rapid Recuperation reminder (in combat, 2s or less left)" },
    { "clickthrough", "Click-through icons (only the tracking icon stays clickable)" },
    { "minimap",  "Minimap button" },
}

local db
local testMode = false
local function opt(k)
    local v = db and db[k]
    if v == nil then return DEFAULTS[k] end
    return v
end

-- Secret values (Forever/Midnight addon restrictions) can't be compared; treat them as unknown (nil).
local function clean(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
-- Calls a game function, returning nil instead of erroring or returning a secret.
local function try(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return clean(v) end
end

local function spellName(id)
    return try(C_Spell and C_Spell.GetSpellName, id) or try(GetSpellInfo, id)
end
local function spellTexture(spell)
    return try(C_Spell and C_Spell.GetSpellTexture, spell) or try(GetSpellTexture, spell)
end

-- Name of the first rank you know, or nil. Several checks, because clients differ.
local function knownName(ids)
    for _, id in ipairs(ids) do
        if try(IsPlayerSpell, id) or try(IsSpellKnown, id)
            or try(C_SpellBook and C_SpellBook.IsSpellKnown, id) then
            return spellName(id) or spellName(ids[1])
        end
    end
    -- Last resort: looking a spell up by name only works for spells in your spellbook.
    local name = spellName(ids[1])
    if name and (try(C_Spell and C_Spell.GetSpellInfo, name) or try(GetSpellInfo, name)) then return name end
    return nil -- explicit, so tostring(knownName(...)) works for unknown spells
end

local function trackingInfo(i)
    local a, b, c, d, e, f = C_Minimap.GetTrackingInfo(i)
    if type(a) == "table" then return a end
    return { name = a, texture = b, active = c, type = d, subType = e, spellID = f }
end

-- In dungeons the game can hide the tracking list's names/IDs, so remember which
-- list position each tracking spell had the last time it was readable.
local trackIdx = {}
local function findTracking(spellID)
    local wanted = spellName(spellID)
    for i = 1, C_Minimap.GetNumTrackingTypes() do
        local info = trackingInfo(i)
        local sid = clean(info.spellID)
        if sid then trackIdx[sid] = i end
        if sid == spellID or (wanted and clean(info.name) == wanted) then
            trackIdx[spellID] = i
            return i, info
        end
    end
    local i = trackIdx[spellID]
    if i then return i, trackingInfo(i) end
end

-- Living target you can attack. If the game hides "can attack", fall back to "not a friend".
local function hostileTarget()
    local ok, ex = pcall(UnitExists, "target")
    if not ok then return false end
    if not (issecretvalue and issecretvalue(ex)) and not ex then return false end -- hidden = assume there
    if try(UnitIsDead, "target") then return false end
    local can = try(UnitCanAttack, "player", "target")
    if can ~= nil then return can and true or false end
    return try(UnitIsFriend, "player", "target") ~= true
end

-- Creature type from a unit's tooltip ("Level 60 Elite Undead"), for when the game hides UnitCreatureType.
local function tooltipType(unit)
    local data = try(C_TooltipInfo and C_TooltipInfo.GetUnit, unit)
    if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for i = 2, #data.lines do -- line 1 is the name
        local t = clean(data.lines[i] and data.lines[i].leftText)
        if type(t) == "string" then
            for k in pairs(TRACK_FOR_TYPE) do if t:find(k, 1, true) then return k end end
        end
    end
end

-- Keys a mob is remembered by: its NPC ID (from the GUID) and its name, whichever the game shows.
local function mobKeys(unit)
    local guid, name = try(UnitGUID, unit), try(UnitName, unit)
    local npc = type(guid) == "string" and guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)") or nil
    return npc and ("npc" .. npc), name
end

-- Dungeons often hide creature types. Every type we do see (target, mouseover, nameplates)
-- is remembered by NPC ID and name (saved), and used when the game won't say.
local function learnType(unit)
    local ctype = try(UnitCreatureType, unit)
    if not TRACK_FOR_TYPE[ctype or ""] then ctype = tooltipType(unit) end
    if not (ctype and TRACK_FOR_TYPE[ctype]) then return nil end
    if db then
        db.types = db.types or {}
        local npc, name = mobKeys(unit)
        if npc then db.types[npc] = ctype end
        if name then db.types[name] = ctype end
    end
    return ctype
end

local function creatureType()
    local ctype = learnType("target")
    if ctype then return ctype end
    local types = db and db.types
    if not types then return nil end
    local npc, name = mobKeys("target")
    return (npc and types[npc]) or (name and types[name])
end

-- Tracking spell your target needs, or nil.
local function wantedTracking()
    if not hostileTarget() then return nil end
    if try(UnitIsPlayer, "target") then return TRACK_FOR_TYPE.Humanoid end -- players are always humanoid
    local ctype = creatureType()
    return ctype and TRACK_FOR_TYPE[ctype]
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------
-- Icons snap to a grid one icon (+gap) wide, so dragged icons line up edge to edge.
local GRID = ICON_SIZE + 4
local function snap(v) return math.floor(v / GRID + 0.5) * GRID end

-- col = default grid column (icons start in a row, 3 cells above screen center)
local function makeIcon(name, template, col)
    local b = CreateFrame("Button", name, UIParent, template)
    b:SetSize(ICON_SIZE, ICON_SIZE)
    b.defaultX, b.defaultY = col * GRID, 3 * GRID
    b:SetPoint("CENTER", UIParent, "CENTER", b.defaultX, b.defaultY)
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
        -- snap the icon's center to the nearest grid cell, measured from screen center
        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local x, y = snap(cx - ux), snap(cy - uy)
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", x, y)
        db[name] = { "CENTER", "CENTER", x, y }
    end)
    b:SetScript("OnEnter", function(self)
        if self:GetAlpha() == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip or name)
        GameTooltip:AddLine("Click to fix. Shift+drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    return b
end

local updateTracking -- defined further down
local activeTrack -- tracking spell last seen active (or clicked), for when the game hides "active"

-- Tracking icon: plain button, so it can show/hide during combat.
local trackBtn = makeIcon("HunterTrackAssist_Tracking", nil, -1)
trackBtn:RegisterForClicks("LeftButtonUp")
trackBtn:SetScript("OnClick", function(self)
    if not self.spellID then return end
    local idx = findTracking(self.spellID)
    if idx then C_Minimap.SetTracking(idx, true)
    else pcall(CastSpellByID or function() end, self.spellID) end -- no list entry: cast it
    activeTrack = self.spellID
    updateTracking()
end)

-- Trueshot icon: secure button so a click casts the spell. Only shown/hidden out of combat.
local tsBtn = makeIcon("HunterTrackAssist_Trueshot", "SecureActionButtonTemplate", 0)
tsBtn:RegisterForClicks("AnyUp", "AnyDown")
tsBtn:SetAttribute("type", "spell")
tsBtn.tip = "Trueshot Aura is missing"
tsBtn.label:SetText("Trueshot")

-- Hunter's Mark icon: secure button casting on your target.
-- ponytail: secure frames can't Show/Hide in combat, so while active it stays shown and
-- fades to invisible when not needed (an invisible click still just casts Mark on your target).
local markBtn = makeIcon("HunterTrackAssist_Mark", "SecureActionButtonTemplate", 1)
markBtn:RegisterForClicks("AnyUp", "AnyDown")
markBtn:SetAttribute("type", "spell")
markBtn:SetAttribute("unit", "target")
markBtn.tip = "Your target has no Hunter's Mark"
markBtn.label:SetText("Mark")

-- Rapid Recuperation icon: casts Serpent Sting on your target (that's what refreshes the buff).
local rapidBtn = makeIcon("HunterTrackAssist_Rapid", "SecureActionButtonTemplate", 2)
rapidBtn:RegisterForClicks("AnyUp", "AnyDown")
rapidBtn:SetAttribute("type", "spell")
rapidBtn:SetAttribute("unit", "target")
rapidBtn.tip = "Rapid Recuperation is about to drop: Serpent Sting your target"
rapidBtn.label:SetText("Rapid Rec.")

---------------------------------------------------------------------------
-- Logic
---------------------------------------------------------------------------
-- Is tracking spell `want` on? Tracking shows as a buff on you, so check that first;
-- the minimap list is only a backup.
local auraPresent
local function trackingActive(want)
    local name = spellName(want)
    local has, hidden = auraPresent("player", "HELPFUL", { want }, { [want] = true }, name)
    if has then activeTrack = want; return true end
    local idx, info = findTracking(want)
    local active = idx and clean(info.active)
    if active then activeTrack = want; return true end
    if active == false and not hidden then return false end
    if hidden or (idx and active == nil) then return activeTrack == want end -- can't see: last known
    return false
end

local function updateTrackingImpl()
    local want = opt("tracking") and wantedTracking()
    if want and not trackingActive(want) then
        local label = spellName(want) or "Tracking"
        trackBtn.spellID = want
        trackBtn.icon:SetTexture(spellTexture(want) or 134400)
        trackBtn.tip = "Wrong tracking for this target: click for " .. label
        trackBtn.label:SetText(label)
        trackBtn:Show()
    elseif testMode then
        trackBtn.spellID = nil
        trackBtn.icon:SetTexture(spellTexture(TRACK_FOR_TYPE.Humanoid) or 134400)
        trackBtn.tip = "Tracking reminder (test)"
        trackBtn.label:SetText("Tracking")
        trackBtn:Show()
    else
        trackBtn:Hide()
    end
end
updateTracking = updateTrackingImpl

-- Walks every aura on a unit (filter "HELPFUL"/"HARMFUL"); calls fn(name, spellId, source) until it returns true.
-- Returns hidden=true if nothing matched and some aura's data was hidden (secret values).
local function eachAura(unit, filter, fn)
    local hidden = false
    for i = 1, 40 do
        local ok, a = pcall(function()
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                return C_UnitAuras.GetAuraDataByIndex(unit, i, filter)
            end
            local n, _, _, _, _, exp, src, _, _, sid = UnitAura(unit, i, filter)
            return n and { name = n, spellId = sid, sourceUnit = src, expirationTime = exp }
        end)
        if not ok then return false, true end
        if not a then return false, hidden end
        local n, sid = nil, nil
        if not (issecretvalue and issecretvalue(a)) then n, sid = clean(a.name), clean(a.spellId) end
        if n == nil and sid == nil then
            hidden = true -- this one aura is hidden; keep looking at the rest
        elseif fn(n, sid, clean(a.sourceUnit), clean(a.expirationTime)) then
            return true
        end
    end
    return false, hidden
end

-- Asks the game itself whether an aura is there. A non-nil answer means "present",
-- even when the aura's details (name, ID) are hidden from addons.
local function present(fn, ...)
    if not fn then return false end
    local ok, v = pcall(fn, ...)
    return ok and v ~= nil
end

-- true / false, plus hidden=true when no check could see and something was hidden.
function auraPresent(unit, filter, ids, idset, name) -- (local, declared above)
    -- 1) "Is spell ID X on this unit?" - every way the game might offer it (clients differ)
    for _, id in ipairs(ids) do
        if unit == "player" then
            if present(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID, id) then return true end
            if present(GetPlayerAuraBySpellID, id) then return true end -- older clients' version
        end
        if present(C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID, unit, id) then return true end
    end
    -- 2) the same by name (catches ranks/IDs we don't know)
    if name then
        if present(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName, unit, name, filter) then return true end
        if present(AuraUtil and AuraUtil.FindAuraByName, name, unit, filter) then return true end
    end
    -- 3) read the classic buff/debuff list by spell ID (UnitAura / UnitBuff / UnitDebuff)
    for _, fn in ipairs({ UnitAura or false, (filter == "HELPFUL" and UnitBuff or UnitDebuff) or false }) do
        if fn then
            for i = 1, 40 do
                local ok, n, _, _, _, _, _, _, _, _, sid = pcall(fn, unit, i, filter)
                if not ok or n == nil then break end
                n, sid = clean(n), clean(sid)
                if (sid and idset[sid]) or (n and n == name) then return true end
            end
        end
    end
    -- 4) the newer aura list
    return eachAura(unit, filter, function(n, sid) return (sid and idset[sid]) or (n and n == name) end)
end

local function idSet(ids) local t = {} for _, id in ipairs(ids) do t[id] = true end return t end
local TRUESHOT_SET, MARK_SET = idSet(TRUESHOT_IDS), idSet(MARK_IDS)

-- Any hunter's Trueshot Aura on you counts: matched by spell ID (any rank) or by name.
local function hasTrueshot()
    return auraPresent("player", "HELPFUL", TRUESHOT_IDS, TRUESHOT_SET, spellName(TRUESHOT_IDS[1]) or "Trueshot Aura")
end

-- Any hunter's Hunter's Mark on your target counts.
local function hasMark()
    return auraPresent("target", "HARMFUL", MARK_IDS, MARK_SET, spellName(MARK_IDS[1]) or "Hunter's Mark")
end

-- Secure (spell-casting) icons can only be shown/hidden out of combat, so while a reminder is
-- ticked its icon stays "shown" and visibility is done with alpha, which also works mid-fight.
-- ponytail: an invisible icon is still clickable; a stray click just casts that spell.
local function setSecure(btn, name, fallbackID, visible, texture)
    btn:SetAlpha(visible and 1 or 0)
    if InCombatLockdown() then return end
    btn:SetAttribute("spell", name)
    btn.icon:SetTexture(texture or spellTexture(name or fallbackID) or 134400)
    btn:SetShown(name ~= nil or testMode)
    -- click-through option (test mode keeps them grabbable so you can still move them)
    btn:EnableMouse(testMode or not opt("clickthrough"))
end

-- Last clear answer, reused while the game hides your buffs. Starts as "don't show":
-- when unsure, stay quiet rather than nag while some hunter's aura may be up.
local trueshotShow = false
local function updateTrueshot()
    local name = opt("trueshot") and knownName(TRUESHOT_IDS) or nil
    local show = false
    if name then
        local has, hidden = hasTrueshot()
        if has then trueshotShow = false elseif not hidden then trueshotShow = true end
        show = trueshotShow and not try(UnitIsDeadOrGhost, "player")
    end
    setSecure(tsBtn, name, TRUESHOT_IDS[1], show or testMode)
end

-- In combat the game hides the target's debuffs. So we remember, per mob, until when it's
-- marked: from every clear reading, and from every Mark you cast/click (lasts 2 minutes).
-- ponytail: a Mark another hunter puts on while debuffs are hidden isn't seen; you'd get the icon.
local MARK_DURATION = 120
local markedUntil = {}   -- mob key -> time the Mark runs out (0 = known unmarked)
local targetCount = 0
local currentKey = "?"   -- key for the current target ("?" when the game hides who it is)
local function targetKey() -- the mob's unique GUID (not its name: packs share names)
    local guid = try(UnitGUID, "target")
    return (type(guid) == "string" and guid) or currentKey
end
local function noteMarked()
    markedUntil[targetKey()] = GetTime() + MARK_DURATION
end

local function updateMark()
    local name = opt("mark") and knownName(MARK_IDS) or nil
    local show = false
    if name and hostileTarget() then
        local has, hidden = hasMark()
        local key = targetKey()
        if has then
            if (markedUntil[key] or 0) <= GetTime() then markedUntil[key] = GetTime() + MARK_DURATION end
        elseif not hidden then
            markedUntil[key] = 0 -- clearly no Mark
        else
            has = (markedUntil[key] or 0) > GetTime() -- can't see: go by what we remember
        end
        show = not has
    end
    setSecure(markBtn, name, MARK_IDS[1], show or testMode)
end
-- clicking the icon casts Mark on the target
markBtn:HookScript("PostClick", function() if opt("mark") then noteMarked(); updateMark() end end)

-- Rapid Recuperation: seconds left on the buff. Read from your buffs when the game allows it;
-- when it hides them (combat on this client), use our own 15s timer from your last Serpent Sting.
local SERPENT_SET = idSet(SERPENT_IDS)
local rapidUntil = 0   -- set when you land Serpent Sting, or from the buff whenever it's readable
local rapidSeen = false -- the buff has shown up on you (counts as "has the talent")
local function rapidLeft()
    -- 1) ask for the buff (1242512) directly
    for _, fn in ipairs({ C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID or false, GetPlayerAuraBySpellID or false }) do
        if fn then
            local ok, a = pcall(fn, RAPID_BUFF)
            if ok and a ~= nil then
                rapidSeen = true; if db then db.rapidSeen = true end
                local exp = not (issecretvalue and issecretvalue(a)) and clean(a.expirationTime) or nil
                if exp and exp > 0 then rapidUntil = exp; return exp - GetTime() end
                -- it's there but the time is hidden: our timer, or assume it's fine
                local t = rapidUntil - GetTime()
                return t > 0 and t or RAPID_DURATION
            end
        end
    end
    -- 2) look through your buffs
    local name, left = spellName(RAPID_BUFF) or spellName(RAPID_ID), nil
    local _, hidden = eachAura("player", "HELPFUL", function(n, sid, _, exp)
        -- exp 0 = the passive talent itself (never runs out); only the timed buff counts
        if (sid == RAPID_BUFF or sid == RAPID_ID or (name and n == name)) and exp and exp > 0 then
            left = exp - GetTime()
            return true
        end
    end)
    if left then rapidSeen = true; if db then db.rapidSeen = true end; rapidUntil = GetTime() + left; return left end
    if hidden then return math.max(0, rapidUntil - GetTime()) end
    return 0
end

local function updateRapid()
    local left = opt("rapid") and rapidLeft() or 0 -- first: seeing the buff also proves the talent
    local talent = knownName({ RAPID_ID }) or ((rapidSeen or db.rapidSeen) and true)
    local serpent = opt("rapid") and talent and knownName(SERPENT_IDS) or nil
    local show = serpent and try(UnitAffectingCombat, "player") and left <= RAPID_WARN or false
    setSecure(rapidBtn, serpent, SERPENT_IDS[1], show or testMode, RAPID_ICON)
end

local function onSpellCast(spellID)
    spellID = clean(spellID)
    if spellID and MARK_SET[spellID] then noteMarked(); return updateMark() end
    if spellID and SERPENT_SET[spellID] then
        rapidUntil = GetTime() + RAPID_DURATION
        updateRapid()
    end
end

-- Each reminder runs on its own: an error in one (the game changing something in
-- dungeons, say) no longer stops the others. The last error is shown by /hta track.
local lastError
local function safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then lastError = tostring(err) end
end

local minimapBtn
local function updateAll()
    if not db then return end
    safe(updateTracking)
    safe(updateTrueshot)
    safe(updateMark)
    safe(updateRapid)
    if minimapBtn then minimapBtn:SetShown(opt("minimap")) end
end

local function restore(btn)
    local pos = db[btn:GetName()]
    btn:ClearAllPoints()
    if pos then
        btn:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        btn:SetPoint("CENTER", UIParent, "CENTER", btn.defaultX, btn.defaultY)
    end
end

local function resetPositions()
    if InCombatLockdown() then return print(P .. "not in combat.") end
    for _, b in ipairs({ trackBtn, tsBtn, markBtn, rapidBtn }) do
        db[b:GetName()] = nil
        restore(b)
    end
    print(P .. "positions reset.")
end

local function setTest(on)
    testMode = on
    print(P .. "test mode " .. (testMode and "ON (shift+drag icons to move)" or "OFF"))
    updateAll()
end

---------------------------------------------------------------------------
-- Options window
---------------------------------------------------------------------------
local win = CreateFrame("Frame", "HunterTrackAssistOptions", UIParent, "BasicFrameTemplateWithInset")
win:SetSize(400, 64 + (#OPTIONS + 1) * 26 + 40)
win:SetPoint("CENTER")
win:SetFrameStrata("HIGH")
win:SetMovable(true); win:EnableMouse(true); win:SetClampedToScreen(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", win.StopMovingOrSizing)
win:Hide()
tinsert(UISpecialFrames, "HunterTrackAssistOptions")
win.TitleText:SetText("Hunter Track Assist")

local checks = {}
local function addCheck(i, label, get, set)
    local cb = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 14, -32 - (i - 1) * 26)
    local t = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    t:SetText(label)
    cb.get = get
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    checks[#checks + 1] = cb
end
for i, o in ipairs(OPTIONS) do
    addCheck(i, o[2], function() return opt(o[1]) end, function(v) db[o[1]] = v; updateAll() end)
end
addCheck(#OPTIONS + 1, "Test mode (show all icons now, until reload)", function() return testMode end, setTest)

local resetBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
resetBtn:SetSize(150, 22)
resetBtn:SetPoint("BOTTOMLEFT", 14, 12)
resetBtn:SetText("Reset icon positions")
resetBtn:SetScript("OnClick", resetPositions)

local hint = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hint:SetPoint("LEFT", resetBtn, "RIGHT", 10, 0)
hint:SetText("Shift+drag icons to move them.")

win:SetScript("OnShow", function()
    for _, cb in ipairs(checks) do cb:SetChecked(cb.get() and true or false) end
end)

local function toggleWindow() win:SetShown(not win:IsShown()) end

---------------------------------------------------------------------------
-- Minimap button (drag to move around the minimap)
---------------------------------------------------------------------------
local function createMinimapButton()
    local b = CreateFrame("Button", "HunterTrackAssistMinimapButton", Minimap)
    b:SetSize(31, 31); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(8)
    b:RegisterForClicks("AnyUp"); b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20); bg:SetPoint("TOPLEFT", 7, -5); bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20); icon:SetPoint("TOPLEFT", 6, -5); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture("Interface\\Icons\\Ability_Hunter_SniperShot")
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53); border:SetPoint("TOPLEFT"); border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    local function place()
        local a, r = math.rad(db.minimapAngle or 160), Minimap:GetWidth() / 2 + 5
        b:ClearAllPoints(); b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            db.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx)); place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", toggleWindow)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Hunter Track Assist")
        GameTooltip:AddLine("|cff888888Click for options, drag to move|r")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    place()
    return b
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("MINIMAP_UPDATE_TRACKING")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("SPELLS_CHANGED")
f:RegisterEvent("PLAYER_DEAD")
f:RegisterEvent("PLAYER_ALIVE")
f:RegisterEvent("PLAYER_UNGHOST")
f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterUnitEvent("UNIT_AURA", "player", "target")
f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
f:SetScript("OnEvent", function(_, event, arg1, _, arg3)
    -- learn mob types from mouseover and nameplates whenever the game shows them,
    -- so they're known later when a dungeon hides them on your target
    if event == "UPDATE_MOUSEOVER_UNIT" then return safe(learnType, "mouseover") end
    if event == "NAME_PLATE_UNIT_ADDED" then return safe(learnType, arg1) end
    if event == "ADDON_LOADED" then
        if arg1 ~= "HunterTrackAssist" then return end
        HunterTrackAssistDB = HunterTrackAssistDB or {}
        db = HunterTrackAssistDB
        restore(trackBtn); restore(tsBtn); restore(markBtn); restore(rapidBtn)
        minimapBtn = createMinimapButton()
        updateAll()
        return
    end
    if not db then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then return safe(onSpellCast, arg3) end
    if event == "PLAYER_TARGET_CHANGED" then targetCount = targetCount + 1; currentKey = "t" .. targetCount end -- new target, even if unnamed
    if event == "UNIT_AURA" then
        if arg1 == "player" then safe(updateTrueshot) else safe(updateMark) end
        return
    end
    updateAll()
end)

-- Re-check a few times a second: the Rapid Recuperation 2s warning has no game event, and
-- a target's type can become readable a moment after you target it.
local tick = 0
f:SetScript("OnUpdate", function(_, elapsed)
    tick = tick + elapsed
    if tick < 0.2 or not db then return end
    tick = 0
    if opt("tracking") or testMode then safe(updateTracking) end
    if opt("rapid") then safe(updateRapid) end
    if opt("mark") then safe(updateMark) end
end)

-- For ForeverHub's page.
HunterTrackAssist = {
    Toggle = toggleWindow,
    OPTIONS = OPTIONS,
    Get = opt,
    Set = function(k, v) db[k] = v; updateAll() end,
    Test = function() setTest(not testMode) end,
    Reset = resetPositions,
}

SLASH_HUNTERTRACKASSIST1 = "/hta"
SlashCmdList.HUNTERTRACKASSIST = function(msg)
    msg = (msg or ""):lower()
    if msg == "reset" then resetPositions()
    elseif msg == "test" then setTest(not testMode)
    elseif msg == "track" then -- diagnostic: what the addon sees right now
        local want = wantedTracking()
        print(P .. ("target=%s hostile=%s player=%s type=%s -> wants %s"):format(
            tostring(UnitExists("target")), tostring(hostileTarget()), tostring(try(UnitIsPlayer, "target")),
            tostring(try(UnitCreatureType, "target")) .. " / tooltip " .. tostring(tooltipType("target"))
                .. " / remembered " .. tostring(creatureType()) .. " / id " .. tostring(mobKeys("target"))
                .. " name " .. tostring(select(2, mobKeys("target"))),
            tostring(want and spellName(want))))
        if want then
            local has, hidden = auraPresent("player", "HELPFUL", { want }, { [want] = true }, spellName(want))
            print(P .. ("tracking buff on you: %s%s -> active: %s -> icon %s"):format(tostring(has),
                hidden and " (some buffs hidden)" or "", tostring(trackingActive(want)),
                trackBtn:IsShown() and "SHOWN" or "hidden"))
        end
        print(P .. ("Hunter's Mark known as: %s | Trueshot known as: %s"):format(
            tostring(knownName(MARK_IDS)), tostring(knownName(TRUESHOT_IDS))))
        print(P .. ("Rapid Recuperation talent: %s | buff %d seen: %s | Serpent Sting: %s | seconds left: %.1f"):format(
            tostring(knownName({ RAPID_ID })), RAPID_BUFF, tostring(rapidSeen), tostring(knownName(SERPENT_IDS)), rapidLeft()))
        print(P .. ("reminders: tracking=%s trueshot=%s mark=%s | %d tracking types:"):format(
            tostring(opt("tracking")), tostring(opt("trueshot")), tostring(opt("mark")), C_Minimap.GetNumTrackingTypes()))
        for i = 1, C_Minimap.GetNumTrackingTypes() do
            local info = trackingInfo(i)
            print(("  %d. %s (spell %s) %s"):format(i, tostring(clean(info.name)), tostring(clean(info.spellID)),
                clean(info.active) and "|cff00ff00active|r" or ""))
        end
        local n = 0
        for _ in pairs(db.types or {}) do n = n + 1 end
        print(P .. "mob types remembered: " .. n .. " | last error: " .. tostring(lastError or "none"))
    elseif msg == "auras" then -- diagnostic: what the addon sees on you
        for _, w in ipairs({ { "player", "HELPFUL", "your buffs", TRUESHOT_SET, "Trueshot" },
                             { "target", "HARMFUL", "target debuffs", MARK_SET, "Hunter's Mark" } }) do
            print(P .. w[3] .. ":")
            local _, hidden = eachAura(w[1], w[2], function(n, sid, src)
                print(("  %s (id %s, from %s)%s"):format(tostring(n), tostring(sid), tostring(src),
                    (sid and w[4][sid]) and (" <- " .. w[5]) or ""))
            end)
            if hidden then print(P .. "some " .. w[3] .. " are hidden by the game.") end
        end
        -- each Trueshot check separately, so we can see which one works on this client
        local tsName = spellName(TRUESHOT_IDS[1]) or "Trueshot Aura"
        local function yn(fn, ...) return present(fn, ...) and "YES" or "no" end
        local function listHas(fn)
            if not fn then return "n/a" end
            for i = 1, 40 do
                local ok, n, _, _, _, _, _, _, _, _, sid = pcall(fn, "player", i, "HELPFUL")
                if not ok or n == nil then return "no" end
                if clean(sid) == 20906 or clean(n) == tsName then return "YES" end
            end
            return "no"
        end
        print(P .. ("Trueshot 20906 checks: PlayerAuraByID=%s, old PlayerAuraByID=%s, UnitAuraByID=%s"):format(
            yn(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID, 20906), yn(GetPlayerAuraBySpellID, 20906),
            yn(C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID, "player", 20906)))
        print(P .. ("Trueshot more checks: by name=%s, AuraUtil=%s, UnitAura list=%s, UnitBuff list=%s, scan=%s"):format(
            yn(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName, "player", tsName, "HELPFUL"),
            yn(AuraUtil and AuraUtil.FindAuraByName, tsName, "player", "HELPFUL"),
            listHas(UnitAura), listHas(UnitBuff),
            (eachAura("player", "HELPFUL", function(n, sid) return (sid and TRUESHOT_SET[sid]) or n == tsName end)) and "YES" or "no"))
        -- each Hunter's Mark check on the target separately
        local mkName = spellName(MARK_IDS[1]) or "Hunter's Mark"
        local function targetListHas(fn)
            if not fn then return "n/a" end
            for i = 1, 40 do
                local ok, n, _, _, _, _, _, _, _, _, sid = pcall(fn, "target", i, "HARMFUL")
                if not ok or n == nil then return "no" end
                sid = clean(sid)
                if (sid and MARK_SET[sid]) or clean(n) == mkName then return "YES" end
            end
            return "no"
        end
        local byID = "no"
        for _, id in ipairs(MARK_IDS) do
            if present(C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID, "target", id) then byID = "YES" end
        end
        print(P .. ("Mark checks: UnitAuraByID=%s, by name=%s, AuraUtil=%s, UnitAura list=%s, UnitDebuff list=%s, scan=%s"):format(
            byID, yn(C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName, "target", mkName, "HARMFUL"),
            yn(AuraUtil and AuraUtil.FindAuraByName, mkName, "target", "HARMFUL"),
            targetListHas(UnitAura), targetListHas(UnitDebuff),
            (eachAura("target", "HARMFUL", function(n, sid) return (sid and MARK_SET[sid]) or n == mkName end)) and "YES" or "no"))
        local ts, tsHidden = hasTrueshot()
        local mk, mkHidden = hasMark()
        print(P .. "Trueshot found: " .. tostring(ts) .. (tsHidden and " (some buffs hidden)" or "")
            .. " | Mark on target: " .. tostring(mk) .. (mkHidden and " (some debuffs hidden)" or "")
            .. " | hostile target: " .. tostring(hostileTarget()))
    else toggleWindow() end
end
