out("Loaded KNGL's utility functions!")
-- Version 1.0

-- file variables
local kngl_utils = {}
local mod_log_filename = "kngl_mod_log.txt"
local local_fn = "FROM kngl_utils.lua: "

--- @function mod_log
--- @description writes my own logs into my own file rather than using out for the standard ca logs. Based on: https://tw-modding.com/wiki/Lua:Debugging
--- @text actual text to write out
--- @log_origin argument given should be the filename, where the functions is called from
function kngl_utils.mod_log(text, log_origin)
    local log_file = io.open(mod_log_filename, "a+")
    if log_file == nil then
        out("ERROR in mod_log: log file could not be opened!")
        return
    end
    if type(text) == "string" and type(log_origin) == "string" then
        log_file:write(log_origin.. text.." \n")
    else
        log_file:write(log_origin.. "ERROR: Arguments for mod_log function must be of type STRING! \n")
    end
    log_file:close()
end

--- @function is_substring
--- @description Find the string sub_s in string s as substring, returns a boolean
--- @s String that is searched
--- @sub_s Substring that is searched for
function kngl_utils.is_substring(s, sub_s)
    local s_len = #s
    local sub_len = #sub_s

    if sub_len == 0 then
        kngl_utils.mod_log("MATCH FOUND, but only since substring was EMPTY!!!", local_fn)
        return true
    end

    -- slide a pointer over the string s
    for i = 1, s_len - sub_len + 1 do
        if s:sub(i, i + sub_len - 1) == sub_s then
            --mod_log("Proper MATCH for substring '" .. sub_s .. "' found at index " .. tostring(i), local_fn)
            return true
        end
    end
    return false
end

--- @function battle_vec_to_2d_string
--- @description Get the x(east-west) and z(north-south) of a given battle vector and return the string "x,y"
function kngl_utils.battle_vec_to_2d_string(battle_vec)
    local x = battle_vec:get_x()
    local z = battle_vec:get_z()
    return x .. "," .. z
end

--- @function string_2d_to_2val
--- @description Get a string "x,z", return two numbers x,z
function kngl_utils.string_2d_to_2val(xz_str)
    local x, z = string.match(xz_str or "", "^%s*([^,]+)%s*,%s*([^,]+)%s*$") -- got the regex from ai, might wanna check/test some more
    if x and z then
        return tonumber(x), tonumber(z)
    end
    kngl_utils.mod_log("ERROR: xz_string can't be split into two numbers!", local_fn)
    return nil, nil
end


--- @function get_SUs_of_type
--- @description Search all sunits for any sunit of a given unit type string, return all as a script_units object
function kngl_utils.get_SUs_of_type(unit_type)
    kngl_utils.mod_log("Starting search for units of type " .. unit_type, local_fn)
    local target_SUs = script_units:new(unit_type)
    -- iterate through each unit of each army of each alliance to check for type
    for i=1, bm:alliances():count() do
        for j=1, bm:alliances():item(i):armies():count() do
            for k=1, bm:alliances():item(i):armies():item(j):units():count() do
                local cur_unit = bm:alliances():item(i):armies():item(j):units():item(k)
                local u_type = cur_unit:type()
                --kngl_utils.mod_log("Alliance Nr: " .. i .. " Army Nr: " .. j .. " Unit Nr: " .. k .. " Unit Type: " .. u_type, local_fn)
                if unit_type == u_type then
                    kngl_utils.mod_log("Successfully found a matching unit at Alliance Nr: " .. i .. " Army Nr: " .. j .. " Unit Nr: " .. k, local_fn)
                    target_SUs:add_sunits(script_unit:new(cur_unit))
                end
            end
        end
    end
    kngl_utils.mod_log("Found " .. target_SUs:count() .. " unit of type " .. unit_type, local_fn)
    return target_SUs
end

kngl_utils.mod_log("Successfully loaded kngl_utils file!", local_fn)

return kngl_utils