-- Decides which sounds the player gets a cue for. Options, hearing and distance are judged here and
-- nowhere else, the same way for every sound.

local Options = require "DirectionalSoundCues/Options"
local Geometry = require "DirectionalSoundCues/Geometry"

local KEEN_HEARING = 1 / 1.2 -- the game has no distance bonus for this trait, so this is ours
local HARD_OF_HEARING = 4.5  -- the game treats sounds as this many times farther away
local OWN_NOISE_TILES = 1.5  -- closer than this, a door or window is the player's own doing
-- The option behind each group. Zombies have a choice of their own.
local GROUP_OPTION = { device = "devices", breach = "danger", danger = "danger", person = "people",
	animal = "animals", machine = "machines", everyday = "everyday" }
local ALERT_ONLY, NO_ZOMBIES = 2, 3 -- choices of the zombie option

local Filtering = {}

--- Starts a listening pass: the options and hearing that everything heard in it is judged by. A
--- report is a pass of its own. `memory` is what Listening remembers for this player. Returns nil when
--- the player hears nothing.
function Filtering.newPass(memory, player, now)
	if player:hasTrait(CharacterTrait.DEAF) then return nil end
	return { player = player, now = now, memory = memory, options = Options.read(),
		isSneaking = player:isSneaking(),
		isHardOfHearing = player:hasTrait(CharacterTrait.HARD_OF_HEARING),
		isKeen = player:hasTrait(CharacterTrait.KEEN_HEARING) }
end

--- Whether any sound of this group can show.
function Filtering.isGroupOn(pass, group)
	if group == "zombie" then
		if pass.options.sneakOnly and not pass.isSneaking then return false end
		return pass.options.zombieVoices ~= NO_ZOMBIES
	end
	return pass.options[GROUP_OPTION[group]]
end

--- A quick look at whether a source could be close enough, before asking the game more about it.
function Filtering.isWithin(pass, x, y, limit)
	return math.abs(x - pass.player:getX()) < limit and math.abs(y - pass.player:getY()) < limit
end

--- How many tiles away this player can hear a sound from. Gear over the ears doesn't make the game's
--- audio quieter, so it must not hide a cue. It only changes how strong one looks.
local function tilesHeard(pass, record)
	local reach = record.reach
	if type(reach) == "number" then
		if pass.isHardOfHearing then return reach / HARD_OF_HEARING end
		return pass.isKeen and reach / KEEN_HEARING or reach
	end
	if pass.isHardOfHearing then return reach.hardOfHearing end
	-- The game muffles sounds from places the player has no line of sight to.
	local isOpen = record.throughWalls or record.square ~= nil and record.square:isCouldSee(pass.player:getPlayerNum())
	return isOpen and reach.open or reach.behindWalls
end

--- Whether the player has chosen not to get a cue for this zombie because they can see it. A zombie
--- in view of the character can still be past the edge of the screen when zoomed in.
local function isHiddenFromCues(pass, zombie)
	if not pass.options.hideSeen or not zombie:isOnScreen() then return false end
	local square = zombie:getCurrentSquare()
	return square ~= nil and square:isCanSee(pass.player:getPlayerNum())
end

--- Whether the player gets a cue for a record. Also fills in its distance.
function Filtering.passes(pass, record)
	if not Filtering.isGroupOn(pass, record.group)
			and not (record.couldBe and Filtering.isGroupOn(pass, record.couldBe)) then
		return false
	end
	local isZombie = record.group == "zombie"
	if isZombie and record.calm and pass.options.zombieVoices == ALERT_ONLY then return false end
	record.distance = Geometry.distancesTo(pass.player, record.x, record.y, record.z)
	if record.distance >= tilesHeard(pass, record) then return false end
	if record.fromTile and not record.byZombie and record.distance < OWN_NOISE_TILES then return false end
	return not (isZombie and isHiddenFromCues(pass, record.source))
end

--- How far away a sound seems to this character, for how strong its cue looks. The game's own
--- modifier covers Hard of Hearing and anything worn over the ears.
function Filtering.heardDistance(player, distance)
	local modifier = player:getHearDistanceModifier()
	if player:hasTrait(CharacterTrait.KEEN_HEARING) then modifier = modifier * KEEN_HEARING end
	return distance * modifier
end

return Filtering
