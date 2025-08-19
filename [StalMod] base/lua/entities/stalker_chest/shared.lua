ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Сундук"
ENT.Author = "☯ vanila ☯"
ENT.Category = "StalMod"
ENT.Spawnable = true
ENT.AdminSpawnable = true
ENT.RenderGroup = RENDERGROUP_OPAQUE

function ENT:SetupDataTables()
    self:NetworkVar("String", 0, "ChestID")
    self:NetworkVar("Int", 1, "SizeX")
    self:NetworkVar("Int", 2, "SizeY")
    self:NetworkVar("Bool", 0, "Locked")
end