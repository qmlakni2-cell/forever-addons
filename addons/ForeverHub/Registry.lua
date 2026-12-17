-- Per-addon pages. Options go through each addon's own slash command / saved
-- variables, so the addons themselves need no changes to appear here.
-- Option kinds: { "check", label, get, set }  { "button", label, run }  { "macro", label, macrotext }
--               { "edit", label, get, set }  { "number", label, get, set }
local function slash(key, msg) return function() SlashCmdList[key](msg or "") end end
local function wb(k) return function() return WaterBegDB and WaterBegDB[k] end end
local function wbSet(k) return function(v) if WaterBegDB then WaterBegDB[k] = v end end end

ForeverHubRegistry = {
  { name = "AltBank", open = slash("ALTBANK"), options = {
    { "check", "Hide AltBank's own minimap button",
      function() return AltBankDB and AltBankDB.hideMinimap end,
      function() SlashCmdList.ALTBANK("minimap") end },
  } },

  { name = "ForeverBiS", open = function() if ForeverBiS then ForeverBiS.Toggle() end end,
    openLabel = "Open Forever BiS", options = {} },

  { name = "ForeverEnchanter", open = slash("FOREVERENCHANTER"), options = {
    { "check", "Detect enchant requests in chat",
      function() return ForeverEnchanterDB and ForeverEnchanterDB.enabled end,
      function(v) SlashCmdList.FOREVERENCHANTER(v and "on" or "off") end },
    { "check", "Auto-invite (no popup)",
      function() return ForeverEnchanterDB and ForeverEnchanterDB.autoInvite end,
      function() SlashCmdList.FOREVERENCHANTER("auto") end },
    { "check", "Block Fiery (no popup, whisper, invite or chat line)",
      function() return ForeverEnchanterDB and ForeverEnchanterDB.blockFiery end,
      function() SlashCmdList.FOREVERENCHANTER("fiery") end },
    { "check", "Show the on-screen button bar (off = use the buttons below)",
      function() return ForeverEnchanterDB and not ForeverEnchanterDB.hideButton end,
      function() SlashCmdList.FOREVERENCHANTER("button") end },
    { "button", "Post ad", slash("FOREVERENCHANTER", "post") },
    { "button", "General", function() if ForeverEnchanter then ForeverEnchanter.PostOne("General") end end },
    { "button", "Trade", function() if ForeverEnchanter then ForeverEnchanter.PostOne("Trade") end end },
    { "button", "Yell", function() if ForeverEnchanter then ForeverEnchanter.PostOne("Yell") end end },
    { "button", "Say", function() if ForeverEnchanter then ForeverEnchanter.PostOne("Say") end end },
    -- same macro as the bar's Star button (star on you + yellow world marker at the cursor)
    { "macro", "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14|t Star", "/tm [@player] !1\n/wm [@cursor] 5" },
    { "button", "Scan enchants", slash("FOREVERENCHANTER", "scan") },
    { "button", "Print settings", slash("FOREVERENCHANTER", "list") },
  } },

  -- HunterTrackAssist only loads for hunters; its own window lists the same toggles.
  { name = "HunterTrackAssist", open = function() if HunterTrackAssist then HunterTrackAssist.Toggle() end end,
    openLabel = "Open Hunter options", options = (function()
      local o = {}
      for _, def in ipairs({ { "tracking", "Tracking reminder" }, { "trueshot", "Trueshot Aura reminder" },
        { "mark", "Hunter's Mark reminder" }, { "rapid", "Rapid Recuperation reminder (combat, 2s or less)" },
        { "clickthrough", "Click-through icons (tracking stays clickable)" }, { "minimap", "Minimap button" } }) do
        o[#o + 1] = { "check", def[2],
          function() return HunterTrackAssist and HunterTrackAssist.Get(def[1]) end,
          function(v) if HunterTrackAssist then HunterTrackAssist.Set(def[1], v) end end }
      end
      o[#o + 1] = { "button", "Test mode", function() if HunterTrackAssist then HunterTrackAssist.Test() end end }
      o[#o + 1] = { "button", "Reset icon positions", function() if HunterTrackAssist then HunterTrackAssist.Reset() end end }
      return o
    end)() },

  { name = "LFGFilter", open = slash("LFGFILTER"), options = {
    { "check", "Show player zone on listings",
      function() return LFGFilterDB and LFGFilterDB.opts and LFGFilterDB.opts.zones end,
      function() SlashCmdList.LFGFILTER("zones") end },
    { "button", "Toggle debug", slash("LFGFILTER", "debug") },
  } },

  { name = "YouLose", options = {
    { "check", "Slot machine + \"You lose!\" when you use a consumable",
      function() return YouLose and YouLose.Get() end,
      function(v) if YouLose then YouLose.Set(v) end end },
    { "button", "Play it", function() if YouLose then YouLose.Test() end end },
  } },

  { name = "WaterBeg", options = {
    { "check", "Beg mages for water",
      function() return WaterBegDB and WaterBegDB.enabled end,
      function() SlashCmdList.WATERBEG("") end },
    { "check", "Show the on-screen Water button (off = use the tick above)",
      function() return WaterBegDB and not WaterBegDB.hideButton end,
      function() SlashCmdList.WATERBEG("button") end },
    { "edit", "Whisper to the mage", wb("msg"), wbSet("msg") },
    { "edit", "Thank-you (empty = none)", wb("thanks"), wbSet("thanks") },
    { "number", "Ask when water below", wb("min"), wbSet("min") },
    { "number", "Re-ask same mage after (min)", wb("cooldown"), wbSet("cooldown") },
  } },
}
