-- UI/VINT-side LuaExtended shared-memory reader for SuperUI HUD bridge
Sui_ext_mem = Sui_ext_mem or {
    block = nil,
    ready = false,
    block_name = "sui_hud_bridge_v1",
    block_size = 64,
}

local function _sui_ext_has_fn(name)
    return type(_G[name]) == "function"
end

function sui_ext_init()
    if Sui_ext_mem.ready and Sui_ext_mem.block then
        return true
    end
    if _sui_ext_has_fn("MemoryFind") then
        local ok, blk = pcall(MemoryFind, Sui_ext_mem.block_name)
        if ok and blk then
            Sui_ext_mem.block = blk
        end
    end
    if (not Sui_ext_mem.block) and _sui_ext_has_fn("MemoryCreate") then
        local ok, blk = pcall(MemoryCreate, Sui_ext_mem.block_name, Sui_ext_mem.block_size)
        if ok and blk then
            Sui_ext_mem.block = blk
        end
    end
    Sui_ext_mem.ready = (Sui_ext_mem.block ~= nil)
    return Sui_ext_mem.ready
end

function sui_ext_read_u8(offset, fallback)
    if not sui_ext_init() then
        return fallback
    end
    local fn = _sui_ext_has_fn("MemoryReadU8") and MemoryReadU8 or (_sui_ext_has_fn("MemoryGetInt") and MemoryGetInt or nil)
    if not fn then
        return fallback
    end
    local ok, val = pcall(fn, Sui_ext_mem.block, offset)
    if ok and type(val) == "number" then
        return val
    end
    return fallback
end

function sui_ext_read_i32(offset, fallback)
    if not sui_ext_init() then
        return fallback
    end
    local fn = _sui_ext_has_fn("MemoryReadI32") and MemoryReadI32 or (_sui_ext_has_fn("MemoryGetInt") and MemoryGetInt or nil)
    if not fn then
        return fallback
    end
    local ok, val = pcall(fn, Sui_ext_mem.block, offset)
    if ok and type(val) == "number" then
        return val
    end
    return fallback
end

function sui_ext_get_hud_state()
    local version = sui_ext_read_u8(0, 0)
    local ready = sui_ext_read_u8(1, 0)
    if version ~= 1 or ready ~= 1 then
        return nil
    end
    return {
        map_mode_override = sui_ext_read_u8(2, 0),
        hud_enable_override = sui_ext_read_u8(3, 0),
        autohide_override = sui_ext_read_u8(4, 0),
        paused = sui_ext_read_u8(5, 0) == 1,
        player_dead = sui_ext_read_u8(6, 0) == 1,
        combat_or_aim = sui_ext_read_u8(7, 0) == 1,
        tick = sui_ext_read_i32(8, 0),
    }
end

-- Helper to normalize LuaExtended / VINT GPS active flags (bool or 1/0)
function sui_ext_normalize_gps_active(val)
    return (val == true) or (val == 1)
end

-- Reads extended bridge state including optional waypoint/GPS override flags
-- when present in the shared memory block (offsets 12..19).
function sui_ext_get_hud_state_ext()
    local base = sui_ext_get_hud_state()
    if not base then
        return nil
    end
    local gps_override_active = sui_ext_read_u8(12, 0) -- 0 = none, 1 = force false, 2 = force true
    local gps_override_value = sui_ext_read_u8(13, 0) == 1
    local waypoint_seq = sui_ext_read_i32(16, base.tick or 0)
    base.gps_override_active = gps_override_active
    base.gps_override_value = gps_override_value
    base.waypoint_seq = waypoint_seq
    return base
end
