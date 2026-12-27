-- Finds sounds. Some the game reports as events, and others the mod has to ask about. Both become
-- the same kind of record, described in Classifying, and pass the same filters in admit.

local ANIMAL_SOUNDS = require "DirectionalSoundCues/Animals"
local Geometry = require "DirectionalSoundCues/Geometry"
local Classifying = require "DirectionalSoundCues/Classifying"
local Filtering = require "DirectionalSoundCues/Filtering"

local BROKE_MS = 200         -- a breaking hit sounds twice at once, far closer than two swings
local SHOT_MS = 500          -- how long after the player fires a window can be their shot's doing
local SHOT_WIDTH = 0.5       -- tiles from the line of aim to the middle of a window it goes through
local SHOT_SLACK = math.rad(5)
local SHOT_REACH_SLACK = 0.5 -- the game allows this much past the weapon's range
-- A car window breaks on the tile at the car's centre, up to half a car from the window itself.
local HALF_CAR_TILES = 2.5
local CAR_TILES = 5          -- a car whose centre is farther than this is out of arm's reach
local SCAN_MS = 1000         -- how often to look for generators and ringing alarms
local REPEAT_MS = 2000       -- an alarm sounds again well within this

-- Tiles at which zombies fade to about -60 dB at full volume, measured from the game's own sound
-- bank. Rounded up, because a missing cue is worse than one for a very faint sound.
local CALM_REACH = { open = 18, behindWalls = 11, hardOfHearing = 3 }
local ALERT_REACH = { open = 30, behindWalls = 20, hardOfHearing = 8 }
local GENERATOR_REACH = { open = 55, behindWalls = 40, hardOfHearing = 6 }
local OTHER_ANIMAL_REACH = { open = 25, behindWalls = 15, hardOfHearing = 5 } -- animals from mods
local PERSON_REACH = { open = 21, behindWalls = 15, hardOfHearing = 5 }
local ANIMAL_TILES = 85      -- no animal call carries farther
local RADIO_TILES = 16       -- the game stops playing radios and TVs beyond this

local Listening = {
	HIT_MS = 250,             -- the reports of one hit arrive together
}

--- What listening remembers for one player. Each player needs their own, times included, because judging
--- a noise also notes it: a second player hearing the same one would take it for a repeat.
function Listening.newMemory()
	return {
		lastHit = nil,           -- the tile the player last hit, and when
		lastShot = nil,          -- where the player last fired from, which way, and when
		lastSwing = nil,         -- when the player last swung something that isn't a gun
		hitNoises = {},          -- the latest hit noise of each player
		repeated = {},           -- when each tile last made a noise that an alarm would repeat
		generators = {},
		lastGeneratorScan = nil,
		ringing = {},            -- how far the alarm of each zombie carrying a ringing one can be heard
		alarms = {},             -- every other watch or clock that is ringing
		lastAlarmScan = nil,
	}
end

--- The way in for every sound: whether the player gets a cue for this record, once anything still
--- unsettled about it is known. Cheap checks come first, so a sound that can't show costs no search.
local function admit(pass, record)
	if not Filtering.passes(pass, record) then return false end
	if record.unsettled and not (Classifying.settle(record) and Filtering.passes(pass, record)) then return false end
	if record.group == "zombie" then
		record.mark = Classifying.markFor(record.source, pass.memory.ringing[record.source] ~= nil)
	end
	return true
end

------------------------------------------------------------------ hits and breaks

local function tileKey(x, y, z) return x .. "," .. y .. "," .. z end

--- Notes that the player hit something on this tile.
local function rememberHit(memory, now, x, y, z)
	memory.lastHit = { tile = tileKey(x, y, z), at = now }
end

--- Hits on windows, doors, barricades and built objects, before the game reports any of their noises.
--- Multiplayer clients don't get this event.
function Listening.noteHit(memory, now, object)
	local square = object:getSquare()
	if square then rememberHit(memory, now, square:getX(), square:getY(), square:getZ()) end
end

--- Fired as a swing or shot lands, before it breaks any window.
function Listening.noteSwing(memory, now, character, weapon)
	if not weapon then return end
	if not weapon:isRanged() then
		memory.lastSwing = now
		return
	end
	memory.lastShot = { at = now, x = character:getX(), y = character:getY(), z = math.floor(character:getZ()),
		-- As far as the game looks for targets and windows.
		range = weapon:getMaxRange(character) + SHOT_REACH_SLACK,
		aim = math.atan2(character:getForwardDirectionY(), character:getForwardDirectionX()) }
end

--- Whether what broke is a vehicle's window. A vehicle can also overlap the tile of a door that breaks,
--- which doesn't get the glass icon.
local function isCarWindow(record)
	return record.icon == "glass" and record.square ~= nil and record.square:getVehicleContainer() ~= nil
end

--- Whether a window or vehicle on this tile lies along the player's last shot. A shot through a window
--- at a target has no hit to go by, and neither has any shot at a vehicle, so this is a guess.
local function isInShot(memory, now, x, y, z, record)
	local lastShot = memory.lastShot
	if not lastShot or now - lastShot.at >= SHOT_MS or z ~= lastShot.z or not record.square then return false end
	local window = record.square:getWindow()
	local dx, dy, width, range = x - lastShot.x, y - lastShot.y, SHOT_WIDTH, lastShot.range
	if window then
		-- A window stands on the north or west edge of its tile.
		dx = dx + (window:isNorth() and 0.5 or 0)
		dy = dy + (window:isNorth() and 0 or 0.5)
	elseif isCarWindow(record) then
		dx, dy, width, range = dx + 0.5, dy + 0.5, HALF_CAR_TILES, range + HALF_CAR_TILES
	else return false end
	local distance = math.sqrt(dx * dx + dy * dy)
	if distance > range then return false end
	local off = math.abs(Geometry.angleBetween(lastShot.aim, math.atan2(dy, dx)))
	return off < math.atan2(width, distance) + SHOT_SLACK
end

--- Whether the player is breaking a window of the vehicle on this tile by hand or with a swing. The
--- game never says who hit a vehicle.
local function isOwnCarBreak(memory, player, now, record)
	if record.distance >= CAR_TILES or not isCarWindow(record) then return false end
	-- The game sets this as the "Smash window" action lands, just before the window breaks.
	return player:getVariableBoolean("OwnerSmashedIt")
		or memory.lastSwing ~= nil and now - memory.lastSwing < Listening.HIT_MS
end

local function isOwnBreak(memory, player, now, x, y, z, record)
	local lastHit = memory.lastHit
	local hit = lastHit and lastHit.tile == tileKey(x, y, z) and now - lastHit.at < Listening.HIT_MS
	return hit or isInShot(memory, now, x, y, z, record) or isOwnCarBreak(memory, player, now, record)
end

--- Whether a noise is a hit. A hit sounds 20 by 20, unlike steps, shouts and gunshots.
local function isHit(radius, volume) return radius == 20 and volume == 20 end

--- A real player other than this one. Animals are a kind of player to the game.
local function isOtherPlayer(player, source)
	return source ~= nil and source ~= player and instanceof(source, "IsoPlayer") and not instanceof(source, "IsoAnimal")
end

--- Notes a player's hit noise. A door or built object sounds the hit on it and, only if it gives way,
--- the same again. Returns the hit, and whether this is the second noise.
local function noteHitNoise(memory, now, hitter, x, y, z)
	local hitNoises, tile = memory.hitNoises, tileKey(x, y, z)
	local first = hitNoises[hitter]
	if first and first.tile == tile and now - first.at < BROKE_MS then
		hitNoises[hitter] = nil
		return first, true
	end
	hitNoises[hitter] = { tile = tile, at = now }
	return hitNoises[hitter], false
end

------------------------------------------------------------------ sounds the game reports

--- Whether this tile made the same noise a moment ago. Older tiles are forgotten.
local function isRepeat(memory, now, x, y, z)
	local tile = tileKey(x, y, z)
	local recent = {}
	for other, at in pairs(memory.repeated) do
		if now - at < REPEAT_MS then recent[other] = at end
	end
	local again = recent[tile] ~= nil
	recent[tile] = now
	memory.repeated = recent
	return again
end

--- Notes the player's own hit from its noise, and returns whether it was one. A multiplayer client only
--- hears its own hit this way, which can come after the window it broke.
function Listening.noteOwnHitNoise(memory, player, now, x, y, z, radius, volume, source)
	if source ~= player or not isHit(radius, volume) then return false end
	rememberHit(memory, now, x, y, z)
	return true
end

--- What to show for a sound the game reports: its record and the listening pass it was judged in, or
--- nil. Reports arrive while other code runs, which can change an option or a trait just before, so
--- each one is a pass of its own.
function Listening.report(memory, player, now, x, y, z, radius, volume, source)
	-- The player's own noises get no cue, except that a hit can break through where a zombie is banging.
	local isOwn = source ~= nil and source == player
	if source and source == player:getVehicle() or isOwn and not isHit(radius, volume) then return nil end
	-- Noted before any filter.
	local hit, gaveWay = nil, false
	if isHit(radius, volume) and (isOwn or isOtherPlayer(player, source)) then
		hit, gaveWay = noteHitNoise(memory, now, source, x, y, z)
	end
	local pass = Filtering.newPass(memory, player, now)
	if not pass then return nil end

	local record
	if gaveWay then
		-- From here a break is one more noise from the tile, not from the player who made it.
		record = hit.opening or Classifying.possibleBreak(x, y, z)
	else
		if hit then
			-- By the second noise, what gave way can be gone, so look now if it could show at all.
			local opening = Classifying.possibleBreak(x, y, z)
			if Filtering.passes(pass, opening) and Classifying.settle(opening) then hit.opening = opening end
		end
		if isOwn then return nil end
		record = Classifying.reportRecord(pass, x, y, z, radius, volume, source)
	end
	-- Asked before any filter, so that an alarm is known for one as soon as it can show.
	if record and record.repeatIcon and isRepeat(memory, now, x, y, z) then record.icon = record.repeatIcon end
	if not record or not admit(pass, record) then return nil end
	if isOwn and not record.byZombie then return nil end
	if record.group == "breach" and not source and not record.byZombie and isOwnBreak(memory, player, now, x, y, z, record) then return nil end
	return record, pass
end

------------------------------------------------------------------ sounds the mod asks about

--- Whether a character's voice or steps are playing.
local function isSounding(character) return not character:getEmitter():isClear() end

--- Finds ringing watches and clocks: worn, in a container, on a corpse or on the ground. This goes
--- through every item the game is updating, so it runs once a second. A living zombie only carries
--- items if it was once a player or a mod gave it some.
local function scanAlarms(pass)
	local memory = pass.memory
	if memory.lastAlarmScan and pass.now - memory.lastAlarmScan < SCAN_MS then return end
	memory.lastAlarmScan = pass.now
	memory.ringing, memory.alarms = {}, {}
	local zombiesOn = Filtering.isGroupOn(pass, "zombie")
	local items = getCell():getProcessItems()
	for i = 0, items:size() - 1 do
		local item = items:get(i)
		if (instanceof(item, "AlarmClockClothing") or instanceof(item, "AlarmClock")) and item:isRinging() then
			local container = item:getOutermostContainer()
			local owner = container and container:getParent()
			if zombiesOn and owner and instanceof(owner, "IsoZombie") and not Classifying.isNpcBody(owner) then
				memory.ringing[owner] = Classifying.alarmReach(item:getAlarmSound())
			elseif not item:isInLocalPlayerInventory() then
				table.insert(memory.alarms, item)
			end
		end
	end
end

local function add(heard, pass, record)
	if admit(pass, record) then table.insert(heard, record) end
end

local function personRecord(person)
	return Classifying.newRecord("person", "person", person, person:getX(), person:getY(), person:getZ(),
		PERSON_REACH, person:getCurrentSquare())
end

--- Zombie voices never reach OnWorldSound, so this asks each zombie's sound emitter. A voice is one
--- long recording with pauses in it, and Lua can't see the pauses, so a cue stays on through them.
local function listenForZombies(pass, heard)
	if not Filtering.isGroupOn(pass, "zombie") and not Filtering.isGroupOn(pass, "person") then return end
	local list = getCell():getZombieList()
	for i = 0, list:size() - 1 do
		local zombie = list:get(i)
		local alarm = pass.memory.ringing[zombie]
		if Filtering.isWithin(pass, zombie:getX(), zombie:getY(), alarm and alarm.open or ALERT_REACH.open)
				and not zombie:isDead() and (alarm or isSounding(zombie)) then
			if Classifying.isNpcBody(zombie) then add(heard, pass, personRecord(zombie))
			else
				local state = zombie:getActionStateName()
				local record = Classifying.zombieRecord(zombie, alarm ~= nil)
				-- The calm range was measured on idle voices, and eating has its own.
				record.reach = alarm or record.calm and state ~= "eatbody" and CALM_REACH or ALERT_REACH
				record.square = zombie:getCurrentSquare()
				-- Banging on a door or wall carries through it.
				record.throughWalls = state == "thump"
				add(heard, pass, record)
			end
		end
	end
end

--- Other players, in multiplayer.
local function listenForPlayers(pass, heard)
	local list = Filtering.isGroupOn(pass, "person") and getOnlinePlayers()
	if not list then return end
	for i = 0, list:size() - 1 do
		local other = list:get(i)
		if other ~= pass.player and not other:isDead() and isSounding(other) then
			add(heard, pass, personRecord(other))
		end
	end
end

--- How far the loudest thing this animal is doing right now carries, or nil when it is quiet.
local function animalReach(animal)
	if not isSounding(animal) then return nil end
	local sounds = ANIMAL_SOUNDS[animal:getAnimalType()]
	if not sounds then return OTHER_ANIMAL_REACH end
	local emitter, farthest = animal:getEmitter(), nil
	for _, entry in ipairs(sounds) do
		if emitter:isPlaying(entry.sound) then
			farthest = farthest or { open = 0, behindWalls = 0, hardOfHearing = 0 }
			farthest.open = math.max(farthest.open, entry.open)
			farthest.behindWalls = math.max(farthest.behindWalls, entry.behindWalls)
			farthest.hardOfHearing = math.max(farthest.hardOfHearing, entry.hardOfHearing)
		end
	end
	return farthest
end

--- Animal calls and steps are separate short sounds, so these cues start and stop with the audio.
local function listenForAnimals(pass, heard)
	if not Filtering.isGroupOn(pass, "animal") then return end
	local list = getCell():getAnimals()
	for i = 0, list:size() - 1 do
		local animal = list:get(i)
		local x, y = animal:getX(), animal:getY()
		local reach = Filtering.isWithin(pass, x, y, ANIMAL_TILES) and animalReach(animal)
		if reach then
			add(heard, pass, Classifying.newRecord("animal", "animal", animal, x, y, animal:getZ(), reach,
				animal:getCurrentSquare()))
		end
	end
end

--- Finding generators means going through every active object, so it runs once a second.
local function scanGenerators(pass)
	local memory = pass.memory
	if memory.lastGeneratorScan and pass.now - memory.lastGeneratorScan < SCAN_MS then return end
	memory.lastGeneratorScan = pass.now
	memory.generators = {}
	local list = getCell():getProcessIsoObjects()
	for i = 0, list:size() - 1 do
		local object = list:get(i)
		if instanceof(object, "IsoGenerator") then table.insert(memory.generators, object) end
	end
end

local function listenForMachines(pass, heard)
	if not Filtering.isGroupOn(pass, "machine") then return end
	scanGenerators(pass)
	for _, generator in ipairs(pass.memory.generators) do
		local square = generator:getSquare()
		if square and generator:isActivated() then
			add(heard, pass, Classifying.newRecord("machine", "machine", generator, square:getX() + 0.5,
				square:getY() + 0.5, square:getZ(), GENERATOR_REACH, square))
		end
	end
end

--- TVs and radios, including the ones in parked cars, and ringing watches and clocks.
local function listenForDevices(pass, heard)
	if not Filtering.isGroupOn(pass, "device") then return end
	for _, item in ipairs(pass.memory.alarms) do
		local square = item:getAlarmSquare()
		if square and item:isRinging() then
			add(heard, pass, Classifying.newRecord("device", nil, item, square:getX() + 0.5, square:getY() + 0.5,
				square:getZ(), Classifying.alarmReach(item:getAlarmSound()), square))
		end
	end
	local devices = getZomboidRadio():getDevices()
	for i = 0, devices:size() - 1 do
		local device = devices:get(i)
		local data = device:getDeviceData()
		local emitter = data and not data:isInventoryDevice() and data:getEmitter()
		if emitter and not emitter:isEmpty() and data:getDeviceVolume() > 0 then
			-- Quiet settings carry less far. Measured on radio static, and rounded up. Walls weren't
			-- measured, so they make no difference.
			local tiles = math.min(RADIO_TILES, 4 + 30 * data:getDeviceVolume())
			local reach = { open = tiles, behindWalls = tiles, hardOfHearing = 4 }
			if data:isVehicleDevice() then
				local vehicle = device:getVehicle()
				if vehicle and vehicle ~= pass.player:getVehicle() then
					add(heard, pass, Classifying.newRecord("device", nil, vehicle, vehicle:getX(), vehicle:getY(),
						vehicle:getZ(), reach))
				end
			else
				add(heard, pass, Classifying.newRecord("device", nil, device, device:getX() + 0.5,
					device:getY() + 0.5, device:getZ(), reach))
			end
		end
	end
end

--- Records of everything playing within earshot, and the listening pass they were judged in. Returns
--- nil when the player hears nothing at all.
function Listening.poll(memory, player, now)
	local pass = Filtering.newPass(memory, player, now)
	if not pass then return nil end
	local heard = {}
	scanAlarms(pass)
	listenForZombies(pass, heard)
	listenForPlayers(pass, heard)
	listenForAnimals(pass, heard)
	listenForMachines(pass, heard)
	listenForDevices(pass, heard)
	return heard, pass
end

return Listening
