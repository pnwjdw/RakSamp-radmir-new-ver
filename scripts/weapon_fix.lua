local ffi = require("ffi")

local WEAPON_UPDATE = 204
local LAST_SLOT = 12

local WEAPON_SYNC_OFFSETS = {
    [200] = 55, -- VehicleSync.currentWeapon
    [203] = 30, -- AimSync.weaponState
    [207] = 37  -- PlayerSync.weapon
}
local AIM_SYNC = 203
local RESET_PACKETS = { [32] = true, [33] = true, [36] = true, [37] = true }

local WEAPON_STATES = {
    [16] = 1, [17] = 1, [18] = 1, [22] = 2, [23] = 2,
    [24] = 2, [25] = 1, [26] = 2, [27] = 2, [28] = 2,
    [29] = 2, [30] = 2, [31] = 2, [32] = 2, [33] = 1,
    [34] = 1, [35] = 1, [36] = 1, [37] = 2, [38] = 2,
    [39] = 1, [40] = 1, [41] = 2, [42] = 2, [43] = 2
}

local WEAPON_SLOTS = {
    [0] = 0, [1] = 0,
    [2] = 1, [3] = 1, [4] = 1, [5] = 1, [6] = 1, [7] = 1, [8] = 1, [9] = 1,
    [10] = 10, [11] = 10, [12] = 10, [13] = 10, [14] = 10, [15] = 10,
    [16] = 8, [17] = 8, [18] = 8,
    [22] = 2, [23] = 2, [24] = 2, [25] = 3, [26] = 3, [27] = 3,
    [28] = 4, [29] = 4, [30] = 5, [31] = 5, [32] = 4,
    [33] = 6, [34] = 6, [35] = 7, [36] = 7, [37] = 7, [38] = 7,
    [39] = 8, [40] = 12, [41] = 9, [42] = 9, [43] = 9, [44] = 11, [45] = 11, [46] = 11
}

local armed_weapon = 0
local inventory = {}

local function resetWeapons()
    armed_weapon = 0
    for slot = 0, LAST_SLOT do
        inventory[slot] = { weapon = 0, ammo = 0 }
    end
end

local function sendWeaponsUpdate()
    local bs = bitStream.new()
    bs:writeUInt8(WEAPON_UPDATE)
    bs:writeUInt16(65535)
    bs:writeUInt16(65535)
    for slot = 0, LAST_SLOT do
        local entry = inventory[slot]
        bs:writeUInt8(slot)
        bs:writeUInt8(entry.weapon)
        bs:writeUInt16(entry.ammo)
    end
    bs:sendPacket()
end

local function setAmmo(weapon, ammo, add)
    local slot = WEAPON_SLOTS[weapon]
    if not slot then
        return
    end

    local entry = inventory[slot]
    if add and entry.weapon == weapon then
        ammo = entry.ammo + ammo
    end
    entry.weapon = weapon
    entry.ammo = ammo
    sendWeaponsUpdate()
end

local function onSendPacket(id, bs)
    local offset = WEAPON_SYNC_OFFSETS[id]
    if not offset or bs:getNumberOfBitsUsed() < (offset + 1) * 8 then
        return
    end

    local data = ffi.cast("uint8_t*", bs:getDataPtr())
    local packed = data[offset]

    if id == AIM_SYNC then
        packed = packed % 64 + (WEAPON_STATES[armed_weapon] or 0) * 64
    else
        packed = packed - packed % 64 + armed_weapon % 64
    end

    data[offset] = packed
end

local RPC_RESET_WEAPONS = 21
local RPC_GIVE_WEAPON = 22
local RPC_SET_ARMED_WEAPON = 67
local RPC_SET_SPAWN_INFO = 68
local RPC_SET_WEAPON_AMMO = 145
local SPAWN_WEAPONS_OFFSET = 176

local RPC_BITS = {
    [RPC_GIVE_WEAPON] = 64,
    [RPC_SET_ARMED_WEAPON] = 32,
    [RPC_SET_SPAWN_INFO] = SPAWN_WEAPONS_OFFSET + 6 * 32,
    [RPC_SET_WEAPON_AMMO] = 24
}

local function onReceiveRPC(id, bs)
    if id == RPC_RESET_WEAPONS then
        resetWeapons()
        sendWeaponsUpdate()
        return
    end

    local min_bits = RPC_BITS[id]
    if not min_bits or bs:getNumberOfBitsUsed() < min_bits then
        return
    end

    local read_offset = bs:getReadOffset()
    bs:setReadOffset(0)
    if id == RPC_GIVE_WEAPON then
        local weapon, ammo = bs:readUInt32(), bs:readUInt32()
        if WEAPON_SLOTS[weapon] then
            armed_weapon = weapon
            setAmmo(weapon, ammo, true)
        end
    elseif id == RPC_SET_ARMED_WEAPON then
        armed_weapon = bs:readUInt32()
    elseif id == RPC_SET_WEAPON_AMMO then
        local weapon, ammo = bs:readUInt8(), bs:readUInt16()
        setAmmo(weapon, ammo)
    elseif id == RPC_SET_SPAWN_INFO then
        bs:setReadOffset(SPAWN_WEAPONS_OFFSET)
        local weapons = { bs:readInt32(), bs:readInt32(), bs:readInt32() }
        local ammo = { bs:readInt32(), bs:readInt32(), bs:readInt32() }
        for index = 3, 1, -1 do
            if weapons[index] ~= 0 then
                setAmmo(weapons[index], ammo[index])
                armed_weapon = weapons[index]
            end
        end
    end
    bs:setReadOffset(read_offset)
end

function onLoad()
    resetWeapons()
    registerHandler("onSendPacket", onSendPacket)
    registerHandler("onReceiveRPC", onReceiveRPC)
    registerHandler("onReceivePacket", function(id)
        if RESET_PACKETS[id] then
            resetWeapons()
        end
    end)
    print("[WeaponFix] Loaded. Author: heroku. FIXED BY YORENOV")
end
