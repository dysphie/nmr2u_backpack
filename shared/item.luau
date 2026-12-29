-- the game has a power cable it never uses. it's a backpack now
DefineItem("Gear_PowerCable", {
    name = "Backpack",
    text = "Holds what you drop on it.",
    weight = 1.5,
    hold = "OpenHeld",
    icon = "/Game/UI/Icons/Common/T_UI_Backpack_Icn.T_UI_Backpack_Icn",
    model = "/Game/Environments/Props/ThirdParty/SurvivalProps/Models/Dufflebag_mdl.Dufflebag_mdl",
})
On("item_select", function(e)
    if e.text == "Gear_PowerCable" then
        Say("/backpack")
    end
end)
