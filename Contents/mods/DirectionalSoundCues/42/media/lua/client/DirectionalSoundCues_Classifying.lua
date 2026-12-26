-- Decides what a sound is: its group, its icon, and what the zombie or break behind it is up to.
--
-- Every sound becomes one record, whether the mod found it or the game reported it:
--   group, icon       what kind of sound it is. Arcs and soundwaves have no icon.
--   style, urgency    which kind of cue it gets, and its rank among them. Lower is more urgent.
--   source            what made it, so that one cue can follow it. Nil when nobody knows.
--   x, y, z           where it is
--   reach             how far it carries: a table of measured ranges, or the game's own radius
--   square            with measured ranges, the tile that decides whether walls are in the way
--   throughWalls      whether walls leave measured ranges alone
--   calm, hunting     what a zombie is up to. Harmless sounds are calm too, and get fainter cues.
--   mark              the picture beside a zombie's arc
--   byZombie          for something giving way, whether a zombie broke it
--   fromTile          a report that names no character, so it could be the player's own noise
--   unsettled         "break" or "shot" while only a search through zombies can tell. Until then the
--                     record says the most it could be, so whatever rejects it is right to.
--   couldBe           the other group an unsettled record could turn out to be in
--   distance          in tiles, filled in when it is filtered

local LOUD_RADIUS = 50       -- doors, footsteps, coughs and falling trees are all below this
local SHOT_RADIUS = 20       -- a noise carrying less far than this is never taken for a gunshot
local VEHICLE_ALERT_RADIUS = 100 -- sirens, horns and alarms
local REPEAT_MS = 2000       -- an alarm sounds again well within this
-- A vehicle's noises come from the tile at its centre. A moving one may have left it by a few tiles.
local OWN_VEHICLE_TILES, OTHER_VEHICLE_TILES = 3, 2

-- Groups with an icon share the edge of the screen. The lower urgency wins when there isn't room for
-- both. A breach is something giving way.
local GROUPS = {
	zombie = { style = "zombie", urgency = 0 },
	device = { style = "device", urgency = 0 },
	breach = { style = "icon", urgency = 1 },
	danger = { style = "icon", urgency = 2 },
	person = { style = "icon", urgency = 3, calm = true },
	animal = { style = "icon", urgency = 4, calm = true },
	machine = { style = "icon", urgency = 5, calm = true },
	everyday = { style = "icon", urgency = 6, calm = true },
}

-- Ringing watches and clocks, by the name of their alarm sound. Zombies only notice them from a few
-- tiles away, but people hear them from much farther. Tiles are measured as in Listening.
local ALARM_REACH = {
	WatchAlarmLoop = { open = 50, behindWalls = 34, hardOfHearing = 4 },
	PocketWatchRinging = { open = 44, behindWalls = 24, hardOfHearing = 3 },
	AlarmClockRingingLoop = { open = 60, behindWalls = 46, hardOfHearing = 5 },
}
-- A window, or a door or anything else, giving way. Zombies notice those from much closer than people
-- hear them. Glass carries farther in every case, which possibleBreak relies on.
local GLASS_REACH = { open = 45, behindWalls = 38, hardOfHearing = 34 }
local BREAK_REACH = { open = 35, behindWalls = 32, hardOfHearing = 8 }

-- Nothing names the noises that come without a source, so they are told apart by how far they carry
-- and how loud they are, keyed radius then volume. On a multiplayer client, the game keeps a source
-- only when it is a character, so alarms, vehicles and jukeboxes arrive this way too.
-- `stands` is what makes the noise: when the tile is loaded, it has to be there.
local SOURCELESS = {
	-- A house alarm repeats from one tile. A distant gunfight, with the same values, happens once.
	[600] = { [600] = { group = "danger", icon = "gun", repeatIcon = "alarm" } },
	-- There is only ever one helicopter, so its icon can follow it across the sky.
	[500] = { [500] = { group = "danger", icon = "helicopter", source = "helicopter" } },
	[150] = { [150] = { group = "danger", icon = "vehicle", stands = "vehicle" } }, -- horns and car alarms
	[100] = { [60] = { group = "danger", icon = "vehicle", stands = "vehicle" } }, -- sirens
	[70] = { [70] = { group = "machine", icon = "machine", stands = "jukebox" } },
	[10] = { [20] = { group = "breach" } }, -- a window, door or wall giving way
	[5000] = { [5000] = { group = "everyday", icon = "noise" } }, -- thunder
	[7] = { [3] = { group = "device" } }, -- ringing watches and clocks
	[15] = { [3] = { group = "device" } },
}

local CALM_STATES = {
	["idle"] = true, ["walktoward"] = true, ["walktoward-network"] = true, ["pathfind"] = true,
	["sitting"] = true, ["onground"] = true, ["face-target"] = true, ["eatbody"] = true,
}
local HUNTING_STATES = {
	["lunge"] = true, ["lunge-network"] = true, ["attack"] = true, ["attack-network"] = true,
	["attackvehicle"] = true, ["attackvehicle-network"] = true,
	["fakedead-attack"] = true, ["fakedead-attack-network"] = true,
}

-- Set by NPC mods on the zombie bodies they use for people.
local NPC_VARIABLES = { "SurvivorNPC", "Bandit", "DTNPC" }

-- The marks that show a zombie is breaking in.
local OPENING_MARKS = { window = true, door = true, windowboarded = true, doorboarded = true }

local Classifying = {}

------------------------------------------------------------------ records

local function setGroup(record, group, icon)
	local kind = GROUPS[group]
	record.group, record.icon, record.style, record.urgency = group, icon, kind.style, kind.urgency
	record.calm = kind.calm == true
end

--- `square` is only needed with measured ranges.
function Classifying.newRecord(group, icon, source, x, y, z, reach, square)
	local record = { source = source, x = x, y = y, z = z, reach = reach, square = square }
	setGroup(record, group, icon)
	return record
end

--- Reports name whole tiles. That is up to a tile out, enough to point the wrong way up close, so this
--- goes by the middle of the tile.
local function newTileRecord(group, icon, source, x, y, z, reach, square)
	local record = Classifying.newRecord(group, icon, source, x + 0.5, y + 0.5, z, reach, square)
	record.fromTile = true
	return record
end

--- Something giving way on this tile, before looking at what: at most, glass that a zombie broke.
function Classifying.possibleBreak(x, y, z)
	local record = newTileRecord("breach", "glass", nil, x, y, z, GLASS_REACH, getCell():getGridSquare(x, y, z))
	record.byZombie, record.unsettled = true, "break"
	return record
end

function Classifying.alarmReach(name) return ALARM_REACH[name] or ALARM_REACH.WatchAlarmLoop end

------------------------------------------------------------------ zombies

--- NPC mods build people out of zombies.
function Classifying.isNpcBody(zombie)
	for _, name in ipairs(NPC_VARIABLES) do
		if zombie:getVariableBoolean(name) then return true end
	end
	return false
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

--- The mark for a zombie making more than its usual noise. Zombies attack a vehicle with someone in
--- it, and bang on an empty one that has its siren on.
function Classifying.markFor(zombie, isRinging)
	local state = zombie:getActionStateName()
	if state == "attackvehicle" or state == "attackvehicle-network" then return "vehicle" end
	if state == "thump" then
		local target = zombie:getThumpTarget()
		if target and instanceof(target, "BaseVehicle") then return "vehicle" end
		local opening, boarded = openingOf(target)
		return opening and (boarded and opening .. "boarded" or opening) or "bang"
	end
	return isRinging and "ring" or nil
end

--- Whether a zombie is after someone, or attacking. One walking to a noise isn't hunting yet, and the
--- game gives it an idle voice too.
local function isHunting(zombie)
	local state = zombie:getActionStateName()
	return state ~= "eatbody" and (zombie:getTarget() ~= nil or HUNTING_STATES[state] == true)
end

--- A zombie's record. It is calm while it makes only its everyday noises, which "Alert zombies only"
--- leaves out. A ringing alarm draws attention like an alert one.
function Classifying.zombieRecord(zombie, isRinging)
	local record = Classifying.newRecord("zombie", nil, zombie, zombie:getX(), zombie:getY(), zombie:getZ())
	record.hunting = isHunting(zombie)
	record.calm = CALM_STATES[zombie:getActionStateName()] == true and not record.hunting and not isRinging
	return record
end

--- How a zombie ranks when arcs are limited: 1 breaking in, 2 hunting, 3 alert, 4 calm.
function Classifying.zombieRank(zombie, isRinging)
	if OPENING_MARKS[Classifying.markFor(zombie, isRinging)] then return 1 end
	local record = Classifying.zombieRecord(zombie, isRinging)
	if record.hunting then return 2 end
	return record.calm and 4 or 3
end

------------------------------------------------------------------ searches through zombies

--- NPC mods can report a gunshot without saying who fired, but always from the NPC's own tile.
local function npcOnTile(x, y, z)
	local list = getCell():getZombieList()
	for i = 0, list:size() - 1 do
		local zombie = list:get(i)
		if math.floor(zombie:getX()) == x and math.floor(zombie:getY()) == y
				and math.floor(zombie:getZ()) == z and Classifying.isNpcBody(zombie) then
			return zombie
		end
	end
	return nil
end

--- The icon for something giving way, and whether a zombie broke it. The game reports the noise just
--- before it removes the window or door, so the zombie's target is still there to look at.
local function classifyBreak(x, y, z, square)
	local list = getCell():getZombieList()
	for i = 0, list:size() - 1 do
		local target = list:get(i):getThumpTarget()
		local there = target and target:getSquare()
		if there and there:getX() == x and there:getY() == y and there:getZ() == z then
			local opening = openingOf(target)
			-- What gives way on a vehicle is a window.
			if instanceof(target, "BaseVehicle") then return "glass", true end
			return opening == "window" and "glass" or opening or "loud", true
		end
	end
	if not square then return "loud", false end
	if square:hasWindowOrWindowFrame() then return "glass", false end
	local opening = openingOf(square:getDoorOrWindow(true) or square:getDoorOrWindow(false))
	if opening then return opening == "window" and "glass" or opening, false end
	-- Car windows give way on the tile at the vehicle's centre.
	return square:getVehicleContainer() and "glass" or "loud", false
end

--- Finds out what an unsettled record really is. Returns false when it should have no cue. This goes
--- through every zombie, so the record has to have passed the filters first.
function Classifying.settle(record)
	local x, y = math.floor(record.x), math.floor(record.y)
	if record.unsettled == "break" then
		record.icon, record.byZombie = classifyBreak(x, y, record.z, record.square)
		record.reach = record.icon == "glass" and GLASS_REACH or BREAK_REACH
	else
		local npc = npcOnTile(x, y, record.z)
		-- The player can already see who is shooting.
		if npc and npc:isOnScreen() then return false end
		if npc then setGroup(record, "danger", "gun") end
	end
	record.unsettled, record.couldBe = nil, nil
	return true
end

------------------------------------------------------------------ reports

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
local function isRepeat(pass, x, y, z)
	local memory, now = pass.memory, pass.now
	local tile = x .. "," .. y .. "," .. z
	local recent = {}
	for other, at in pairs(memory.repeated) do
		if now - at < REPEAT_MS then recent[other] = at end
	end
	local again = recent[tile] ~= nil
	recent[tile] = now
	memory.repeated = recent
	return again
end

--- Sorts a noise without a source.
local function sourcelessRecord(pass, x, y, z, radius, volume)
	local known = SOURCELESS[radius] and SOURCELESS[radius][volume]
	if known then
		if known.group == "breach" then return Classifying.possibleBreak(x, y, z) end
		if known.group == "device" then
			-- The mod finds these by itself, except in multiplayer, where only the server updates items.
			if not isClient() then return nil end
			return newTileRecord("device", nil, nil, x, y, z, ALARM_REACH.WatchAlarmLoop, getCell():getGridSquare(x, y, z))
		end
		local icon, stands = known.icon, true
		-- Asked before any filter, so that an alarm is known for one as soon as it can show.
		if known.repeatIcon and isRepeat(pass, x, y, z) then icon = known.repeatIcon end
		if known.stands == "vehicle" then
			local vehicle = vehicleAt(pass.player, x, y, z)
			if vehicle == "own" then return nil end
			stands = vehicle == "other"
		elseif known.stands == "jukebox" then stands = isJukeboxAt(x, y, z) end
		if stands then return newTileRecord(known.group, icon, known.source, x, y, z, radius) end
		-- What should have made it isn't there, so sort it like any other noise.
	end
	local isLoud = radius >= LOUD_RADIUS
	local record = newTileRecord(isLoud and "danger" or "everyday", isLoud and "loud" or "noise", nil, x, y, z, radius)
	if radius >= SHOT_RADIUS then record.unsettled, record.couldBe = "shot", "danger" end
	return record
end

local function isGunshot(shooter, radius)
	local weapon = shooter:getPrimaryHandItem()
	if not weapon or not instanceof(weapon, "HandWeapon") or not weapon:isRanged() then return false end
	-- Shouts and coughs come from people holding guns too, but carry less far.
	return radius >= math.max(30, weapon:getSoundRadius() * 0.5)
end

--- Laundry machines pass a helper object that Lua has no type for, so go by its class name.
--- House alarms do too, and those are not machines here.
local function isLaundry(source)
	local name = tostring(source)
	return string.find(name, "ClothingWasherLogic", 1, true) ~= nil
		or string.find(name, "ClothingDryerLogic", 1, true) ~= nil
end

--- The group and icon for a noise from an object, or nil when it should have no cue from here.
local function classifyObject(player, source, x, y, z, radius)
	-- The mod follows these for as long as they play.
	if instanceof(source, "IsoGenerator") or instanceof(source, "IsoWaveSignal") then return nil end
	if instanceof(source, "BaseVehicle") then
		return radius >= VEHICLE_ALERT_RADIUS and "danger" or "everyday", "vehicle"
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

--- A character's noise comes from where it stands, not from a tile.
local function characterRecord(source, radius, isRinging)
	local isZombie = instanceof(source, "IsoZombie")
	if isZombie and not Classifying.isNpcBody(source) then
		local record = Classifying.zombieRecord(source, isRinging)
		record.reach = radius
		return record
	end
	local group, icon = "person", "person"
	if instanceof(source, "IsoAnimal") then group, icon = "animal", "animal"
	elseif isGunshot(source, radius) then
		if isZombie and source:isOnScreen() then return nil end
		group, icon = "danger", "gun"
	end
	return Classifying.newRecord(group, icon, source, source:getX(), source:getY(), source:getZ(), radius)
end

--- The record for a sound the game reports, or nil when it should have no cue from here.
function Classifying.reportRecord(pass, x, y, z, radius, volume, source)
	if not source then return sourcelessRecord(pass, x, y, z, radius, volume) end
	if instanceof(source, "IsoGameCharacter") then
		return characterRecord(source, radius, pass.memory.ringing[source] ~= nil)
	end
	local group, icon = classifyObject(pass.player, source, x, y, z, radius)
	return group and newTileRecord(group, icon, source, x, y, z, radius) or nil
end

return Classifying
