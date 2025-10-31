out("Executing KNGL's Battle Mod Script!")
package.path = package.path .. ";data/script/other/mod/?.lua"
out("PACKAGE.PATH: " .. package.path)
local kngl_utils = require ("kngl_utils")
local mod_log = kngl_utils.mod_log
local kngl_fire_grid = require ("kngl_fire_grid")



-- file constants
local local_fn = "FROM kngl_set_forest_fire.lua: "
local set_forest_fire_ability = "kngl_forest_fire_ability"
local fire_wisp_summon_ability = "kngl_spread_fire_summon"           -- name of the special ability which summons a spirit with the actual forest fire vortex ability
local fire_vortex_ability = "kngl_forest_fire_spread_ability"
local fire_seed_unit = "sff_fire_seed_summon"
local fire_wisp_unit = "kngl_spread_fire_spirit"
local grid_size = 20                                            -- Size of the grid (should be set to diameter of vortex), ALSO IN FIRE GRID FILE
local spread_period = 10000                                      -- period in ms, when the possibility of spreading existing fires is checked
local spread_base_chance = 0.2                                  -- base chance a given fireseed spreads to a new cell

-- file variables
local spread_fire_summons -- script_units object containing all spread fire spirits. Recalculated, whenever the spread fire summon ability is used.
local fireseeds = {} -- contains the forest fire seeds that have started a fire via fireseeds[su_id]=su


-----------------------------------------------------------------FUNCTIONS-----------------------------------------------------------------

---@function get_cell_for_pos
---@description Get the cell value for the given coordinate value
local function get_cell_val(coordinate)
    return math.floor(coordinate/grid_size)
end


--- @function spawn_fire_wisp
--- @description summons a firewisp(which owns the fire vortex ability) at the given position x, z via the given scriptunit
local function spawn_fire_wisp(x, z, firestarter_su)
    firestarter_su:take_control()
    local y = bm:get_terrain_height(x, z)
    mod_log("Spawning the fire wisp at x=" .. x .. ", y=" .. y .. ", z=" .. z, local_fn)
    local bv_pos = battle_vector:new(x, y, z)
    local spread_usable = firestarter_su.unit:can_perform_special_ability(fire_wisp_summon_ability)
    if spread_usable then
        mod_log("Attempting to make su " .. firestarter_su.unit:unique_ui_id() .. " use his summon wisp ability!", local_fn)
        firestarter_su.uc:perform_special_ability_ground(fire_wisp_summon_ability, bv_pos)
        mod_log("Successfully spawned fire wisp!", local_fn)
    else
        mod_log("Spread Fire Summon not usable... No Spread Fire wisp spawned!!!", local_fn)
    end   
end


--- @function start_new_fire
--- @description Register the fire cell corresponding to the fireseed's location and spawn a fire spirit there
local function start_new_fire(firestarter_su)
    firestarter_su:take_control()
    local su_id = firestarter_su.unit:unique_ui_id()
    local new_fire_bv = firestarter_su.unit:position()
    -- mod_log("Starting new fire for unit " .. su_id .. " at position " .. v_to_s(new_fire_bv), local_fn)
    local x = get_cell_val(new_fire_bv:get_x())
    local z = get_cell_val(new_fire_bv:get_z())
    mod_log("Attempting to call the create fire cell method for x: " .. x .. ", z: " .. z .. ", and source id: " .. su_id, local_fn)
    kngl_fire_grid.start_new_fire(x, z, su_id)
    fireseeds[su_id] = firestarter_su
    -- spawn the spread fire wisp that actually casts the forest fire vortex
    spawn_fire_wisp(x*20, z*20, firestarter_su)
end


--- @function spawn_fire_vortex
--- @description Go through the list of summoned fire spirits and check if they are still alive. If so, hide them, use their ability on themselves, and, finally, kill them.
local function spawn_fire_vortex()
    mod_log("Checking for living spread fire summons..", local_fn)
    local num_summons = spread_fire_summons:count() -- done cause spread_fire_summons might gain a newly appended summon while the function runs
    local vortex_ctr = 0
    if num_summons > 0 then
        for i=1, num_summons do
            local summon = spread_fire_summons:item(i)
            if summon.unit:number_of_men_alive() > 0 then
                summon:take_control()
                summon:set_enabled(false, true) -- hides the unit and refreshes the unit card's visibilty
                mod_log("Found a living summon! Unit unique UI ID: " .. summon.unit:unique_ui_id(), local_fn)
                local can_perf = summon.unit:can_perform_special_ability(fire_vortex_ability)
                if can_perf then
                    local pos = summon.unit:position()
                    summon.uc:perform_special_ability_ground(fire_vortex_ability, pos)
                    mod_log("Successfully spawned a fire vortex for the unit", local_fn)
                    vortex_ctr = vortex_ctr + 1
                else
                    mod_log("Failed to spawn a vortex for a living fire spirit!!!", local_fn)
                end   
                summon:kill(true) -- kills the unit without spawning a corpse
            end
        end
        mod_log("Number of new fire vortices started " .. vortex_ctr, local_fn)
    else
        mod_log("Not a single fire vortex cast, as there are 0 spread fire spirits(whether dead or alive!)!", local_fn)
    end
end

-- COMMAND HANDLER: for detecting use of certain special abilities
function sff_special_ability_command_handler(event)
    local event_name = event:get_name()
    if event_name == "Special Ability" then
        local s1 = event:get_string1()
        mod_log("The command handler detected a special ability event: " .. s1, local_fn)

        -- If the set forest fire ability was used, update the fire_seeds SUs object and spawn a fire wisp at the location of every new seed
        if s1 == set_forest_fire_ability then
            mod_log("Proceeding to search for summoned fire seeds!", local_fn)
            local all_fire_seeds = kngl_utils.get_SUs_of_type(fire_seed_unit)
            local found_seed = false
            local num_seeds = all_fire_seeds:count()
            if num_seeds <= 0 then
                mod_log("ERROR: A set forest fire ability use was registered but no fire seed can be found!!!", local_fn)
            else
                for i=1, num_seeds do
                    local seed_su = all_fire_seeds:item(i)
                    local seed_id = seed_su.unit:unique_ui_id()
                    if not fireseeds[seed_id] then
                        seed_su:take_control()
                        seed_su:set_enabled(false, true)
                        mod_log("Successfully found a new fireseed with unit ID " .. seed_id, local_fn)

                        start_new_fire(seed_su)
                        found_seed = true
                    end
                end
            end
            if not found_seed then
                mod_log("ERROR: A set forest fire ability use was registered but NO NEW fire seed can be found!!!", local_fn)
            end
        end

        -- If the summon spread fire spirit ability was used, update the spread_fire_summons SUs object and call the spawn_fire_vortex function
        if s1 == fire_wisp_summon_ability then
            mod_log("Proceeding to search for summoned fire wisps!", local_fn)
            spread_fire_summons = kngl_utils.get_SUs_of_type(fire_wisp_unit)
            spawn_fire_vortex()
        end

    end
end

-- Spread fire function called periodically via recurring callback
local function spread_fire()
    mod_log("Spread fire function called(via periodic cb)!", local_fn)
    if not fireseeds then
        mod_log("Fireseeds is empty, hence no spread!", local_fn)
        return
    end
    for su_id, seed_su in pairs(fireseeds) do
        local available_cells = kngl_fire_grid.get_virgin_forest_nr(su_id)
        if available_cells > 0 and math.random() < spread_base_chance * (1.0 + available_cells/5) then
            mod_log("Alea iacta est, let one of unit-" .. su_id .. "'s available cells(" .. available_cells .. ") burn!", local_fn)
            local x, z = kngl_fire_grid.spread_fire_cell(su_id)
            spawn_fire_wisp(x, z, seed_su)
        end
    end
end

-----------------------------------------------------------------EXECUTIONS-----------------------------------------------------------------

mod_log("----------------------------------------------------NEW_BATTLE----------------------------------------------------", local_fn)
mod_log("Starting KNGL Set Forest Fire Mod's main Battle Script!!!", local_fn)

-- register a command handler for the summon spread fire spirit ability --TODO Check if this catches ai intrinsic ability casts? If so, retire the LClick listener
bm:register_command_handler("sff_special_ability_command_handler")

-- timer to check if existing forest fires should be spread
bm:repeat_callback(spread_fire, spread_period, "sff_spread_callback")


-- OLD Code
--[[mod_log("Adding a persistent Left-Click listener for detecting usage of the 'Set Forest Fire' special ability!", local_fn)
-- listener that executes iff the ability 'Set Forest Fire' was used
core:add_listener(
    "LClick_set_forest_fire",
    "ComponentLClickUp",
    function (context)
        --mod_log("LClick detected: " .. context.string, local_fn)
        if kngl_utils.is_substring(context.string, "button_ability") then              -- checks if an ability button was pressed
            local ui_comp = UIComponent(context.component)
            local img_p = tostring(ui_comp:GetImagePath())
            mod_log("Image Path " .. img_p, local_fn)
            if kngl_utils.is_substring(img_p, "kngl_set_forest_fires_icon") then       -- checks if the button was my ability button via looking at the icon name
                local cur_state = ui_comp:CurrentState()
                mod_log("State of UI Element: " .. cur_state, local_fn)
                if cur_state == "hover" then                                -- checks if the ability is usable (i.e. not on cooldown, already being cast, etc.)
                    return true
                end
            end
        end
        return false
    end,
    function(context)
        mod_log("LClick_set_forest_fire EXECUTION on " .. context.string, local_fn)
        bm:callback(firestart, 1000)
    end,
    true
); ]]
