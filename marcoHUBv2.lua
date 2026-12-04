local function Log(msg)
    LogToConsole(tostring(msg))
end

-- CONFIGURATION

local cfg = {
    id = 5640,
    seed = 20585,
    delay = 1,
    sizeX = 100,
    sizeY = 240,
    autoSize = true,
    autoRet = false,
    dropSeed = false,
    dropAmount = 50000,
}

local spCfg = { id1 = 5640, id2 = 5640, seed = 20585, swap = false }
local magCfg = { mode = 0, removeAmount = 250, itemID = 20585, itemAmount = 250, autoMove = true }
local floatingCfg = { itemID = 20584, takeAll = false }
local exchangeCfg = { mode = 0, type = 1, removeAmount = 250, autoMove = true }
local putPlatCfg = { delay = 1 }
local dropCfg = { id = 20585, amount = 50000 }
local find = { query = "", results = {}, searching = false, status = "" }

local magModes = { "50k", "20k", "5k" }
local magLoops = { 220, 100, 30 }
local exchangeTypes = { "Egg to WL", "Chand to POG", "POG to Cloud & Rubber" }
local exchangeTrades = { { 13 }, { 3 }, { 24, 25 } }
local ITEM_MAX = 30000

local scripts = { "AutoPTHT", "AutoSPTHT", "AutoRetriveMag", "TakeFloatingItem", "AutoExchange", "AutoPutPlat" }
local selected = nil
local running = {}
local open = true
local magplantEmpty = false
local retrieving = false
local pthtCount = 0
local remotes = {}
local magIndex = 0
local spliceMode = false
local spMags = {}
local activeMag = 0

-- HELPERS

local function Alive(name)
    return function() return running[name] == true end
end

local PthtAlive = Alive("AutoPTHT")
local SpthtAlive = Alive("AutoSPTHT")
local MagAlive = Alive("AutoRetriveMag")
local FloatingAlive = Alive("TakeFloatingItem")
local ExchangeAlive = Alive("AutoExchange")
local PutPlatAlive = Alive("AutoPutPlat")
local DropIDAlive = Alive("DropByID")

local function PlantAlive()
    return running["AutoPTHT"] == true or running["AutoSPTHT"] == true
end

local function UpdateWorldSize()
    local w = GetWorld()
    if w and w.width and w.width > 0 then
        cfg.sizeX, cfg.sizeY = w.width, w.height
    end
end

UpdateWorldSize()

local function PlayerTile()
    local p = GetLocal().pos
    return math.floor(p.x / 32), math.floor(p.y / 32)
end

local function MoveRight()
    local x, y = PlayerTile()
    FindPath(x + 1, y, 500)
end

local function SendDialog(name, fields)
    SendPacket(2, "action|dialog_return\ndialog_name|" .. name .. "\n" .. fields)
end

local function Path(x, y, state)
    SendPacketRaw(false, { state = state, px = x, py = y, x = x * 32, y = y * 32 })
end

local function RemoveItems(x, y, amount)
    SendDialog("itemsucker_block", "tilex|" .. x .. "|\ntiley|" .. y .. "|\nitemtoremove|" .. amount .. "|")
end

local function SendTakeMagplant(x, y)
    SendDialog("itemsucker_block",
        "tilex|" .. x .. "|\ntiley|" .. y .. "|\nbuttonClicked|getplantationdevice\nchk_enablesucking|1")
end

local function ForEachTile(alive, fn)
    local w = GetWorld()
    for y = 0, w.height - 1 do
        for x = 0, w.width - 1 do
            if not alive() then return "dead" end
            if fn(x, y, GetTile(x, y)) then return "stopped" end
        end
    end
end

local function IsRemoteMagplant(t)
    return t ~= nil and t.fg == 25004 and t.bg == 682
end

-- MAGPLANT FUNCTIONS

local function FindRemoteMagplants()
    local list = {}
    ForEachTile(PthtAlive, function(x, y, t)
        if IsRemoteMagplant(t) then list[#list + 1] = { x = x, y = y } end
    end)
    return list
end

local function FindSpliceMagplants()
    local list = {}
    ForEachTile(SpthtAlive, function(x, y, t)
        if t ~= nil and t.fg == 25004 and t.bg == 14 then
            list[#list + 1] = { x = x, y = y }
            if #list >= 2 then return true end
        end
    end)
    return list
end

local function TakeRemote(pos)
    SendTakeMagplant(pos.x, pos.y)
    Sleep(2000)
end

local function Find20kMagplants()
    local list = {}
    ForEachTile(PthtAlive, function(x, y, t)
        if t ~= nil and t.fg == 20590 and t.bg ~= 682 then
            list[#list + 1] = { x = x, y = y }
        end
    end)
    return list
end

local function Retrieve20kMagplants()
    retrieving = true

    for _, pos in ipairs(Find20kMagplants()) do
        for _ = 1, magLoops[2] do
            if not PthtAlive() then
                retrieving = false
                return
            end
            RemoveItems(pos.x, pos.y, 250)
            Sleep(10)
        end
    end

    Sleep(300)
    retrieving = false
end

local function TakeAllMagplantRemote()
    Sleep(800)
    remotes = FindRemoteMagplants()

    for _, pos in ipairs(remotes) do
        if not PthtAlive() then return end
        TakeRemote(pos)
    end

    magplantEmpty = false
    Sleep(500)
end

local function DropSeedBackpack()
    Sleep(1000)
    SendDialog("dropbp_menu", "drop_amt_" .. cfg.seed .. "|" .. cfg.dropAmount)
    Sleep(1000)
end

local function HandleEmpty()
    if cfg.dropSeed and #remotes > 0 then
        magIndex = magIndex + 1

        if magIndex <= #remotes then
            Sleep(800)
            TakeRemote(remotes[magIndex])
            magplantEmpty = false
        else
            DropSeedBackpack()
            if not PthtAlive() then return end

            TakeAllMagplantRemote()
            if not PthtAlive() then return end

            magIndex = 1
            if remotes[1] then TakeRemote(remotes[1]) end
        end
    else
        TakeAllMagplantRemote()
    end
end

local function HandleEmptySplice()
    Sleep(800)
    if spMags[activeMag] then TakeRemote(spMags[activeMag]) end
    magplantEmpty = false
    Sleep(500)
end

-- PTHT HOOK

local PTHT_HOOK = "PTHTBubble"
local ptht_hooked = false

local function OnBubble(var)
    if PlantAlive() and not retrieving and var[0] == "OnTalkBubble" then
        for _, v in pairs(var) do
            if type(v) == "string" and v:lower():find("empty") then
                magplantEmpty = true
                break
            end
        end
    end
    return false
end

local function HookOn()
    if ptht_hooked then return end
    AddHook("call", PTHT_HOOK, OnBubble)
    ptht_hooked = true
end

local function HookOff()
    if not ptht_hooked then return end
    RemoveHook(PTHT_HOOK)
    ptht_hooked = false
end

local function CheckAndTake()
    if not magplantEmpty then return false end

    if spliceMode then
        HandleEmptySplice()
        return false
    end

    HandleEmpty()
    return true
end

-- PTHT FUNCTIONS

local function Act(x, y, value)
    local d = cfg.delay

    Path(x, y, 32)
    Sleep(d)

    SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 })
    Sleep(d)

    SendPacketRaw(false, { type = 3, value = value, px = x, py = y, x = x * 32, y = y * 32 })
    Sleep(d)
end

local function Plant(x, y) Act(x, y, spliceMode and spCfg.id1 or cfg.id) end
local function Harvest(x, y) Act(x, y, 18) end

local function IsRipe(x, y)
    local t = GetTile(x, y)
    local seed = spliceMode and spCfg.seed or cfg.seed
    return t.fg == seed and t.extra.progress >= 1
end

local function Sweep(step, fn)
    for y = cfg.sizeY - 1, 0, -1 do
        for x = 0, cfg.sizeX - 1, step do
            if not PlantAlive() then return end
            if CheckAndTake() then return end
            if fn(x, y) then return end
        end
    end
end

local function PT()
    Sweep(6, function(x, y)
        if GetTile(x, y).fg == 0 then Plant(x, y) end
    end)
end

local function FillEmptySpace()
    Sweep(1, function(x, y)
        while PlantAlive() and GetTile(x, y).fg == 0 do
            if CheckAndTake() then return true end
            Plant(x, y)
        end
    end)
end

local function HT()
    Sweep(6, function(x, y)
        if IsRipe(x, y) then Harvest(x, y) end
    end)
end

local function HTSisa()
    Sweep(1, function(x, y)
        while PlantAlive() and IsRipe(x, y) do
            if CheckAndTake() then return true end
            Harvest(x, y)
        end
    end)
end

local function PTHTLoop()
    remotes = FindRemoteMagplants()
    magIndex = 1
    if remotes[1] then TakeRemote(remotes[1]) end

    while PthtAlive() do
        if cfg.autoRet then Retrieve20kMagplants() end
        if not PthtAlive() then break end

        if magplantEmpty then HandleEmpty() end

        HT()
        HTSisa()
        Sleep(500)
        PT()

        if not magplantEmpty and PthtAlive() then
            FillEmptySpace()
            Sleep(500)

            if PthtAlive() then
                local x, y = PlayerTile()
                SendDialog("world_spray", "tilex|" .. x .. "|\ntiley|" .. y .. "|\nusingid|12600|")
                Sleep(500)
                HT()
                HTSisa()

                if PthtAlive() and not magplantEmpty then
                    pthtCount = pthtCount + 1
                end
            end
        end
    end

    retrieving = false
    running["AutoPTHT"] = false
    HookOff()
end

-- SPLICE PTHT

local function NeedSplice(t)
    if t == nil or t.fg == 0 or t.fg == spCfg.seed then return false end
    if t.extra == nil or type(t.extra.progress) ~= "number" then return false end
    return t.extra.progress ~= 1
end

local function SplicePass()
    Sweep(1, function(x, y)
        local tries = 0

        while SpthtAlive() and tries < 3 do
            if not NeedSplice(GetTile(x, y)) then break end
            CheckAndTake()
            Act(x, y, spCfg.id2)
            tries = tries + 1
        end
    end)
end

local function UseMagplant(i)
    activeMag = i
    Sleep(800)
    if spMags[i] then TakeRemote(spMags[i]) end
    magplantEmpty = false
end

local function SPTHTLoop()
    spMags = FindSpliceMagplants()

    if #spMags < 2 then
        Log("Splice magplants not found (need 2 magplants with bg 14).")
        running["AutoSPTHT"] = false
        HookOff()
        if not PthtAlive() then spliceMode = false end
        return
    end

    if spCfg.swap then spMags[1], spMags[2] = spMags[2], spMags[1] end

    while SpthtAlive() do
        activeMag = 0
        HT()
        HTSisa()
        Sleep(500)
        if not SpthtAlive() then break end

        UseMagplant(1)
        PT()
        FillEmptySpace()
        if not SpthtAlive() then break end

        UseMagplant(2)
        SplicePass()
        if not SpthtAlive() then break end

        activeMag = 0
        Sleep(500)

        local x, y = PlayerTile()
        SendDialog("world_spray", "tilex|" .. x .. "|\ntiley|" .. y .. "|\nusingid|12600|")
        Sleep(500)
        HT()
        HTSisa()

        if SpthtAlive() then pthtCount = pthtCount + 1 end
    end

    running["AutoSPTHT"] = false
    HookOff()
    if not PthtAlive() then spliceMode = false end
end

-- AUTO RETRIEVE MAGPLANT

local function RetriveMagLoop()
    while MagAlive() do
        for _ = 1, magLoops[magCfg.mode + 1] or 220 do
            if not MagAlive() then break end

            local x, y = PlayerTile()
            RemoveItems(x, y + 1, magCfg.removeAmount)
            Sleep(10)

            SendDialog("drop_item", "itemID|" .. magCfg.itemID .. "|\ncount|" .. magCfg.itemAmount)
            Sleep(10)
        end

        if magCfg.autoMove and MagAlive() then MoveRight() end
    end

    running["AutoRetriveMag"] = false
end

-- TAKE FLOATING ITEMS

local function TakeAllObjects(itemID)
    while FloatingAlive() do
        local found = false

        for _, obj in pairs(GetObjectList()) do
            if not FloatingAlive() then break end

            if itemID == nil or obj.id == itemID then
                local x = math.floor(obj.pos.x / 32)
                local y = math.floor(obj.pos.y / 32)

                SendPacketRaw(false, { type = 0, state = 0, value = 0, px = x, py = y, x = x * 32, y = y * 32 })
                Sleep(1)

                SendPacketRaw(false, { type = 11, value = obj.oid, px = x, py = y, x = x * 32, y = y * 32 })
                found = true
                Sleep(1)
                break
            end
        end

        if not found then
            Log("All matching objects have been collected or none remain.")
            break
        end

        Sleep(1)
    end

    running["TakeFloatingItem"] = false
end

-- AUTO EXCHANGE

local function ExchangeLoop()
    AddHook("OnVariant", "block_dialog", function(var)
        if var[0] == "OnDialogRequest" then return true end
    end)

    local function TakeItem()
        local x, y = PlayerTile()
        RemoveItems(x, y + 1, exchangeCfg.removeAmount)
        Sleep(10)
    end

    while ExchangeAlive() do
        local trades = exchangeTrades[exchangeCfg.type]

        for _ = 1, magLoops[exchangeCfg.mode + 1] or 220 do
            if not ExchangeAlive() then break end

            for i, trade in ipairs(trades) do
                if i > 1 then
                    Sleep(10)
                    if not ExchangeAlive() then break end
                end

                TakeItem()
                SendDialog("nv_exchange_list", "buttonClicked|nv_trade_" .. trade)
            end

            Sleep(10)
        end

        if exchangeCfg.autoMove and ExchangeAlive() then MoveRight() end
    end

    RemoveHook("block_dialog")
    running["AutoExchange"] = false
end

-- AUTO PUT PLAT

local function AutoPutPlatLoop()
    local world = GetWorld()

    if not world then
        Log("World not found.")
        running["AutoPutPlat"] = false
        return
    end

    for y = world.height - 2, 0, -2 do
        if not PutPlatAlive() then break end

        for x = 0, world.width - 1 do
            if not PutPlatAlive() then break end

            local tile = GetTile(x, y)

            if tile and tile.fg == 0 then
                Path(x, y, 32)
                Sleep(10)

                while PutPlatAlive() do
                    local current = GetTile(x, y)
                    if not current or current.fg ~= 0 then break end

                    SendPacketRaw(false, { state = 32, x = x * 32 - 32, y = y * 32 })
                    Sleep(10)

                    SendPacketRaw(false, { type = 3, value = 5640, px = x, py = y, x = x * 32, y = y * 32 })
                    Sleep(putPlatCfg.delay)
                end
            end
        end
    end

    Log(PutPlatAlive() and "PUT PLAT DONE" or "AutoPutPlat stopped.")
    running["AutoPutPlat"] = false
end

-- MISC: DROP BACKPACK BY ID

local function DropByIDLoop()
    while DropIDAlive() do
        SendDialog("dropbp_menu", "drop_amt_" .. dropCfg.id .. "|" .. dropCfg.amount)
        Sleep(1000)
    end

    running["DropByID"] = false
end

-- FIND ITEM ID

local function ItemInfo(id)
    local ok, r = pcall(GetItemInfoByID, id)
    if ok and type(r) == "table" then return r end
end

local function SearchItems(q)
    find.searching = true
    find.results = {}
    find.status = ""

    if type(GetItemInfoByID) ~= "function" then
        find.status = "GetItemInfoByID is not available."
        find.searching = false
        return
    end

    local n = tonumber(q)

    if n then
        local info = ItemInfo(n)
        if info and info.name then
            find.results[1] = { id = n, name = info.name }
        end
    else
        local lq = q:lower()

        for id = 0, ITEM_MAX do
            local info = ItemInfo(id)

            if info and info.name and info.name:lower():find(lq, 1, true) then
                find.results[#find.results + 1] = { id = id, name = info.name }
                if #find.results >= 50 then break end
            end

            if id % 500 == 0 then Sleep(1) end
        end
    end

    find.status = (#find.results == 0) and "No items found." or (#find.results .. " found. Tap to copy ID.")
    find.searching = false
end

-- UI HELPERS

local function HowToUse(...)
    ImGui.SeparatorText("How to use")
    for _, line in ipairs({ ... }) do
        ImGui.TextWrapped(line)
    end
    ImGui.Spacing()
end

local function InputInt(label, tbl, key, min)
    ImGui.SetNextItemWidth(250)
    local _, v = ImGui.InputInt(label, tbl[key])
    if min and v < min then v = min end
    tbl[key] = v
end

local function Checkbox(label, tbl, key)
    local _
    _, tbl[key] = ImGui.Checkbox(label, tbl[key])
end

local function Combo(label, tbl, key, items)
    local _
    ImGui.SetNextItemWidth(250)
    _, tbl[key] = ImGui.Combo(label, tbl[key], items)
end

-- UI PANELS

local function DrawPTHTInputs()
    HowToUse("1. You must use a Nova Magplant.", "2. Put Blackrock Wall in the seed magplant.")

    ImGui.Text("PTHT count: " .. pthtCount)
    ImGui.Spacing()

    InputInt("Block ID", cfg, "id")
    InputInt("Seed ID", cfg, "seed")
    InputInt("Delay (ms)", cfg, "delay", 0)

    Checkbox("Auto retrieve 20k magplant", cfg, "autoRet")
    Checkbox("Auto drop seed backpack", cfg, "dropSeed")

    ImGui.BeginDisabled(not cfg.dropSeed)
    InputInt("Drop amount", cfg, "dropAmount", 1)
    ImGui.EndDisabled()

    Checkbox("Auto world size", cfg, "autoSize")
    if cfg.autoSize then UpdateWorldSize() end

    ImGui.BeginDisabled(cfg.autoSize)
    InputInt("Size X", cfg, "sizeX", 1)
    InputInt("Size Y", cfg, "sizeY", 1)
    ImGui.EndDisabled()
end

local function DrawSPTHTInputs()
    HowToUse(
        "1. You must use Nova Magplants.",
        "2. The world must have exactly 2 magplants with background 14.",
        "3. The first magplant is planted first, the second one is planted to splice."
    )

    ImGui.Text("SPTHT count: " .. pthtCount)
    ImGui.Spacing()

    InputInt("First plant ID", spCfg, "id1")
    InputInt("Second plant ID", spCfg, "id2")
    InputInt("Result seed ID", spCfg, "seed")
    InputInt("Delay (ms)", cfg, "delay", 0)

    Checkbox("Swap magplant order", spCfg, "swap")

    Checkbox("Auto world size", cfg, "autoSize")
    if cfg.autoSize then UpdateWorldSize() end

    ImGui.BeginDisabled(cfg.autoSize)
    InputInt("Size X", cfg, "sizeX", 1)
    InputInt("Size Y", cfg, "sizeY", 1)
    ImGui.EndDisabled()
end

local function DrawMagInputs()
    HowToUse(
        "1. Turn off enable collect on magplant.",
        "2. Stand above the magplant that you want to retrieve.",
        "3. Face the player to the left."
    )

    Combo("Magplant Type", magCfg, "mode", magModes)
    InputInt("Retrieve amount", magCfg, "removeAmount", 1)
    InputInt("Drop Item ID", magCfg, "itemID", 0)
    InputInt("Drop amount", magCfg, "itemAmount", 1)
    Checkbox("Auto move to right side", magCfg, "autoMove")
end

local function DrawFloatingInputs()
    ImGui.SeparatorText("Settings")

    Checkbox("Take All", floatingCfg, "takeAll")

    ImGui.BeginDisabled(floatingCfg.takeAll)
    InputInt("Item ID", floatingCfg, "itemID", 0)
    ImGui.EndDisabled()
end

local function DrawExchangeInputs()
    HowToUse("1. Stand above the magplant that you want to use.")

    Combo("Magplant Type", exchangeCfg, "mode", magModes)

    ImGui.SetNextItemWidth(250)
    local changed, idx = ImGui.Combo("Exchange Type", exchangeCfg.type - 1, exchangeTypes)
    if changed then exchangeCfg.type = idx + 1 end

    InputInt("Retrieve Amount", exchangeCfg, "removeAmount", 1)
    Checkbox("Auto move to right side", exchangeCfg, "autoMove")
end

local function DrawPutPlatInputs()
    HowToUse("1. Take magplant remote manually.")
    InputInt("Delay (ms)", putPlatCfg, "delay", 0)
end

local panels = {
    AutoPTHT = DrawPTHTInputs,
    AutoSPTHT = DrawSPTHTInputs,
    AutoRetriveMag = DrawMagInputs,
    TakeFloatingItem = DrawFloatingInputs,
    AutoExchange = DrawExchangeInputs,
    AutoPutPlat = DrawPutPlatInputs,
}

-- START / STOP

local starters = {
    AutoPTHT = function()
        magplantEmpty = false
        retrieving = false
        spliceMode = false
        pthtCount = 0
        if cfg.autoSize then UpdateWorldSize() end
        HookOn()
        RunThread(PTHTLoop)
    end,

    AutoSPTHT = function()
        magplantEmpty = false
        retrieving = false
        spliceMode = true
        activeMag = 0
        pthtCount = 0
        if cfg.autoSize then UpdateWorldSize() end
        HookOn()
        RunThread(SPTHTLoop)
    end,

    AutoRetriveMag = function()
        RunThread(RetriveMagLoop)
    end,

    TakeFloatingItem = function()
        local itemID = (not floatingCfg.takeAll) and floatingCfg.itemID or nil
        RunThread(function() TakeAllObjects(itemID) end)
    end,

    AutoExchange = function()
        RunThread(ExchangeLoop)
    end,

    AutoPutPlat = function()
        RunThread(AutoPutPlatLoop)
    end,

    DropByID = function()
        RunThread(DropByIDLoop)
    end,
}

local function StartScript(name)
    if running[name] then return end

    if (name == "AutoPTHT" and SpthtAlive()) or (name == "AutoSPTHT" and PthtAlive()) then
        Log("Stop AutoPTHT / AutoSPTHT first before starting the other one.")
        return
    end

    running[name] = true
    Log("Start: " .. name)
    starters[name]()
end

local function StopScript(name)
    running[name] = false
    Log("Stop: " .. name)

    if name == "AutoPTHT" or name == "AutoSPTHT" then
        retrieving = false
        HookOff()
    end
end

-- TABS

local function DrawMainScript()
    if ImGui.BeginChild("list", ImVec2(200, 0), ImGui.ChildFlags.Borders) then
        for _, name in ipairs(scripts) do
            if ImGui.Selectable(name, selected == name) then
                selected = name
            end
        end
    end
    ImGui.EndChild()

    ImGui.SameLine()

    if ImGui.BeginChild("detail", ImVec2(0, 0), ImGui.ChildFlags.Borders) then
        if selected then
            local isRunning = running[selected] == true

            ImGui.Text(selected)
            ImGui.Separator()
            ImGui.Text("Status: " .. (isRunning and "Running" or "Stopped"))
            ImGui.Spacing()

            panels[selected]()
            ImGui.Spacing()

            ImGui.BeginDisabled(isRunning)
            if ImGui.Button("Start " .. selected, ImVec2(-1, 60)) then
                StartScript(selected)
            end
            ImGui.EndDisabled()

            ImGui.BeginDisabled(not isRunning)
            if ImGui.Button("Stop " .. selected, ImVec2(-1, 60)) then
                StopScript(selected)
            end
            ImGui.EndDisabled()
        else
            ImGui.TextDisabled("Select a script on the left")
        end
    end
    ImGui.EndChild()
end

local function DrawMisc()
    ImGui.SeparatorText("Drop Backpack")

    InputInt("Item ID", dropCfg, "id", 0)
    InputInt("Drop amount", dropCfg, "amount", 1)

    local on = running["DropByID"] == true
    local changed, v = ImGui.Checkbox("Drop backpack by ID", on)

    if changed then
        if v then StartScript("DropByID") else StopScript("DropByID") end
    end
end

local function DrawFindItem()
    ImGui.SeparatorText("Find Item ID")

    ImGui.SetNextItemWidth(250)
    local _, text = ImGui.InputText("Name or ID", find.query)
    find.query = text

    ImGui.BeginDisabled(find.searching or find.query == "")
    if ImGui.Button("Search", ImVec2(250, 50)) then
        local q = find.query
        RunThread(function() SearchItems(q) end)
    end
    ImGui.EndDisabled()

    if find.searching then
        ImGui.TextDisabled("Searching...")
    elseif find.status ~= "" then
        ImGui.TextWrapped(find.status)
    end

    if ImGui.BeginChild("results", ImVec2(0, 0), ImGui.ChildFlags.Borders) then
        for _, item in ipairs(find.results) do
            ImGui.PushID(item.id)
            if ImGui.Selectable(item.name .. "  [" .. item.id .. "]", false) then
                ImGui.SetClipboardText(tostring(item.id))
            end
            ImGui.PopID()
        end
    end
    ImGui.EndChild()
end

-- MAIN RENDER

local function Render()
    if not open then return end

    ImGui.SetNextWindowPos(ImVec2(50, 50), ImGui.Cond.FirstUseEver)
    ImGui.SetNextWindowSize(ImVec2(680, 520), ImGui.Cond.FirstUseEver)

    local visible
    visible, open = ImGui.Begin("Script Manager", open)

    if visible then
        if ImGui.BeginTabBar("tabs") then
            if ImGui.BeginTabItem("Main Script") then
                DrawMainScript()
                ImGui.EndTabItem()
            end

            if ImGui.BeginTabItem("Misc") then
                DrawMisc()
                ImGui.EndTabItem()
            end

            if ImGui.BeginTabItem("Find Item ID") then
                DrawFindItem()
                ImGui.EndTabItem()
            end

            ImGui.EndTabBar()
        end
    end

    ImGui.End()
end

AddHook("OnDraw", "ScriptManagerUI", Render)