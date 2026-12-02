-- Per-addon pages. Options go through each addon's own slash command / saved
-- variables, so the addons themselves need no changes to appear here.
-- Option kinds: { "check", label, get, set }  { "button", label, run }
local function slash(key, msg) return function() SlashCmdList[key](msg or "") end end

-- TerraWoW settings live in TerraWoWDB.settings / TerraWoWCharDB.settings; set them via /terra config
local function terra(key, label, default, char)
  return { "check", label,
    function()
      local db = char and TerraWoWCharDB or TerraWoWDB
      local v = db and db.settings and db.settings[key]
      if v == nil then return default end
      return v
    end,
    function(v) SlashCmdList.TERRAWOW("config " .. key .. (v and " on" or " off")) end }
end

ForeverHubRegistry = {
  { name = "AltBank", open = slash("ALTBANK"), options = {
    { "check", "Hide AltBank's own minimap button",
      function() return AltBankDB and AltBankDB.hideMinimap end,
      function() SlashCmdList.ALTBANK("minimap") end },
  } },

  { name = "ForeverEnchanter", open = slash("FOREVERENCHANTER"), options = {
    { "check", "Detect enchant requests in chat",
      function() return ForeverEnchanterDB and ForeverEnchanterDB.enabled end,
      function(v) SlashCmdList.FOREVERENCHANTER(v and "on" or "off") end },
    { "check", "Auto-invite (no popup)",
      function() return ForeverEnchanterDB and ForeverEnchanterDB.autoInvite end,
      function() SlashCmdList.FOREVERENCHANTER("auto") end },
    { "check", "Show the ad button",
      function() return ForeverEnchanterDB and not ForeverEnchanterDB.hideButton end,
      function() SlashCmdList.FOREVERENCHANTER("button") end },
    { "button", "Post ad", slash("FOREVERENCHANTER", "post") },
    { "button", "Scan enchants", slash("FOREVERENCHANTER", "scan") },
    { "button", "Print settings", slash("FOREVERENCHANTER", "list") },
  } },

  { name = "HunterTrackAssist", open = slash("HUNTERTRACKASSIST", "test"), openLabel = "Test mode", options = {
    { "check", "Active everywhere (not just raid bosses)",
      function() return HunterTrackAssistDB and HunterTrackAssistDB.everywhere end,
      function() SlashCmdList.HUNTERTRACKASSIST("all") end },
    { "button", "Reset icon positions", slash("HUNTERTRACKASSIST", "reset") },
  } },

  { name = "LFGFilter", open = slash("LFGFILTER"), options = {
    { "button", "Toggle debug", slash("LFGFILTER", "debug") },
  } },

  { name = "TerraWoW", open = slash("TERRAWOW"), options = {
    terra("mapPins", "Bounty pins on the world map", true),
    terra("hud", "Hunter panel during a bounty", true),
    terra("recorder", "Recorder mode (this character)", false, true),
    terra("debug", "Debug messages", false),
    { "button", "List commands", slash("TERRAWOW", "help") },
  } },

  { name = "WaterBeg", options = {
    { "check", "Beg mages for water",
      function() return WaterBegDB and WaterBegDB.enabled end,
      function() SlashCmdList.WATERBEG() end },
  } },
}
