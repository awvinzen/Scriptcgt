id = 5640
seed = 20585
delay = 1

world = GetWorld()
sizeX, sizeY = world.width-1, 239

function Path(x, y, state)
    SendPacketRaw(false, {state = state,
    px = x,
    py = y,
    x = x * 32,
    y = y * 32})
end

-- ==== REMOTE MAGPLANT ====
local magplantEmpty = false

function TakeAllMagplantRemote()
    LogToConsole("STOP PLANTING - Magplant empty, take dulu!")
    Sleep(800)

    for y = 0, world.height - 1 do
        for x = 0, world.width - 1 do
            local tile = GetTile(x, y)
            if tile ~= nil and tile.fg == 25004 and tile.bg == 682 then
                LogToConsole("Remote Take magplant di "..x..","..y)
                SendPacket(2, "action|dialog_return\ndialog_name|itemsucker_block\ntilex|"..x.."|\ntiley|"..y.."|\nbuttonClicked|getplantationdevice\nchk_enablesucking|1")
                Sleep(2000)
            end
        end
    end

    magplantEmpty = false
    Sleep(500)
    LogToConsole("Take selesai, lanjut planting dari posisi terakhir...")
end

AddHook('call', 1, function(var, netid, delay)
    if var[0] == "OnTalkBubble" then
        for i, v in pairs(var) do
            if type(v) == "string" and v:lower():find("empty") then
                LogToConsole("BUBBLE DETECT EMPTY: "..v)
                magplantEmpty = true
                break
            end
        end
    end
    return false
end)

function CheckAndTake()
    if magplantEmpty then
        TakeAllMagplantRemote()
        return true
    end
    return false
end

-- ==== PTHT - BISA DI-INTERRUPT ====
function PT()
for y = sizeY, 0, -1 do
    for x = 0, sizeX, 6 do
        if CheckAndTake() then return end
        if GetTile(x, y).fg == 0 then
            Path(x, y, 32)
            Sleep(delay)
            SendPacketRaw(false, {state = 32, x = x * 32 - 32, y = y * 32})
            Sleep(delay)
            SendPacketRaw(false, {type = 3, value = id, px = x, py = y, x = x * 32, y = y * 32})
            Sleep(delay)
        end
    end
end
end

function FillEmptySpace()
for y = sizeY, 0, -1 do
    for x = 0, sizeX, 1 do
        if CheckAndTake() then return end
        if GetTile(x, y).fg == 0 then
            while GetTile(x, y).fg == 0 do
                if CheckAndTake() then return end
                Path(x, y, 32)
                Sleep(delay)
                SendPacketRaw(false, {state = 32, x = x * 32 - 32, y = y * 32})
                Sleep(delay)
                SendPacketRaw(false, {type = 3, value = id, px = x, py = y, x = x * 32, y = y * 32})
                Sleep(delay)
            end
        end
    end
end
end

function HT()
for y = sizeY, 0, -1 do
    for x = 0, sizeX, 6 do
        if CheckAndTake() then return end
        if GetTile(x, y).fg == seed and GetTile(x,y).extra.progress >= 1 then
            Path(x, y, 32)
            Sleep(delay)
            SendPacketRaw(false, {state = 32, x = x * 32 - 32, y = y * 32})
            Sleep(delay)
            SendPacketRaw(false, {type = 3, value = 18, px = x, py = y, x = x * 32, y = y * 32})
            Sleep(delay)
        end
    end
end
end

while true do
if magplantEmpty then
    TakeAllMagplantRemote()
end
HT()
Sleep(500)
PT()
if magplantEmpty then
    LogToConsole("PT ke-interrupt karena magplant empty, ulang loop...")
else
    FillEmptySpace()
    Sleep(500)
    SendPacket(2, "action|dialog_return\ndialog_name|world_spray\ntilex|" .. math.floor(GetLocal().pos.x / 32) .. "|\ntiley|" .. math.floor(GetLocal().pos.y / 32) .. "|\nusingid|12600|")
    Sleep(500)
    HT()
end

LogToConsole("PTHT DONE")
end