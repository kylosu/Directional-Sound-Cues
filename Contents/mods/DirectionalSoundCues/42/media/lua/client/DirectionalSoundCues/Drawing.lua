-- Draws a player's cues as they stand: arcs and claw marks for zombies and soundwaves for electronics
-- around the character, and icons near the edge of the screen. Tracking decides what there is to draw.

require "ISUI/ISUIElement"
local Geometry = require "DirectionalSoundCues/Geometry"
local Options = require "DirectionalSoundCues/Options"

local lerp = Geometry.lerp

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

-- Arcs and icons blend from near through mid to far. Soundwaves keep one colour of their own.
local BY_DISTANCE = { near = { 1.00, 0.36, 0.26 }, mid = { 1.00, 0.78, 0.42 }, far = { 0.86, 0.92, 1.00 },
	device = { 0.36, 0.78, 1.00 } }
-- Chosen by comparing the four with protanopia, deuteranopia and tritanopia simulated. Orange against
-- blue holds up in all three, and soundwaves are far lighter than either. A paler yellow would stand
-- apart from the middle of the range better, but it all but vanishes on snow.
local COLOUR_BLIND = { near = { 1.00, 0.40, 0.00 }, mid = { 0.94, 0.73, 0.41 }, far = { 0.25, 0.55, 1.00 },
	device = { 1.00, 0.94, 0.35 } }
local WHITE_CHOICE, COLOUR_BLIND_CHOICE = 2, 3 -- choices of the colour option

-- TVs, radios and ringing watches sit on a smaller ring, inside the zombies' one.
local DEVICE_RING = 0.72

local MARK_HALF = 26         -- the brush-stroke picture beside a zombie's arc, with its empty border
local MARKS = { "window", "door", "windowboarded", "doorboarded", "vehicle", "bang", "ring" }

local STRENGTH = { 0.6, 1.0, 1.5 }
local SIZE = { 0.8, 1.0, 1.3, 1.6 }

local CLAW_LENGTH = 50       -- how far claw marks reach past the ring, in texture pixels
local PULSE_MS = 450
local BREACH_PULSES = 3      -- a window or door giving way pulses more than once

local textures = nil
local huntTextures = nil
local deviceTextures = nil
local markTextures = nil
local floorTexture = nil
local discTexture = nil
local iconTextures = nil
local artLoaded = false
local overlay = nil

local Drawing = {}

--- 0 next to the player, 1 at the edge of their hearing. The curve favours close sounds.
local function farness(cue)
	return math.sqrt(math.min(cue.seemsAt / FAR_TILES, 1))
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
	if options.colour == WHITE_CHOICE then return 1, 1, 1 end
	local palette = options.colour == COLOUR_BLIND_CHOICE and COLOUR_BLIND or BY_DISTANCE
	if style == "device" then return palette.device[1], palette.device[2], palette.device[3] end
	local from, to, t = palette.near, palette.mid, far * 2
	if far > 0.5 then from, to, t = palette.mid, palette.far, far * 2 - 1 end
	return lerp(from[1], to[1], t), lerp(from[2], to[2], t), lerp(from[3], to[3], t)
end

--- An upright arrowhead, pointing up for a floor above and down for one below.
function Overlay:drawFloorMark(side, x, y, half, alpha, r, g, b)
	local tip = -half * side
	self:drawTextureAllPoint(floorTexture, x - half, y + tip, x + half, y + tip,
		x + half, y - tip, x - half, y - tip, r, g, b, alpha)
end

function Overlay:drawCue(options, cue, centreX, centreY, unit)
	local far = farness(cue)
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

function Overlay:drawIcon(options, cue, centreX, centreY, unit)
	local far = farness(cue)
	local alpha = cue.alpha * cue.level * lerp(ICON_ALPHA_NEAR, ICON_ALPHA_FAR, far)
	alpha = math.min(alpha * STRENGTH[options.strength], 1)
	-- Something giving way takes the near colour, however far off.
	local r, g, b = colourFor(options, cue.group == "breach" and 0 or far)
	local outX, outY = math.cos(cue.angle), math.sin(cue.angle)
	local x, y = edgePoint(self.playerIndex, centreX, centreY, outX, outY, unit)

	-- A soft pulse as it appears, to catch the eye.
	local beat = cue.age / PULSE_MS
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

function Overlay:render()
	local player, cues = getSpecificPlayer(self.playerIndex), self.state.cues
	if not player or player:isDead() or #cues == 0 or not isArtLoaded() then return end

	local options = Options.read()
	local index = self.playerIndex
	local x, y, z = player:getX(), player:getY(), player:getZ()
	local centreX = isoToScreenX(index, x, y, z + 0.3)
	local centreY = isoToScreenY(index, x, y, z + 0.3)
	local unit = getCore():getScreenHeight() / 1440

	for i = #cues, 1, -1 do
		local cue = cues[i]
		if cue.style == "icon" then self:drawIcon(options, cue, centreX, centreY, unit)
		else self:drawCue(options, cue, centreX, centreY, unit) end
	end
end

--- Whether the interface is on. The game hides every part of it at once.
function Drawing.isShown() return overlay:getIsVisible() end

--- Starts drawing the cues in a player's state, in place of anything drawn before.
function Drawing.start(playerIndex, state)
	textures, huntTextures, deviceTextures = {}, {}, {}
	for i, name in ipairs({ "near", "mid", "far" }) do
		textures[i] = getTexture("media/textures/DSC_" .. name .. ".png")
		huntTextures[i] = getTexture("media/textures/DSC_hunt_" .. name .. ".png")
		deviceTextures[i] = getTexture("media/textures/DSC_device_" .. name .. ".png")
	end
	markTextures = {}
	for _, name in ipairs(MARKS) do
		markTextures[name] = getTexture("media/textures/DSC_mark_" .. name .. ".png")
	end
	floorTexture = getTexture("media/textures/DSC_floor.png")
	discTexture = getTexture("media/textures/DSC_disc.png")
	iconTextures = {}
	for _, name in ipairs(ICONS) do
		iconTextures[name] = getTexture("media/textures/DSC_icon_" .. name .. ".png")
	end
	artLoaded = false
	if overlay then overlay:removeFromUIManager() end
	overlay = Overlay:new(0, 0, 1, 1)
	overlay.playerIndex, overlay.state = playerIndex, state
	overlay:initialise()
	overlay:addToUIManager()
	overlay.javaObject:setConsumeMouseEvents(false)
	overlay:backMost() -- windows and menus stay on top
end

return Drawing
