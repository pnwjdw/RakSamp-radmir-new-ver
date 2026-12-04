require("addon")
local crypto = require("crypto_lua")

local SALT = "71QNzN7t8v"
local WAIT_MS = 5000

local LOWERCASE = "abcdefghijklmnopqrstuvwxyz"
local UPPERCASE_HEX = "ABCDEF"
local DIGITS = "0123456789"

local function parseHex(hex)
    local bytes = {}
    for byte in hex:gmatch("%x%x") do
        bytes[#bytes + 1] = tonumber(byte, 16)
    end
    return bytes
end

local PACKET_AUTH_READY = parseHex(
    "D7 02 00 05 00 00 00 01 0B 00 00 00 " ..
    "51 75 65 73 74 73 54 61 6C 6B 73"
)

local PACKET_GAMETEXT = parseHex(
    "D7 02 00 02 00 00 00 01 42 00 00 00 " ..
    "69 6E 74 65 72 66 61 63 65 28 27 47 61 6D 65 54 65 78 74 27 29 2E 61 64 64 28 27 " ..
    "5B 31 2C 22 7E 79 7E C7 E0 E3 F0 F3 E7 EA E0 22 2C 31 30 30 30 30 2C 30 2C 2D 31 2C 31 2C 30 2C 33 2E 30 30 5D 27 29"
)

local nick = ""
local address = ""
local file_path = ""
local hwid = ""
local hwid_template = ""
local hwid_sent = false
local send_counter = 0

local function packetEquals(bs, expected)
    local size = bs:getNumberOfBytesUsed()
    if size ~= #expected then
        return false
    end

    bs:setReadOffset(0)
    for i = 1, size do
        if bs:readUInt8() ~= expected[i] then
            bs:setReadOffset(0)
            return false
        end
    end
    bs:setReadOffset(0)
    return true
end

local function randomString(length, charset)
    local result = {}
    for i = 1, length do
        local index = math.random(#charset)
        result[i] = charset:sub(index, index)
    end
    return table.concat(result)
end

local function generateTemplate()
    local result = {}

    for group = 1, 8 do
        if group > 1 then
            result[#result + 1] = "_"
        end

        for i = 1, 4 do
            local kind = math.random(3)
            if kind == 1 then
                result[#result + 1] = "0"
            elseif kind == 2 then
                result[#result + 1] = randomString(1, DIGITS)
            else
                result[#result + 1] = randomString(1, UPPERCASE_HEX)
            end
        end
    end

    result[#result + 1] = "."

    for i = 1, 15 do
        result[#result + 1] = math.random(3) == 1 and "0" or randomString(1, DIGITS)
    end

    return table.concat(result)
end

local function generateHwid()
    local result = {}

    for i = 1, #hwid_template do
        local char = hwid_template:sub(i, i)
        if char == "0" or char == "_" or char == "." then
            result[i] = char
        elseif char:match("%d") then
            result[i] = randomString(1, DIGITS)
        else
            result[i] = randomString(1, UPPERCASE_HEX)
        end
    end

    return table.concat(result)
end

local function generateMail()
    return randomString(30, LOWERCASE) .. "@" .. randomString(5, LOWERCASE) ..
        (math.random(2) == 1 and ".com" or ".ru")
end

local function hashHwid(value)
    return string.upper(crypto.sha1(value .. SALT))
end

local function getScriptsPath()
    local root = getPath() or "."
    root = root:gsub("[\\/]+$", "")
    return root .. "\\scripts\\"
end

local function readFile(path)
    local file = io.open(path, "r")
    if not file then
        return nil
    end
    local content = file:read("*a")
    file:close()
    return content
end

local function writeFile(path, content)
    local file = io.open(path, "w")
    if not file then
        return false
    end
    file:write(content)
    file:close()
    return true
end

local function normalizeAddress(value)
    local host = value:match("^%[([^%]]+)%]") or value:match("^([^:]+)")
    return host or value
end

local function sanitizeFileName(value)
    return (value:gsub('[<>:"/\\|?*]', "_"))
end

local function validateLine(line)
    local stored_nick, pass, mail, stored_hwid, stored_address =
        line:match("^([^:]+):([^:]+):([^:]+):([^:]+):([^:]+)$")

    if not stored_nick or not pass or not mail or not stored_hwid or not stored_address then
        return false
    end

    if stored_nick ~= nick or stored_address ~= address then
        return false
    end

    if pass == "" or mail == "" or stored_hwid == "" then
        return false
    end

    return true, stored_hwid, pass, mail
end

local function sendEndedInitializeBrowser()
    local bs = bitStream.new()
    bs:writeUInt8(0xD7)
    bs:writeUInt16(0x0002)
    bs:writeUInt32(0x00000000)
    bs:writeUInt32(0x16)
    bs:writeString("EndedInitializeBrowser")
    bs:writeUInt32(0x00000000)
    bs:sendPacket()
    bs:reset()
	print("[HWID] EndedInitializeBrowser")
end

local function sendHwid()
    if hwid == "" or hwid_sent or not isBotConnected() then
        return
    end

    hwid_sent = true

    local bs = bitStream.new()
    bs:writeUInt8(0xD7)
    bs:writeUInt16(0x0001)
    bs:writeUInt32(0x34)
    bs:writeBool8(false)
    bs:writeUInt32(#hwid)
    bs:writeString(hwid)
    local hash = hashHwid(hwid)
    bs:writeUInt32(#hash)
    bs:writeString(hash)
    bs:writeBool8(false)
    bs:sendPacket()
    bs:reset()

    send_counter = send_counter + 1
    print("[HWID] HWID sent: " .. hwid)

    newTask(function()
        wait(3000)
        sendEndedInitializeBrowser()
        hwid_sent = false
    end)
end

local function loadOrCreateData()
    local content = readFile(file_path)
    local valid, stored_hwid = false, nil

    if content then
        local line = content:gsub("^%s+", ""):gsub("%s+$", "")
        valid, stored_hwid = validateLine(line)
    end

    if valid then
        hwid = stored_hwid
        print("[HWID] HWID loaded from file")
    else
        hwid_template = generateTemplate()
        hwid = generateHwid()

        local line = table.concat({
            nick,
            randomString(15, LOWERCASE),
            generateMail(),
            hwid,
            address
        }, ":")

        if writeFile(file_path, line .. "\n") then
            print("[HWID] Data file created")
        else
            print("[HWID] Failed to write data file: " .. file_path)
        end
    end
end

function initializeHwid()
    math.randomseed(os.time())

    nick = getBotNick() or "unknown"
    address = normalizeAddress(getServerAddress() or "unknown")
    file_path = getScriptsPath() .. sanitizeFileName(nick .. address) .. ".txt"

    loadOrCreateData()
    print("[HWID] File: " .. file_path)
end

function onReceivePacket(_, bs)
    if packetEquals(bs, PACKET_AUTH_READY) then
        local trigger_counter = send_counter
        hwid_sent = false

        newTask(function()
            wait(WAIT_MS)
            if trigger_counter == send_counter then
                sendHwid()
            end
        end)

        return
    end

    if packetEquals(bs, PACKET_GAMETEXT) then
        sendHwid()
    end
end

initializeHwid()
