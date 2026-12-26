-- Shows zombies the player can hear as soft arcs around the character, or claw marks when they are
-- hunting. TVs, radios and ringing watches show as soundwaves, and other sounds as small icons near
-- the edge of the screen.
-- Inspired by Sound Direction Indicator by Nolan Ritchie. Shares no code or art with it.

require "ISUI/ISUIElement"
local ANIMAL_SOUNDS = require "DirectionalSoundCues_Animals"

local OPTIONS_ID = "DirectionalSoundCues"

local FADE_IN_MS = 120
local FADE_OUT_MS = 700
local EASE_MS = 90           -- how quickly a cue slides when its source moves
local MAX_STEP_MS = 100      -- a pause or a loading hitch should not be added to the clock in one go
local LISTEN_MS = 100        -- how often to check which zombies are making a sound
local MERGE_ANGLE = math.rad(25)
local FAR_TILES = 40         -- with normal hearing, cues look the same from here outwards
local KEEN_HEARING = 1 / 1.2 -- the game has no distance bonus for this trait, so this is ours
local HARD_OF_HEARING = 4.5  -- the game treats sounds as this many times farther away
local FLOOR_TILES = 3        -- the game counts a floor as this many tiles when judging sounds
local OVERHEAD_TILES = 0.6   -- closer than this on another floor, only up or down matters
local OWN_NOISE_TILES = 1.5  -- closer than this, a door or window is the player's own doing
local HIT_MS = 250           -- the reports of one hit arrive together
local BROKE_MS = 200         -- a breaking hit sounds twice at once, far closer than two swings
local SHOT_MS = 500          -- how long after the player fires a window can be their shot's doing
local SHOT_WIDTH = 0.5       -- tiles from the line of aim to the middle of a window it goes through
local SHOT_SLACK = math.rad(5)

-- The textures are drawn for a ring of this radius. See tools/make-textures.py.
local TEX_RADIUS = 256
local TEX_W, TEX_H = 512, 256
local TEX_PIVOT_X, TEX_PIVOT_Y = 256, 326

-- Ring radius in pixels on a 1440p screen.
local RADIUS_NEAR, RADIUS_FAR = 150, 230
local ALPHA_NEAR, ALPHA_FAR = 0.70, 0.32

-- Icons, in pixels on a 1440p screen.
local EDGE_MARGIN = 120
local BUTTON_BAR_GAP = 64    -- from the game's button bar to the middle of an icon
local ICON_HALF = 23
local ICON_ALPHA_NEAR, ICON_ALPHA_FAR = 1, 0.85
local ICONS = { "gun", "alarm", "vehicle", "helicopter", "glass", "door", "loud", "noise", "person", "animal", "machine" }

local COLOUR_NEAR = { 1.00, 0.36, 0.26 }
local COLOUR_MID = { 1.00, 0.78, 0.42 }
local COLOUR_FAR = { 0.86, 0.92, 1.00 }

-- TVs, radios and ringing watches sit on a smaller ring, inside the zombies' one.
local DEVICE_RING = 0.72
local DEVICE_COLOUR = { 0.36, 0.78, 1.00 }
local MAX_DEVICES = 3

local MARK_HALF = 26         -- the brush-stroke picture beside a zombie's arc, with its empty border
-- What a zombie is banging on, or a ringing alarm it carries. When zombies share an arc, the lowest
-- number shows. Boards buy time, so an opening without them comes first.
local MARK_RANK = { window = 1, door = 2, windowboarded = 3, doorboarded = 4, bang = 5, ring = 6 }

local STRENGTH = { 0.6, 1.0, 1.5 }
local SIZE = { 0.8, 1.0, 1.3, 1.6 }
local LINGER_MS = { 500, 1200, 2500 }
local MAX_CUES = { 2, 3, 4, 6, 8, math.huge }

-- Tiles at which zombies fade to about -60 dB at full volume, measured from the game's own sound
-- bank. Rounded up, because a missing cue is worse than one for a very faint sound.
local CALM_REACH = { open = 18, behindWalls = 11, hardOfHearing = 3 }
local ALERT_REACH = { open = 30, behindWalls = 20, hardOfHearing = 8 }
local GENERATOR_REACH = { open = 55, behindWalls = 40, hardOfHearing = 6 }
local OTHER_ANIMAL_REACH = { open = 25, behindWalls = 15, hardOfHearing = 5 } -- animals from mods
local PERSON_REACH = { open = 21, behindWalls = 15, hardOfHearing = 5 }
-- Ringing watches and clocks, by the name of their alarm sound. Zombies only notice them from a few
-- tiles away, but people hear them from much farther.
local ALARM_REACH = {
	WatchAlarmLoop = { open = 50, behindWalls = 34, hardOfHearing = 4 },
	PocketWatchRinging = { open = 44, behindWalls = 24, hardOfHearing = 3 },
	AlarmClockRingingLoop = { open = 60, behindWalls = 46, hardOfHearing = 5 },
}
-- A window, or a door or anything else, giving way.
local GLASS_REACH = { open = 45, behindWalls = 38, hardOfHearing = 34 }
local BREAK_REACH = { open = 35, behindWalls = 32, hardOfHearing = 8 }
local ANIMAL_TILES = 85      -- no animal call carries farther
local RADIO_TILES = 16       -- the game stops playing radios and TVs beyond this
local CALM_LEVEL = 0.65      -- calm zombies and harmless sounds get fainter cues, but thin soundwaves need full strength
local CALM_STATES = {
	["idle"] = true, ["walktoward"] = true, ["walktoward-network"] = true, ["pathfind"] = true,
	["sitting"] = true, ["onground"] = true, ["face-target"] = true, ["eatbody"] = true,
}
local HUNTING_STATES = {
	["lunge"] = true, ["lunge-network"] = true, ["attack"] = true, ["attack-network"] = true,
	["attackvehicle"] = true, ["attackvehicle-network"] = true,
	["fakedead-attack"] = true, ["fakedead-attack-network"] = true,
}
local CLAW_LENGTH = 50       -- how far claw marks reach past the ring, in texture pixels

-- Groups with an icon at the edge of the screen. A lower rank wins when there isn't room for both.
local EDGE_RANK = { breach = 1, danger = 2, person = 3, animal = 4, machine = 5, everyday = 6 }
local MAX_ICONS = 3
local ICON_HOLD_MS = 2500    -- long enough to notice and look at
local PULSE_MS = 450
local BREACH_HOLD_MS = 5000  -- a window or door giving way stays longer, and pulses more than once
local BREACH_PULSES = 3

-- Nothing names the noises that come without a source, so they are told apart by how far they carry
-- and how loud they are, keyed radius then volume. On a multiplayer client, the game keeps a source
-- only when it is a character, so alarms, vehicles and jukeboxes arrive this way too.
-- `stands` is what makes the noise: when the tile is loaded, it has to be there.
local SOURCELESS = {
	-- A house alarm repeats from one tile. A distant gunfight, with the same values, happens once.
	[600] = { [600] = { group = "danger", icon = "gun", repeatIcon = "alarm" } },
	[500] = { [500] = { group = "danger", icon = "helicopter" } },
	[150] = { [150] = { group = "danger", icon = "vehicle", stands = "vehicle" } }, -- horns and car alarms
	[100] = { [60] = { group = "danger", icon = "vehicle", stands = "vehicle" } }, -- sirens
	[70] = { [70] = { group = "machine", icon = "machine", stands = "jukebox" } },
	[10] = { [20] = { group = "breach" } }, -- a window, door or wall giving way
	[5000] = { [5000] = { group = "everyday", icon = "noise" } }, -- thunder
	[7] = { [3] = { group = "device" } }, -- ringing watches and clocks
	[15] = { [3] = { group = "device" } },
}
local LOUD_RADIUS = 50       -- doors, footsteps, coughs and falling trees are all below this
local VEHICLE_ALERT_RADIUS = 100 -- sirens, horns and alarms
local REPEAT_MS = 2000       -- an alarm sounds again well within this
-- A vehicle's noises come from the tile at its centre. A moving one may have left it by a few tiles.
local OWN_VEHICLE_TILES, OTHER_VEHICLE_TILES = 3, 2

-- Set by NPC mods on the zombie bodies they use for people.
local NPC_VARIABLES = { "SurvivorNPC", "Bandit", "DTNPC" }

local options = nil
local clock = 0              -- real milliseconds, stopped while the game is paused
local lastTick = nil
local cues = {}
local repeated = {}          -- when each tile last made a noise that an alarm would repeat
local lastHit = nil          -- the tile the player last hit, and when
local lastShot = nil         -- where the player last fired from, which way, and when
local otherHits = {}         -- the latest hit noise of each other player
local round = 0              -- counts listenForZombies passes
local lastListen = 0
local generators = {}
local lastGeneratorScan = nil
local ringing = {}           -- how far the alarm of each zombie carrying a ringing one can be heard
local alarms = {}            -- every other watch or clock that is ringing
local lastAlarmScan = nil
local textures = nil
local huntTextures = nil
local deviceTextures = nil
local markTextures = nil
local floorTexture = nil
local discTexture = nil
local iconTextures = nil
local artLoaded = false
local overlay = nil

------------------------------------------------------------------ options

local function addChoices(id, name, tip, default, items)
	local combo = options:addComboBox(id, getText(name), tip and getText(tip) or nil)
	for i, item in ipairs(items) do combo:addItem(item, i == default) end
end

-- Translations are not loaded yet when this file runs, so this waits for OnGameBoot.
local function createOptions()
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
	addChoices("colour", "UI_DSC_Colour", nil, 1,
		{ "UI_DSC_Colour_Distance", "UI_DSC_Colour_White" })
	options:addTickBox("devices", getText("UI_DSC_Devices"), true, getText("UI_DSC_DevicesTip"))
	options:addTickBox("danger", getText("UI_DSC_Danger"), true, getText("UI_DSC_DangerTip"))
	options:addTickBox("people", getText("UI_DSC_People"), false, getText("UI_DSC_PeopleTip"))
	options:addTickBox("animals", getText("UI_DSC_Animals"), false, getText("UI_DSC_AnimalsTip"))
	options:addTickBox("machines", getText("UI_DSC_Machines"), false, getText("UI_DSC_MachinesTip"))
	options:addTickBox("everyday", getText("UI_DSC_Everyday"), false, getText("UI_DSC_EverydayTip"))
	options:addTickBox("showNumber", getText("UI_DSC_ShowNumber"), false)
end

local function optionValue(id)
	return options:getOption(id):getValue()
end

------------------------------------------------------------------ geometry

local function lerp(a, b, t) return a + (b - a) * t end

--- Screen angle from one world position to another. East is 0 and south is a quarter turn.
--- Tiles are drawn twice as wide as they are tall, so up-screen distances count for half.
local function screenAngle(fromX, fromY, toX, toY)
	local dx, dy = toX - fromX, toY - fromY
	return math.atan2((dx + dy) * 0.5, dx - dy)
end

local function angleBetween(from, to)
	local d = (to - from) % (2 * math.pi)
	if d > math.pi then d = d - 2 * math.pi end
	return d
end

--- Straight-line distance in tiles, and the part of it along the ground.
local function distancesTo(player, x, y, z)
	local dx, dy = x - player:getX(), y - player:getY()
	local dz = (z - player:getZ()) * FLOOR_TILES
	local flat = dx * dx + dy * dy
	return math.sqrt(flat + dz * dz), math.sqrt(flat)
end

--- 1 when the sound is on a floor above, -1 below, 0 on the player's floor.
local function floorSide(player, z)
	local floors = math.floor(z) - math.floor(player:getZ())
	return floors > 0 and 1 or floors < 0 and -1 or 0
end

--- Where a sound's cue belongs on the ring. Straight above goes to the top, straight below to
--- the bottom, so neither merges with a sound that has a real direction.
local function cueAngle(player, x, y, side, flat)
	if side ~= 0 and flat < OVERHEAD_TILES then return -side * math.pi / 2 end
	return screenAngle(player:getX(), player:getY(), x, y)
end

------------------------------------------------------------------ hearing

--- How far away a sound seems to this character. The game's own modifier covers Hard of Hearing
--- and anything worn over the ears.
local function heardDistance(player, distance)
	local modifier = player:getHearDistanceModifier()
	if player:hasTrait(CharacterTrait.KEEN_HEARING) then modifier = modifier * KEEN_HEARING end
	return distance * modifier
end

--- 0 next to the player, 1 at the edge of their hearing. The curve favours close sounds.
local function farness(player, distance)
	return math.sqrt(math.min(heardDistance(player, distance) / FAR_TILES, 1))
end

local function rankOf(sound) return EDGE_RANK[sound.group] or 0 end

--- Which kind of cue a sound gets. Cues of different kinds never merge or compete for room.
local function styleOf(sound)
	if sound.group == "zombie" or sound.group == "device" then return sound.group end
	return "icon"
end

local function maxCues(style)
	if style == "icon" then return MAX_ICONS end
	if style == "device" then return MAX_DEVICES end
	return MAX_CUES[optionValue("max")]
end

local function isLive(cue)
	local hold = LINGER_MS[optionValue("linger")]
	if cue.style == "icon" then hold = math.max(hold, cue.group == "breach" and BREACH_HOLD_MS or ICON_HOLD_MS) end
	return not cue.dropped and clock - cue.heardAt < hold
end

--- The cue a sound belongs to: its own, or one of the same style pointing the same way.
local function findCue(source, angle, side, kind)
	local style = styleOf(kind)
	local closest, closestGap = nil, MERGE_ANGLE
	for _, cue in ipairs(cues) do
		if source and cue.source == source and cue.group == kind.group then return cue end
		local gap = math.abs(angleBetween(cue.angle, angle))
		local taken = kind.round ~= nil and cue.round == kind.round
		-- Icons take up the same spot whatever their floor, so they share it.
		local matches = cue.style == style and (style == "icon" or cue.side == side) and not taken
		if matches and gap < closestGap then closest, closestGap = cue, gap end
	end
	return closest
end

--- Whether sound a should lose its place to sound b.
local function isLessUrgent(a, b)
	if rankOf(a) ~= rankOf(b) then return rankOf(a) > rankOf(b) end
	return a.distance > b.distance
end

--- Keeps to the limit for each kind of cue by letting the least urgent one fade when a more urgent
--- sound arrives. Returns false when the new sound is the least urgent.
local function makeRoom(distance, group)
	local sound = { distance = distance, group = group }
	local style = styleOf(sound)
	local count, least = 0, nil
	for _, cue in ipairs(cues) do
		if cue.style == style and isLive(cue) then
			count = count + 1
			if not least or isLessUrgent(cue, least) then least = cue end
		end
	end
	if count < maxCues(style) then return true end
	if not isLessUrgent(least, sound) then return false end
	least.dropped = true
	return true
end

--- The mark that matters more, for zombies that share an arc. Either can be nil.
local function strongerMark(a, b)
	if not a or not b then return a or b end
	return MARK_RANK[a] <= MARK_RANK[b] and a or b
end

--- `kind` holds the group, the icon for sounds at the edge of the screen, whether the sound is
--- calm, the mark for a banging or ringing zombie, whether a zombie is hunting, and which listening
--- pass found it.
local function hear(player, x, y, z, distance, source, kind)
	local side = floorSide(player, z)
	local _, flat = distancesTo(player, x, y, z)
	local angle = cueAngle(player, x, y, side, flat)
	local cue = findCue(source, angle, side, kind)
	if cue then
		local sameSource = source ~= nil and cue.source == source and cue.group == kind.group
		local live = isLive(cue)
		if live and not sameSource then
			if rankOf(kind) > rankOf(cue) then return end
			-- A distant sound must not drag a close cue away while that one is still current.
			if rankOf(kind) == rankOf(cue) and distance > cue.distance + 1 then return end
		end
		if not live and not makeRoom(distance, kind.group) then return end
		if not live or cue.icon ~= kind.icon or kind.group == "breach" then cue.bornAt = clock end
		cue.x, cue.y, cue.z, cue.source = x, y, z, source
		cue.heardAt, cue.dropped = clock, false
		-- Only a listening pass knows about every zombie that shares this arc, so only it clears these.
		if kind.round then cue.mark, cue.hunting = kind.mark, kind.hunting
		else cue.mark, cue.hunting = strongerMark(kind.mark, cue.mark), kind.hunting or cue.hunting end
		cue.group, cue.icon, cue.round = kind.group, kind.icon, kind.round
		-- A calm zombie's noise must not fade the arc it shares with a hunting one.
		cue.calm = kind.calm and not cue.hunting
		-- A cue that took over a live one stands for an earlier break too.
		cue.byZombie, cue.shared = kind.byZombie, live
		return
	end
	if not makeRoom(distance, kind.group) then return end
	table.insert(cues, {
		x = x, y = y, z = z, side = side, source = source, heardAt = clock, bornAt = clock,
		dropped = false, group = kind.group, style = styleOf(kind), icon = kind.icon, mark = kind.mark,
		calm = kind.calm, round = kind.round, byZombie = kind.byZombie, level = kind.calm and CALM_LEVEL or 1,
		hunting = kind.hunting, claws = kind.hunting and 1 or 0,
		angle = angle, distance = distance, flat = flat, alpha = 0,
	})
end

--- NPC mods build people out of zombies.
local function isNpcBody(zombie)
	for _, name in ipairs(NPC_VARIABLES) do
		if zombie:getVariableBoolean(name) then return true end
	end
	return false
end

--- Whether the player has chosen not to get a cue for this zombie because they can see it. A zombie
--- in view of the character can still be past the edge of the screen when zoomed in.
local function isHiddenFromCues(player, zombie)
	if not optionValue("hideSeen") or not zombie:isOnScreen() then return false end
	local square = zombie:getCurrentSquare()
	return square ~= nil and square:isCanSee(player:getPlayerNum())
end

--- Whether a zombie's target is a window or a door, and whether it is boarded up. Returns nil for
--- fences, walls, furniture and vehicles.
local function openingOf(target)
	if not target then return nil end
	local boarded = false
	if instanceof(target, "IsoBarricade") then
		target, boarded = target:getBarricadedObject(), true
		if not target then return nil end
	end
	local isBuilt = instanceof(target, "IsoThumpable")
	local opening = nil
	if instanceof(target, "IsoWindow") or instanceof(target, "IsoWindowFrame") or isBuilt and target:isWindow() then
		opening = "window"
	elseif instanceof(target, "IsoDoor") or isBuilt and target:isDoor() then
		opening = "door"
	end
	-- Zombies reach the glass first when the boards are on the far side.
	return opening, opening ~= nil and (boarded or target:isBarricaded())
end

--- The mark for a zombie making more than its usual noise.
local function markFor(zombie)
	if zombie:getActionStateName() == "thump" then
		local opening, boarded = openingOf(zombie:getThumpTarget())
		return opening and (boarded and opening .. "boarded" or opening) or "bang"
	end
	return ringing[zombie] and "ring" or nil
end

--- Whether a zombie is after someone, or attacking. One walking to a noise isn't hunting yet, and the
--- game gives it an idle voice too.
local function isHunting(zombie)
	local state = zombie:getActionStateName()
	return state ~= "eatbody" and (zombie:getTarget() ~= nil or HUNTING_STATES[state] == true)
end

--- Whether a zombie is making only its everyday noises, which "Alert zombies only" leaves out. A
--- ringing alarm draws attention like an alert one.
local function isCalm(zombie)
	return CALM_STATES[zombie:getActionStateName()] == true and not isHunting(zombie) and not ringing[zombie]
end

--- Laundry machines pass a helper object that Lua has no type for, so go by its class name.
--- House alarms do too, and those are not machines here.
local function isLaundry(source)
	local name = tostring(source)
	return string.find(name, "ClothingWasherLogic", 1, true) ~= nil
		or string.find(name, "ClothingDryerLogic", 1, true) ~= nil
end

--- NPC mods can report a gunshot without saying who fired, but always from the NPC's own tile.
local function npcOnTile(x, y, z)
	local list = getCell():getZombieList()
	for i = 0, list:size() - 1 do
		local zombie = list:get(i)
		if math.floor(zombie:getX()) == x and math.floor(zombie:getY()) == y
				and math.floor(zombie:getZ()) == z and isNpcBody(zombie) then
			return zombie
		end
	end
	return nil
end

local function isGunshot(shooter, radius)
	local weapon = shooter:getPrimaryHandItem()
	if not weapon or not instanceof(weapon, "HandWeapon") or not weapon:isRanged() then return false end
	-- Shouts and coughs come from people holding guns too, but carry less far.
	return radius >= math.max(30, weapon:getSoundRadius() * 0.5)
end

local function tileKey(x, y, z) return x .. "," .. y .. "," .. z end

--- Notes that the player hit something on this tile.
local function rememberHit(x, y, z)
	lastHit = { tile = tileKey(x, y, z), at = clock }
end

--- Hits on windows, doors, barricades and built objects, before the game reports any of their noises.
--- Multiplayer clients don't get this event.
local function onWeaponHit(character, weapon, object)
	if character ~= getPlayer() then return end
	local square = object:getSquare()
	if square then rememberHit(square:getX(), square:getY(), square:getZ()) end
end

--- A multiplayer client only hears its own hit as a noise, which can come after the window it broke.
local function onOwnHitNoise(x, y, z)
	rememberHit(x, y, z)
	for _, cue in ipairs(cues) do
		if cue.group == "breach" and not cue.byZombie and not cue.shared and clock - cue.heardAt < HIT_MS
				and math.floor(cue.x) == x and math.floor(cue.y) == y and cue.z == z then
			cue.dropped = true
		end
	end
end

--- Fired as a swing or shot lands, before a bullet breaks any window on its way.
local function onSwingHit(character, weapon)
	if character ~= getPlayer() or not weapon or not weapon:isRanged() then return end
	lastShot = { at = clock, x = character:getX(), y = character:getY(), z = math.floor(character:getZ()),
		aim = math.atan2(character:getForwardDirectionY(), character:getForwardDirectionX()) }
end

--- Whether a window on this tile lies along the player's last shot. A shot through a window at a
--- target has no hit to go by, so this is a guess.
local function isInShot(x, y, z)
	if not lastShot or clock - lastShot.at >= SHOT_MS or z ~= lastShot.z then return false end
	local square = getCell():getGridSquare(x, y, z)
	local window = square and square:getWindow()
	if not window then return false end
	-- A window stands on the north or west edge of its tile.
	local dx = x - lastShot.x + (window:isNorth() and 0.5 or 0)
	local dy = y - lastShot.y + (window:isNorth() and 0 or 0.5)
	local off = math.abs(angleBetween(lastShot.aim, math.atan2(dy, dx)))
	return off < math.atan2(SHOT_WIDTH, math.sqrt(dx * dx + dy * dy)) + SHOT_SLACK
end

local function isOwnBreak(x, y, z)
	local hit = lastHit and lastHit.tile == tileKey(x, y, z) and clock - lastHit.at < HIT_MS
	return hit or isInShot(x, y, z)
end

--- The icon for something giving way, and whether a zombie broke it. The game reports the noise just
--- before it removes the window or door, so the zombie's target is still there to look at.
local function classifyBreak(x, y, z)
	local list = getCell():getZombieList()
	for i = 0, list:size() - 1 do
		local target = list:get(i):getThumpTarget()
		local square = target and target:getSquare()
		if square and square:getX() == x and square:getY() == y and square:getZ() == z then
			local opening = openingOf(target)
			-- What gives way on a vehicle is a window.
			if instanceof(target, "BaseVehicle") then return "glass", true end
			return opening == "window" and "glass" or opening or "loud", true
		end
	end
	local square = getCell():getGridSquare(x, y, z)
	if not square then return "loud", false end
	if square:hasWindowOrWindowFrame() then return "glass", false end
	local opening = openingOf(square:getDoorOrWindow(true) or square:getDoorOrWindow(false))
	if opening then return opening == "window" and "glass" or opening, false end
	-- Car windows give way on the tile at the vehicle's centre.
	return square:getVehicleContainer() and "glass" or "loud", false
end

--- A real player other than this one. Animals are a kind of player to the game.
local function isOtherPlayer(player, source)
	return source ~= nil and source ~= player and instanceof(source, "IsoPlayer") and not instanceof(source, "IsoAnimal")
end

--- A door or built object sounds the hit on it and, only if it gives way, the same again. Returns what
--- was there at the first noise when this is the second, because by then it can be gone.
local function brokenByOther(other, x, y, z)
	local tile = tileKey(x, y, z)
	local first = otherHits[other]
	if first and first.tile == tile and clock - first.at < BROKE_MS then
		otherHits[other] = nil
		return first
	end
	local icon, byZombie = classifyBreak(x, y, z)
	otherHits[other] = { tile = tile, at = clock, icon = icon, byZombie = byZombie }
	return nil
end

local function isWithinTiles(vehicle, x, y, tiles)
	return math.abs(math.floor(vehicle:getX()) - x) <= tiles and math.abs(math.floor(vehicle:getY()) - y) <= tiles
end

--- Whether a vehicle noise on this tile is the player's own, another vehicle's, or neither: returns
--- "own", "other" or nil. A tile that isn't loaded can't be looked at, so it counts as another's.
local function vehicleAt(player, x, y, z)
	local square = getCell():getGridSquare(x, y, z)
	local own = player:getVehicle()
	local there = square and square:getVehicleContainer()
	if there and there ~= own then return "other" end
	if own and isWithinTiles(own, x, y, OWN_VEHICLE_TILES) then return "own" end
	if not square then return "other" end
	for dx = -OTHER_VEHICLE_TILES, OTHER_VEHICLE_TILES do
		for dy = -OTHER_VEHICLE_TILES, OTHER_VEHICLE_TILES do
			local beside = getCell():getGridSquare(x + dx, y + dy, z)
			local vehicle = beside and beside:getVehicleContainer()
			if vehicle and vehicle ~= own then return "other" end
		end
	end
	return nil
end

local function isJukeboxAt(x, y, z)
	local square = getCell():getGridSquare(x, y, z)
	if not square then return true end
	local objects = square:getObjects()
	for i = 0, objects:size() - 1 do
		if instanceof(objects:get(i), "IsoJukebox") then return true end
	end
	return false
end

--- Whether this tile made the same noise a moment ago. Older tiles are forgotten.
local function isRepeat(x, y, z)
	local tile = tileKey(x, y, z)
	local recent = {}
	for other, at in pairs(repeated) do
		if clock - at < REPEAT_MS then recent[other] = at end
	end
	local again = recent[tile] ~= nil
	recent[tile] = clock
	repeated = recent
	return again
end

--- Sorts a noise without a source.
local function classifyUnknown(player, x, y, z, radius, volume)
	local known = SOURCELESS[radius] and SOURCELESS[radius][volume]
	if known then
		if known.group == "breach" then
			local icon, byZombie = classifyBreak(x, y, z)
			if not byZombie and isOwnBreak(x, y, z) then return nil end
			return "breach", icon, byZombie
		end
		if known.group == "device" then
			-- scanAlarms finds these, except in multiplayer, where only the server updates items.
			if isClient() then return "device" end
			return nil
		end
		if known.repeatIcon and isRepeat(x, y, z) then return known.group, known.repeatIcon end
		if known.stands == "vehicle" then
			local vehicle = vehicleAt(player, x, y, z)
			if vehicle == "own" then return nil end
			if vehicle == "other" then return known.group, known.icon end
		elseif known.stands ~= "jukebox" or isJukeboxAt(x, y, z) then
			return known.group, known.icon
		end
		-- What should have made it isn't there, so sort it like any other noise.
	end
	local npc = radius >= 20 and npcOnTile(x, y, z)
	if npc then
		-- The player can already see who is shooting.
		if npc:isOnScreen() then return nil end
		return "danger", "gun"
	end
	if radius >= LOUD_RADIUS then return "danger", "loud" end
	return "everyday", "noise"
end

--- The group and icon for a world sound, or nil when it should have no cue from here. For something
--- giving way, also whether a zombie broke it.
local function classify(player, source, x, y, z, radius, volume)
	if not source then return classifyUnknown(player, x, y, z, radius, volume) end
	if source == player or source == player:getVehicle() then return nil end
	-- listenForMachines follows these for as long as they play.
	if instanceof(source, "IsoGenerator") or instanceof(source, "IsoWaveSignal") then return nil end
	if instanceof(source, "IsoAnimal") then return "animal", "animal" end
	if instanceof(source, "IsoGameCharacter") then
		local isZombie = instanceof(source, "IsoZombie")
		if isZombie and not isNpcBody(source) then return "zombie" end
		if isGunshot(source, radius) then
			if isZombie and source:isOnScreen() then return nil end
			return "danger", "gun"
		end
		return "person", "person"
	end
	if instanceof(source, "BaseVehicle") then
		if radius >= VEHICLE_ALERT_RADIUS then return "danger", "vehicle" end
		return "everyday", "vehicle"
	end
	if instanceof(source, "IsoJukebox") or isLaundry(source) then return "machine", "machine" end
	-- A car alarm's first noise comes from the alarm itself, which Lua has no type for either.
	if string.find(tostring(source), "VehicleAlarm", 1, true) then
		if vehicleAt(player, x, y, z) == "own" then return nil end
		return "danger", "vehicle"
	end
	if string.find(tostring(source), "iso.Alarm", 1, true) then return "danger", "alarm" end
	if radius >= LOUD_RADIUS then return "danger", "loud" end
	return "everyday", "noise"
end

local function isGroupOn(group)
	if group == "zombie" then return optionValue("zombieVoices") ~= 3 end
	if group == "person" then return optionValue("people") end
	if group == "animal" then return optionValue("animals") end
	if group == "machine" then return optionValue("machines") end
	if group == "device" then return optionValue("devices") end
	if group == "breach" then return optionValue("danger") end
	return optionValue(group) -- danger and everyday
end

--- Which of a sound's ranges applies to this player. The game muffles sounds from places the
--- player has no line of sight to.
local function reachFrom(player, square, reach)
	if player:hasTrait(CharacterTrait.HARD_OF_HEARING) then return reach.hardOfHearing end
	local open = square ~= nil and square:isCouldSee(player:getPlayerNum())
	return open and reach.open or reach.behindWalls
end

local function onWorldSound(x, y, z, radius, volume, source)
	local player = getPlayer()
	if not overlay or not player or player:isDead() then return end
	-- Noted before any filter. A hit sounds 20 by 20, unlike steps, shouts and gunshots.
	local broken = nil
	if radius == 20 and volume == 20 then
		if source == player then onOwnHitNoise(x, y, z)
		elseif isOtherPlayer(player, source) then broken = brokenByOther(source, x, y, z) end
	end
	if player:hasTrait(CharacterTrait.DEAF) then return end
	local group, icon, byZombie
	-- From here a break is one more noise from the tile, not from the player who made it.
	if broken then group, icon, byZombie, source = "breach", broken.icon, broken.byZombie, nil
	else group, icon, byZombie = classify(player, source, x, y, z, radius, volume) end
	if not group or not isGroupOn(group) then return end
	local calmZombie = group == "zombie" and isCalm(source)
	if calmZombie and optionValue("zombieVoices") == 2 then return end
	if group == "zombie" and isHiddenFromCues(player, source) then return end

	-- Sounds report whole tiles. That is up to a tile out, enough to point the wrong way up close.
	local isCharacter = source ~= nil and instanceof(source, "IsoGameCharacter")
	if isCharacter then x, y, z = source:getX(), source:getY(), source:getZ()
	else x, y = x + 0.5, y + 0.5 end

	local distance = distancesTo(player, x, y, z)
	-- There is only ever one helicopter, so its icon can follow it across the sky.
	if icon == "helicopter" then source = icon end
	-- Zombies notice things breaking from much closer than people hear them.
	if group == "breach" then
		radius = reachFrom(player, getCell():getGridSquare(x, y, z), icon == "glass" and GLASS_REACH or BREAK_REACH)
	elseif group == "device" then
		radius = reachFrom(player, getCell():getGridSquare(x, y, z), ALARM_REACH.WatchAlarmLoop)
	-- Gear over the ears doesn't make the game's audio quieter, so it must not hide a cue.
	elseif player:hasTrait(CharacterTrait.HARD_OF_HEARING) then radius = radius / HARD_OF_HEARING
	elseif player:hasTrait(CharacterTrait.KEEN_HEARING) then radius = radius / KEEN_HEARING end
	if distance >= radius then return end
	if distance < OWN_NOISE_TILES and not isCharacter and not byZombie then return end
	hear(player, x, y, z, distance, source,
		{ group = group, icon = icon,
			calm = calmZombie or group ~= "zombie" and group ~= "breach" and group ~= "danger" and group ~= "device",
			mark = group == "zombie" and markFor(source) or nil, byZombie = byZombie,
			hunting = group == "zombie" and isHunting(source) })
end

local function isWithin(player, x, y, limit)
	return math.abs(x - player:getX()) < limit and math.abs(y - player:getY()) < limit
end

local function addHeard(heard, player, group, source, x, y, z, reach, calm, mark, hunting)
	local distance = distancesTo(player, x, y, z)
	if distance >= reach then return end
	table.insert(heard, { group = group, source = source, x = x, y = y, z = z,
		distance = distance, order = distance, calm = calm and group ~= "device", mark = mark, hunting = hunting,
		icon = styleOf({ group = group }) == "icon" and group or nil })
end

--- Finds ringing watches and clocks: worn, in a container, on a corpse or on the ground. This goes
--- through every item the game is updating, so it runs once a second. A living zombie only carries
--- items if it was once a player or a mod gave it some.
local function scanAlarms()
	if lastAlarmScan and clock - lastAlarmScan < 1000 then return end
	lastAlarmScan = clock
	ringing, alarms = {}, {}
	local zombiesOn = optionValue("zombieVoices") ~= 3
	local items = getCell():getProcessItems()
	for i = 0, items:size() - 1 do
		local item = items:get(i)
		if (instanceof(item, "AlarmClockClothing") or instanceof(item, "AlarmClock")) and item:isRinging() then
			local container = item:getOutermostContainer()
			local owner = container and container:getParent()
			if zombiesOn and owner and instanceof(owner, "IsoZombie") and not isNpcBody(owner) then
				ringing[owner] = ALARM_REACH[item:getAlarmSound()] or ALARM_REACH.WatchAlarmLoop
			elseif not item:isInLocalPlayerInventory() then
				table.insert(alarms, item)
			end
		end
	end
end

--- Zombie voices never reach OnWorldSound, so this asks each zombie's sound emitter. A voice is one
--- long recording with pauses in it, and Lua can't see the pauses, so a cue stays on through them.
local function listenForZombies(player, heard)
	local choice = optionValue("zombieVoices")
	local people = optionValue("people")
	if choice == 3 and not people then return end
	local list = getCell():getZombieList()
	for i = 0, list:size() - 1 do
		local zombie = list:get(i)
		local x, y = zombie:getX(), zombie:getY()
		local alarm = ringing[zombie]
		if isWithin(player, x, y, alarm and alarm.open or ALERT_REACH.open) and not zombie:isDead()
				and (alarm or not zombie:getEmitter():isClear()) then
			local state = zombie:getActionStateName()
			local hunting, calm = isHunting(zombie), isCalm(zombie)
			if isNpcBody(zombie) then
				if people then
					addHeard(heard, player, "person", zombie, x, y, zombie:getZ(),
						reachFrom(player, zombie:getCurrentSquare(), PERSON_REACH), true)
				end
			elseif choice ~= 3 and not (calm and choice == 2) and not isHiddenFromCues(player, zombie) then
				-- The calm range was measured on idle voices, and eating has its own.
				local ranges = alarm or calm and state ~= "eatbody" and CALM_REACH or ALERT_REACH
				local reach = reachFrom(player, zombie:getCurrentSquare(), ranges)
				-- Banging on a door or wall carries through it.
				if state == "thump" and reach == ranges.behindWalls then reach = ranges.open end
				addHeard(heard, player, "zombie", zombie, x, y, zombie:getZ(), reach, calm,
					markFor(zombie), hunting)
			end
		end
	end
end

--- Other players, in multiplayer.
local function listenForPlayers(player, heard)
	local list = optionValue("people") and getOnlinePlayers()
	if not list then return end
	for i = 0, list:size() - 1 do
		local other = list:get(i)
		if other ~= player and not other:isDead() and not other:getEmitter():isClear() then
			addHeard(heard, player, "person", other, other:getX(), other:getY(), other:getZ(),
				reachFrom(player, other:getCurrentSquare(), PERSON_REACH), true)
		end
	end
end

--- How far the loudest thing this animal is doing right now carries, or 0 when it is quiet.
local function animalReach(player, animal)
	local emitter = animal:getEmitter()
	if emitter:isClear() then return 0 end
	local square = animal:getCurrentSquare()
	local sounds = ANIMAL_SOUNDS[animal:getAnimalType()]
	if not sounds then return reachFrom(player, square, OTHER_ANIMAL_REACH) end
	local farthest = 0
	for _, entry in ipairs(sounds) do
		if emitter:isPlaying(entry.sound) then
			farthest = math.max(farthest, reachFrom(player, square, entry))
		end
	end
	return farthest
end

--- Animal calls and steps are separate short sounds, so these cues start and stop with the audio.
local function listenForAnimals(player, heard)
	if not optionValue("animals") then return end
	local list = getCell():getAnimals()
	for i = 0, list:size() - 1 do
		local animal = list:get(i)
		local x, y = animal:getX(), animal:getY()
		if isWithin(player, x, y, ANIMAL_TILES) then
			addHeard(heard, player, "animal", animal, x, y, animal:getZ(), animalReach(player, animal), true)
		end
	end
end

--- Finding generators means going through every active object, so it runs once a second.
local function scanGenerators()
	if lastGeneratorScan and clock - lastGeneratorScan < 1000 then return end
	lastGeneratorScan = clock
	generators = {}
	local list = getCell():getProcessIsoObjects()
	for i = 0, list:size() - 1 do
		local object = list:get(i)
		if instanceof(object, "IsoGenerator") then table.insert(generators, object) end
	end
end

local function listenForMachines(player, heard)
	if not optionValue("machines") then return end
	scanGenerators()
	for _, generator in ipairs(generators) do
		local square = generator:getSquare()
		if square and generator:isActivated() then
			addHeard(heard, player, "machine", generator, square:getX() + 0.5, square:getY() + 0.5,
				square:getZ(), reachFrom(player, square, GENERATOR_REACH), true)
		end
	end
end

--- TVs and radios, including the ones in parked cars, and ringing watches and clocks.
local function listenForDevices(player, heard)
	if not optionValue("devices") then return end
	for _, item in ipairs(alarms) do
		local square = item:getAlarmSquare()
		if square and item:isRinging() then
			local reach = ALARM_REACH[item:getAlarmSound()] or ALARM_REACH.WatchAlarmLoop
			addHeard(heard, player, "device", item, square:getX() + 0.5, square:getY() + 0.5, square:getZ(),
				reachFrom(player, square, reach), true)
		end
	end
	local devices = getZomboidRadio():getDevices()
	for i = 0, devices:size() - 1 do
		local device = devices:get(i)
		local data = device:getDeviceData()
		local emitter = data and not data:isInventoryDevice() and data:getEmitter()
		if emitter and not emitter:isEmpty() and data:getDeviceVolume() > 0 then
			-- Quiet settings carry less far. Measured on radio static, and rounded up.
			local reach = math.min(RADIO_TILES, 4 + 30 * data:getDeviceVolume())
			if player:hasTrait(CharacterTrait.HARD_OF_HEARING) then reach = 4 end
			if data:isVehicleDevice() then
				local vehicle = device:getVehicle()
				if vehicle and vehicle ~= player:getVehicle() then
					addHeard(heard, player, "device", vehicle, vehicle:getX(), vehicle:getY(),
						vehicle:getZ(), reach, true)
				end
			else
				addHeard(heard, player, "device", device, device:getX() + 0.5, device:getY() + 0.5,
					device:getZ(), reach, true)
			end
		end
	end
end

--- Finds everything playing within earshot and gives each direction one cue of each kind at most.
local function listen(player)
	if player:hasTrait(CharacterTrait.DEAF) then return end
	local heard = {}
	scanAlarms()
	listenForZombies(player, heard)
	listenForPlayers(player, heard)
	listenForAnimals(player, heard)
	listenForMachines(player, heard)
	listenForDevices(player, heard)

	-- Favour a source that already has a cue, so two at similar distances don't swap.
	local shown = {}
	for _, cue in ipairs(cues) do
		if cue.source then shown[cue.source] = true end
	end
	for _, entry in ipairs(heard) do
		if shown[entry.source] then entry.order = entry.distance - 1.5 end
	end
	table.sort(heard, function(a, b)
		if rankOf(a) ~= rankOf(b) then return rankOf(a) < rankOf(b) end
		return a.order < b.order
	end)

	round = round + 1
	local directions = {}
	for _, entry in ipairs(heard) do
		local side = floorSide(player, entry.z)
		local _, flat = distancesTo(player, entry.x, entry.y, entry.z)
		local angle = cueAngle(player, entry.x, entry.y, side, flat)
		local style = styleOf(entry)
		local covered = false
		for _, taken in ipairs(directions) do
			if taken.style == style and (style == "icon" or taken.side == side)
					and math.abs(angleBetween(taken.angle, angle)) < MERGE_ANGLE then
				covered = true
				-- A zombie banging or hunting behind a closer one still shows on the arc they share.
				taken.entry.mark = strongerMark(taken.entry.mark, entry.mark)
				if entry.hunting then taken.entry.hunting, taken.entry.calm = true, false end
				break
			end
		end
		if not covered then
			table.insert(directions, { style = style, angle = angle, side = side, entry = entry })
		end
	end
	for _, direction in ipairs(directions) do
		local entry = direction.entry
		hear(player, entry.x, entry.y, entry.z, entry.distance, entry.source,
			{ group = entry.group, icon = entry.icon, calm = entry.calm, mark = entry.mark,
				hunting = entry.hunting, round = round })
	end
end

------------------------------------------------------------------ drawing

local Overlay = ISUIElement:derive("DirectionalSoundCuesOverlay")

function Overlay:drawSmear(texture, centreX, centreY, angle, scale, alpha, r, g, b)
	if alpha < 0.005 then return end
	local outX, outY = math.cos(angle), math.sin(angle)
	local sideX, sideY = -outY, outX
	local left, right = -TEX_PIVOT_X * scale, (TEX_W - TEX_PIVOT_X) * scale
	local top, bottom = TEX_PIVOT_Y * scale, (TEX_PIVOT_Y - TEX_H) * scale
	self:drawTextureAllPoint(texture,
		centreX + sideX * left + outX * top, centreY + sideY * left + outY * top,
		centreX + sideX * right + outX * top, centreY + sideY * right + outY * top,
		centreX + sideX * right + outX * bottom, centreY + sideY * right + outY * bottom,
		centreX + sideX * left + outX * bottom, centreY + sideY * left + outY * bottom,
		r, g, b, alpha)
end

local function colourFor(far, style)
	if optionValue("colour") == 2 then return 1, 1, 1 end
	if style == "device" then return DEVICE_COLOUR[1], DEVICE_COLOUR[2], DEVICE_COLOUR[3] end
	local from, to, t = COLOUR_NEAR, COLOUR_MID, far * 2
	if far > 0.5 then from, to, t = COLOUR_MID, COLOUR_FAR, far * 2 - 1 end
	return lerp(from[1], to[1], t), lerp(from[2], to[2], t), lerp(from[3], to[3], t)
end

--- An upright arrowhead, pointing up for a floor above and down for one below.
function Overlay:drawFloorMark(side, x, y, half, alpha, r, g, b)
	local tip = -half * side
	self:drawTextureAllPoint(floorTexture, x - half, y + tip, x + half, y + tip,
		x + half, y - tip, x - half, y - tip, r, g, b, alpha)
end

function Overlay:drawCue(cue, player, centreX, centreY, unit)
	local far = farness(player, cue.distance)
	local isDevice = cue.style == "device"
	local shapes = isDevice and deviceTextures or textures
	local radius = lerp(RADIUS_NEAR, RADIUS_FAR, far) * unit * SIZE[optionValue("size")]
	if isDevice then radius = radius * DEVICE_RING end
	local alpha = cue.alpha * cue.level * lerp(ALPHA_NEAR, ALPHA_FAR, far) * STRENGTH[optionValue("strength")]
	alpha = math.min(alpha, 0.9)
	local markAlpha = math.min(alpha * 1.4, 1)
	-- Something on top of the player, or straight above or below, has no direction worth showing.
	alpha = alpha * math.max(0, math.min((cue.flat - 0.3) / 0.6, 1))
	local r, g, b = colourFor(far, cue.style)

	-- Blend neighbouring shapes, so a cue changes width smoothly with distance.
	local step = far * (#shapes - 1)
	local first = math.min(math.floor(step), #shapes - 2)
	local blend = step - first
	local scale = radius / TEX_RADIUS
	local claws = cue.claws
	self:drawSmear(shapes[first + 1], centreX, centreY, cue.angle, scale, alpha * (1 - blend) * (1 - claws), r, g, b)
	self:drawSmear(shapes[first + 2], centreX, centreY, cue.angle, scale, alpha * blend * (1 - claws), r, g, b)
	self:drawSmear(huntTextures[first + 1], centreX, centreY, cue.angle, scale, alpha * (1 - blend) * claws, r, g, b)
	self:drawSmear(huntTextures[first + 2], centreX, centreY, cue.angle, scale, alpha * blend * claws, r, g, b)

	-- Claw marks reach farther out than the smooth arc, so everything beside them moves out too.
	local textRadius = radius + 34 * unit + CLAW_LENGTH * scale * claws * 0.5
	if cue.side ~= 0 then
		self:drawFloorMark(cue.side, centreX + math.cos(cue.angle) * textRadius,
			centreY + math.sin(cue.angle) * textRadius, 13 * unit, markAlpha, r, g, b)
		textRadius = textRadius + 30 * unit
	end
	if cue.mark then
		local x, y = centreX + math.cos(cue.angle) * textRadius, centreY + math.sin(cue.angle) * textRadius
		-- The same strokes in black, just below, keep it readable on pale walls and snow.
		self:drawSquare(markTextures[cue.mark], x, y + 2 * unit, MARK_HALF * unit, markAlpha * 0.6, 0, 0, 0)
		self:drawSquare(markTextures[cue.mark], x, y, MARK_HALF * unit, markAlpha, r, g, b)
		textRadius = textRadius + 36 * unit
	end
	if optionValue("showNumber") then
		local half = getTextManager():getFontHeight(UIFont.Small) / 2
		self:drawTextCentre(tostring(math.floor(cue.distance + 0.5)),
			centreX + math.cos(cue.angle) * textRadius,
			centreY + math.sin(cue.angle) * textRadius - half,
			r, g, b, markAlpha, UIFont.Small)
	end
end

--- Where a line from the character at this angle meets the edge, kept clear of the game's own bars.
local function edgePoint(index, centreX, centreY, outX, outY, unit)
	local margin = EDGE_MARGIN * unit
	local left, top = getPlayerScreenLeft(index), getPlayerScreenTop(index)
	local right = left + getPlayerScreenWidth(index) - margin
	local bottom = top + getPlayerScreenHeight(index) - margin
	left, top = left + margin, top + margin
	-- The bar's width is a game setting, so on small screens it can be wider than the margin.
	local bar = getPlayerData(index).equipped
	if bar:getIsVisible() then left = math.max(left, bar:getRight() + BUTTON_BAR_GAP * unit) end
	local reachX = outX > 0 and (right - centreX) / outX or outX < 0 and (left - centreX) / outX or math.huge
	local reachY = outY > 0 and (bottom - centreY) / outY or outY < 0 and (top - centreY) / outY or math.huge
	local reach = math.max(math.min(reachX, reachY), 0)
	return centreX + outX * reach, centreY + outY * reach
end

function Overlay:drawSquare(texture, x, y, half, alpha, r, g, b)
	self:drawTextureAllPoint(texture, x - half, y - half, x + half, y - half,
		x + half, y + half, x - half, y + half, r, g, b, alpha)
end

function Overlay:drawIcon(cue, player, centreX, centreY, unit)
	local far = farness(player, cue.distance)
	local alpha = cue.alpha * cue.level * lerp(ICON_ALPHA_NEAR, ICON_ALPHA_FAR, far)
	alpha = math.min(alpha * STRENGTH[optionValue("strength")], 1)
	-- Something giving way is always red, however far off.
	local r, g, b = colourFor(cue.group == "breach" and 0 or far)
	local outX, outY = math.cos(cue.angle), math.sin(cue.angle)
	local x, y = edgePoint(player:getPlayerNum(), centreX, centreY, outX, outY, unit)

	-- A soft pulse as it appears, to catch the eye.
	local beat = (clock - cue.bornAt) / PULSE_MS
	local age = beat < (cue.group == "breach" and BREACH_PULSES or 1) and beat % 1 or 1
	local half = ICON_HALF * unit * (1 + 0.6 * (1 - age) * (1 - age))
	self:drawSquare(discTexture, x, y, half * 2.1, alpha * 0.45, 0, 0, 0)
	self:drawSquare(iconTextures[cue.icon], x, y, half, alpha, r, g, b)

	-- The same arrowhead as the floor mark, turned to point outwards.
	local tipX, tipY = x + outX * 38 * unit, y + outY * 38 * unit
	local size = 11 * unit
	local upX, upY = outX * size, outY * size
	local sideX, sideY = -outY * size, outX * size
	self:drawTextureAllPoint(floorTexture,
		tipX - sideX + upX, tipY - sideY + upY, tipX + sideX + upX, tipY + sideY + upY,
		tipX + sideX - upX, tipY + sideY - upY, tipX - sideX - upX, tipY - sideY - upY, r, g, b, alpha)

	local inner = 42 * unit
	if cue.side ~= 0 then
		self:drawFloorMark(cue.side, x - outX * inner, y - outY * inner, 11 * unit, alpha, r, g, b)
		inner = inner + 26 * unit
	end
	if optionValue("showNumber") then
		local halfText = getTextManager():getFontHeight(UIFont.Small) / 2
		self:drawTextCentre(tostring(math.floor(cue.distance + 0.5)),
			x - outX * inner, y - outY * inner - halfText, r, g, b, alpha, UIFont.Small)
	end
end

local function updateCue(cue, player, elapsed)
	local ease = 1 - math.exp(-elapsed / EASE_MS)
	local distance, flat = distancesTo(player, cue.x, cue.y, cue.z)
	cue.side = floorSide(player, cue.z)
	local angle = cueAngle(player, cue.x, cue.y, cue.side, flat)
	cue.angle = cue.angle + angleBetween(cue.angle, angle) * ease
	cue.distance = lerp(cue.distance, distance, ease)
	cue.flat = flat
	cue.level = lerp(cue.level, cue.calm and CALM_LEVEL or 1, ease)
	cue.claws = lerp(cue.claws, cue.hunting and 1 or 0, ease)
	if isLive(cue) then cue.alpha = math.min(1, cue.alpha + elapsed / FADE_IN_MS)
	else cue.alpha = math.max(0, cue.alpha - elapsed / FADE_OUT_MS) end
end

--- Textures load in the background. Until then, the game draws a red checkerboard in their place.
local function isArtLoaded()
	if artLoaded then return true end
	for _, group in ipairs({ textures, huntTextures, deviceTextures, iconTextures, markTextures }) do
		for _, texture in pairs(group) do
			if not texture:isReady() then return false end
		end
	end
	artLoaded = floorTexture:isReady() and discTexture:isReady()
	return artLoaded
end

--- OnTick keeps going while the interface is hidden, which render doesn't, and stops while paused.
local function advanceClock()
	local now = getTimestampMs()
	clock = clock + math.min(now - (lastTick or now), MAX_STEP_MS)
	lastTick = now
end

function Overlay:render()
	-- Not capped: after the interface was hidden, fades have all that time to catch up on.
	local elapsed = clock - (self.drawnAt or clock)
	self.drawnAt = clock

	local player = getPlayer()
	if not player or player:isDead() then
		cues = {}
		return
	end
	if clock - lastListen >= LISTEN_MS then
		lastListen = clock
		listen(player)
	end
	if #cues == 0 or not isArtLoaded() then return end

	local index = player:getPlayerNum()
	local x, y, z = player:getX(), player:getY(), player:getZ()
	local centreX = isoToScreenX(index, x, y, z + 0.3)
	local centreY = isoToScreenY(index, x, y, z + 0.3)
	local unit = getCore():getScreenHeight() / 1440

	for i = #cues, 1, -1 do
		local cue = cues[i]
		updateCue(cue, player, elapsed)
		if cue.alpha <= 0 and not isLive(cue) then table.remove(cues, i)
		elseif cue.style == "icon" then self:drawIcon(cue, player, centreX, centreY, unit)
		else self:drawCue(cue, player, centreX, centreY, unit) end
	end
end

local function start()
	textures, huntTextures, deviceTextures = {}, {}, {}
	for i, name in ipairs({ "near", "mid", "far" }) do
		textures[i] = getTexture("media/textures/DSC_" .. name .. ".png")
		huntTextures[i] = getTexture("media/textures/DSC_hunt_" .. name .. ".png")
		deviceTextures[i] = getTexture("media/textures/DSC_device_" .. name .. ".png")
	end
	markTextures = {}
	for name in pairs(MARK_RANK) do
		markTextures[name] = getTexture("media/textures/DSC_mark_" .. name .. ".png")
	end
	floorTexture = getTexture("media/textures/DSC_floor.png")
	discTexture = getTexture("media/textures/DSC_disc.png")
	iconTextures = {}
	for _, name in ipairs(ICONS) do
		iconTextures[name] = getTexture("media/textures/DSC_icon_" .. name .. ".png")
	end
	artLoaded = false
	cues, generators, lastGeneratorScan = {}, {}, nil
	repeated, lastHit, lastShot, otherHits = {}, nil, nil, {}
	ringing, alarms, lastAlarmScan = {}, {}, nil
	if overlay then overlay:removeFromUIManager() end
	overlay = Overlay:new(0, 0, 1, 1)
	overlay:initialise()
	overlay:addToUIManager()
	overlay.javaObject:setConsumeMouseEvents(false)
	overlay:backMost() -- windows and menus stay on top
end

Events.OnGameBoot.Add(createOptions)
Events.OnGameStart.Add(start)
Events.OnTick.Add(advanceClock)
Events.OnWorldSound.Add(onWorldSound)
Events.OnWeaponHitThumpable.Add(onWeaponHit)
Events.OnWeaponSwingHitPoint.Add(onSwingHit)
