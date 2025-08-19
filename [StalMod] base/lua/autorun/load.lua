StalMod = {}
StalMod.Storage = StalMod.Storage or {}
StalMod.Inventory = StalMod.Inventory or {}
StalMod.Equipment = StalMod.Equipment or {}

function StalMod:LoadFile(path, force_prefix)
    local filename = path:match("([^/]+)$") or path
    local prefix = force_prefix or filename:match("^(%w+_)")
    
    if SERVER then
        if prefix == "sv_" then
            include(path)
        elseif prefix == "cl_" then
            AddCSLuaFile(path)
        elseif prefix == "sh_" then
            include(path)
            AddCSLuaFile(path)
        else
            print("Ошибка загрузки \"" .. path .. "\"")
        end
    else
        if prefix == "cl_" or prefix == "sh_" then
            include(path)
        else
            print("Ошибка загрузки \"" .. path .. "\"")
        end
    end
end

function StalMod:LoadDirectory(dir, force_prefix)
    local files, folders = file.Find(dir .. "/*", "LUA")
    
    for _, file in ipairs(files) do
        if file:EndsWith(".lua") then
            StalMod:LoadFile(dir .. "/" .. file, force_prefix)
        end
    end
    
    for _, folder in ipairs(folders) do
        if folder ~= "." and folder ~= ".." then
            StalMod:LoadDirectory(dir .. folder .. "/", force_prefix)
        end
    end
end

StalMod:LoadDirectory("inventory")