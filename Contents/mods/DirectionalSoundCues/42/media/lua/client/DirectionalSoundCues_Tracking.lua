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

local Geometry = require "DirectionalSoundCues_Geometry"
local Options = require "DirectionalSoundCues_Options"
local Filtering = require "DirectionalSoundCues_Filtering"
local Listening = require "DirectionalSoundCues_Listening"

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

local CALM_LEVEL = 0.65      -- calm zombies and harmless sounds get fainter cues, but thin soundwaves need full strength
-- What a zombie is banging on, or a ringing alarm it carries. When zombies share an arc, the lowest
-- number shows. Boards buy time, so an opening without them comes first.
local MARK_RANK = { window = 1, door = 2, windowboarded = 3, doorboarded = 4, bang = 5, ring = 6 }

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

--- The cue a sound belongs to: its own, or one of the same style pointing the same way.
local function findCue(state, record, angle, side)
	local source, style = record.source, record.style
	local closest, closestGap = nil, MERGE_ANGLE
	for _, cue in ipairs(state.cues) do
		if source and cue.source == source and cue.group == record.group then return cue end
		local gap = math.abs(angleBetween(cue.angle, angle))
		local taken = record.round ~= nil and cue.round == record.round
		-- Icons take up the same spot whatever their floor, so they share it.
		local matches = cue.style == style and (style == "icon" or cue.side == side) and not taken
		if matches and gap < closestGap then closest, closestGap = cue, gap end
	end
	return closest
end

--- Whether sound a should lose its place to sound b.
local function isLessUrgent(a, b)
	if a.urgency ~= b.urgency then return a.urgency > b.urgency end
	return a.distance > b.distance
end

--- Keeps to the limit for each kind of cue by letting the least urgent one fade when a more urgent
--- sound arrives. Returns false when the new sound is the least urgent.
local function makeRoom(state, options, record)
	local count, least = 0, nil
	for _, cue in ipairs(state.cues) do
		if cue.style == record.style and isLive(state, options, cue) then
			count = count + 1
			if not least or isLessUrgent(cue, least) then least = cue end
		end
	end
	if count < maxCues(options, record.style) then return true end
	if not isLessUrgent(least, record) then return false end
	least.dropped = true
	return true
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
	local side = floorSide(player, z)
	local _, flat = distancesTo(player, x, y, z)
	local angle = cueAngle(player, x, y, side, flat)
	local cue = findCue(state, record, angle, side)
	if cue then
		local sameSource = source ~= nil and cue.source == source and cue.group == record.group
		local live = isLive(state, options, cue)
		if live and not sameSource then
			if record.urgency > cue.urgency then return end
			-- A distant sound must not drag a close cue away while that one is still current.
			if record.urgency == cue.urgency and distance > cue.distance + 1 then return end
		end
		if not live and not makeRoom(state, options, record) then return end
		if not live or cue.icon ~= record.icon or record.group == "breach" then cue.age = 0 end
		cue.x, cue.y, cue.z, cue.source = x, y, z, source
		cue.heardAt, cue.dropped = state.clock, false
		-- Only a listening pass knows about every zombie that shares this arc, so only it clears these.
		if record.round then cue.mark, cue.hunting = record.mark, record.hunting
		else cue.mark, cue.hunting = strongerMark(record.mark, cue.mark), record.hunting or cue.hunting end
		cue.group, cue.urgency, cue.icon, cue.round = record.group, record.urgency, record.icon, record.round
		-- A calm zombie's noise must not fade the arc it shares with a hunting one.
		cue.calm = record.calm and not cue.hunting
		-- A cue that took over a live one stands for an earlier break too.
		cue.byZombie, cue.shared = record.byZombie, live
		return
	end
	if not makeRoom(state, options, record) then return end
	table.insert(state.cues, {
		x = x, y = y, z = z, side = side, source = source, heardAt = state.clock, age = 0,
		dropped = false, group = record.group, style = record.style, urgency = record.urgency,
		icon = record.icon, mark = record.mark, calm = record.calm, round = record.round,
		byZombie = record.byZombie, level = record.calm and CALM_LEVEL or 1,
		hunting = record.hunting, claws = record.hunting and 1 or 0,
		angle = angle, distance = distance, flat = flat, alpha = 0,
		seemsAt = Filtering.heardDistance(player, distance),
	})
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
		entry.order = shown[entry.source] and entry.distance - 1.5 or entry.distance
	end
	table.sort(heard, function(a, b)
		if a.urgency ~= b.urgency then return a.urgency < b.urgency end
		return a.order < b.order
	end)

	state.round = state.round + 1
	local directions = {}
	for _, entry in ipairs(heard) do
		local side = floorSide(player, entry.z)
		local _, flat = distancesTo(player, entry.x, entry.y, entry.z)
		local angle = cueAngle(player, entry.x, entry.y, side, flat)
		local style = entry.style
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
		direction.entry.round = state.round
		hear(state, pass, direction.entry)
	end
end

local function updateCue(state, options, cue, player, elapsed, isShown)
	local ease = 1 - math.exp(-elapsed / EASE_MS)
	local distance, flat = distancesTo(player, cue.x, cue.y, cue.z)
	cue.side = floorSide(player, cue.z)
	local angle = cueAngle(player, cue.x, cue.y, cue.side, flat)
	cue.angle = cue.angle + angleBetween(cue.angle, angle) * ease
	cue.distance = lerp(cue.distance, distance, ease)
	cue.flat = flat
	cue.seemsAt = Filtering.heardDistance(player, cue.distance)
	cue.level = lerp(cue.level, cue.calm and CALM_LEVEL or 1, ease)
	cue.claws = lerp(cue.claws, cue.hunting and 1 or 0, ease)
	cue.age = cue.age + elapsed
	if isLive(state, options, cue) then cue.alpha = math.min(1, cue.alpha + elapsed / FADE_IN_MS)
	-- Fading out unseen would leave the end of an old sound to show when the interface comes back.
	else cue.alpha = isShown and math.max(0, cue.alpha - elapsed / FADE_OUT_MS) or 0 end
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
