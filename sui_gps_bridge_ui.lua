-- SuperUI / LuaExtended GPS callback bridge v9.
-- Intercepts ONLY SuperUI's existing PAUSE_MAP_CURSOR -> hud_gps_cursor_update
-- subscription, forwards the original callback, and then normalizes the GPS
-- flag into Hud_map.gps_active when that table is visible in this UI context.
-- No SuperUI source files are modified.

local PREFIX = "[SUI_GPS_BRIDGE][UI] "
local DATAITEM = "PAUSE_MAP_CURSOR"
local ORIGINAL_CALLBACK = "hud_gps_cursor_update"
local BRIDGE_CALLBACK = "sui_gps_bridge_hud_cursor_update"
local STATUS_CALLBACK = "sui_gps_bridge_status"

if _G.__sui_gps_bridge_v9_loaded == true then
    if type(debug_print) == "function" then
        pcall(debug_print, PREFIX .. "duplicate load ignored")
    end
    return
end
_G.__sui_gps_bridge_v9_loaded = true

local original_subscribe = vint_dataitem_add_subscription
local original_hud_callback = nil
local callback_count = 0
local last_gps = nil
local last_hud_value = nil
local registration_count = 0

local function log(message)
    local line = PREFIX .. tostring(message)
    if type(debug_print) == "function" then
        pcall(debug_print, line)
    elseif type(print) == "function" then
        pcall(print, line)
    end
end

local function normalize_gps(value)
    return value == true or value == 1
end

local function read_cursor(di_h)
    if type(vint_dataitem_get) ~= "function" then
        return false, nil, nil, nil, "vint_dataitem_get unavailable"
    end
    local ok, x, y, gps = pcall(vint_dataitem_get, di_h)
    if not ok then
        return false, nil, nil, nil, tostring(x)
    end
    return true, x, y, gps, nil
end

_G[BRIDGE_CALLBACK] = function(di_h)
    callback_count = callback_count + 1

    -- Preserve SuperUI's original callback first.
    local original_ok = false
    local original_error = "original callback unavailable"
    if type(original_hud_callback) == "function" then
        original_ok, original_error = pcall(original_hud_callback, di_h)
    end

    -- Read the same dataitem and normalize both Lua booleans and numeric flags.
    local read_ok, cursor_x, cursor_y, gps_raw, read_error = read_cursor(di_h)
    local gps_active = false
    if read_ok then
        gps_active = normalize_gps(gps_raw)
    end

    -- This runs as the replacement for SuperUI's HUD callback. If Hud_map is
    -- not visible in this UI Lua environment, leave SuperUI's original result
    -- untouched and report it clearly instead of guessing or crashing.
    local hud_map = _G.Hud_map
    if read_ok and type(hud_map) == "table" then
        local previous = hud_map.gps_active
        hud_map.gps_active = gps_active
        last_hud_value = hud_map.gps_active
        log("CALLBACK count=" .. tostring(callback_count) ..
            " x=" .. tostring(cursor_x) ..
            " y=" .. tostring(cursor_y) ..
            " gps_raw=" .. tostring(gps_raw) ..
            " normalized=" .. tostring(gps_active) ..
            " original_ok=" .. tostring(original_ok) ..
            " hud_map=table previous=" .. tostring(previous) ..
            " now=" .. tostring(hud_map.gps_active))
    else
        last_hud_value = "unavailable"
        if not read_ok then
            log("CALLBACK count=" .. tostring(callback_count) ..
                " READ_ERROR=" .. tostring(read_error) ..
                " original_ok=" .. tostring(original_ok) ..
                " original_error=" .. tostring(original_error))
        else
            log("CALLBACK count=" .. tostring(callback_count) ..
                " gps_raw=" .. tostring(gps_raw) ..
                " normalized=" .. tostring(gps_active) ..
                " original_ok=" .. tostring(original_ok) ..
                " HUD_MAP_UNAVAILABLE type=" .. tostring(type(hud_map)))
        end
    end

    if not original_ok then
        log("ORIGINAL_CALLBACK_ERROR " .. tostring(original_error))
    end
    if read_ok then
        last_gps = gps_active
    end
end

_G[STATUS_CALLBACK] = function()
    local hud_map = _G.Hud_map
    local current = "unavailable"
    if type(hud_map) == "table" then
        current = tostring(hud_map.gps_active)
    end
    log("STATUS callbacks=" .. tostring(callback_count) ..
        " registrations=" .. tostring(registration_count) ..
        " last_gps=" .. tostring(last_gps) ..
        " last_hud_value=" .. tostring(last_hud_value) ..
        " current_Hud_map_gps=" .. current)
    return true
end

local function hooked_subscribe(dataitem, event, callback_name)
    if dataitem == DATAITEM and event == "update" and callback_name == ORIGINAL_CALLBACK then
        registration_count = registration_count + 1
        local callback = _G[ORIGINAL_CALLBACK]
        if type(callback) ~= "function" then
            log("WRAP_SKIPPED original callback is not global; preserving original subscription")
            return original_subscribe(dataitem, event, callback_name)
        end

        original_hud_callback = callback
        local ok, result = pcall(original_subscribe, dataitem, event, BRIDGE_CALLBACK)
        if ok then
            log("WRAP_REGISTERED dataitem=" .. DATAITEM ..
                " original=" .. ORIGINAL_CALLBACK ..
                " replacement=" .. BRIDGE_CALLBACK ..
                " original_is_global=true registration=" .. tostring(registration_count))
            return result
        end

        log("WRAP_REGISTER_FAILED error=" .. tostring(result) .. "; falling back to original callback")
        return original_subscribe(dataitem, event, callback_name)
    end

    return original_subscribe(dataitem, event, callback_name)
end

log("v9 entry loaded; installing guarded HUD callback wrapper")
log("API vint_dataitem_add_subscription=" .. tostring(type(original_subscribe) == "function"))
log("API vint_dataitem_get=" .. tostring(type(vint_dataitem_get) == "function"))
if type(original_subscribe) == "function" then
    vint_dataitem_add_subscription = hooked_subscribe
    log("HOOK_INSTALLED; waiting for SuperUI " .. DATAITEM .. " subscription")
else
    log("ERROR subscription API unavailable; no changes made")
end
