-- Forever BiS: data side. Item index from AtlasLoot, item info/stats, class rules, sets.
local _, ns = ...

local GetItemInfo        = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemStats       = (C_Item and C_Item.GetItemStats) or GetItemStats
local RequestLoad        = C_Item and C_Item.RequestLoadItemDataByID
local LoadAddOn          = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn

---------------------------------------------------------------------------
-- Slots
---------------------------------------------------------------------------
ns.SLOTS = {
    { "HEAD", "Head" }, { "NECK", "Neck" }, { "SHOULDER", "Shoulder" }, { "BACK", "Back" },
    { "CHEST", "Chest" }, { "WRIST", "Wrist" }, { "HANDS", "Hands" }, { "WAIST", "Waist" },
    { "LEGS", "Legs" }, { "FEET", "Feet" }, { "FINGER1", "Ring 1" }, { "FINGER2", "Ring 2" },
    { "TRINKET1", "Trinket 1" }, { "TRINKET2", "Trinket 2" }, { "MAINHAND", "Main Hand" },
    { "OFFHAND", "Off Hand" }, { "RANGED", "Ranged" },
}

-- equip location -> set slots it can go in (first free one is used)
ns.SLOT_FOR = {
    INVTYPE_HEAD = { "HEAD" }, INVTYPE_NECK = { "NECK" }, INVTYPE_SHOULDER = { "SHOULDER" },
    INVTYPE_CLOAK = { "BACK" }, INVTYPE_CHEST = { "CHEST" }, INVTYPE_ROBE = { "CHEST" },
    INVTYPE_WRIST = { "WRIST" }, INVTYPE_HAND = { "HANDS" }, INVTYPE_WAIST = { "WAIST" },
    INVTYPE_LEGS = { "LEGS" }, INVTYPE_FEET = { "FEET" },
    INVTYPE_FINGER = { "FINGER1", "FINGER2" }, INVTYPE_TRINKET = { "TRINKET1", "TRINKET2" },
    INVTYPE_WEAPON = { "MAINHAND", "OFFHAND" }, INVTYPE_2HWEAPON = { "MAINHAND" },
    INVTYPE_WEAPONMAINHAND = { "MAINHAND" }, INVTYPE_WEAPONOFFHAND = { "OFFHAND" },
    INVTYPE_SHIELD = { "OFFHAND" }, INVTYPE_HOLDABLE = { "OFFHAND" },
    INVTYPE_RANGED = { "RANGED" }, INVTYPE_RANGEDRIGHT = { "RANGED" },
    INVTYPE_THROWN = { "RANGED" }, INVTYPE_RELIC = { "RANGED" },
}

---------------------------------------------------------------------------
-- Stats and the per-class weights behind the "recommended" score
---------------------------------------------------------------------------
-- Display order of stats in totals and the search "sort by" list.
ns.STATS = {
    "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT",
    "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT",
    "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
    "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT",
    "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_HIT_RATING_SHORT",
    "ITEM_MOD_SPELL_CRIT_RATING_SHORT", "ITEM_MOD_SPELL_HIT_RATING_SHORT",
    "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
    "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT", "ITEM_MOD_BLOCK_RATING_SHORT",
    "RESISTANCE0_NAME",
}

local S = {
    STR = "ITEM_MOD_STRENGTH_SHORT", AGI = "ITEM_MOD_AGILITY_SHORT", STA = "ITEM_MOD_STAMINA_SHORT",
    INT = "ITEM_MOD_INTELLECT_SHORT", SPI = "ITEM_MOD_SPIRIT_SHORT", AP = "ITEM_MOD_ATTACK_POWER_SHORT",
    RAP = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", SP = "ITEM_MOD_SPELL_POWER_SHORT",
    HEAL = "ITEM_MOD_SPELL_HEALING_DONE_SHORT", CRIT = "ITEM_MOD_CRIT_RATING_SHORT",
    HIT = "ITEM_MOD_HIT_RATING_SHORT", SCRIT = "ITEM_MOD_SPELL_CRIT_RATING_SHORT",
    SHIT = "ITEM_MOD_SPELL_HIT_RATING_SHORT", MP5 = "ITEM_MOD_MANA_REGENERATION_SHORT",
    DEF = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", ARMOR = "RESISTANCE0_NAME",
}
local function W(t) local r = {} for k, v in pairs(t) do r[S[k]] = v end return r end
-- ponytail: rough general-purpose weights, one list per class (no specs); tune here.
ns.WEIGHTS = {
    WARRIOR = W { STR = 1, AGI = 0.7, STA = 0.5, AP = 0.5, CRIT = 10, HIT = 10, DEF = 0.5, ARMOR = 0.02 },
    PALADIN = W { STR = 0.8, INT = 0.8, STA = 0.5, SP = 0.8, HEAL = 0.6, CRIT = 8, SCRIT = 8, MP5 = 2 },
    HUNTER  = W { AGI = 1, RAP = 0.5, AP = 0.4, INT = 0.3, STA = 0.3, CRIT = 12, HIT = 12 },
    ROGUE   = W { AGI = 1, STR = 0.5, AP = 0.5, STA = 0.3, CRIT = 12, HIT = 14 },
    PRIEST  = W { INT = 0.8, SPI = 0.6, STA = 0.3, HEAL = 1, SP = 0.6, SCRIT = 8, MP5 = 2 },
    SHAMAN  = W { INT = 0.8, STR = 0.5, AGI = 0.4, STA = 0.4, SP = 0.8, HEAL = 0.6, AP = 0.3, MP5 = 2, CRIT = 8 },
    MAGE    = W { INT = 0.6, STA = 0.4, SP = 1, SPI = 0.2, SHIT = 10, SCRIT = 8 },
    WARLOCK = W { INT = 0.5, STA = 0.6, SP = 1, SPI = 0.2, SHIT = 10, SCRIT = 8 },
    DRUID   = W { INT = 0.7, AGI = 0.6, STR = 0.6, STA = 0.5, SP = 0.6, HEAL = 0.6, AP = 0.4, MP5 = 2, SPI = 0.4 },
}

ns.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

function ns.StatName(key) return _G[key] or key end

-- short labels for the one-line stat summary under each search result
local SHORT = {
    ITEM_MOD_STRENGTH_SHORT = "Str", ITEM_MOD_AGILITY_SHORT = "Agi", ITEM_MOD_STAMINA_SHORT = "Sta",
    ITEM_MOD_INTELLECT_SHORT = "Int", ITEM_MOD_SPIRIT_SHORT = "Spi", ITEM_MOD_ATTACK_POWER_SHORT = "AP",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP", ITEM_MOD_SPELL_POWER_SHORT = "SP",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "Heal", ITEM_MOD_CRIT_RATING_SHORT = "Crit",
    ITEM_MOD_HIT_RATING_SHORT = "Hit", ITEM_MOD_SPELL_CRIT_RATING_SHORT = "SpCrit",
    ITEM_MOD_SPELL_HIT_RATING_SHORT = "SpHit", ITEM_MOD_MANA_REGENERATION_SHORT = "MP5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Def", ITEM_MOD_DODGE_RATING_SHORT = "Dodge",
    ITEM_MOD_PARRY_RATING_SHORT = "Parry", ITEM_MOD_BLOCK_RATING_SHORT = "Block", RESISTANCE0_NAME = "Armor",
}
-- "20 Agi, 10 Sta" in the display order of ns.STATS
function ns.StatLine(st)
    local parts = {}
    for _, k in ipairs(ns.STATS) do
        if st[k] and st[k] ~= 0 then parts[#parts + 1] = st[k] .. " " .. (SHORT[k] or ns.StatName(k)) end
    end
    return table.concat(parts, ", ")
end
function ns.ClassName(c) return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c end

---------------------------------------------------------------------------
-- What each class can wear (classic rules)
---------------------------------------------------------------------------
local MAX_ARMOR = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, MAGE = 1, PRIEST = 1, WARLOCK = 1 }
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local RELIC = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" } -- libram, idol, totem
local function set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
-- weapon subclass IDs: 0/1 axe, 2 bow, 3 gun, 4/5 mace, 6 polearm, 7/8 sword, 10 staff,
-- 13 fist, 14 misc, 15 dagger, 16 thrown, 18 crossbow, 19 wand
local WEAPONS = {
    WARRIOR = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 14, 15, 16, 18),
    PALADIN = set(0, 1, 4, 5, 6, 7, 8, 14),
    HUNTER  = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 14, 15, 16, 18),
    ROGUE   = set(2, 3, 4, 7, 13, 14, 15, 16, 18),
    PRIEST  = set(4, 10, 14, 15, 19),
    SHAMAN  = set(0, 1, 4, 5, 10, 13, 14, 15),
    MAGE    = set(7, 10, 14, 15, 19),
    WARLOCK = set(7, 10, 14, 15, 19),
    DRUID   = set(4, 5, 10, 13, 14, 15),
}

function ns.Usable(item, class)
    if item.classID == 4 then -- armor
        local s = item.subID
        if s == 0 then return true end
        if s >= 1 and s <= 4 then return s <= (MAX_ARMOR[class] or 1) end
        if s == 6 then return SHIELD[class] or false end
        if RELIC[s] then return RELIC[s] == class end
        return true
    elseif item.classID == 2 then -- weapon
        return (WEAPONS[class] and WEAPONS[class][item.subID]) or false
    end
    return true
end

---------------------------------------------------------------------------
-- Item info (needs the game's item cache; nil until loaded)
---------------------------------------------------------------------------
-- Our own copy of every item once the game has loaded it, saved between sessions.
-- The game's item cache is small: loading thousands of AtlasLoot items pushed
-- earlier ones out again, so names flipped back to "loading" and everything was
-- re-asked over and over. Bump CACHE_VER if the stored fields ever change.
local CACHE_VER = 1
local function Cache()
    local db = ns.DB()
    if db.cacheVer ~= CACHE_VER then db.items = {}; db.cacheVer = CACHE_VER end
    return db.items
end
ns.Cache = Cache

-- name, link, quality, itemLevel, icon - or nil while the item isn't loaded yet
function ns.Info(id)
    local cache = Cache()
    local c = cache[id]
    if not c then
        local name, link, quality, ilvl, _, _, _, _, _, icon = GetItemInfo(id)
        if not name then
            if RequestLoad then pcall(RequestLoad, id) end
            return nil
        end
        local st = {}
        for k, v in pairs(GetItemStats(link) or {}) do if type(v) == "number" then st[k] = v end end
        c = { name, link, quality, ilvl, icon, st }
        cache[id] = c
    end
    return c[1], c[2], c[3], c[4], c[5]
end

function ns.Stats(id)
    local c = Cache()[id]
    if not c and ns.Info(id) then c = Cache()[id] end
    return c and c[6]
end

-- Your stat weights for a class (saved); starts as a copy of the defaults above.
function ns.Weights(class)
    local db = ns.DB()
    db.weights = db.weights or {}
    if not db.weights[class] then
        db.weights[class] = {}
        for k, v in pairs(ns.WEIGHTS[class] or {}) do db.weights[class][k] = v end
    end
    return db.weights[class]
end

function ns.ResetWeights(class)
    ns.DB().weights[class] = nil
    return ns.Weights(class)
end

function ns.ScoreStats(st, class)
    local w, sum = ns.Weights(class), 0
    for k, v in pairs(st) do sum = sum + v * (w[k] or 0) end
    return sum
end

function ns.Score(id, class)
    local st = ns.Stats(id)
    if not st then return nil end
    return ns.ScoreStats(st, class)
end

-- Instant info that works without the cache: equip location, item class/subclass.
function ns.Instant(id)
    local _, _, _, equipLoc, icon, classID, subID = GetItemInfoInstant(id)
    return equipLoc, classID, subID, icon
end

---------------------------------------------------------------------------
-- Item index from AtlasLoot
---------------------------------------------------------------------------
ns.items = {} -- id -> { id, equipLoc, classID, subID, src, cat }
ns.list = {}  -- array of the same entries
ns.CATEGORIES = { "Dungeons & Raids", "PvP / Battlegrounds", "Reputation", "Crafting" }
local MODULES = { -- AtlasLoot data module suffix -> category
    { "DungeonsAndRaids", "Dungeons & Raids" }, { "PvP", "PvP / Battlegrounds" },
    { "Factions", "Reputation" }, { "Crafting", "Crafting" },
}

local function strip(s)
    s = tostring(s or "")
    return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

local function toID(v)
    if type(v) == "number" then return v > 0 and v or nil end
    if type(v) == "string" then return tonumber(v:match("^(%d+)$")) end
end

ns.instances = {} -- array of { name, cat } for the Source dropdown
local instSeen = {}

function ns.AddIndexed(id, src, cat, inst)
    if ns.items[id] then return end
    local equipLoc, classID, subID = ns.Instant(id)
    if not (equipLoc and ns.SLOT_FOR[equipLoc]) then return end -- not gear
    local e = { id = id, equipLoc = equipLoc, classID = classID, subID = subID, src = src, cat = cat, inst = inst }
    ns.items[id] = e
    ns.list[#ns.list + 1] = e
    if inst and not instSeen[inst] then
        instSeen[inst] = true
        ns.instances[#ns.instances + 1] = { name = inst, cat = cat }
    end
end

-- Reads every loot table AtlasLoot has into ns.items. Returns false if AtlasLoot isn't installed.
function ns.BuildIndex()
    if ns.indexed then return true end
    local AL = _G.AtlasLoot
    if not (AL and AL.ItemDB and AL.ItemDB.Storage) then return false end
    for _, fork in ipairs({ "AtlasLootClassic_", "AtlasLootContinued_" }) do
        for _, m in ipairs(MODULES) do pcall(LoadAddOn, fork .. m[1]) end
    end
    local current = AL.CURRENT_VERSION_NUM
    for modName, mod in pairs(AL.ItemDB.Storage) do
        local cat
        for _, m in ipairs(MODULES) do if tostring(modName):find(m[1], 1, true) then cat = m[2] end end
        if cat and type(mod) == "table" then
            for key, content in pairs(mod) do
                -- only tables for this game version (AtlasLoot also ships TBC/Wrath tables)
                if type(content) == "table" and type(content.items) == "table"
                    and (not current or not content.gameVersion or content.gameVersion == current) then
                    local where = strip(content.name or key)
                    for _, boss in ipairs(content.items) do
                        if type(boss) == "table" then
                            local src = boss.name and (where .. " - " .. strip(boss.name)) or where
                            for dk, list in pairs(boss) do
                                if type(dk) == "number" and type(list) == "table" then
                                    for _, entry in ipairs(list) do
                                        local id = type(entry) == "table" and toID(entry[2])
                                        if id then ns.AddIndexed(id, src, cat, where) end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    ns.indexed = true
    -- copy whatever the game already has in memory (no requests; the rest loads in the background)
    local cache = Cache()
    for _, e in ipairs(ns.list) do
        if not cache[e.id] and GetItemInfo(e.id) then ns.Info(e.id) end
    end
    return true
end

-- How many indexed items the game has loaded (names/stats are only known once loaded).
function ns.LoadedCount()
    local n = 0
    local cache = Cache()
    for _, e in ipairs(ns.list) do if cache[e.id] then n = n + 1 end end
    return n
end

-- Ask the game for up to `batch` items we don't have yet. Goes over the list a few
-- times (some requests fail or arrive late); returns true when there's nothing left to do.
local warmPos, passes = 1, 0
function ns.WarmStep(batch)
    local cache, asked = Cache(), 0
    while asked < batch and passes < 3 do
        local e = ns.list[warmPos]
        if not e then warmPos, passes = 1, passes + 1; break -- give answers time to arrive
        else
            if not cache[e.id] then ns.Info(e.id); asked = asked + 1 end
            warmPos = warmPos + 1
        end
    end
    return passes >= 3
end

---------------------------------------------------------------------------
-- Search
---------------------------------------------------------------------------
-- f = { text, slot (set slot key or nil), cat (or nil), class, usable (bool), sort ("score"/"ilvl"/stat key) }
-- returns array of { e = entry, value = number } sorted high to low
function ns.Search(f)
    local out, text = {}, f.text and f.text ~= "" and f.text:lower() or nil
    local cache = Cache() -- only items we already have; never pokes the game here
    for _, e in ipairs(ns.list) do
      if cache[e.id] then
        if (not f.cat or e.cat == f.cat) and (not f.inst or e.inst == f.inst)
            and (not f.usable or ns.Usable(e, f.class)) then
            local okSlot = not f.slot
            if f.slot then
                for _, s in ipairs(ns.SLOT_FOR[e.equipLoc]) do if s == f.slot then okSlot = true end end
            end
            if okSlot then
                local name, _, _, ilvl = ns.Info(e.id)
                if name and (not text or name:lower():find(text, 1, true)) then
                    local v
                    if f.sort == "ilvl" then v = ilvl or 0
                    elseif f.sort == "score" then v = ns.Score(e.id, f.class) or 0
                    else
                        local st = ns.Stats(e.id)
                        v = st and st[f.sort] or 0
                    end
                    -- sorting by a stat only lists items that have it
                    if f.sort == "score" or f.sort == "ilvl" or v > 0 then
                        out[#out + 1] = { e = e, value = v, name = name }
                    end
                end
            end
        end
      end
    end
    table.sort(out, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.name < b.name
    end)
    return out
end

---------------------------------------------------------------------------
-- Sets (saved account-wide, per class)
---------------------------------------------------------------------------
function ns.DB()
    ForeverBiSDB = ForeverBiSDB or {}
    ForeverBiSDB.sets = ForeverBiSDB.sets or {}
    ForeverBiSDB.current = ForeverBiSDB.current or {}
    return ForeverBiSDB
end

function ns.Sets(class)
    local db = ns.DB()
    db.sets[class] = db.sets[class] or {}
    if #db.sets[class] == 0 then db.sets[class][1] = { name = "BiS", items = {} } end
    return db.sets[class]
end

function ns.CurrentIndex(class)
    local db, sets = ns.DB(), ns.Sets(class)
    local i = db.current[class] or 1
    if i > #sets then i = 1 end
    db.current[class] = i
    return i
end

function ns.Current(class) return ns.Sets(class)[ns.CurrentIndex(class)] end

function ns.NewSet(class, name)
    local sets = ns.Sets(class)
    sets[#sets + 1] = { name = name or ("Set " .. (#sets + 1)), items = {} }
    ns.DB().current[class] = #sets
end

function ns.DeleteSet(class)
    local sets, i = ns.Sets(class), ns.CurrentIndex(class)
    table.remove(sets, i)
    ns.DB().current[class] = math.max(1, i - 1)
    ns.Sets(class) -- recreates an empty "BiS" set if that was the last one
end

-- Puts an item in a set; returns the slot used or nil if it isn't gear.
-- wantSlot (optional): the slot you clicked; used if the item fits there.
function ns.AddToSet(set, id, wantSlot)
    local equipLoc = ns.Instant(id)
    local slots = equipLoc and ns.SLOT_FOR[equipLoc]
    if not slots then return nil end
    local slot
    for _, s in ipairs(slots) do if s == wantSlot then slot = s end end
    if not slot then
        slot = slots[1]
        for _, s in ipairs(slots) do if not set.items[s] then slot = s break end end
    end
    set.items[slot] = id
    if equipLoc == "INVTYPE_2HWEAPON" then
        set.items.OFFHAND = nil -- two-hander uses both hands
    elseif slot == "OFFHAND" and set.items.MAINHAND and ns.Instant(set.items.MAINHAND) == "INVTYPE_2HWEAPON" then
        set.items.MAINHAND = nil
    end
    return slot
end

-- Summed stats of a set; second value = how many items aren't loaded yet.
function ns.Totals(set)
    local t, missing = {}, 0
    for _, id in pairs(set.items) do
        local st = ns.Stats(id)
        if st then
            for k, v in pairs(st) do t[k] = (t[k] or 0) + v end
        else
            missing = missing + 1
        end
    end
    return t, missing
end
