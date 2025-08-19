include("shared.lua")

-- Состояние перетаскивания
local dragState = {
    active = false,
    item = nil,
    source = nil, -- "chest" или "player"
    offsetX = 0,
    offsetY = 0,
    startTime = 0
}

local chestFrame
local activeChest
local chestInventory = {}

function ENT:Draw()
    self:DrawModel()
    
    if LocalPlayer():GetPos():Distance(self:GetPos()) < 300 then
        local ang = self:GetAngles()
        ang:RotateAroundAxis(ang:Up(), 90)
        ang:RotateAroundAxis(ang:Forward(), 90)
        
        cam.Start3D2D(self:GetPos() + self:GetUp() * 40, ang, 0.1)
            draw.SimpleText("Сундук", "DermaLarge", 0, 0, Color(255,255,255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            if self:GetLocked() then
                draw.SimpleText("(Закрыт)", "DermaDefault", 0, 20, Color(255,50,50), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
            end
        cam.End3D2D()
    end
end

net.Receive("StalMod_ChestUpdate", function()
    chestInventory = {}
    activeChest = net.ReadEntity()
    local count = net.ReadUInt(16)
    
    for i = 1, count do
        table.insert(chestInventory, {
            id = net.ReadString(),
            uniqueID = net.ReadString(),
            pos = {
                x = net.ReadUInt(8),
                y = net.ReadUInt(8)
            },
            amount = net.ReadUInt(16)
        })
    end
    
    OpenChestUI()
end)

function OpenChestUI()
    if IsValid(chestFrame) then chestFrame:Remove() end
    if not IsValid(activeChest) then return end
    
    local w, h = 1000, 600
    chestFrame = vgui.Create("DFrame")
    chestFrame:SetSize(w, h)
    chestFrame:Center()
    chestFrame:SetTitle("Сундук")
    chestFrame:MakePopup()
    chestFrame:ShowCloseButton(true)
    
    chestFrame.OnClose = function()
        net.Start("StalMod_ChestClose")
        net.SendToServer()
        activeChest = nil
        dragState.active = false
    end
    
    -- Панель сундука
    local chestPanel = vgui.Create("DPanel", chestFrame)
    chestPanel:Dock(LEFT)
    chestPanel:SetWidth(w/2 - 15)
    chestPanel:DockMargin(10, 30, 5, 10)
    chestPanel.Paint = function(self, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(60, 60, 70, 220))
        draw.SimpleText("Сундук ("..activeChest:GetSizeX().."x"..activeChest:GetSizeY()..")", "DermaDefaultBold", w/2, 5, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        
        -- Рисуем сетку и предметы
        DrawInventoryGrid(activeChest:GetSizeX(), activeChest:GetSizeY(), w, h - 25)
        DrawItems(chestInventory, w, h - 25, activeChest:GetSizeX(), activeChest:GetSizeY(), false)
    end
    
    -- Обработка мыши в сундуке
    chestPanel.OnMousePressed = function(panel, mouse)
        if mouse ~= MOUSE_LEFT then return end
        
        local mx, my = panel:ScreenToLocal(gui.MousePos())
        local item = GetHoveredItem(mx, my, chestInventory, activeChest:GetSizeX(), activeChest:GetSizeY(), panel:GetWide(), panel:GetTall() - 25)
        
        if item then
            StartDragging(item, mx, my, "chest")
        end
    end
    
    -- Панель инвентаря игрока
    local invPanel = vgui.Create("DPanel", chestFrame)
    invPanel:Dock(RIGHT)
    invPanel:SetWidth(w/2 - 15)
    invPanel:DockMargin(5, 30, 10, 10)
    invPanel.Paint = function(self, w, h)
        draw.RoundedBox(4, 0, 0, w, h, Color(60, 60, 70, 220))
        draw.SimpleText("Инвентарь ("..StalMod.Inventory.INVENTORY_SIZE_X.."x"..StalMod.Inventory.INVENTORY_SIZE_Y..")", "DermaDefaultBold", w/2, 5, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        
        -- Рисуем сетку и предметы
        DrawInventoryGrid(StalMod.Inventory.INVENTORY_SIZE_X, StalMod.Inventory.INVENTORY_SIZE_Y, w, h - 25)
        
        if LocalPlayer().Inventory and LocalPlayer().Inventory.items then
            DrawItems(LocalPlayer().Inventory.items, w, h - 25, StalMod.Inventory.INVENTORY_SIZE_X, StalMod.Inventory.INVENTORY_SIZE_Y, true)
        end
    end
    
    -- Обработка мыши в инвентаре
    invPanel.OnMousePressed = function(panel, mouse)
        if mouse ~= MOUSE_LEFT then return end
        
        local mx, my = panel:ScreenToLocal(gui.MousePos())
        local item = GetHoveredItem(mx, my, LocalPlayer().Inventory.items, StalMod.Inventory.INVENTORY_SIZE_X, StalMod.Inventory.INVENTORY_SIZE_Y, panel:GetWide(), panel:GetTall() - 25)
        
        if item then
            print("[ChestDebug] Получено сообщение о перемещении")
            StartDragging(item, mx, my, "player")
        end
    end
    
    -- Кнопка закрытия
    local closeBtn = vgui.Create("DButton", chestFrame)
    closeBtn:SetText("✕")
    closeBtn:SetPos(w - 30, 0)
    closeBtn:SetSize(30, 30)
    closeBtn:SetFont("DermaDefaultBold")
    closeBtn.DoClick = function()
        chestFrame:Close()
    end
    
    -- Кнопка замка
    if LocalPlayer():IsAdmin() then
        local lockBtn = vgui.Create("DButton", chestFrame)
        lockBtn:SetText(activeChest:GetLocked() and "🔒" or "🔓")
        lockBtn:SetPos(w - 60, 0)
        lockBtn:SetSize(30, 30)
        lockBtn.DoClick = function()
            net.Start("StalMod_ChestLock")
                net.WriteEntity(activeChest)
            net.SendToServer()
            chestFrame:Close()
        end
    end
    
    -- Обработка отпускания мыши
    chestFrame.OnMouseReleased = function(panel, mouse)
        if mouse == MOUSE_LEFT and dragState.active then
            EndDragging()
        end
    end

    invPanel.OnMouseReleased = function(panel, mouse)
        if mouse == MOUSE_LEFT and dragState.active then
            EndDragging()
        end
    end
end

function DrawInventoryGrid(sizeX, sizeY, panelW, panelH)
    surface.SetDrawColor(255, 255, 255, 30)
    
    -- Вертикальные линии
    for x = 0, sizeX do
        local lineX = x * (panelW / sizeX)
        surface.DrawLine(lineX, 0, lineX, panelH)
    end
    
    -- Горизонтальные линии
    for y = 0, sizeY do
        local lineY = y * (panelH / sizeY)
        surface.DrawLine(0, lineY, panelW, lineY)
    end
end

function DrawItems(items, panelW, panelH, gridSizeX, gridSizeY, isPlayer)
    if not items then return end
    
    local cellW = panelW / gridSizeX
    local cellH = panelH / gridSizeY
    
    for _, item in ipairs(items) do
        local itemInfo = StalMod.Inventory.Items[item.id]
        if not itemInfo then continue end
        
        local x = (item.pos.x - 1) * cellW
        local y = (item.pos.y - 1) * cellH
        local width = itemInfo.SizeX * cellW
        local height = itemInfo.SizeY * cellH
        
        -- Пропускаем перетаскиваемый предмет
        if dragState.active and dragState.item and dragState.item.uniqueID == item.uniqueID then
            continue
        end
        
        -- Цвет фона предмета
        local bgColor = isPlayer and Color(80, 160, 80, 200) or Color(80, 80, 160, 200)
        surface.SetDrawColor(bgColor)
        surface.DrawRect(x, y, width, height)
        
        -- Рамка
        surface.SetDrawColor(isPlayer and Color(120, 220, 120) or Color(120, 120, 220))
        surface.DrawOutlinedRect(x, y, width, height)
        
        -- Иконка
        local iconMat = Material(itemInfo.IconMat or "error")
        if not iconMat:IsError() then
            surface.SetMaterial(iconMat)
            surface.SetDrawColor(255, 255, 255)
            surface.DrawTexturedRect(x + 2, y + 2, width - 4, height - 4)
        end
        
        -- Количество для стаков
        if itemInfo.Stackable and item.amount > 1 then
            draw.SimpleText(item.amount, "DermaDefaultBold", x + 5, y + 5, color_white)
        end
    end
end

function GetHoveredItem(mx, my, items, gridSizeX, gridSizeY, panelW, panelH)
    if not items then return nil end
    
    local cellW = panelW / gridSizeX
    local cellH = panelH / gridSizeY
    
    local gridX = math.floor(mx / cellW) + 1
    local gridY = math.floor(my / cellH) + 1
    
    for _, item in ipairs(items) do
        local itemInfo = StalMod.Inventory.Items[item.id]
        if not itemInfo then continue end
        
        if gridX >= item.pos.x and gridX < item.pos.x + itemInfo.SizeX and
           gridY >= item.pos.y and gridY < item.pos.y + itemInfo.SizeY then
            return item
        end
    end
    
    return nil
end

function StartDragging(item, mx, my, source)
    local itemInfo = StalMod.Inventory.Items[item.id]
    if not itemInfo then return end
    
    -- Рассчитываем смещение внутри предмета
    local cellW, cellH
    if source == "chest" then
        cellW = (chestFrame:GetChildren()[2]:GetWide() / activeChest:GetSizeX())
        cellH = ((chestFrame:GetChildren()[2]:GetTall() - 25) / activeChest:GetSizeY())
    else
        cellW = (chestFrame:GetChildren()[3]:GetWide() / StalMod.Inventory.INVENTORY_SIZE_X)
        cellH = ((chestFrame:GetChildren()[3]:GetTall() - 25) / StalMod.Inventory.INVENTORY_SIZE_Y)
    end
    
    local itemX = (item.pos.x - 1) * cellW
    local itemY = (item.pos.y - 1) * cellH
    
    dragState = {
        active = true,
        item = item,
        source = source,
        offsetX = mx - itemX,
        offsetY = my - itemY,
        sizeX = itemInfo.SizeX,
        sizeY = itemInfo.SizeY,
        startTime = CurTime()
    }
end

function EndDragging()
    if not dragState.active then return end
    
    local mx, my = gui.MousePos()
    local targetPanel = nil
    local targetType = nil
    
    -- Определяем, над какой панелью отпустили предмет
    if IsValid(chestFrame) then
        -- Находим панели по их позиции в иерархии
        local children = chestFrame:GetChildren()
        local chestPanel = children[2]  -- Первая панель (сундук)
        local invPanel = children[3]    -- Вторая панель (инвентарь)
        
        if not IsValid(chestPanel) or not IsValid(invPanel) then
            print("[Chest] Ошибка: не найдены панели инвентаря!")
            dragState.active = false
            return
        end
        
        local cx, cy = chestPanel:LocalToScreen(0, 0)
        local cw, ch = chestPanel:GetSize()
        local ix, iy = invPanel:LocalToScreen(0, 0)
        local iw, ih = invPanel:GetSize()
        
        -- Проверяем, находится ли курсор над панелью сундука
        if mx >= cx and mx <= cx + cw and my >= cy and my <= cy + ch then
            targetPanel = chestPanel
            targetType = "chest"
        -- Проверяем, находится ли курсор над панелью инвентаря игрока
        elseif mx >= ix and mx <= ix + iw and my >= iy and my <= iy + ih then
            targetPanel = invPanel
            targetType = "player"
        end
    end
    
    -- Если отпустили над панелью, вычисляем позицию
    if targetPanel and targetType and targetType ~= dragState.source then
        local localX, localY = targetPanel:ScreenToLocal(mx, my)
        local panelW, panelH = targetPanel:GetSize()
        
        local gridSizeX, gridSizeY
        if targetType == "chest" then
            gridSizeX = activeChest:GetSizeX()
            gridSizeY = activeChest:GetSizeY()
        else
            gridSizeX = StalMod.Inventory.INVENTORY_SIZE_X
            gridSizeY = StalMod.Inventory.INVENTORY_SIZE_Y
        end
        
        local cellW = panelW / gridSizeX
        local cellH = panelH / gridSizeY
        
        -- Рассчитываем целевую позицию в сетке
        local targetX = math.floor(localX / cellW) + 1
        local targetY = math.floor(localY / cellH) + 1
        
        -- Проверка границ с учетом размера предмета
        if targetX < 1 or targetY < 1 or 
           (targetX + dragState.sizeX - 1) > gridSizeX or 
           (targetY + dragState.sizeY - 1) > gridSizeY 
        then
            LocalPlayer():ChatPrint("Нельзя разместить здесь - выходит за границы!")
            dragState.active = false
            return
        end
        
        print("[Chest] Отправка запроса на перемещение:", 
              "From:", dragState.source, 
              "To:", targetType, 
              "Pos:", targetX, targetY)
        
        -- Отправляем запрос на сервер
        net.Start("StalMod_ChestMoveItem")
            net.WriteEntity(activeChest)
            net.WriteString(dragState.source)
            net.WriteString(dragState.item.uniqueID)
            net.WriteString(targetType)
            net.WriteUInt(targetX, 8)
            net.WriteUInt(targetY, 8)
        net.SendToServer()
    else
        print("[Chest] Предмет отпущен вне панелей или над той же панелью")
    end
    
    dragState.active = false
end

-- Отрисовка перетаскиваемого предмета
hook.Add("HUDPaint", "ChestDragItemPaint", function()
    if not dragState.active then return end
    
    local mx, my = gui.MousePos()
    local itemInfo = StalMod.Inventory.Items[dragState.item.id]
    if not itemInfo then
        dragState.active = false
        return
    end
    
    -- Размер предмета в пикселях
    local width = dragState.sizeX * 50
    local height = dragState.sizeY * 50
    
    -- Позиция с учетом смещения
    local posX = mx - dragState.offsetX
    local posY = my - dragState.offsetY
    
    -- Фон предмета
    local bgColor = dragState.source == "chest" and Color(80, 80, 160, 180) or Color(80, 160, 80, 180)
    surface.SetDrawColor(bgColor)
    surface.DrawRect(posX, posY, width, height)
    
    -- Рамка
    surface.SetDrawColor(255, 255, 255, 200)
    surface.DrawOutlinedRect(posX, posY, width, height, 2)
    
    -- Иконка
    local iconMat = Material(itemInfo.IconMat or "error")
    if not iconMat:IsError() then
        surface.SetMaterial(iconMat)
        surface.SetDrawColor(255, 255, 255)
        surface.DrawTexturedRect(posX + 5, posY + 5, width - 10, height - 10)
    end
    
    -- Название предмета
    draw.SimpleText(itemInfo.Name, "DermaDefault", posX + width/2, posY - 20, color_white, TEXT_ALIGN_CENTER)
    
    -- Количество для стаков
    if itemInfo.Stackable and dragState.item.amount > 1 then
        draw.SimpleText(dragState.item.amount, "DermaDefaultBold", posX + 10, posY + 10, color_white)
    end
end)