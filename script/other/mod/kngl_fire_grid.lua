out("Executing KNGL's Fire Grid Mod Script!")
local kngl_utils = require ("kngl_utils")
local mod_log = kngl_utils.mod_log



-- file constants
local local_fn = "FROM kngl_fire_grid.lua: "
local grid_size = 20                                            -- Size of the grid (should be set to diameter of vortex), ALSO IN BATTLE SCRIPT FILE!!!

-- file variables
local kngl_fire_grid = {}               -- table to export the file's functions
local all_cells = {}                    -- table to list all firecells by id [id] = FireCell
local cell_grid = {}                    -- table to connect a grid to a firecell ["xcell_zcell"] = firecell_id
local virgin_forest = {}                -- table to list unburnt forest grid cells next to an existing fire by [caster_id] = {firecell_id, firecell_id, ...}
local next_fire_id = 1

-----------------------------------------------------------------FUNCTIONS-----------------------------------------------------------------

-- Delete a cellID from the virgin_forest table (if it even was in there)
local function remove_cell_from_virgin_forest(cID)
    local cell = all_cells[cID]
    if virgin_forest[cell.caster_id] then
        for i, forest_cell_id in ipairs(virgin_forest[cell.caster_id]) do
            if forest_cell_id == cID then
                table.remove(virgin_forest[cell.caster_id], i)
                mod_log("Found and removed cell ID " .. cID .. " in virgin_forest table of caster ID " .. cell.caster_id, local_fn)
                break
            end
        end
    end
end


--- Creates a new cell and registers it to fire_cells, fire_grid, virgin_forest.
---@param x number
---@param z number
---@param caster string
local function create_fire_cell(x, z, caster, set_on_fire)
    mod_log("Creating and registering a new fire cell at (" .. x .. ", " .. z .. ") for caster unit " .. caster, local_fn)
    local id = next_fire_id
    next_fire_id = next_fire_id + 1
    -- mod_log("Fire cell id: " .. id, local_fn)

    -- determine ground type at cell position
    local pos = v_to_ground(v(x*grid_size, 0, z*grid_size))
    local cell_terrain = bm:ground_type(pos)
    mod_log("Ground type of cell at position " .. v_to_s(pos) .. " is " .. cell_terrain, local_fn)
    local is_forest = false
    if cell_terrain == "forest" then
        is_forest = true
    end
    
    local cell = {
        id = id,
        x = x,
        z = z,
        is_forest = is_forest,
        on_fire = set_on_fire,
        caster_id = caster,
    }

    -- register newly created cells into the relevant tables
    all_cells[id] = cell
    local cell_string = tostring(x) .. "_" .. tostring(z)
    cell_grid[cell_string] = id
    --mod_log("Registered cell into all_cells and cell_grid tables", local_fn)
    if is_forest and not set_on_fire then
        if not virgin_forest[caster] then
            virgin_forest[caster] = {}
        end
        table.insert(virgin_forest[caster], id)
        --mod_log("Found an unburnt forest cell, registering it into virgin_forest table.", local_fn)
    end
    return cell.id
end

-- given an existing cell, check if its 4 neighbours (NSEW) already exist, if not, create them
local function register_neighbours(cID)
    local center_cell = all_cells[cID]
    mod_log("Registering neighbours for cell " .. cID, local_fn)
    local n_north = tostring(center_cell.x - 1) .. "_"  .. tostring(center_cell.z)
    local n_south = tostring(center_cell.x + 1) .. "_"  .. tostring(center_cell.z)
    local n_east = tostring(center_cell.x) .. "_"  .. tostring(center_cell.z - 1)
    local n_west = tostring(center_cell.x) .. "_"  .. tostring(center_cell.z + 1)

    local new_cell_id = 0
    if not cell_grid[n_north] then
        new_cell_id = create_fire_cell(center_cell.x - 1, center_cell.z, center_cell.caster_id, false)
        mod_log("Created and registered a northern neighbour, id: " .. new_cell_id, local_fn)
    end
    if not cell_grid[n_south] then
        new_cell_id = create_fire_cell(center_cell.x + 1, center_cell.z, center_cell.caster_id, false)
        mod_log("Created and registered a southern neighbour, id: " .. new_cell_id, local_fn)
    end
    if not cell_grid[n_east] then
        new_cell_id = create_fire_cell(center_cell.x, center_cell.z - 1, center_cell.caster_id, false)
        mod_log("Created and registered a eastern neighbour, id: " .. new_cell_id, local_fn)
    end
    if not cell_grid[n_west] then
        new_cell_id = create_fire_cell(center_cell.x, center_cell.z + 1, center_cell.caster_id, false)
        mod_log("Created and registered a western neighbour, id: " .. new_cell_id, local_fn)
    end
end


-- returns the number of virgin_forest cells for a given caster_id
function kngl_fire_grid.get_virgin_forest_nr(caster_id)
    if not virgin_forest[caster_id] then
        return 0
    else
        return #virgin_forest[caster_id]
    end
end


-- called by battle script, when a new fire was started, to register it as a cell on fire(if not already registered) and register neighbouring cells too
function kngl_fire_grid.start_new_fire(x, z, caster)
    -- Check if cell already existed and if so change on fire to true and change the caster and drop it from virgin forest if there
    local cell_string = tostring(x) .. "_" .. tostring(z)
    --mod_log("Attempting to start a new fire at cell postition: " .. cell_string, local_fn)
    if cell_grid[cell_string] then
        local cID = cell_grid[cell_string]
        mod_log("Cell already registered with cell ID: " .. cID, local_fn)
        local cell = all_cells[cID]
        if cell.on_fire then
            mod_log("Cell was already on fire, no new fire started!", local_fn)
        else
            remove_cell_from_virgin_forest(cID)
            cell.caster_id = caster
            cell.on_fire = true
            mod_log("Cell removed from virgin_forest and set on fire!", local_fn)
        end
    else -- Cell did not exist: Create and register new cell, set on fire, if necessary create neighbouring cells
        local cID = create_fire_cell(x, z, caster, true)
        mod_log("Successfully created a new cell and set it on fire with cell ID: " .. cID, local_fn)
        register_neighbours(cID)
    end
end


-- called by battle script, when an existing forest fire should be expanded, choose a random virgin forest cell of the caster, turn it on and register neighbours
function kngl_fire_grid.spread_fire_cell(caster)
    local vf_id = math.random(kngl_fire_grid.get_virgin_forest_nr(caster))
    local cID = virgin_forest[caster][vf_id]
    local cell = all_cells[cID]
    remove_cell_from_virgin_forest(cID)
    cell.on_fire = true
    register_neighbours(cID)
    mod_log("Set cell " .. cID .. " on fire for caster " .. caster, local_fn)
    return cell.x * 20, cell.z * 20
end


mod_log("Successfully loaded kngl_fire_grid file!", local_fn)

return kngl_fire_grid