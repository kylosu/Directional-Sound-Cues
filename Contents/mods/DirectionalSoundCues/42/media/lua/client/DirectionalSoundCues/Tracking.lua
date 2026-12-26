-- Keeps each player's cues: which sounds share one, how many there can be, how long they stay and how
-- they ease and fade. It runs on game ticks, whether or not anything is drawn.
--
-- A cue, as drawing reads it:
--   style, icon       "zombie" for arcs, "device" for soundwaves, or "icon" and which one
--   group             what kind of sound it is, as in Classifying
--   mark              the picture beside an arc
--   angle, side       the direction on screen, and whether it is on a floor above (1) or below (-1)
--   distance, flat    in tiles, straight and along the ground
--   seemsAt           how far away it seems to this character, in tiles
--   alpha, level      how far it has faded in, and how strong its kind of sound is. Both 0 to 1.
--   claws             from 0 for a smooth arc to 1 for claw marks
--   age               milliseconds since it appeared, or since it last had something new to show
--
-- An arc also keeps the zombies it stands for. When zombie cues are limited, it ranks by them as they
-- are at that moment. With no limit it only keeps the one it points at.

local Geometry = require "DirectionalSoundCues/Geometry"
local Options = require "DirectionalSoundCues/Options"
local Classifying = require "DirectionalSoundCues/Classifying"
local Filtering = require "DirectionalSoundCues/Filtering"
local Listening = require "DirectionalSoundCues/Listening"

local lerp, angleBetween = Geometry.lerp, Geometry.angleBetween
local distancesTo, floorSide, cueAngle = Geometry.distancesTo, Geometry.floorSide, Geometry.cueAngle

local FADE_IN_MS = 120
local FADE_OUT_MS = 700
local EASE_MS = 90           -- how quickly a cue slides when its source moves
local MAX_STEP_MS = 100      -- a pause or a loading hitch should not be added to the clock in one go
local LISTEN_MS = 100        -- how often to check which zombies are making a sound
local MERGE_ANGLE = math.rad(25)

local LINGER_MS = { 500, 1200, 2500 }
local ICON_HOLD_MS = 2500    -- long enough to notice and look at
local BREACH_HOLD_MS = 5000  -- a window or door giving way stays longer
local MAX_CUES = { 2, 3, 4, 6, 8, math.huge }
local MAX_DEVICES = 3
local MAX_ICONS = 3
local NEAR_TILES = 4         -- a zombie this close ranks with those breaking in
local KEEP_TILES = 1.5       -- the lead of a source that has a cue: another must be this much closer to take over

local CALM_LEVEL = 0.65      -- calm zombies and harmless sounds get fainter cues, but thin soundwaves need full strength
-- What a zombie is banging on or attacking, or a ringing alarm it carries. When zombies share an arc,
-- the lowest number shows. Boards buy time, so an opening without them comes first.
local MARK_RANK = { window = 1, door = 2, windowboarded = 3, doorboarded = 4, vehicle = 5, bang = 6, ring = 7 }

local Tracking = {}

--- Everything kept for one player. A new game starts from a new one, so nothing carries over.
function Tracking.newState()
	return {
		clock = 0,               -- real milliseconds, stopped while the game is paused
		lastTick = nil,
		lastListen = 0,
		round = 0,               -- counts listening passes
		cues = {},
		memory = Listening.newMemory(),
	}
end

------------------------------------------------------------------ limits and sharing

local function maxCues(options, style)
	if style == "icon" then return MAX_ICONS end
	if style == "device" then return MAX_DEVICES end
	return MAX_CUES[options.max]
end

local function isLive(state, options, cue)
	local hold = LINGER_MS[options.linger]
	if cue.style == "icon" then hold = math.max(hold, cue.group == "breach" and BREACH_HOLD_MS or ICON_HOLD_MS) end
	return not cue.dropped and state.clock - cue.heardAt < hold
end

--- Where a world position lies from the player: the floor side, the angle on screen, the distance, and
--- the distance along the ground.
local function bearing(player, x, y, z)
	local side = floorSide(player, z)
	local distance, flat = distancesTo(player, x, y, z)
	return side, cueAngle(player, x, y, side, flat), distance, flat
end

--- The angle between two cues that could be one, being of a style and on the same side, or nil when
--- they could not. Icons take up the same spot whatever their floor, so they share it.
local function mergeGap(style, side, angle, otherStyle, otherSide, otherAngle)
	if style ~= otherStyle or style ~= "icon" and side ~= otherSide then return nil end
	local gap = math.abs(angleBetween(angle, otherAngle))
	return gap < MERGE_ANGLE and gap or nil
end

--- The cue a sound belongs to: its own, or one of the same style pointing the same way.
local function findCue(state, record, angle, side)
	local source, style = record.source, record.style
	local closest, closestGap = nil, math.huge
	for _, cue in ipairs(state.cues) do
		if source and cue.source == source and cue.group == record.group then return cue end
		local gap = mergeGap(style, side, angle, cue.style, cue.side, cue.angle)
		local taken = record.round ~= nil and cue.round == record.round
		if gap and not taken and gap < closestGap then closest, closestGap = cue, gap end
	end
	return closest
end

--- The most urgent rank among a set of zombies as they are now, the distance of the closest one of that
--- rank, and the distance of the closest one of all. One within `nearTiles` ranks with those breaking in.
local function zombieStanding(state, player, zombies, nearTiles)
	local rank, distance, closest = math.huge, math.huge, math.huge
	for zombie in pairs(zombies) do
		if not zombie:isDead() then
			local away = distancesTo(player, zombie:getX(), zombie:getY(), zombie:getZ())
			local own = away <= nearTiles and 1
				or Classifying.zombieRank(zombie, state.memory.ringing[zombie] ~= nil)
			if own < rank or own == rank and away < distance then rank, distance = own, away end
			closest = math.min(closest, away)
		end
	end
	return rank, distance, closest
end

--- The rank and distance of a sound that wants a cue. Lower ranks are more urgent.
local function standingOfRecord(state, player, record)
	if record.style ~= "zombie" then return record.urgency, record.distance end
	return zombieStanding(state, player, record.zombies, NEAR_TILES)
end

--- The same for a cue, after bringing it up to date: zombies not heard for a while are dropped from it,
--- and whether it counts as near is noted. An arc keeps a small lead for already being there, so two
--- similar zombies don't take turns, and one that counted as near goes on doing so a little farther out.
local function refreshStanding(state, player, options, cue)
	if cue.style ~= "zombie" then return cue.urgency, cue.distance end
	-- Zombies that haven't been heard for a while no longer count.
	for zombie, heardAt in pairs(cue.zombies) do
		if state.clock - heardAt >= LINGER_MS[options.linger] then cue.zombies[zombie] = nil end
	end
	local nearTiles = cue.near and NEAR_TILES + KEEP_TILES or NEAR_TILES
	local rank, distance, closest = zombieStanding(state, player, cue.zombies, nearTiles)
	cue.near = closest <= nearTiles
	return rank, distance - KEEP_TILES
end

--- Whether a sound of this standing should lose its place to one of the other.
local function isLessUrgent(rank, distance, otherRank, otherDistance)
	if rank ~= otherRank then return rank > otherRank end
	return distance > otherDistance
end

--- Keeps to the limit for each kind of cue by letting the least urgent one fade when a more urgent
--- sound arrives. Returns false when the new sound is the least urgent.
local function makeRoom(state, pass, record)
	local player, options = pass.player, pass.options
	local max = maxCues(options, record.style)
	if max == math.huge then return true end
	local count, drawn, least, leastRank, leastDistance = 0, 0, nil, nil, nil
	for _, cue in ipairs(state.cues) do
		if cue.style == record.style then
			drawn = drawn + 1
			if isLive(state, options, cue) then
				count = count + 1
				local rank, distance = refreshStanding(state, player, options, cue)
				if not least or isLessUrgent(rank, distance, leastRank, leastDistance) then
					least, leastRank, leastDistance = cue, rank, distance
				end
			end
		end
	end
	if count >= max then
		local rank, distance = standingOfRecord(state, player, record)
		if not isLessUrgent(leastRank, leastDistance, rank, distance) then return false end
		least.dropped = true
	end
	-- An arc making way goes as fast as the new one arrives, so the limit is only briefly exceeded.
	if record.style == "zombie" and drawn >= max then
		for _, cue in ipairs(state.cues) do
			if cue.style == "zombie" and not isLive(state, options, cue) then cue.fadeMs = FADE_IN_MS end
		end
	end
	return true
end

--- Notes which zombies an arc stands for. Each zombie counts for one arc only.
local function join(state, cue, zombies)
	for zombie in pairs(zombies) do
		for _, other in ipairs(state.cues) do
			if other ~= cue and other.zombies then other.zombies[zombie] = nil end
		end
		cue.zombies[zombie] = state.clock
	end
end

--- The mark that matters more, for zombies that share an arc. Either can be nil.
local function strongerMark(a, b)
	if not a or not b then return a or b end
	return MARK_RANK[a] <= MARK_RANK[b] and a or b
end

--- Gives a record a cue: the one it already has, one it shares, or a new one. Only polled records carry
--- a `round`, the listening pass that found them.
local function hear(state, pass, record)
	local player, options, source = pass.player, pass.options, record.source
	local x, y, z, distance = record.x, record.y, record.z, record.distance
	local side, angle, _, flat = bearing(player, x, y, z)
	local isArc = record.style == "zombie"
	-- With no limit nothing ranks arcs, so there is no need to follow everything that shares one.
	if isArc and (not record.zombies or maxCues(options, "zombie") == math.huge) then
		record.zombies = { [source] = true }
	end
	local cue = findCue(state, record, angle, side)
	if cue then
		local sameSource = source ~= nil and cue.source == source and cue.group == record.group
		local live = isLive(state, options, cue)
		-- Even a zombie that the arc doesn't turn to point at counts towards its rank.
		if isArc and live then join(state, cue, record.zombies) end
		if live and not sameSource then
			if record.urgency > cue.urgency then return end
			-- A distant sound must not drag a close cue away while that one is still current.
			if record.urgency == cue.urgency and distance > cue.distance + 1 then return end
		end
		if not live and not makeRoom(state, pass, record) then return end
		if isArc and not live then
			join(state, cue, record.zombies)
			cue.near = distance <= NEAR_TILES
		end
		if not live or cue.icon ~= record.icon or record.group == "breach" then cue.age = 0 end
		cue.x, cue.y, cue.z, cue.source = x, y, z, source
		cue.heardAt, cue.dropped, cue.fadeMs = state.clock, false, nil
		-- Only a listening pass knows about every zombie that shares this arc, so only it clears these.
		-- An arc that has ended has nothing to keep.
		if record.round or not live then cue.mark, cue.hunting = record.mark, record.hunting
		else cue.mark, cue.hunting = strongerMark(record.mark, cue.mark), record.hunting or cue.hunting end
		-- A cue that took over a live break stands for that one too.
		cue.shared = live and (cue.shared or cue.group == "breach")
		cue.group, cue.urgency, cue.icon, cue.round = record.group, record.urgency, record.icon, record.round
		-- A calm zombie's noise must not fade the arc it shares with a hunting one.
		cue.calm = record.calm and not cue.hunting
		cue.byZombie = record.byZombie
		return
	end
	if not makeRoom(state, pass, record) then return end
	local added = {
		x = x, y = y, z = z, side = side, source = source, heardAt = state.clock, age = 0,
		dropped = false, group = record.group, style = record.style, urgency = record.urgency,
		icon = record.icon, mark = record.mark, calm = record.calm, round = record.round,
		byZombie = record.byZombie, level = record.calm and CALM_LEVEL or 1,
		hunting = record.hunting, claws = record.hunting and 1 or 0,
		angle = angle, distance = distance, flat = flat, alpha = 0,
		seemsAt = Filtering.heardDistance(player, distance),
		near = distance <= NEAR_TILES, zombies = isArc and {} or nil,
	}
	table.insert(state.cues, added)
	if isArc then join(state, added, record.zombies) end
end

--- Takes back a break on this tile that turns out to be the player's own.
local function dropOwnBreak(state, x, y, z)
	for _, cue in ipairs(state.cues) do
		if cue.group == "breach" and not cue.byZombie and not cue.shared and state.clock - cue.heardAt < Listening.HIT_MS
				and math.floor(cue.x) == x and math.floor(cue.y) == y and cue.z == z then
			cue.dropped = true
		end
	end
end

------------------------------------------------------------------ hearing and ticking

--- Puts the most urgent arcs first, so that each is up to date before a lesser one asks for a place.
--- Arcs of one rank, and everything that isn't an arc, stay in the order they were in.
local function rankArcs(state, player, directions)
	for i, direction in ipairs(directions) do
		direction.order = i
		direction.rank = direction.style == "zombie" and standingOfRecord(state, player, direction.entry) or math.huge
	end
	table.sort(directions, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.order < b.order
	end)
end

--- Finds everything playing within earshot and gives each direction one cue of each kind at most.
local function listen(state, player)
	local heard, pass = Listening.poll(state.memory, player, state.clock)
	if not heard then return end

	-- Favour a source that already has a cue, so two at similar distances don't swap.
	local shown = {}
	for _, cue in ipairs(state.cues) do
		if cue.source then shown[cue.source] = true end
	end
	for _, entry in ipairs(heard) do
		entry.order = shown[entry.source] and entry.distance - KEEP_TILES or entry.distance
	end
	table.sort(heard, function(a, b)
		if a.urgency ~= b.urgency then return a.urgency < b.urgency end
		return a.order < b.order
	end)

	state.round = state.round + 1
	local directions = {}
	for _, entry in ipairs(heard) do
		local side, angle = bearing(player, entry.x, entry.y, entry.z)
		local style = entry.style
		local covered = false
		for _, taken in ipairs(directions) do
			if mergeGap(style, side, angle, taken.style, taken.side, taken.angle) then
				covered = true
				-- A zombie banging or hunting behind a closer one still shows on the arc they share.
				taken.entry.mark = strongerMark(taken.entry.mark, entry.mark)
				if entry.hunting then taken.entry.hunting, taken.entry.calm = true, false end
				if style == "zombie" then taken.entry.zombies[entry.source] = true end
				break
			end
		end
		if not covered then
			if style == "zombie" then entry.zombies = { [entry.source] = true } end
			table.insert(directions, { style = style, angle = angle, side = side, entry = entry })
		end
	end
	-- Which zombie an arc points at goes by distance. Rank only matters for the limit.
	if maxCues(pass.options, "zombie") < math.huge then rankArcs(state, player, directions) end
	for _, direction in ipairs(directions) do
		direction.entry.round = state.round
		hear(state, pass, direction.entry)
	end
end

local function updateCue(state, options, cue, player, elapsed, isShown)
	local ease = 1 - math.exp(-elapsed / EASE_MS)
	local side, angle, distance, flat = bearing(player, cue.x, cue.y, cue.z)
	cue.side = side
	cue.angle = cue.angle + angleBetween(cue.angle, angle) * ease
	cue.distance = lerp(cue.distance, distance, ease)
	cue.flat = flat
	cue.seemsAt = Filtering.heardDistance(player, cue.distance)
	cue.level = lerp(cue.level, cue.calm and CALM_LEVEL or 1, ease)
	cue.claws = lerp(cue.claws, cue.hunting and 1 or 0, ease)
	cue.age = cue.age + elapsed
	if isLive(state, options, cue) then cue.alpha = math.min(1, cue.alpha + elapsed / FADE_IN_MS)
	-- Fading out unseen would leave the end of an old sound to show when the interface comes back.
	else cue.alpha = isShown and math.max(0, cue.alpha - elapsed / (cue.fadeMs or FADE_OUT_MS)) or 0 end
end

--- Moves a player's cues on by one game tick. Ticks stop while the game is paused, and so does all of
--- this. `player` is nil while there is no character. `isShown` is false while the interface is hidden,
--- when a cue that ends goes at once.
function Tracking.tick(state, player, isShown)
	local now = getTimestampMs()
	local elapsed = math.min(now - (state.lastTick or now), MAX_STEP_MS)
	state.lastTick = now
	state.clock = state.clock + elapsed

	if not player or player:isDead() then
		state.cues = {}
		return
	end
	if state.clock - state.lastListen >= LISTEN_MS then
		state.lastListen = state.clock
		listen(state, player)
	end
	local cues = state.cues
	if #cues == 0 then return end
	local options = Options.read()
	for i = #cues, 1, -1 do
		updateCue(state, options, cues[i], player, elapsed, isShown)
		if cues[i].alpha <= 0 and not isLive(state, options, cues[i]) then table.remove(cues, i) end
	end
end

--- Takes in a sound the game reports.
function Tracking.report(state, player, x, y, z, radius, volume, source)
	if not player or player:isDead() then return end
	local memory, now = state.memory, state.clock
	if Listening.noteOwnHitNoise(memory, player, now, x, y, z, radius, volume, source) then
		dropOwnBreak(state, x, y, z)
	end
	local record, pass = Listening.report(memory, player, now, x, y, z, radius, volume, source)
	if record then hear(state, pass, record) end
end

--- Notes that this player hit something, so that it isn't taken for a break-in.
function Tracking.noteHit(state, object) Listening.noteHit(state.memory, state.clock, object) end

--- Notes that this player's swing or shot has landed.
function Tracking.noteSwing(state, character, weapon)
	Listening.noteSwing(state.memory, state.clock, character, weapon)
end

return Tracking
