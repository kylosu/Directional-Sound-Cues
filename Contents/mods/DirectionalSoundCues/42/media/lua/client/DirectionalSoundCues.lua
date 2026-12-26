-- Shows zombies the player can hear as soft arcs around the character, or claw marks when they are
-- hunting. TVs, radios and ringing watches show as soundwaves, and other sounds as small icons near
-- the edge of the screen.
-- Inspired by Sound Direction Indicator by Nolan Ritchie. Shares no code or art with it.

require "ISUI/ISUIElement"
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
local FAR_TILES = 40         -- with normal hearing, cues look the same from here outwards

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

local CALM_LEVEL = 0.65      -- calm zombies and harmless sounds get fainter cues, but thin soundwaves need full strength
local CLAW_LENGTH = 50       -- how far claw marks reach past the ring, in texture pixels

local MAX_ICONS = 3
local ICON_HOLD_MS = 2500    -- long enough to notice and look at
local PULSE_MS = 450
local BREACH_HOLD_MS = 5000  -- a window or door giving way stays longer, and pulses more than once
local BREACH_PULSES = 3

local clock = 0              -- real milliseconds, stopped while the game is paused
local lastTick = nil
local cues = {}
local round = 0              -- counts listening passes
local lastListen = 0
local textures = nil
local huntTextures = nil
local deviceTextures = nil
local markTextures = nil
local floorTexture = nil
local discTexture = nil
local iconTextures = nil
local artLoaded = false
local overlay = nil

------------------------------------------------------------------ tracking

local function maxCues(options, style)
	if style == "icon" then return MAX_ICONS end
	if style == "device" then return MAX_DEVICES end
	return MAX_CUES[options.max]
end

local function isLive(options, cue)
	local hold = LINGER_MS[options.linger]
	if cue.style == "icon" then hold = math.max(hold, cue.group == "breach" and BREACH_HOLD_MS or ICON_HOLD_MS) end
	return not cue.dropped and clock - cue.heardAt < hold
end

--- The cue a sound belongs to: its own, or one of the same style pointing the same way.
local function findCue(record, angle, side)
	local source, style = record.source, record.style
	local closest, closestGap = nil, MERGE_ANGLE
	for _, cue in ipairs(cues) do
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
local function makeRoom(options, record)
	local count, least = 0, nil
	for _, cue in ipairs(cues) do
		if cue.style == record.style and isLive(options, cue) then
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
local function hear(pass, record)
	local player, options, source = pass.player, pass.options, record.source
	local x, y, z, distance = record.x, record.y, record.z, record.distance
	local side = floorSide(player, z)
	local _, flat = distancesTo(player, x, y, z)
	local angle = cueAngle(player, x, y, side, flat)
	local cue = findCue(record, angle, side)
	if cue then
		local sameSource = source ~= nil and cue.source == source and cue.group == record.group
		local live = isLive(options, cue)
		if live and not sameSource then
			if record.urgency > cue.urgency then return end
			-- A distant sound must not drag a close cue away while that one is still current.
			if record.urgency == cue.urgency and distance > cue.distance + 1 then return end
		end
		if not live and not makeRoom(options, record) then return end
		if not live or cue.icon ~= record.icon or record.group == "breach" then cue.bornAt = clock end
		cue.x, cue.y, cue.z, cue.source = x, y, z, source
		cue.heardAt, cue.dropped = clock, false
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
	if not makeRoom(options, record) then return end
	table.insert(cues, {
		x = x, y = y, z = z, side = side, source = source, heardAt = clock, bornAt = clock,
		dropped = false, group = record.group, style = record.style, urgency = record.urgency,
		icon = record.icon, mark = record.mark, calm = record.calm, round = record.round,
		byZombie = record.byZombie, level = record.calm and CALM_LEVEL or 1,
		hunting = record.hunting, claws = record.hunting and 1 or 0,
		angle = angle, distance = distance, flat = flat, alpha = 0,
	})
end

--- Takes back a break on this tile that turns out to be the player's own.
local function dropOwnBreak(x, y, z)
	for _, cue in ipairs(cues) do
		if cue.group == "breach" and not cue.byZombie and not cue.shared and clock - cue.heardAt < Listening.HIT_MS
				and math.floor(cue.x) == x and math.floor(cue.y) == y and cue.z == z then
			cue.dropped = true
		end
	end
end

local function onWorldSound(x, y, z, radius, volume, source)
	local player = getPlayer()
	if not overlay or not player or player:isDead() then return end
	if Listening.noteOwnHitNoise(player, clock, x, y, z, radius, volume, source) then dropOwnBreak(x, y, z) end
	local record, pass = Listening.report(player, clock, x, y, z, radius, volume, source)
	if record then hear(pass, record) end
end

--- Finds everything playing within earshot and gives each direction one cue of each kind at most.
local function listen(player)
	local heard, pass = Listening.poll(player, clock)
	if not heard then return end

	-- Favour a source that already has a cue, so two at similar distances don't swap.
	local shown = {}
	for _, cue in ipairs(cues) do
		if cue.source then shown[cue.source] = true end
	end
	for _, entry in ipairs(heard) do
		entry.order = shown[entry.source] and entry.distance - 1.5 or entry.distance
	end
	table.sort(heard, function(a, b)
		if a.urgency ~= b.urgency then return a.urgency < b.urgency end
		return a.order < b.order
	end)

	round = round + 1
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
		direction.entry.round = round
		hear(pass, direction.entry)
	end
end

------------------------------------------------------------------ drawing

--- 0 next to the player, 1 at the edge of their hearing. The curve favours close sounds.
local function farness(player, distance)
	return math.sqrt(math.min(Filtering.heardDistance(player, distance) / FAR_TILES, 1))
end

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

local function colourFor(options, far, style)
	if options.colour == 2 then return 1, 1, 1 end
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

function Overlay:drawCue(options, cue, player, centreX, centreY, unit)
	local far = farness(player, cue.distance)
	local isDevice = cue.style == "device"
	local shapes = isDevice and deviceTextures or textures
	local radius = lerp(RADIUS_NEAR, RADIUS_FAR, far) * unit * SIZE[options.size]
	if isDevice then radius = radius * DEVICE_RING end
	local alpha = cue.alpha * cue.level * lerp(ALPHA_NEAR, ALPHA_FAR, far) * STRENGTH[options.strength]
	alpha = math.min(alpha, 0.9)
	local markAlpha = math.min(alpha * 1.4, 1)
	-- Something on top of the player, or straight above or below, has no direction worth showing.
	alpha = alpha * math.max(0, math.min((cue.flat - 0.3) / 0.6, 1))
	local r, g, b = colourFor(options, far, cue.style)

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
	if options.showNumber then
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

function Overlay:drawIcon(options, cue, player, centreX, centreY, unit)
	local far = farness(player, cue.distance)
	local alpha = cue.alpha * cue.level * lerp(ICON_ALPHA_NEAR, ICON_ALPHA_FAR, far)
	alpha = math.min(alpha * STRENGTH[options.strength], 1)
	-- Something giving way is always red, however far off.
	local r, g, b = colourFor(options, cue.group == "breach" and 0 or far)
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
	if options.showNumber then
		local halfText = getTextManager():getFontHeight(UIFont.Small) / 2
		self:drawTextCentre(tostring(math.floor(cue.distance + 0.5)),
			x - outX * inner, y - outY * inner - halfText, r, g, b, alpha, UIFont.Small)
	end
end

local function updateCue(options, cue, player, elapsed)
	local ease = 1 - math.exp(-elapsed / EASE_MS)
	local distance, flat = distancesTo(player, cue.x, cue.y, cue.z)
	cue.side = floorSide(player, cue.z)
	local angle = cueAngle(player, cue.x, cue.y, cue.side, flat)
	cue.angle = cue.angle + angleBetween(cue.angle, angle) * ease
	cue.distance = lerp(cue.distance, distance, ease)
	cue.flat = flat
	cue.level = lerp(cue.level, cue.calm and CALM_LEVEL or 1, ease)
	cue.claws = lerp(cue.claws, cue.hunting and 1 or 0, ease)
	if isLive(options, cue) then cue.alpha = math.min(1, cue.alpha + elapsed / FADE_IN_MS)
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

	local options = Options.read()
	local index = player:getPlayerNum()
	local x, y, z = player:getX(), player:getY(), player:getZ()
	local centreX = isoToScreenX(index, x, y, z + 0.3)
	local centreY = isoToScreenY(index, x, y, z + 0.3)
	local unit = getCore():getScreenHeight() / 1440

	for i = #cues, 1, -1 do
		local cue = cues[i]
		updateCue(options, cue, player, elapsed)
		if cue.alpha <= 0 and not isLive(options, cue) then table.remove(cues, i)
		elseif cue.style == "icon" then self:drawIcon(options, cue, player, centreX, centreY, unit)
		else self:drawCue(options, cue, player, centreX, centreY, unit) end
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
	cues = {}
	Listening.reset()
	if overlay then overlay:removeFromUIManager() end
	overlay = Overlay:new(0, 0, 1, 1)
	overlay:initialise()
	overlay:addToUIManager()
	overlay.javaObject:setConsumeMouseEvents(false)
	overlay:backMost() -- windows and menus stay on top
end

Events.OnGameBoot.Add(Options.create)
Events.OnGameStart.Add(start)
Events.OnTick.Add(advanceClock)
Events.OnWorldSound.Add(onWorldSound)
Events.OnWeaponHitThumpable.Add(function(character, _, object) Listening.noteHit(clock, character, object) end)
Events.OnWeaponSwingHitPoint.Add(function(character, weapon) Listening.noteSwing(clock, character, weapon) end)
