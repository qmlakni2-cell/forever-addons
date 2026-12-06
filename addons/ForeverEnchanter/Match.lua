-- Pure string logic, no WoW API, so it can be tested outside the game.
local _, ns = ...

-- Words that mean "someone is asking" (matched as whole words).
local ASKING = { "lf", "lfe", "wtb", "need", "needs", "looking", "anyone", "any", "who", "someone", "somebody" }
-- Phrases that mean "this is an enchanter selling", so skip it.
local AD = {
  "wts", "lfw", "lf work", "lf customer", "lf customers", "selling", "offering", "tips",
  "i can do", "your mats", "ur mats", "own mats", "for free", "enchanter here",
  "enchanting service", "enchanting services", "taking orders", "all enchants", "open for",
}

-- Asking for an enchanter without naming one of your enchants.
ns.ANY = "an enchanter"
local ENCHANTER = { "enchanter", "enchanters", "enchanting", "enchant", "enchants", "ench", "lfe" }

local function words(s)
  return " " .. s:lower():gsub("[^%w]+", " ") .. " "
end

local function hasAny(w, list)
  for _, word in ipairs(list) do
    if w:find(" " .. word .. " ", 1, true) then return true end
  end
end

local function count(s, pattern)
  local n = 0
  for _ in s:gmatch(pattern) do n = n + 1 end
  return n
end

-- Cities by the words people use for them. "if" (Ironforge) is left out: too common a word.
local CITIES = {
  { "Undercity", { "uc", "undercity" } },
  { "Thunder Bluff", { "tb", "thunder bluff", "thunderbluff" } },
  { "Orgrimmar", { "org", "orgri", "orgrimmar", "og" } },
  { "Stormwind City", { "sw", "stormwind" } },
  { "Ironforge", { "ironforge" } },
  { "Darnassus", { "darn", "darna", "darnassus" } },
}

-- The city a message names when it isn't the zone you're in ("LF enchanter in UC"), or nil.
function ns.OtherCity(msg, zone)
  local w = words(msg:gsub("|h.-|h", " "))
  zone = (zone or ""):lower()
  for _, c in ipairs(CITIES) do
    if hasAny(w, c[2]) and not zone:find(c[1]:lower():gsub(" city$", ""), 1, true) then return c[1] end
  end
end

-- Returns the recipe name the message asks for, or nil.
function ns.Match(msg, recipes)
  local lower = msg:lower()
  -- Sellers link their profession ([Enchanting]); buyers don't.
  if lower:find("|htrade:", 1, true) then return end
  -- Drop item/spell links' hidden codes so they don't count as words.
  local plain = lower:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|h.-|h", " "):gsub("|r", "")
  local w = words(plain)
  if hasAny(w, AD) then return end
  -- Stat lists ("+9 Spi, +7 Sta, +4 Int...") are ads.
  if count(plain, "%+%d+") >= 3 then return end

  local asking = hasAny(w, ASKING)
  -- "ench crusader?" counts as asking; a plain mention of enchanting doesn't.
  if not asking and not (w:find(" ench", 1, true) and plain:find("?", 1, true)) then return end

  local found, hits = nil, 0
  for _, r in ipairs(recipes) do
    for _, key in ipairs(r.keys) do
      if plain:find(key, 1, true) then
        found, hits = found or r.name, hits + 1
        break
      end
    end
  end
  -- Naming 3+ different enchants is a menu, not a request.
  if hits >= 3 then return end
  -- "LF enchanter" / "LF enchant" / "LFE", alone or with an enchant that isn't on your list
  if not found and asking and hasAny(w, ENCHANTER) then return ns.ANY end
  return found
end
