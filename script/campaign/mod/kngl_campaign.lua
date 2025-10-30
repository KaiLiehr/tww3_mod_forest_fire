out("Executing KNGL's Campaign Mod Script!")
package.path = package.path .. ";data/script/other/mod/?.lua"
out("PACKAGE.PATH: " .. package.path)
local kngl_utils = require ("kngl_utils")
local mod_log = kngl_utils.mod_log
-- file variables
local local_fn = "FROM kngl_campaign.lua: "
local faction_name = "?"

--- @function log_new_campaign
--- @description Log that a new campaign was started
local function log_new_campaign()
    mod_log("New Campaign started!", local_fn)
end

--- @function log_campaign_loaded
--- @description Log that a campaign was loaded(be it from a save or after a battle)
local function log_campaign_loaded()
    mod_log("----------------------------------------------------CAMPAIGN_LOADED----------------------------------------------------", local_fn)
    local player_faction = cm:get_local_faction() -- TODO: Does this work in multiplayer with simultaneous turns?
    faction_name = player_faction:name()
    mod_log("Playing as "  ..faction_name, local_fn)
end


cm:add_first_tick_callback(log_campaign_loaded);
cm:add_first_tick_callback_new(log_new_campaign);

-- log each human controlled faction turn start
core:add_listener(
    "kngl_human_turn_start",
    "FactionTurnStart",
    function(context)
        return context:faction():is_human()
    end,
    function(context)
        local cur_turn = cm:turn_number()
        local cur_faction = context:faction():name()
        mod_log("TURN: " .. cur_turn .. " PLAYER FACTION: " .. cur_faction, local_fn)
    end,
    true
);