AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("StalMod_ChestUpdate")
util.AddNetworkString("StalMod_ChestMoveItem")
util.AddNetworkString("StalMod_ChestClose")
util.AddNetworkString("StalMod_ChestLock")

function ENT:Initialize()
    self:SetModel("models/props_junk/wood_crate001a.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    
    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:Wake()
    end
    
    self:SetSizeX(10)
    self:SetSizeY(8)
    self:SetLocked(false)
    
    self.Inventory = {
        items = {},
        grid = {},
        sizeX = self:GetSizeX(),
        sizeY = self:GetSizeY()
    }
    
    self:InitializeGrid()
    
    if self:GetChestID() == "" then
        self:GenerateChestID()
    end
    
    self:LoadInventory()
end

function ENT:InitializeGrid()
    for x = 1, self.Inventory.sizeX do
        self.Inventory.grid[x] = {}
        for y = 1, self.Inventory.sizeY do
            self.Inventory.grid[x][y] = false
        end
    end
end

function ENT:GenerateChestID()
    self:SetChestID(util.SHA256(tostring(self) .. os.time() .. math.random(1, 99999)))
end

function ENT:LoadInventory()
    local query = sql.Query("SELECT * FROM gmod_chest_items WHERE chestID = " .. sql.SQLStr(self:GetChestID()))
    if not query then return end
    
    for _, item in ipairs(query) do
        self:AddItem({
            id = item.itemID,
            uniqueID = item.uniqueID,
            pos = {x = item.posX, y = item.posY},
            amount = item.amount,
            maxStack = item.maxStack
        })
    end
end

function ENT:AddItem(itemData)
    local itemInfo = StalMod.Inventory.Items[itemData.id]
    if not itemInfo then return false end
    
    -- Проверка на стаки
    if itemInfo.Stackable then
        for _, existingItem in ipairs(self.Inventory.items) do
            if existingItem.id == itemData.id and existingItem.amount < existingItem.maxStack then
                existingItem.amount = existingItem.amount + (itemData.amount or 1)
                return true
            end
        end
    end
    
    -- Проверка свободного места
    if not self:CanPlaceItem(itemData.pos.x, itemData.pos.y, itemInfo) then
        return false
    end
    
    -- Занимаем место в сетке
    for dx = 0, (itemInfo.SizeX or 1) - 1 do
        for dy = 0, (itemInfo.SizeY or 1) - 1 do
            self.Inventory.grid[itemData.pos.x + dx][itemData.pos.y + dy] = itemData.uniqueID
        end
    end
    
    table.insert(self.Inventory.items, {
        id = itemData.id,
        uniqueID = itemData.uniqueID,
        pos = itemData.pos,
        amount = itemData.amount or 1,
        maxStack = itemData.maxStack or itemInfo.MaxStack or 1
    })
    
    return true
end

function ENT:CanPlaceItem(x, y, itemInfo)
    for dx = 0, (itemInfo.SizeX or 1) - 1 do
        for dy = 0, (itemInfo.SizeY or 1) - 1 do
            local checkX = x + dx
            local checkY = y + dy
            
            -- Проверка границ
            if checkX > self.Inventory.sizeX or checkY > self.Inventory.sizeY or
               checkX < 1 or checkY < 1 then
                return false
            end
            
            -- Проверка занятости ячейки
            if self.Inventory.grid[checkX] and self.Inventory.grid[checkX][checkY] then
                return false
            end
        end
    end
    return true
end

function ENT:FindItemByUID(uniqueID)
    for k, item in ipairs(self.Inventory.items) do
        if item.uniqueID == uniqueID then
            return item, k
        end
    end
    return nil
end

function ENT:RemoveItem(uniqueID)
    local item, index = self:FindItemByUID(uniqueID)
    if not item then return false end
    
    local itemInfo = StalMod.Inventory.Items[item.id]
    
    -- Освобождаем место в сетке
    for dx = 0, (itemInfo.SizeX or 1) - 1 do
        for dy = 0, (itemInfo.SizeY or 1) - 1 do
            local x = item.pos.x + dx
            local y = item.pos.y + dy
            if self.Inventory.grid[x] then
                self.Inventory.grid[x][y] = false
            end
        end
    end
    
    table.remove(self.Inventory.items, index)
    return true
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() then return end
    if self:GetLocked() then
        activator:ChatPrint("Сундук закрыт на замок!")
        return
    end
    
    net.Start("StalMod_ChestUpdate")
        net.WriteEntity(self)
        net.WriteUInt(#self.Inventory.items, 16)
        for _, item in ipairs(self.Inventory.items) do
            net.WriteString(item.id)
            net.WriteString(item.uniqueID)
            net.WriteUInt(item.pos.x, 8)
            net.WriteUInt(item.pos.y, 8)
            net.WriteUInt(item.amount, 16)
        end
    net.Send(activator)
    
    activator.ActiveChest = self
end

function ENT:SaveInventory()
    local pos = self:GetPos()
    local ang = self:GetAngles()
    
    sql.Query(string.format([[
        INSERT OR REPLACE INTO gmod_chests (id, map, posX, posY, posZ, angX, angY, angZ, sizeX, sizeY, locked)
        VALUES (%s, %s, %f, %f, %f, %f, %f, %f, %d, %d, %d)
    ]],
        sql.SQLStr(self:GetChestID()),
        sql.SQLStr(game.GetMap()),
        pos.x, pos.y, pos.z,
        ang.p, ang.y, ang.r,
        self:GetSizeX(),
        self:GetSizeY(),
        self:GetLocked() and 1 or 0
    ))
    
    sql.Query("DELETE FROM gmod_chest_items WHERE chestID = " .. sql.SQLStr(self:GetChestID()))
    
    for _, item in ipairs(self.Inventory.items) do
        sql.Query(string.format([[
            INSERT INTO gmod_chest_items (chestID, itemID, uniqueID, posX, posY, amount, maxStack)
            VALUES (%s, %s, %s, %d, %d, %d, %d)
        ]],
            sql.SQLStr(self:GetChestID()),
            sql.SQLStr(item.id),
            sql.SQLStr(item.uniqueID),
            item.pos.x,
            item.pos.y,
            item.amount,
            item.maxStack
        ))
    end
end

function ENT:OnRemove()
    self:SaveInventory()
end

net.Receive("StalMod_ChestMoveItem", function(len, ply)
    local chest = net.ReadEntity()
    if not IsValid(chest) or chest ~= ply.ActiveChest then
        print("[Chest] Ошибка: неверный сундук или игрок не взаимодействует с ним")
        return
    end
    
    local fromType = net.ReadString()
    local uniqueID = net.ReadString()
    local toType = net.ReadString()
    local toX = net.ReadUInt(8)
    local toY = net.ReadUInt(8)
    
    print("[Chest] Получен запрос на перемещение:",
          "Player:", ply:Nick(),
          "From:", fromType,
          "To:", toType,
          "Pos:", toX, toY)

    -- Перемещение из инвентаря игрока в сундук
    if fromType == "player" and toType == "chest" then
        -- Поиск предмета в инвентаре игрока
        local itemData, itemIndex
        for k, item in ipairs(ply.Inventory.items) do
            if item.uniqueID == uniqueID then
                itemData = table.Copy(item)
                itemIndex = k
                break
            end
        end
        
        if not itemData then
            ply:ChatPrint("Предмет не найден в вашем инвентаре!")
            print("[Chest] Ошибка: предмет не найден в инвентаре игрока")
            return
        end
        
        -- Проверка возможности размещения в сундуке
        local itemInfo = StalMod.Inventory.Items[itemData.id]
        if not chest:CanPlaceItem(toX, toY, itemInfo) then
            ply:ChatPrint("Нельзя разместить здесь! Место занято.")
            print("[Chest] Ошибка: место в сундуке занято")
            return
        end
        
        -- Удаляем предмет из инвентаря игрока
        StalMod.Inventory.UpdateGridForRemovedItem(ply.Inventory, itemData)
        table.remove(ply.Inventory.items, itemIndex)
        
        -- Добавляем предмет в сундук
        itemData.pos = {x = toX, y = toY}
        table.insert(chest.Inventory.items, itemData)
        chest:UpdateGridForAddedItem(itemData)
        
        print("[Chest] Предмет успешно перемещен в сундук")
    
    -- Перемещение из сундука в инвентарь игрока
    elseif fromType == "chest" and toType == "player" then
        -- Поиск предмета в сундуке
        local itemData, itemIndex
        for k, item in ipairs(chest.Inventory.items) do
            if item.uniqueID == uniqueID then
                itemData = table.Copy(item)
                itemIndex = k
                break
            end
        end
        
        if not itemData then
            ply:ChatPrint("Предмет не найден в сундуке!")
            print("[Chest] Ошибка: предмет не найден в сундуке")
            return
        end
        
        -- Проверка возможности размещения в инвентаре игрока
        if not ply.Inventory:CanPlaceItemAt(toX, toY, itemData.id, uniqueID) then
            ply:ChatPrint("Нельзя разместить здесь! Место занято.")
            print("[Chest] Ошибка: место в инвентаре занято")
            return
        end
        
        -- Удаляем предмет из сундука
        chest:UpdateGridForRemovedItem(itemData)
        table.remove(chest.Inventory.items, itemIndex)
        
        -- Добавляем предмет в инвентарь игрока
        itemData.pos = {x = toX, y = toY}
        table.insert(ply.Inventory.items, itemData)
        StalMod.Inventory.UpdateGridForAddedItem(ply.Inventory, itemData)
        
        print("[Chest] Предмет успешно перемещен в инвентарь игрока")
    else
        print("[Chest] Ошибка: неизвестная комбинация fromType/toType", fromType, toType)
        return
    end
    
    -- Обновляем интерфейс игрока
    StalMod.Inventory.NotifyClientInventoryUpdate(ply)
    chest:SendInventoryUpdate(ply)
    
    -- Сохраняем изменения
    chest:SaveInventory()
    SaveInventoryToDatabase(ply)
end)

net.Receive("StalMod_ChestClose", function(len, ply)
    if IsValid(ply.ActiveChest) then
        ply.ActiveChest:SaveInventory()
        ply.ActiveChest = nil
    end
end)

net.Receive("StalMod_ChestLock", function(len, ply)
    local chest = net.ReadEntity()
    if not IsValid(chest) or not ply:IsAdmin() then return end
    
    chest:SetLocked(not chest:GetLocked())
    chest:SaveInventory()
    
    ply:ChatPrint("Сундук " .. (chest:GetLocked() and "закрыт" or "открыт") .. " на замок")
end)

function ENT:SendInventoryUpdate(ply)
    net.Start("StalMod_ChestUpdate")
        net.WriteEntity(self)
        net.WriteUInt(#self.Inventory.items, 16)
        for _, item in ipairs(self.Inventory.items) do
            net.WriteString(item.id)
            net.WriteString(item.uniqueID)
            net.WriteUInt(item.pos.x, 8)
            net.WriteUInt(item.pos.y, 8)
            net.WriteUInt(item.amount, 16)
        end
    net.Send(ply)
    
    -- Для отладки
    print(string.format("[Chest] Отправлено обновление инвентаря сундука (%d предметов)", #self.Inventory.items))
end

-- Обновление сетки при добавлении предмета
function ENT:UpdateGridForAddedItem(itemData)
    local itemInfo = StalMod.Inventory.Items[itemData.id]
    if not itemInfo then return end
    
    for dx = 0, itemInfo.SizeX - 1 do
        for dy = 0, itemInfo.SizeY - 1 do
            local x = itemData.pos.x + dx
            local y = itemData.pos.y + dy
            self.Inventory.grid[x] = self.Inventory.grid[x] or {}
            self.Inventory.grid[x][y] = itemData.uniqueID
        end
    end
end

-- Обновление сетки при удалении предмета
function ENT:UpdateGridForRemovedItem(itemData)
    local itemInfo = StalMod.Inventory.Items[itemData.id]
    if not itemInfo then return end
    
    for dx = 0, itemInfo.SizeX - 1 do
        for dy = 0, itemInfo.SizeY - 1 do
            local x = itemData.pos.x + dx
            local y = itemData.pos.y + dy
            if self.Inventory.grid[x] then
                self.Inventory.grid[x][y] = nil
            end
        end
    end
end