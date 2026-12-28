-- Gameplay-side LuaExtended shared-memory writer for SuperUI HUD bridge
-- Block: "sui_hud_bridge_v1" (64 bytes)
Sui_ext_writer = Sui_ext_writer or {
    block = nil,
    tick = 0,
    block_name = "sui_hud_bridge_v1",
    block_size = 64,
}

local function _has_fn(name)
    return type(_G[name]) == "function"
end

function Sui_ext_writer_init()
    if Sui_ext_writer.block then
        return true
    end
    if _has_fn("MemoryFind") then
        local ok, blk = pcall(MemoryFind, Sui_ext_writer.block_name)
        if ok and blk then
            Sui_ext_writer.block = blk
        end
    end
    if (not Sui_ext_writer.block) and _has_fn("MemoryCreate") then
        local ok, blk = pcall(MemoryCreate, Sui_ext_writer.block_name, Sui_ext_writer.block_size)
        if ok and blk then
            Sui_ext_writer.block = blk
        end
    end
    if Sui_ext_writer.block and _has_fn("MemorySetInt") then
        pcall(MemorySetInt, Sui_ext_writer.block, 0, 1)
        pcall(MemorySetInt, Sui_ext_writer.block, 1, 1)
        return true
    end
    return false
end

local function _write_u8(offset, val)
    if not Sui_ext_writer.block or not _has_fn("MemorySetInt") then
        return false
    end
    return pcall(MemorySetInt, Sui_ext_writer.block, offset, math.floor(val or 0))
end

local function _write_i32(offset, val)
    if not Sui_ext_writer.block then
        return false
    end
    if _has_fn("MemoryWriteI32") then
        return pcall(MemoryWriteI32, Sui_ext_writer.block, offset, math.floor(val or 0))
    elseif _has_fn("MemorySetInt") then
        return pcall(MemorySetInt, Sui_ext_writer.block, offset, math.floor(val or 0))
    end
    return false
end

function Sui_ext_writer_update(opts)
    if not Sui_ext_writer_init() then
        return false
    end
    opts = opts or {}
    Sui_ext_writer.tick = Sui_ext_writer.tick + 1

    _write_u8(0, 1)
    _write_u8(1, 1)
    _write_u8(2, opts.map_mode_override or 0)
    _write_u8(3, opts.hud_enable_override or 0)
    _write_u8(4, opts.autohide_override or 0)
    _write_u8(5, opts.paused and 1 or 0)
    _write_u8(6, opts.player_dead and 1 or 0)
    _write_u8(7, opts.combat_or_aim and 1 or 0)
    _write_i32(8, Sui_ext_writer.tick)
    if opts.gps_override_mode ~= nil then
        _write_u8(12, opts.gps_override_mode)
        _write_u8(13, opts.gps_override_value and 1 or 0)
    end
    if opts.waypoint_seq ~= nil then
        _write_i32(16, opts.waypoint_seq)
    end
    return true
end


-- Updates waypoint/GPS override state in sequence and bumps tick so readers
-- observe waypoint completion/removal in deterministic order.
function Sui_ext_writer_set_waypoint_override(mode, active_bool, opts)
    opts = opts or {}
    -- mode: 0 = none/clear override, 1 = force GPS off (e.g. waypoint ended), 2 = force GPS on
    opts.gps_override_mode = mode or 0
    opts.gps_override_value = active_bool and true or false
    opts.waypoint_seq = (Sui_ext_writer.waypoint_seq or 0) + 1
    Sui_ext_writer.waypoint_seq = opts.waypoint_seq
    return Sui_ext_writer_update(opts)
end

function Sui_ext_writer_end_waypoint(opts)
    return Sui_ext_writer_set_waypoint_override(1, false, opts)
end
