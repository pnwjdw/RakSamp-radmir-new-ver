require("addon")

local nick = ""
local address = ""
local file_path = ""
local pass = ""
local mail = ""
local loaded = false

local registering = false
local training_blocked = false

local function getScriptsPath()
    local root = getPath() or "."
    root = root:gsub("[\\/]+$", "")
    return root .. "\\scripts\\"
end

local function normalizeAddress(value)
    local host = value:match("^%[([^%]]+)%]") or value:match("^([^:]+)")
    return host or value
end

local function sanitizeFileName(value)
    return (value:gsub('[<>:"/\\|?*]', "_"))
end

local function readBytes(bs)
    local size = bs:getNumberOfBytesUsed()
    local bytes = {}
    bs:setReadOffset(0)
    for i = 1, size do
        bytes[i] = bs:readUInt8()
    end
    bs:setReadOffset(0)
    return bytes
end

local function cefText(bytes)
    if #bytes < 13 then
        return nil
    end

    if bytes[1] ~= 0xD7 or bytes[2] ~= 0x02 then
        return nil
    end

    local length = bytes[9] + bytes[10] * 256 + bytes[11] * 65536 + bytes[12] * 16777216

    if length < 1 or length > 8192 or #bytes < 12 + length then
        return nil
    end

    local chars = {}
    for i = 1, length do
        chars[i] = string.char(bytes[12 + i])
    end

    return table.concat(chars)
end

local function hexString(hex)
    local chars = {}
    for byte in hex:gmatch("%x%x") do
        chars[#chars + 1] = string.char(tonumber(byte, 16))
    end
    return table.concat(chars)
end

local function sendEvent(name, args)
    if not isBotConnected() then
        return
    end

    local bs = bitStream.new()
    bs:writeUInt8(0xD7)
    bs:writeUInt16(0x0002)
    bs:writeUInt32(0x00000000)
    bs:writeUInt32(#name)
    bs:writeString(name)
    bs:writeUInt32(#args * 2)

    for i = 1, #args do
        local kind = args[i][1]
        local value = args[i][2]

        if kind == "s" then
            bs:writeUInt8(0x73)
            bs:writeUInt32(#value)
            bs:writeString(value)
        else
            bs:writeUInt8(0x64)
            bs:writeUInt32(value)
        end
    end

    bs:sendPacket()
    bs:reset()
end

local REG_TEXT = "playSound('train/stop.mp3', 0, 1, 0.5)"
local WELCOME = hexString("C4 EE E1 F0 EE 20 EF EE E6 E0 EB EE E2 E0 F2 FC")
local RESTORE = hexString("C2 EE F1 F1 F2 E0 ED EE E2 EB E5 ED E8 E5 20 EF EE E7 E8 F6 E8 E8")

local function startRegistration()
    registering = true
    training_blocked = false

    sendEvent("OnRegistrationData", {
        { "s", mail },
        { "s", pass }
    })

    print("[Auth] Registration started")
end

local function answerDialog()
    sendEvent("OnDialogResponse", {
        { "d", 0 },
        { "d", 1 },
        { "d", 0xFFFFFFFF },
        { "s", "" }
    })
end

local function loadData()
    nick = getBotNick() or ""
    address = normalizeAddress(getServerAddress() or "")
    file_path = getScriptsPath() .. sanitizeFileName(nick .. address) .. ".txt"

    local file = io.open(file_path, "r")
    if not file then
        return false
    end

    local content = file:read("*a")
    file:close()

    local line = content:gsub("^%s+", ""):gsub("%s+$", "")
    local stored_nick, stored_pass, stored_mail, _, stored_address =
        line:match("^([^:]+):([^:]+):([^:]+):([^:]+):([^:]+)$")

    if not stored_nick or not stored_pass or not stored_mail then
        return false
    end

    if stored_nick ~= nick or stored_address ~= address then
        return false
    end

    if stored_pass == "" or stored_mail == "" then
        return false
    end

    pass = stored_pass
    mail = stored_mail
    return true
end

function onReceivePacket(_, bs)
    if not loaded then
        return
    end

    local text = cefText(readBytes(bs))
    if not text then
        return
    end
	print(text)

    if text == "Authorization" then
        if not registering then
            sendEvent("OnAuthorizationStart", {
                { "s", pass }
            })
        end
        return
    end

    if text == "News" then
        sendEvent("SliderInterfaces_OnPlayerClose", {})
        return
    end

    if text == REG_TEXT then
        if not registering then
            startRegistration()
        end
        return
    end

    if registering then
        if text:find("setRegistrationStage(2)", 1, true) then
            sendEvent("OnRegistrationCharacter", {
                { "d", 0 },
                { "d", 0 },
                { "d", 0 }
            })

            newTask(function()
                wait(8000)
                sendEvent("OnRegistrationCharacter", {
                    { "d", 1 },
                    { "d", 1 },
                    { "d", 6 }
                })
            end)
            return
        end

        if text:find("setRegistrationStage(3)", 1, true) then
            sendEvent("OnRegistrationBonuses", {
                { "s", "" }
            })
            return
        end

        if text:find("setRegistrationStage(4)", 1, true) then
            sendEvent("OnRegistrationPromocode", {
                { "s", "" }
            })
            return
        end

        if text == "TrainingRole" then
            if not training_blocked then
                training_blocked = true
                sendEvent("SDSY_OnPlayerAccept", {
                    { "d", 0 }
                })
            end
            return
        end
		
    end

    if text:find(WELCOME, 1, true) then
        answerDialog()
        training_blocked = false
        registering = false
        return
    end

    if text:find(RESTORE, 1, true) then
        answerDialog()
    end
	
	if text == "interface(\"Authorization\").$refs.auth.setError(\"password\", \"Неправильный пароль\")" then
		exit()
	end
end

loaded = loadData()

if loaded then
    print("[Auth] Data file: " .. file_path)
else
    print("[Auth] Data file not found: " .. file_path)
    exit()
end
