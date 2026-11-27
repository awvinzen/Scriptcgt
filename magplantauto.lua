local world = GetWorld()

local magplants = {}
local currentIndex = 1
local magplantEmpty = false
local isReplacing = false

function FindAllMagplants()
    magplants = {}
    for ty = 0, world.height - 1 do
        for tx = 0, world.width - 1 do
            local tile = GetTile(tx, ty)
            if tile ~= nil and tile.fg == 25004 and tile.bg ~= 682 then
                table.insert(magplants, {x = tx, y = ty})
            end
        end
    end
    LogToConsole("Ketemu "..#magplants.." magplant di world")
    for i, pos in pairs(magplants) do
        LogToConsole("  ["..i.."] "..pos.x..","..pos.y)
    end
    return magplants
end

function GetCurrentMagplant()
    if #magplants == 0 then return nil end
    return magplants[currentIndex]
end

function IsEmptyVariant(var)
    if var[0] ~= "OnTalkBubble" then return false end
    for i, v in pairs(var) do
        if type(v) == "string" and v:lower():find("empty") then
            return true
        end
    end
    return false
end

AddHook('call', 1, function(var, netid, delay)
    if isReplacing then return false end
    if IsEmptyVariant(var) then
        LogToConsole("DETECT: empty!")
        magplantEmpty = true
    end
    return false
end)

function TakeMagplant()
    local magplant = GetCurrentMagplant()
    if magplant == nil then return end
    if isReplacing then return end

    isReplacing = true
    magplantEmpty = false

    LogToConsole("Take magplant ["..currentIndex.."] di "..magplant.x..","..magplant.y)

    -- Langsung take, tanpa teleport
    SendPacket(2, "action|dialog_return\ndialog_name|itemsucker_block\ntilex|"..magplant.x.."|\ntiley|"..magplant.y.."|\nbuttonClicked|getplantationdevice\nchk_enablesucking|1")

    Sleep(2000)

    currentIndex = currentIndex + 1
    if currentIndex > #magplants then
        currentIndex = 1
    end

    isReplacing = false
end

-- MAIN
FindAllMagplants()
Sleep(1000)

while true do
    if magplantEmpty and not isReplacing then
        TakeMagplant()
    end
    Sleep(500)
end