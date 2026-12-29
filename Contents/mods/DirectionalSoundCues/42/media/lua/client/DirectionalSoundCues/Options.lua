-- The mod's options. Saved settings go by the identifiers and by each choice's place in its list, so
-- neither can change. New choices go at the end.

local OPTIONS_ID = "DirectionalSoundCues"
local IDS = { "strength", "size", "linger", "max", "zombieVoices", "hideSeen", "colour", "devices", "danger",
	"people", "animals", "machines", "everyday", "showNumber", "sneakOnly" }

local options = nil

local Options = {}

local function addChoices(id, name, tip, default, items)
	local combo = options:addComboBox(id, getText(name), tip and getText(tip) or nil)
	for i, item in ipairs(items) do combo:addItem(item, i == default) end
end

-- Translations are not loaded yet when this file runs, so this waits for OnGameBoot.
function Options.create()
	options = PZAPI.ModOptions:create(OPTIONS_ID, getText("UI_DSC_Title"))
	addChoices("strength", "UI_DSC_Strength", nil, 2,
		{ "UI_DSC_Strength_Faint", "UI_DSC_Strength_Normal", "UI_DSC_Strength_Strong" })
	addChoices("size", "UI_DSC_Size", nil, 2,
		{ "UI_DSC_Size_Small", "UI_DSC_Size_Medium", "UI_DSC_Size_Large", "UI_DSC_Size_Huge" })
	addChoices("linger", "UI_DSC_Linger", "UI_DSC_LingerTip", 2,
		{ "UI_DSC_Linger_Short", "UI_DSC_Linger_Normal", "UI_DSC_Linger_Long" })
	addChoices("max", "UI_DSC_Max", "UI_DSC_MaxTip", 6,
		{ "2", "3", "4", "6", "8", "UI_DSC_Max_All" })
	addChoices("zombieVoices", "UI_DSC_Zombies", "UI_DSC_ZombiesTip", 1,
		{ "UI_DSC_Zombies_All", "UI_DSC_Zombies_Alert", "UI_DSC_Zombies_Off" })
	options:addTickBox("hideSeen", getText("UI_DSC_HideSeen"), false, getText("UI_DSC_HideSeenTip"))
	options:addTickBox("sneakOnly", getText("UI_DSC_SneakOnly"), false, getText("UI_DSC_SneakOnlyTip"))
	addChoices("colour", "UI_DSC_Colour", nil, 1,
		{ "UI_DSC_Colour_Distance", "UI_DSC_Colour_White", "UI_DSC_Colour_Blind" })
	options:addTickBox("devices", getText("UI_DSC_Devices"), true, getText("UI_DSC_DevicesTip"))
	options:addTickBox("danger", getText("UI_DSC_Danger"), true, getText("UI_DSC_DangerTip"))
	options:addTickBox("people", getText("UI_DSC_People"), false, getText("UI_DSC_PeopleTip"))
	options:addTickBox("animals", getText("UI_DSC_Animals"), false, getText("UI_DSC_AnimalsTip"))
	options:addTickBox("machines", getText("UI_DSC_Machines"), false, getText("UI_DSC_MachinesTip"))
	options:addTickBox("everyday", getText("UI_DSC_Everyday"), false, getText("UI_DSC_EverydayTip"))
	options:addTickBox("showNumber", getText("UI_DSC_ShowNumber"), false)
end

--- Every option's value as it is now, by identifier. Read once for each listening pass and each
--- frame, then handed on, so everything in one pass goes by the same values.
function Options.read()
	local values = {}
	for _, id in ipairs(IDS) do values[id] = options:getOption(id):getValue() end
	return values
end

return Options
