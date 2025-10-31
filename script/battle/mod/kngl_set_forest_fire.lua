out("Executing KNGL's Battle Mod Script!")
package.path = package.path .. ";data/script/other/mod/?.lua"
out("PACKAGE.PATH: " .. package.path)
local kngl_utils = require ("kngl_utils")
local mod_log = kngl_utils.mod_log
--local bv_to_2dstr = kngl_utils.battle_vec_to_2d_string
--local str2d_to_2val = kngl_utils.string_2d_to_2val
local kngl_fire_grid = require ("kngl_fire_grid")



-- file constants
local local_fn = "FROM kngl_set_forest_fire.lua: "
local set_forest_fire_ability = "kngl_forest_fire_ability"
local fire_wisp_summon_ability = "kngl_spread_fire_summon"           -- name of the special ability which summons a spirit with the actual forest fire vortex ability
local fire_vortex_ability = "kngl_forest_fire_spread_ability"
local fire_seed_unit = "sff_fire_seed_summon"
local fire_wisp_unit = "kngl_spread_fire_spirit"
local grid_size = 20                                            -- Size of the grid (should be set to diameter of vortex), ALSO IN FIRE GRID FILE
local spread_period = 5000                                      -- period in ms, when the possibility of spreading existing fires is checked
local spread_base_chance = 0.2                                  -- base chance a given fireseed spreads to a new cell

-- file variables
local sff_users -- script_units object containing all set fire ability users. Calculated once at battle start.
local spread_fire_summons -- script_units object containing all spread fire spirits. Recalculated, whenever the spread fire summon ability is used.
local number_of_set_fires = 0 -- counts the number of active fires
local fireseeds = {} -- contains the forest fire seeds that have started a fire via fireseeds[su_id]=su
local firestart_times = {} -- table with sunits_ui_id as key and a table of times as value
local firestart_positions = {} -- table with fire_ids (sunits_ui_id + firestart count) as key, and a table of positions as value
-- TODO Is this table only meant for starting positions? Then change to 1D table, else register all fires here?


-----------------------------------------------------------------FUNCTIONS-----------------------------------------------------------------

---@function get_cell_for_pos
---@description Get the cell value for the given coordinate value
local function get_cell_val(coordinate)
    return math.floor(coordinate/grid_size)
end

--- @function get_sff_users
--- @description Return a script_units object containing all (script_)units that "own" my ability
local function get_sff_users()
    local ability_users = script_units:new("forest_fire_users")
    -- iterate through each unit's abilities of each army of each alliance to check for owned ability
    mod_log("Number of Alliances " .. bm:num_alliances(), local_fn)
    for i=1, bm:num_alliances() do
        mod_log("Alliance Nr: " .. i, local_fn)
        for j=1, bm:num_armies_in_alliance(i) do
            mod_log("Army Nr: " .. j, local_fn)
            local army_script_units = bm:get_scriptunits_for_army(i, j)
            if army_script_units then
                for k=1, army_script_units:count() do
                    mod_log("Unit Nr: " .. k, local_fn)
                    local cur_sunit = army_script_units:item(k)
                    local abilities = cur_sunit.unit:owned_non_passive_special_abilities()
                    if abilities then
                        for l=1, #abilities do
                            mod_log("Name of ability nr " .. l ..": " .. abilities[l], local_fn)
                            if abilities[l] == "kngl_forest_fire_ability" then
                                mod_log("Successfully found an sff unit! Unitnr: " .. k, local_fn)
                                ability_users:add_sunits(cur_sunit)
                            end
                        end
                    else
                        mod_log("No abilities found!")
                    end
                end 
            end
        end
    end
    return ability_users
end

--- @function register_new_fires
--- @description Checks if the possible firestarters have already been registered, if not, add a new time to the table and return the actual firestarters
local function register_new_fires(possible_firestarters)
    local real_firestarters = {}
    local cur_time = bm:time_elapsed_ms()
    mod_log("Attempting to register new firestarters, current time is " .. cur_time, local_fn)
    if #possible_firestarters>0 then
        -- go through all possible firestarters to check if they have already been recently registered, if not, add them
        for i=1, #possible_firestarters do
            local cur_sunit = possible_firestarters[i]
            local cur_sunit_id = cur_sunit.unit:unique_ui_id()
            mod_log("Looking at firestart time for unit: " .. cur_sunit_id, local_fn)
            -- add sunit to firestart_times(if not already there)
            if firestart_times[cur_sunit_id] == nil then
                firestart_times[cur_sunit_id]  = {}
            end
            -- check times of the sunit in firestart_times for current time
            local already_recorded = false
            for _,k in ipairs(firestart_times[cur_sunit_id]) do
                -- checks if no prior recorded time was within 5seconds of now
                if k > (cur_time-5000) then
                    mod_log("A recent firestart time was already recorded for unit " .. cur_sunit_id, local_fn)
                    already_recorded = true
                end
            end
            if not already_recorded then
                -- add new time to firestart_times and add cur_sunit to real_firestarters
                mod_log("New firestart time added for " .. cur_sunit_id, local_fn)
                table.insert(firestart_times[cur_sunit_id], cur_time)
                table.insert(real_firestarters, cur_sunit)
            end
        end
    else
        mod_log("No possible firestarter found, hence no pre-recorded times were checked", local_fn)
    end
    return real_firestarters
end

--- @function check_for_firestarts
--- @description Checks all sff users for two attributes(bound_fire_demon and knight) temporarily assigned to the caster after casting sff, returns a table of all firestarting units
local function check_for_firestarts()
    mod_log("Checking for firestarts", local_fn)
    local firestarter_sunits = {}
    if sff_users:count()>0 then
        for i=1, sff_users:count() do
            local cur_sunit = sff_users:item(i)
            mod_log("Looking at unit: " .. cur_sunit.unit:unique_ui_id(), local_fn)
            if cur_sunit.unit:has_attribute("bound_fire_daemon") and cur_sunit.unit:has_attribute("knight") then
                mod_log("Found a firestarter! Unit unique UI ID: " .. cur_sunit.unit:unique_ui_id(), local_fn)
                table.insert(firestarter_sunits, cur_sunit)
            else
                mod_log("Unit " .. cur_sunit.unit:unique_ui_id() .. " was not a firestarter", local_fn)
            end
        end
    end
    return firestarter_sunits
end

--- @function spawn_fire_spirit
--- @description summons a firespirit at the given position string("x,z") which owns the actual fire vortex ability
local function spawn_fire_spirit(pos_str, firestarter_su)
    local x, z = kngl_utils.str2d_to_2val(pos_str)
    if x and z then
        local y = bm:get_terrain_height(x, z)
        mod_log("Spawning the fire cell at x=" .. x .. ", y=" .. y .. ", z=" .. z, local_fn)
        local bv_pos = battle_vector:new(x, y, z)
        local bv_dir = battle_vector:new(1.0, 0.0, 1.0)

        local spread_usable = firestarter_su.unit:can_perform_special_ability(fire_wisp_summon_ability)
        if spread_usable then
            firestarter_su.uc:perform_special_ability_ground(fire_wisp_summon_ability, bv_pos)
            mod_log("Spread Fire Spirit spawned at location " .. v_to_s(bv_pos), local_fn)
        else
            mod_log("Spread Fire Summon not usable... No Spread Fire Spirit spawned!!!", local_fn)
        end   
    else
        mod_log("ERROR: Could not get x and z coordinates to spawn vortex!", local_fn)
    end
end

--- @function spawn_fire_wisp
--- @description summons a firewisp(which owns the fire vortex ability) at the given position x, z via the given scriptunit
local function spawn_fire_wisp(x, z, firestarter_su)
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
    local su_id = firestarter_su.unit:unique_ui_id()
    local new_fire_bv = firestarter_su.unit:position()
    -- mod_log("Starting new fire for unit " .. su_id .. " at position " .. v_to_s(new_fire_bv), local_fn)
    local x = get_cell_val(new_fire_bv:get_x())
    local z = get_cell_val(new_fire_bv:get_z())
    mod_log("Attempting to call the create fire cell method for x: " .. x .. ", z: " .. z .. ", and source id: " .. su_id, local_fn)
    kngl_fire_grid.start_new_fire(x, z, su_id)
    fireseeds[su_id] = firestarter_su -- TODO Replace with Fireseed later
    -- spawn the spread fire wisp that actually casts the forest fire vortex
    spawn_fire_wisp(x*20, z*20, firestarter_su)
end

--- @function firestart
--- @description function called(via timed callback), iff sff was executed. Determines if a fire was started and executes the corresponding steps to start it.
local function firestart()
    local possible_firestarters = check_for_firestarts()
    local confirmed_firestarters = register_new_fires(possible_firestarters)
    for i=1, #confirmed_firestarters do
        start_new_fire(confirmed_firestarters[i])
        number_of_set_fires = number_of_set_fires + 1
    end
    mod_log("Number of set fires: " .. number_of_set_fires, local_fn)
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
                -- summon:take_control() TODO re-enable
                summon:set_enabled(false, true) -- hides the unit and refreshes the unit card's visibilty
                mod_log("Found a living summon! Unit unique UI ID: " .. summon.unit:unique_ui_id(), local_fn)
                local can_perf = summon.unit:can_perform_special_ability(fire_vortex_ability)
                if can_perf then
                    local pos = summon.unit:position()
                    summon.uc:perform_special_ability_ground(fire_vortex_ability, pos) -- TODO specify direction?
                    mod_log("Successfully spawned a fire vortex for the unit", local_fn)
                    vortex_ctr = vortex_ctr + 1
                else
                    mod_log("Failed to spawn a vortex for a living fire spirit!!!", local_fn)
                end   
                summon:kill(true) -- kills the unit without spawning a corpse
                -- table.insert(firestarter_sunits, cur_sunit) TODO register the fire spread somewhere, better new table cause double source registry?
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
                        --seed_su:set_enabled(false, true) TODO Re-enabled
                        --seed_su:take_control()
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
            spawn_fire_vortex() -- TODO does this create a race condition issue???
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
sff_users = get_sff_users() -- get all units that have the set forest fire ability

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
