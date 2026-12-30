-- what is inside stays the same thing: ammo, attachments and all
local ITEM, REACH = "Gear_PowerCable", 110
local MODEL = "/Game/Environments/Props/ThirdParty/SurvivalProps/Models/Dufflebag_mdl.Dufflebag_mdl"
local putting = {} -- what players are moving from their pockets into a bag
local bags, placed = {}, false -- { item, wearer (a player's id, or nil), stuff, at, prop, missing }

local function Setting(name, fallback)
    local v = GetSetting(name)
    return if v == nil then fallback else v
end
local function Keep(list, fn)
    local r = {}
    for _, x in list do
        if fn(x) then
            table.insert(r, x)
        end
    end
    return r
end
local function BagOf(item)
    for _, b in bags do
        if b.item.id == item.id then
            return b
        end
    end
    local b = { item = item, wearer = nil, stuff = {}, at = item:GetOrigin(), prop = nil, missing = 0 }
    table.insert(bags, b)
    return b
end
local function WornBy(player)
    for _, b in bags do
        if b.wearer == player.id then
            return b
        end
    end
    return nil
end
local function Tidy(b)
    b.stuff = Keep(b.stuff, function(s)
        return s:IsValid()
    end)
end
local function Place(b)
    return if b.item:IsValid() then b.item:GetOrigin() else b.at
end

local function Store(b, item)
    Tidy(b)
    if #b.stuff >= Setting("BackpackSlots", 12) then
        return false
    end
    item:Hide()
    table.insert(b.stuff, item)
    return true
end
local function Spill(b)
    for _, s in b.stuff do
        if s:IsValid() then
            s:SetOrigin(b.at + Vector(0, 0, 40))
            s:Show()
        end
    end
    b.stuff = {}
end
local function TakeOff(b)
    b.wearer = nil
    b.missing = 0
    if b.prop then
        b.prop:Remove()
        b.prop = nil
    end
end
local function PutOn(b, player)
    b.wearer = player.id
    b.at = player:GetOrigin()
    After(0.1, function()
        if b.wearer ~= player.id or b.prop then
            return
        end
        b.prop = CreateProp(MODEL, b.at)
        if b.prop then
            b.prop:AttachTo(player, "SK_Spine", Vector())
        end
    end)
end

-- the next ones go beside it
local function Ahead(player, i)
    i = i or 0
    local a = player:GetAngles()
    local turn = math.rad(if a then a.y else 0) + (if i % 2 == 1 then 1 else -1) * ((i + 1) // 2) * 0.5
    return player:GetOrigin() + Vector(math.cos(turn) * 90, math.sin(turn) * 90, 20)
end
local function Spawn(at)
    local i = SpawnItem(ITEM, at)
    if i then
        BagOf(i)
    end
end

local function Kind(name)
    if name == "LargePlank" or string.find(name, "^Ammo") then
        return 3
    end
    return if string.find(name, "^Med_") or string.find(name, "^Gear_") then 2 else 1
end

local function Open(b, player)
    Tidy(b)
    local stuff, slots = { {}, {}, {} }, Setting("BackpackSlots", 12) // 1
    for _, s in b.stuff do
        table.insert(stuff[Kind(s.name)], s)
    end
    local pockets = Keep(player:GetItems(), function(n)
        return n ~= ITEM
    end)
    player:ShowGrid(
        {
            { title = "Weapons", items = stuff[1], slots = 8 },
            { title = "Gear", items = stuff[2], slots = 4 },
            { title = "Ammo", items = stuff[3], slots = 8 },
            { title = "Inventory", items = pockets, slots = 8 },
        },
        function(group, index)
            if not group then
                return
            end
            local reachable = if b.wearer
                then b.wearer == player.id
                else b.item:IsValid() and (Place(b) - player:GetOrigin()):Length() <= 350
            if not player:IsAlive() or not reachable then
                player:CloseGrid()
                return
            end -- gone, or too far by now
            if group < 4 then
                local s = stuff[group][index]
                local at = s and table.find(b.stuff, s)
                if at and s:IsValid() and not s:Fits(player) then
                    player:Print("No room for that")
                elseif at and s:IsValid() then
                    table.remove(b.stuff, at)
                    s:GiveTo(player)
                end
            elseif #b.stuff < slots then
                putting[player.id] = { bag = b, name = pockets[index], till = GetTime() + 2 }
                player:DropItem(pockets[index])
            else
                player:Print("Your backpack is full")
            end
            After(0.3, function()
                if player:IsAlive() and (b.wearer == player.id or not b.wearer) then
                    Open(b, player)
                end
            end)
        end
    )
end

On("item_use", function(e)
    if e.item.name ~= ITEM then
        return
    end
    local b = BagOf(e.item)
    if e.action ~= "Pickup" then
        Open(b, e.player)
        return true
    end
    if WornBy(e.player) then
        e.player:Print("You already have a backpack")
        return true
    end
    PutOn(b, e.player) -- and the game picks it up
end)
AddCommand("backpack", function(player)
    local b = WornBy(player)
    if b then
        Open(b, player)
    end
end, "Look into the backpack you wear")

On("item_drop", function(e)
    local item, player = e.item, e.player
    if item.name == ITEM then
        local b = WornBy(player)
        if b then
            TakeOff(b)
            b.item = item
            b.at = item:GetOrigin()
        else
            BagOf(item)
        end
        return
    end
    local p = putting[player.id]
    putting[player.id] = nil
    if p and p.name == item.name and GetTime() < p.till and Store(p.bag, item) then
        return
    end
    local look, eye = player:GetForward(), player:GetOrigin() + Vector(0, 0, 60)
    if look then
        for _, b in bags do
            if not b.wearer and b.item:IsValid() then
                local to = b.item:GetOrigin() - eye
                local far = to:Length()
                if far < 260 and to:Dot(look) > far * 0.85 and Store(b, item) then
                    return
                end
            end
        end
    end
    local tries, timer = 0, nil
    timer = Every(0.2, function() -- while it falls and rolls
        tries += 1
        if tries > 12 or not item:IsValid() or item:IsHidden() then
            Cancel(timer)
            return
        end
        local at, best, near = item:GetOrigin(), nil, REACH
        for _, b in bags do
            if not b.wearer and b.item:IsValid() then
                local d = b.item:GetOrigin():Distance(at)
                if d < near then
                    near = d
                    best = b
                end
            end
        end
        if best and Store(best, item) then
            Cancel(timer)
        end
    end)
end)

Every(1, function()
    for _, b in bags do
        local p = b.wearer and GetPlayer(b.wearer)
        if not b.wearer then
            if b.item:IsValid() then
                b.at = b.item:GetOrigin()
                b.missing = 0
            else
                b.missing += 1
                if b.missing > 3 then
                    Spill(b)
                end
            end
        elseif p and p:HasItem(ITEM) then
            b.at = p:GetOrigin()
            b.missing = 0
        else
            b.missing += 1
            if b.missing > 3 then
                TakeOff(b)
                if not b.item:IsValid() then
                    Spill(b)
                end
            end -- it didn't fit, or its wearer has gone
        end
    end
    bags = Keep(bags, function(b)
        return b.wearer or b.item:IsValid() or #b.stuff > 0
    end)
end)

On("map_start", function()
    for _, i in GetItemsNear(Vector(), 1e7) do
        if i.name == ITEM then
            BagOf(i)
            placed = true
        end
    end
end) -- after a reload
On("player_spawn", function(e)
    if placed then
        return
    end
    placed = true
    After(1, function()
        local p = GetPlayer(e.player.id)
        if p then
            for i = 0, Setting("BackpackCount", 1) - 1 do
                Spawn(Ahead(p, i))
            end
        end
    end)
end)
On("zombie_death", function(e)
    if not e.victim or math.random() * 100 >= Setting("BackpackDropChance", 0.5) then
        return
    end
    local at = e.victim:GetOrigin()
    if at then
        After(0, function()
            Spawn(at + Vector(0, 0, 40))
        end)
    end
end)
AddAdminCommand("givebackpack", function(player, args)
    local p = if Trim(args) == "" then player else FindPlayer(Trim(args))
    if p then
        Spawn(Ahead(p))
    end
end, "[name]")
