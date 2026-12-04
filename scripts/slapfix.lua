-- Original script by Drags. FIXED BY YORENOV
require("addon")
local ffi = require("ffi")

local SET_PLAYER_POSITION = 12
local PLAYER_SYNC = 207
local POSITION_BITS = 3 * 32
local VERTICAL_SPEED_OFFSET = 47
local speed_bytes = ffi.new("float[1]")
local speed_size = ffi.sizeof(speed_bytes)

local mode = 2
local slap
local sync_speed

local function syncPosition(x, y, z, speed)
    sync_speed = speed
    setBotPosition(x, y, z)
    updateSync()
    sync_speed = nil
end

local function updateSlap()
    if not slap then
        return
    end

    if slap.phase == "fall" then
        slap.z = math.max(slap.z, slap.ground_z) + slap.fall_speed
        syncPosition(slap.x, slap.y, slap.z, slap.fall_speed / 5)
        if slap.z > slap.ground_z then
            return
        end

        syncPosition(slap.x, slap.y, slap.ground_z)
        slap.phase = "recover"
        slap.end_x = slap.x + 1
    end

    if slap.x > slap.end_x then
        slap = nil
        return
    end

    slap.x = slap.x + 0.2
    syncPosition(slap.x, slap.y, slap.ground_z, 0.05)
end

local function onSendPacket(id, bs)
    if id ~= PLAYER_SYNC or not sync_speed then
        return
    end

    if bs:getNumberOfBitsUsed() < (VERTICAL_SPEED_OFFSET + speed_size) * 8 then
        return
    end

    local data = ffi.cast("uint8_t*", bs:getDataPtr())
    speed_bytes[0] = sync_speed
    ffi.copy(data + VERTICAL_SPEED_OFFSET, speed_bytes, speed_size)

    if slap.phase == "fall" then
        slap.fall_speed = math.max(slap.fall_speed - 0.8, -0.8)
    end
end

local function onReceiveRPC(id, bs)
    if id ~= SET_PLAYER_POSITION or bs:getNumberOfBitsUsed() < POSITION_BITS then
        return
    end

    local read_offset = bs:getReadOffset()
    bs:setReadOffset(0)
    local x = bs:readFloat()
    local y = bs:readFloat()
    local z = bs:readFloat()
    bs:setReadOffset(read_offset)

    local current_x, current_y, current_z = getBotPosition()
    if x ~= current_x or y ~= current_y or z == current_z then
        slap = nil
        return
    end
    if slap then
        return
    end

    if mode == 1 then
        print("Ignore slap")
        return false
    end

    print("Slapped")
    slap = {
        x = current_x,
        y = current_y,
        z = z,
        ground_z = current_z,
        fall_speed = -0.1,
        phase = "fall"
    }
end

local function setMode(params)
    local selected = tostring(params or ""):match("^%s*([12])%s*$")
    if not selected then
        print("Select mode: 1 - stay AFK | 2 - emulate slap")
        return
    end

    mode = tonumber(selected)
    print("Current mode - " .. selected)
end

function onLoad()
    registerCommand("slapmode", setMode)
    registerHandler("onReceiveRPC", onReceiveRPC)
    registerHandler("onSendPacket", onSendPacket)
    registerHandler("onDisconnect", function()
        slap = nil
    end)

    newTask(function()
        while true do
            updateSlap()
            wait(90)
        end
    end)
end
