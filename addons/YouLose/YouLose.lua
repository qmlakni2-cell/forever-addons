-- You Lose: every time you use a consumable (potion, elixir, flask, food,
-- drink...), a slot machine spins and tells you "You lose!".
-- Your own casts are always readable, so: remember which spells the
-- consumables in your bags cast, and react when you cast one of them.

local ADDON = ...
local P = "|cffffd200You Lose|r "
local SOUND = "Interface\\AddOns\\YouLose\\Sounds\\youlose.ogg"
local CONSUMABLE = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
-- Consumables that aren't eaten or drunk: scrolls, weapon oils/stones, bandages.
local SKIP_SUB = { [4] = true, [6] = true, [7] = true }

local db = { enabled = true }
local spells = {} -- spellID -> true

local GetItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local NumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
local ItemID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID

local function isDrinkable(itemID)
    local _, _, _, _, _, classID, subID = GetItemInfoInstant(itemID)
    return classID == CONSUMABLE and not SKIP_SUB[subID]
end

local function scanBags()
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) or 0 do
            local id = ItemID(bag, slot)
            if id and isDrinkable(id) then
                local _, spellID = GetItemSpell(id)
                if spellID then spells[spellID] = true end
            end
        end
    end
end

local function youLose()
    PlaySoundFile(SOUND, "Master")
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, "YOU LOSE", { r = 1, g = 0.15, b = 0.15 })
    else
        UIErrorsFrame:AddMessage("YOU LOSE", 1, 0.15, 0.15)
    end
end

SLASH_YOULOSE1 = "/youlose"
SlashCmdList.YOULOSE = function(msg)
    if (msg or ""):lower() == "test" then return youLose() end
    db.enabled = not db.enabled
    print(P .. (db.enabled and "on" or "off") .. ". /youlose test = hear it")
end

YouLose = {
    Get = function() return db.enabled end,
    Set = function(v) db.enabled = v and true or false end,
    Test = youLose,
}

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:SetScript("OnEvent", function(_, event, arg1, _, spellID)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        YouLoseDB = YouLoseDB or { enabled = true }
        db = YouLoseDB
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if issecretvalue and issecretvalue(spellID) then return end
        if db.enabled and spells[spellID] then youLose() end
    else
        pcall(scanBags) -- login and bag changes; learned spells are kept even after the last one is used
    end
end)
