if SERVER then
    hook.Add("Initialize", "StalMod_ChestDBInit", function()
        if not sql.TableExists("gmod_chests") then
            sql.Query([[
                CREATE TABLE gmod_chests (
                    id VARCHAR(36) PRIMARY KEY,
                    map VARCHAR(64) NOT NULL,
                    posX FLOAT NOT NULL,
                    posY FLOAT NOT NULL,
                    posZ FLOAT NOT NULL,
                    angX FLOAT NOT NULL,
                    angY FLOAT NOT NULL,
                    angZ FLOAT NOT NULL,
                    sizeX INTEGER DEFAULT 10,
                    sizeY INTEGER DEFAULT 8,
                    locked INTEGER DEFAULT 0
                )
            ]])
        end

        if not sql.TableExists("gmod_chest_items") then
            sql.Query([[
                CREATE TABLE gmod_chest_items (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    chestID VARCHAR(36) NOT NULL,
                    itemID TEXT NOT NULL,
                    uniqueID TEXT NOT NULL,
                    posX INTEGER NOT NULL,
                    posY INTEGER NOT NULL,
                    amount INTEGER DEFAULT 1,
                    maxStack INTEGER DEFAULT 1,
                    FOREIGN KEY(chestID) REFERENCES gmod_chests(id)
                )
            ]])
        end
        
        -- Создание индексов для оптимизации
        sql.Query("CREATE INDEX IF NOT EXISTS idx_chest_items_chestID ON gmod_chest_items(chestID)")
        sql.Query("CREATE INDEX IF NOT EXISTS idx_chests_map ON gmod_chests(map)")
        
        -- Загрузка сундуков карты
        timer.Simple(5, function()
            local map = game.GetMap()
            local chests = sql.Query("SELECT * FROM gmod_chests WHERE map = " .. sql.SQLStr(map))
            
            if chests then
                for _, chestData in ipairs(chests) do
                    local chest = ents.Create("stalker_chest")
                    chest:SetPos(Vector(chestData.posX, chestData.posY, chestData.posZ))
                    chest:SetAngles(Angle(chestData.angX, chestData.angY, chestData.angZ))
                    chest:SetSizeX(chestData.sizeX)
                    chest:SetSizeY(chestData.sizeY)
                    chest:SetLocked(chestData.locked == 1)
                    chest:SetChestID(chestData.id)
                    chest:Spawn()
                    chest:Activate()
                end
                print("[StalMod] Загружено " .. #chests .. " сундуков для карты " .. map)
            end
        end)
    end)

    -- Команда для спавна сундука
    concommand.Add("gm_spawn_chest", function(ply, cmd, args)
        if IsValid(ply) and not ply:IsAdmin() then
            ply:ChatPrint("Только для администраторов!")
            return
        end
        
        local tr
        if IsValid(ply) then
            tr = ply:GetEyeTrace()
        else
            tr = {HitPos = Vector(0,0,0)}
        end
        
        local chest = ents.Create("stalker_chest")
        chest:SetPos(tr.HitPos + Vector(0,0,30))
        chest:Spawn()
        chest:Activate()
        
        if IsValid(ply) then
            ply:ChatPrint("Сундук создан!")
        end
    end)
end

function StalMod.Inventory:UpdateGridForAddedItem(inv, itemData)
    local itemInfo = self.Items[itemData.id]
    for dx = 0, itemInfo.SizeX - 1 do
        for dy = 0, itemInfo.SizeY - 1 do
            local x = itemData.pos.x + dx
            local y = itemData.pos.y + dy
            inv.grid[x] = inv.grid[x] or {}
            inv.grid[x][y] = itemData.uniqueID
        end
    end
end

function StalMod.Inventory:UpdateGridForRemovedItem(inv, itemData)
    local itemInfo = self.Items[itemData.id]
    for dx = 0, itemInfo.SizeX - 1 do
        for dy = 0, itemInfo.SizeY - 1 do
            local x = itemData.pos.x + dx
            local y = itemData.pos.y + dy
            if inv.grid[x] then
                inv.grid[x][y] = nil
            end
        end
    end
end