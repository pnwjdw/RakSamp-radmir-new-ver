local function getHost()
    local address = getServerAddress()
    if not address then
        return nil
    end

    address = address:gsub("^%s+", ""):gsub("%s+$", "")
    if address == "" then
        return nil
    end

    return address:match("^%[([^%]]+)%]") or address:match("^([^:]+)") or address
end

local function getDirectory()
    local root = getPath() or "."
    root = root:gsub("[\\/]+$", "")
    return root .. "\\scripts\\pingServer\\bin"
end

function onRequestConnect()
    local host = getHost()
    if not host then
        return
    end

    local command = string.format('cd /d "%s" && pingServer.exe --http "%s:825" 10000 > nul', getDirectory(), host)
    local result = os.execute(command)

    if result == 0 or result == true then
        print("[Ping] " .. host .. " online")
    else
        print("[Ping] " .. host .. " offline")
    end
end
