-- In-game tests for Directional Sound Cues. They watch what the mod draws, not its internals.
-- Arcs around the character are zombies, smooth or claw marks, some with a mark beside them.
-- Soundwaves are electronics. Icons near the screen edge are everything else.

require "ZomboidDevTests"
require "ISUI/ISUIElement"

local Wait, Kit = ZomboidDevTests.Wait, ZomboidDevTests.Kit

local LOUD = 60    -- carries far enough to count as a loud noise
local QUIET = 40   -- an everyday noise
local EAST, SOUTH, NORTHWEST = 26.6, 153.4, -90 -- on screen, for offsets (x, 0), (0, y) and (-x, -x)
local LEFT = 180   -- on screen, for the offset (-x, x)
local EDGE_MARGIN, BUTTON_BAR_GAP = 120, 64 -- pixels at 1440p

------------------------------------------------------------------ watching what is drawn

--- Screen angle in degrees from the drawn corners: from the inner edge towards the outer one.
local function outwardAngle(x1, y1, x2, y2, x3, y3, x4, y4)
	return math.deg(math.atan2((y1 + y2 - y3 - y4) / 2, (x1 + x2 - x3 - x4) / 2))
end

local function gap(a, b)
	local d = math.abs(a - b) % 360
	return d > 180 and 360 - d or d
end

--- Where a world position lies from the player, as an angle on screen.
local function angleTo(x, y)
	local dx, dy = x - getPlayer():getX(), y - getPlayer():getY()
	return math.deg(math.atan2((dx + dy) / 2, dx - dy))
end

local function newDrawing() return { arcs = {}, waves = {}, icons = {}, last = nil } end

--- A cue is drawn as several blended textures at one angle. Claw and smooth ones cross-fade, so the
--- one drawn more strongly says which it is.
local function addSmear(drawing, list, kind, angle, alpha, r, g, b)
	local cue = list[#list]
	if not (cue and cue == drawing.last and not cue.mark and not cue.floor and gap(cue.angle, angle) < 0.5) then
		cue = { angle = angle, alpha = 0, smooth = 0, claw = 0, wave = 0, r = r, g = g, b = b }
		table.insert(list, cue)
		drawing.last = cue
	end
	cue.alpha = cue.alpha + alpha
	cue[kind] = cue[kind] + alpha
	cue.kind = cue.wave > 0 and "wave" or cue.claw > cue.smooth and "claw" or "smooth"
end

local function record(drawing, name, x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, alpha)
	local icon = string.match(name, "DSC_icon_(%a+)")
	local mark = string.match(name, "DSC_mark_(%a+)")
	if icon then
		drawing.last = { icon = icon, x = (x1 + x3) / 2, y = (y1 + y3) / 2, size = x2 - x1, alpha = alpha,
			left = drawing.discLeft, r = r, g = g, b = b }
		table.insert(drawing.icons, drawing.last)
	elseif mark then
		-- Each mark is drawn twice, a black shadow and then the colour one. A barely visible mark can
		-- come before its arc is drawn at all.
		local cue = drawing.last
		if cue and cue.kind and r + g + b > 0 and alpha >= 0.005 then
			cue.mark = mark
			cue.markColour = { r = r, g = g, b = b }
		end
	elseif string.find(name, "DSC_floor", 1, true) then
		local cue = drawing.last
		if not cue then return end
		-- The first arrowhead after an icon points outwards. Any other one is a floor mark.
		if cue.icon and not cue.angle then cue.angle = outwardAngle(x1, y1, x2, y2, x3, y3, x4, y4)
		else cue.floor = y1 < y3 and "up" or "down" end
	elseif string.find(name, "DSC_disc", 1, true) then
		drawing.discLeft = x1 -- the dark backing, drawn just before its icon
	else
		local angle = outwardAngle(x1, y1, x2, y2, x3, y3, x4, y4)
		if string.find(name, "DSC_device_", 1, true) then
			addSmear(drawing, drawing.waves, "wave", angle, alpha, r, g, b)
		else
			local kind = string.find(name, "DSC_hunt_", 1, true) and "claw" or "smooth"
			addSmear(drawing, drawing.arcs, kind, angle, alpha, r, g, b)
		end
		-- Just past the outside of the arc, where a label can go.
		drawing.last.x, drawing.last.y = (x1 + x2) / 2, (y1 + y2) / 2
	end
end

local function isBlank(c)
	local shown = c.state.shown
	return #shown.arcs == 0 and #shown.waves == 0 and #shown.icons == 0
end

--- Waits until nothing has been drawn for a moment, and until ready returns true if given.
local function untilBlank(c, ready, limit)
	local quietSince = getTimestampMs()
	return Wait.untilTrue(function()
		if not isBlank(c) then quietSince = getTimestampMs() end
		return getTimestampMs() - quietSince > 300 and (ready == nil or ready())
	end, limit or 10)
end

local ART = { "near", "mid", "far", "hunt_near", "hunt_mid", "hunt_far", "device_near", "device_mid",
	"device_far", "floor", "disc", "mark_window", "mark_door", "mark_windowboarded", "mark_doorboarded",
	"mark_bang", "mark_ring", "mark_vehicle", "icon_gun", "icon_alarm", "icon_vehicle", "icon_helicopter", "icon_glass",
	"icon_door", "icon_loud", "icon_noise", "icon_person", "icon_animal", "icon_machine" }

--- The mod draws nothing until all its art has loaded, so a batch's first case has to wait for it.
local function isArtReady()
	for _, name in ipairs(ART) do
		if not getTexture("media/textures/DSC_" .. name .. ".png"):isReady() then return false end
	end
	return true
end

local function setOption(id, value)
	local option = PZAPI.ModOptions:getOptions("DirectionalSoundCues"):getOption(id)
	local before = option:getValue()
	option:setValue(value)
	Kit.onCleanup(function() option:setValue(before) end)
end

--- Starts recording. c.state.shown always holds the cues of the last whole frame.
local function watch(c)
	-- A TV left on in the house would add a soundwave to the arcs.
	setOption("devices", false)
	local drawing = newDrawing()
	c.state.shown = drawing
	Kit.replace(ISUIElement, "drawTextureAllPoint",
		function(original, self, texture, x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, a)
			local name = texture and tostring(texture:getName()) or ""
			if string.find(name, "DSC_", 1, true) then
				record(drawing, name, x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, a)
			end
			return original(self, texture, x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, a)
		end)
	-- Not on a tick: the game can tick without redrawing its interface, which would look like no cues.
	Kit.listen("OnPostUIDraw", function()
		c.state.shown = drawing
		drawing = newDrawing()
	end)
	-- The last case's cues have to be gone first.
	return untilBlank(c, isArtReady, 30)
end

local function near(list, angle, tolerance)
	for _, cue in ipairs(list) do
		if cue.angle and gap(cue.angle, angle) <= tolerance then return cue end
	end
	return nil
end

local function arcs(c) return #c.state.shown.arcs end
local function icons(c) return #c.state.shown.icons end

local function iconNames(c)
	local names = {}
	for _, cue in ipairs(c.state.shown.icons) do table.insert(names, cue.icon) end
	table.sort(names)
	return table.concat(names, ",")
end

------------------------------------------------------------------ making things happen

--- A zombie that stands still, so the direction to it doesn't change.
local function stillZombie(dx, dy)
	local zombie = Kit.zombie(dx, dy)
	zombie:setUseless(true)
	return zombie
end

--- Makes a world sound on the tile a character stands on.
local function soundAt(character, radius, source)
	addSound(source, math.floor(character:getX()), math.floor(character:getY()), math.floor(character:getZ()),
		radius, radius)
end

--- Has a zombie make a noise at once, instead of waiting for its next groan.
local function groan(zombie) soundAt(zombie, QUIET, zombie) end

--- A louder noise, which carries far enough for a Hard of Hearing character a dozen tiles away.
local function hail(zombie) soundAt(zombie, LOUD, zombie) end

local function remove(zombie)
	zombie:removeFromWorld()
	zombie:removeFromSquare()
end

--- Keeps the game's own report of each sound that passes the test.
local function hearReal(c, matches)
	Kit.listen("OnWorldSound", function(x, y, z, radius, volume, source)
		if matches(radius, source) then
			c.state.heard = { x = x + 0.5, y = y + 0.5, radius = radius, volume = volume }
		end
	end)
end

--- Checks that the one icon on screen is this one, pointing at the sound the game reported.
local function checkRealIcon(c, icon)
	if not c:check(c.state.heard ~= nil, "the game made the sound") then return end
	local heard = c.state.heard
	c:evidence("radius", heard.radius)
	c:evidence("volume", heard.volume)
	c:equal(icon, iconNames(c), "it gets one " .. icon .. " icon")
	c:check(near(c.state.shown.icons, angleTo(heard.x, heard.y), 5) ~= nil, "the icon points at it")
	c:equal(0, arcs(c), "it gets no arc")
end

--- The nearest square around the player, from `from` to `to` tiles out, where find returns something.
local function searchAround(from, to, find)
	local px, py = math.floor(getPlayer():getX()), math.floor(getPlayer():getY())
	for distance = from, to do
		for dx = -distance, distance do
			for dy = -distance, distance do
				if math.max(math.abs(dx), math.abs(dy)) == distance then
					local square = getCell():getGridSquare(px + dx, py + dy, 0)
					local found = square and find(square)
					if found then return found, square end
				end
			end
		end
	end
	return nil
end

--- Whether the square and everything within `radius` of it is empty ground under the sky.
local function isOpenAround(square, radius)
	for dx = -radius, radius do
		for dy = -radius, radius do
			local other = getCell():getGridSquare(square:getX() + dx, square:getY() + dy, 0)
			if not other or not other:isOutside() or not other:isFree(false) or other:isVehicleIntersecting() then
				return false
			end
		end
	end
	return true
end

--- Moves the player to open ground, so nothing blocks the view and there is room to build.
local function openGround()
	local _, square = searchAround(0, 60, function(found) return isOpenAround(found, 5) end)
	assert(square, "no open ground nearby")
	return Kit.teleport(square:getX(), square:getY(), 0)
end

local function squareAt(dx, dy)
	local player = getPlayer()
	return getCell():getGridSquare(math.floor(player:getX()) + dx, math.floor(player:getY()) + dy,
		math.floor(player:getZ()))
end

local function addObject(square, object)
	square:AddSpecialObject(object)
	Kit.onCleanup(function() square:transmitRemoveItemFromSquare(object) end)
	return object
end

local function addPlank(opening)
	local barricade = IsoBarricade.AddBarricadeToObject(opening, getPlayer())
	barricade:addPlank(nil, nil)
	Kit.onCleanup(function() barricade:getSquare():transmitRemoveItemFromSquare(barricade) end)
end

--- Builds a "window", "door", "windowboarded", "doorboarded" or "shelves" at a tile offset. It is tough
--- enough to stand up to a zombie for a whole case.
local function build(kind, dx, dy)
	local square = squareAt(dx, dy)
	local object
	if string.find(kind, "window", 1, true) then
		object = IsoWindow.new(getCell(), square, getSprite("fixtures_windows_01_1"), true)
		object:setIsLocked(true)
	elseif string.find(kind, "door", 1, true) then
		object = IsoDoor.new(getCell(), square, getSprite("fixtures_doors_01_1"), true)
		object:setIsLocked(true)
	else
		object = IsoThumpable.new(getCell(), square, "carpentry_02_68", false)
		object:setIsThumpable(true)
		object:setMaxHealth(100000)
	end
	object:setHealth(100000)
	addObject(square, object)
	if string.find(kind, "boarded", 1, true) then addPlank(object) end
	return object
end

--- A still zombie that bangs on the object, from the tile at this offset.
local function thumpingZombie(dx, dy, object)
	local zombie = stillZombie(dx, dy)
	zombie:setThumpTarget(object)
	-- The game drops the target now and then. A zombie that stops banging can't start again for 200
	-- updates, and one the game reuses can still have that wait left over.
	Kit.listen("OnTick", function()
		zombie:setThumpTimer(0)
		if not zombie:getThumpTarget() then zombie:setThumpTarget(object) end
	end)
	Kit.onCleanup(function() zombie:setThumpTarget(nil) end)
	return zombie
end

--- A still zombie that is after the player. The game takes the target away from still zombies on every
--- tick before the mod listens, so this only suits noises made at once with groan.
local function huntingZombie(dx, dy)
	local zombie = stillZombie(dx, dy)
	zombie:setTarget(getPlayer())
	Kit.listen("OnTick", function()
		if not zombie:getTarget() then zombie:setTarget(getPlayer()) end
	end)
	Kit.onCleanup(function() zombie:setTarget(nil) end)
	return zombie
end

--- A battery radio, switched on, at a tile offset.
local function playingRadio(dx, dy)
	local square = squareAt(dx, dy)
	local radio = addObject(square, IsoRadio.new(getCell(), square, getSprite("appliances_radio_01_0")))
	local data = radio:getDeviceData()
	data:setIsBatteryPowered(true)
	data:setHasBattery(true)
	data:setPower(1)
	data:setDeviceVolume(0.8)
	data:setIsTurnedOn(true)
	Kit.onCleanup(function()
		data:setIsTurnedOn(false)
		data:cleanSoundsAndEmitter()
	end)
	return radio
end

--- The cue in the list pointing at a character.
local function cueAt(list, character, tolerance)
	return near(list, angleTo(character:getX(), character:getY()), tolerance or 12)
end

--- Hides the interface, as the player's Toggle UI key does.
local function hideInterface()
	Kit.onCleanup(function() if not ISUIHandler.allUIVisible then ISUIHandler.toggleUI() end end)
	ISUIHandler.toggleUI()
end

--- Shows the interface again and keeps every frame drawn from then on in c.state.frames. Call it
--- after watch, whose listener has to run first.
local function showInterface(c)
	c.state.frames = {}
	Kit.listen("OnPostUIDraw", function() table.insert(c.state.frames, c.state.shown) end)
	ISUIHandler.toggleUI()
end

--- Waits for these zombies to start banging.
local function untilBanging(zombies)
	return Wait.untilTrue(function()
		for _, zombie in ipairs(zombies) do
			if zombie:getActionStateName() ~= "thump" then return false end
		end
		return true
	end, 10)
end

--- Seats the player in a car.
local function getIn(car)
	local player = getPlayer()
	Kit.onCleanup(function() car:exit(player) end)
	car:enter(0, player)
	car:setCharacterPosition(player, 0, "inside")
end

------------------------------------------------------------------ cases

ZomboidDevTests.batch {
	id = "cues",
	-- 1 is "Never": the game's own helicopter, distant gunfights and house alarms would add icons.
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{
			-- Until a texture has loaded, the game draws a red checkerboard in its place. This has to
			-- stay the first case, because the art is loaded by the time any later one runs.
			id = "cues.no-placeholder-art",
			steps = {
				function(c)
					local drawn = { ready = 0, notReady = 0 }
					c.state.drawn = drawn
					c:evidence("artLoadedAtStart", getTexture("media/textures/DSC_icon_loud.png"):isReady())
					Kit.replace(ISUIElement, "drawTextureAllPoint", function(original, self, texture, ...)
						if texture and string.find(tostring(texture:getName()), "DSC_", 1, true) then
							local key = texture:isReady() and "ready" or "notReady"
							drawn[key] = drawn[key] + 1
						end
						return original(self, texture, ...)
					end)
					Kit.sound(10, 0, LOUD)
					groan(stillZombie(-6, 0))
					return Wait.seconds(2)
				end,
				function(c)
					Kit.sound(10, 0, LOUD)
					return Wait.untilTrue(function() return c.state.drawn.ready > 0 end, 10)
				end,
				function(c)
					c:evidence("drawsBeforeLoaded", c.state.drawn.notReady)
					c:check(not c.timedOut, "cues are drawn once their art has loaded")
					c:equal(0, c.state.drawn.notReady, "nothing is drawn before its art has loaded")
				end,
			},
		},

		-- Arcs
		{
			id = "cues.arc-directions",
			steps = {
				watch,
				function(c)
					c.state.zombies = {}
					-- Zombies land anywhere on their tile, so these stay well over the 25 degrees that merge.
					for _, at in ipairs({ { 8, 0 }, { 0, 8 }, { 7, 7 }, { 5, -8 }, { -7, -7 } }) do
						table.insert(c.state.zombies, stillZombie(at[1], at[2]))
					end
					for _, zombie in ipairs(c.state.zombies) do groan(zombie) end
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(5, arcs(c), "five zombies in five directions give five arcs")
					c:equal(0, icons(c), "zombies give no icons")
					for i, zombie in ipairs(c.state.zombies) do
						c:check(near(c.state.shown.arcs, angleTo(zombie:getX(), zombie:getY()), 4) ~= nil,
							"an arc points at zombie " .. i)
					end
					Kit.sound(-10, 3, LOUD)
					return Wait.seconds(0.8)
				end,
				function() return Kit.screenshot("arcs-and-icon") end,
				function(c) c:equal(1, icons(c), "a loud noise adds an icon") end,
			},
		},
		{
			id = "cues.arc-steady-then-fades",
			steps = {
				watch,
				function(c)
					c.state.zombie = stillZombie(5, 0)
					groan(c.state.zombie)
					return Wait.seconds(0.4)
				end,
				function(c)
					c.state.lowest = 1
					Kit.listen("OnTickEvenPaused", function()
						if c.state.held then return end
						local arc = c.state.shown.arcs[1]
						c.state.lowest = math.min(c.state.lowest, arc and arc.alpha or 0)
					end)
					return Wait.seconds(0.7)
				end,
				function(c)
					c.state.held = true
					c:evidence("lowestAlpha", c.state.lowest)
					c:check(c.state.lowest > 0.2, "the arc stays solid for its first second")
					remove(c.state.zombie)
					return Wait.untilTrue(function() return arcs(c) == 0 end, 4)
				end,
				function(c) c:check(not c.timedOut, "it fades once the zombie is gone") end,
			},
		},
		{
			id = "cues.nearby-zombies-share-an-arc",
			steps = {
				watch,
				function()
					groan(stillZombie(8, 0))
					groan(stillZombie(8, 1))
					return Wait.seconds(0.6)
				end,
				function(c) c:equal(1, arcs(c), "two zombies in almost the same direction share one arc") end,
			},
		},
		{
			id = "cues.zombie-voice",
			steps = {
				watch,
				function(c)
					c.state.zombie = Kit.zombie(5, 0)
					return Wait.untilTrue(function() return arcs(c) > 0 end, 30)
				end,
				function(c)
					if not c:check(not c.timedOut, "a zombie five tiles away gets an arc within 30 seconds") then return end
					return Wait.seconds(0.3)
				end,
				function(c)
					local zombie = c.state.zombie
					c:check(near(c.state.shown.arcs, angleTo(zombie:getX(), zombie:getY()), 25) ~= nil,
						"the arc points at the zombie")
				end,
			},
		},

		-- Icons
		{
			id = "cues.icon-directions",
			steps = {
				watch,
				function()
					Kit.sound(10, 0, LOUD)
					Kit.sound(0, 10, LOUD)
					Kit.sound(-10, -10, LOUD)
					return Wait.seconds(0.8)
				end,
				function(c)
					c:equal("loud,loud,loud", iconNames(c), "three loud noises give three icons")
					c:equal(0, arcs(c), "loud noises give no arcs")
					for name, angle in pairs({ east = EAST, south = SOUTH, northwest = NORTHWEST }) do
						c:check(near(c.state.shown.icons, angle, 3) ~= nil, "an icon points " .. name)
					end
					local width, height = getCore():getScreenWidth(), getCore():getScreenHeight()
					local margin = EDGE_MARGIN * height / 1440
					-- On the left, the game's button bar can push icons further in.
					local bar = getPlayerData(0).equipped:getRight() + BUTTON_BAR_GAP * height / 1440
					local shift = math.max(bar - margin, 0)
					for i, icon in ipairs(c.state.shown.icons) do
						local inset = math.min(icon.x - shift, icon.y, width - icon.x, height - icon.y)
						c:near(margin, inset, 2, "icon " .. i .. " sits just inside the screen edge")
					end
				end,
			},
		},
		{
			id = "cues.icon-clear-of-buttons",
			steps = {
				watch,
				function()
					Kit.sound(-10, 10, LOUD)
					return Wait.seconds(0.8)
				end,
				function() return Kit.screenshot("icon-beside-buttons") end,
				function(c)
					local bar = getPlayerData(0).equipped
					c:check(bar:getIsVisible(), "the game's button bar is showing")
					local icon = near(c.state.shown.icons, LEFT, 3)
					if not c:check(icon ~= nil, "a noise to the left gets an icon on the left") then return end
					c:evidence("barRight", bar:getRight())
					c:evidence("iconLeft", icon.left)
					c:check(icon.left > bar:getRight(), "the icon and its backing are clear of the button bar")
					c:check(icon.x < getCore():getScreenWidth() / 4, "it is still near the left edge")
				end,
			},
		},
		{
			id = "cues.icon-limit",
			steps = {
				watch,
				function()
					Kit.sound(0, -30, LOUD)
					Kit.sound(-20, 0, LOUD)
					Kit.sound(0, 14, LOUD)
					Kit.sound(10, 0, LOUD)
					return Wait.seconds(1.2)
				end,
				function(c)
					c:equal(3, icons(c), "four loud noises show three icons")
					c:check(near(c.state.shown.icons, -26.6, 5) == nil, "the farthest one is left out")
				end,
			},
		},
		{
			id = "cues.icon-merging",
			steps = {
				watch,
				function()
					Kit.sound(10, 0, LOUD)
					Kit.sound(10, 1, LOUD)
					groan(stillZombie(6, 0))
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(1, icons(c), "two loud noises in almost the same direction share one icon")
					c:equal(1, arcs(c), "a zombie in that direction keeps its own arc")
				end,
			},
		},
		{
			id = "cues.icon-pulses-holds-fades",
			steps = {
				watch,
				function(c)
					c.state.biggest = 0
					Kit.listen("OnTickEvenPaused", function()
						local icon = c.state.shown.icons[1]
						if icon then c.state.biggest = math.max(c.state.biggest, icon.size) end
					end)
					Kit.sound(10, 0, LOUD)
					return Wait.seconds(2)
				end,
				function(c)
					local icon = c.state.shown.icons[1]
					if not c:check(icon ~= nil, "the icon is still there after two seconds") then return end
					c:evidence("alphaAtTwoSeconds", icon.alpha)
					c:check(icon.alpha > 0.7, "it is still solid")
					c:check(c.state.biggest > icon.size * 1.2, "it started larger, as a pulse")
					return Wait.seconds(2.5)
				end,
				function(c) c:equal(0, icons(c), "it has faded 4.5 seconds after a single noise") end,
			},
		},
		{
			id = "cues.icon-floors",
			steps = {
				watch,
				function()
					Kit.sound(8, 0, LOUD, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					local icon = c.state.shown.icons[1]
					c:equal("up", icon and icon.floor, "a noise upstairs gets an up mark")
					return untilBlank(c)
				end,
				function()
					Kit.sound(0, 8, LOUD, -1)
					return Wait.seconds(0.6)
				end,
				function(c)
					local icon = c.state.shown.icons[1]
					c:equal("down", icon and icon.floor, "a noise downstairs gets a down mark")
					return untilBlank(c)
				end,
				function()
					Kit.sound(8, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c)
					local icon = c.state.shown.icons[1]
					c:check(icon ~= nil and icon.floor == nil, "a noise on the same floor gets no mark")
				end,
			},
		},
		{
			id = "cues.pause-freezes",
			steps = {
				watch,
				function()
					Kit.sound(10, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function()
					Kit.pause()
					return Wait.seconds(5)
				end,
				function(c)
					c:equal(1, icons(c), "the icon is still there after five paused seconds")
					Kit.resume()
					return untilBlank(c)
				end,
				function(c) c:check(not c.timedOut, "it fades once the game runs again") end,
			},
		},
		{
			id = "cues.hearing",
			steps = {
				watch,
				function()
					Kit.sound(LOUD + 10, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(0, icons(c), "a noise that doesn't carry this far shows nothing")
					Kit.sound(20, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(1, icons(c), "normal hearing shows a loud noise 20 tiles away")
					return untilBlank(c)
				end,
				function(c)
					Kit.addTrait(CharacterTrait.HARD_OF_HEARING)
					c.state.sounds = {}
					Kit.listen("OnWorldSound", function(x, y, z, radius, volume, source)
						table.insert(c.state.sounds, table.concat({ x - math.floor(getPlayer():getX()),
							y - math.floor(getPlayer():getY()), z, radius, volume, tostring(source) }, " "))
					end)
					Kit.sound(20, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:evidence("soundsWhileHardOfHearing", c.state.sounds)
					c:evidence("iconsWhileHardOfHearing", iconNames(c))
					c:evidence("hasTrait", getPlayer():hasTrait(CharacterTrait.HARD_OF_HEARING))
					c:evidence("hearingModifier", getPlayer():getHearDistanceModifier())
					c:equal(0, icons(c), "Hard of Hearing does not")
					return untilBlank(c)
				end,
				function(c)
					Kit.addTrait(CharacterTrait.DEAF)
					Kit.sound(5, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c) c:equal(0, icons(c), "a deaf character gets nothing even up close") end,
			},
		},
		{
			id = "cues.everyday-is-optional",
			steps = {
				watch,
				function()
					Kit.sound(10, 0, QUIET)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(isBlank(c), "an everyday noise shows nothing by default")
					setOption("everyday", true)
					Kit.sound(10, 0, QUIET)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("noise", iconNames(c), "it gets an icon once the option is on")
					return untilBlank(c)
				end,
				function()
					setOption("danger", false)
					Kit.sound(10, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c) c:check(isBlank(c), "a loud noise shows nothing with its option off") end,
			},
		},

		-- NPCs that a mod builds out of zombies, as Stay With Me does
		{
			id = "cues.npc-is-not-a-zombie",
			steps = {
				watch,
				function(c)
					c.state.body = stillZombie(5, 0)
					groan(c.state.body)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(1, arcs(c), "a plain zombie gets an arc")
					c.state.body:setVariable("SurvivorNPC", true)
					return untilBlank(c)
				end,
				function(c)
					c:check(not c.timedOut, "the arc goes once the body belongs to an NPC")
					groan(c.state.body)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(isBlank(c), "an NPC making noise shows nothing by default")
					setOption("people", true)
					groan(c.state.body)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("person", iconNames(c), "it gets a person icon once that option is on")
					c:equal(0, arcs(c), "and still no arc")
				end,
			},
		},
		{
			id = "cues.npc-gunshot",
			steps = {
				watch,
				function(c)
					c.state.close, c.state.far = stillZombie(5, 0), stillZombie(25, -25)
					c.state.close:setVariable("SurvivorNPC", true)
					c.state.far:setVariable("SurvivorNPC", true)
					return Wait.seconds(1)
				end,
				function(c)
					local npc = c.state.close
					c:check(npc:isOnScreen(), "the close NPC is on screen")
					soundAt(npc, 45, nil)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(isBlank(c), "a shot from an NPC you can see shows nothing")
					Kit.sound(25, -20, 45)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(isBlank(c), "the same noise with no NPC there shows nothing")
					local npc = c.state.far
					c:check(not npc:isOnScreen(), "the far NPC is off screen")
					soundAt(npc, 45, nil)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("gun", iconNames(c), "a shot from an NPC off screen gets a gun icon")
					local npc = c.state.far
					c:check(near(c.state.shown.icons, angleTo(npc:getX(), npc:getY()), 5) ~= nil, "it points at the NPC")
				end,
			},
		},

		-- Sounds the game makes itself. The helicopter is imitated, because a real one takes too long
		-- to arrive.
		{
			id = "cues.helicopter-imitated",
			steps = {
				watch,
				function()
					Kit.sound(60, 0, 500)
					return Wait.seconds(0.6)
				end,
				function(c) c:equal("helicopter", iconNames(c), "a helicopter gets its own icon") end,
			},
		},
		{
			id = "cues.real-distant-gunfight",
			steps = {
				watch,
				function(c)
					hearReal(c, function(radius) return radius >= 100 end)
					getAmbientStreamManager():doGunEvent()
					return Wait.seconds(0.6)
				end,
				function(c) checkRealIcon(c, "gun") end,
			},
		},
		{
			id = "cues.real-car-horn",
			steps = {
				watch,
				function(c)
					hearReal(c, function(_, source) return source ~= nil and instanceof(source, "BaseVehicle") end)
					local car = searchAround(8, 20, function(square)
						if not square:isOutside() or not square:isFree(false) then return nil end
						return addVehicleDebug("Base.CarNormal", IsoDirections.E, nil, square)
					end)
					assert(car, "no room for a car nearby")
					Kit.onCleanup(function() car:permanentlyRemove() end)
					c.state.car = car
					return Wait.seconds(1)
				end,
				function(c)
					c:check(isBlank(c), "a parked car shows nothing")
					c.state.car:onHornStart()
					return Wait.seconds(0.6)
				end,
				function(c)
					c.state.car:onHornStop()
					checkRealIcon(c, "vehicle")
				end,
			},
		},
		{
			id = "cues.real-window",
			steps = {
				watch,
				function(c)
					hearReal(c, function(_, source) return source == nil end)
					local window, square = searchAround(1, 60, function(square)
						local found = square:getWindow()
						return found and not found:isSmashed() and found or nil
					end)
					assert(window, "no window nearby")
					c.state.window = window
					return Kit.teleport(square:getX() + 5, square:getY() + 3, 0)
				end,
				function(c)
					if not c:check(not c.timedOut, "the player is near a window") then return end
					return Wait.seconds(0.5)
				end,
				function(c)
					c.state.heard = nil
					c.state.window:smashWindow(false, false)
					return Wait.seconds(0.6)
				end,
				function(c) checkRealIcon(c, "glass") end,
			},
		},
		{
			-- Has to stay last. Nothing can stop a house alarm once it rings.
			id = "cues.real-house-alarm",
			steps = {
				watch,
				function(c)
					hearReal(c, function(radius, source) return source ~= nil and radius >= 100 end)
					local room = searchAround(12, 60, function(square) return square:getRoom() end)
					assert(room, "no building nearby")
					getAmbientStreamManager():doAlarm(room:getRoomDef(), true)
					return Wait.seconds(1)
				end,
				function(c)
					checkRealIcon(c, "alarm")
					return Kit.screenshot("house-alarm")
				end,
				function() return Wait.seconds(4) end,
				function(c) c:equal("alarm", iconNames(c), "the icon stays while the alarm rings") end,
			},
		},
	},
}

ZomboidDevTests.batch {
	id = "features",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{
			id = "features.hunting-claws",
			steps = {
				watch,
				openGround,
				function(c)
					local hunting = Kit.zombie(-6, 0)
					hunting:faceThisObject(getPlayer())
					c.state.calm, c.state.hunting = stillZombie(6, 0), hunting
					-- It has to notice the player by itself, or the game makes it forget at once.
					return Wait.untilTrue(function() return hunting:getTarget() ~= nil end, 10)
				end,
				function(c)
					groan(c.state.calm)
					groan(c.state.hunting)
					return Wait.seconds(0.7)
				end,
				function(c)
					c:check(c.state.calm:getTarget() == nil, "setup: the calm zombie has no target")
					c:check(c.state.hunting:getTarget() ~= nil, "setup: the hunting zombie has a target")
					c:evidence("huntingState", c.state.hunting:getActionStateName())
					local calm = cueAt(c.state.shown.arcs, c.state.calm)
					local hunting = cueAt(c.state.shown.arcs, c.state.hunting)
					c:equal("smooth", calm and calm.kind, "a calm zombie gets a smooth arc")
					c:equal("claw", hunting and hunting.kind, "a hunting zombie gets claw marks")
					return Kit.screenshot("claw-marks")
				end,
			},
		},
		{
			id = "features.marks",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.banging = {
						{ build = "window", mark = "window", dx = 4, dy = 0 },
						{ build = "door", mark = "door", dx = 0, dy = 4 },
						{ build = "windowboarded", mark = "windowboarded", dx = -4, dy = 0 },
						{ build = "doorboarded", mark = "doorboarded", dx = 4, dy = 4 },
						{ build = "shelves", mark = "bang", dx = 0, dy = -4 },
					}
					for _, at in ipairs(c.state.banging) do
						at.zombie = thumpingZombie(at.dx, at.dy, build(at.build, at.dx, at.dy))
					end
					local zombies = {}
					for _, at in ipairs(c.state.banging) do table.insert(zombies, at.zombie) end
					return untilBanging(zombies)
				end,
				function(c)
					for _, at in ipairs(c.state.banging) do
						c:evidence(at.build .. "Target", tostring(at.zombie:getThumpTarget()))
						c:equal("thump", at.zombie:getActionStateName(), "setup: a zombie bangs on the " .. at.build)
						groan(at.zombie)
					end
					return Wait.seconds(0.7)
				end,
				function(c)
					c:equal(5, arcs(c), "five banging zombies give five arcs, and their marks add none")
					for _, at in ipairs(c.state.banging) do
						local arc = cueAt(c.state.shown.arcs, at.zombie)
						c:equal(at.mark, arc and arc.mark, "banging on the " .. at.build .. " gets its mark")
					end
					return Kit.screenshot("marks")
				end,
			},
		},
		{
			-- Calm zombies stand past the 18 tiles a calm voice carries, so only the reported noise can
			-- draw them.
			id = "features.reported-calm",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.calm, c.state.hunting = stillZombie(23, 0), huntingZombie(-23, 0)
					return Wait.ticks(10)
				end,
				function(c)
					groan(c.state.calm)
					groan(c.state.hunting)
					return Wait.seconds(0.7)
				end,
				function(c)
					c:check(c.state.calm:getTarget() == nil, "setup: the calm zombie has no target")
					c:equal("idle", c.state.calm:getActionStateName(), "setup: it is idle")
					local calm = cueAt(c.state.shown.arcs, c.state.calm)
					local hunting = cueAt(c.state.shown.arcs, c.state.hunting)
					if not c:check(calm ~= nil and hunting ~= nil, "all zombies shown: both reports get an arc") then return end
					c:evidence("calmAlpha", calm.alpha)
					c:evidence("huntingAlpha", hunting.alpha)
					c:equal("smooth", calm.kind, "the calm one is smooth")
					c:check(calm.alpha < hunting.alpha * 0.8, "and fainter than an equally distant hunting one")
					setOption("zombieVoices", 2)
					return untilBlank(c)
				end,
				function(c)
					c.state.banging = thumpingZombie(0, 6, build("shelves", 0, 6))
					return Wait.untilTrue(function() return c.state.banging:getActionStateName() == "thump" end, 10)
				end,
				function(c)
					groan(c.state.calm)
					groan(c.state.hunting)
					groan(c.state.banging)
					return Wait.seconds(0.7)
				end,
				function(c)
					c:check(cueAt(c.state.shown.arcs, c.state.calm) == nil, "alert only: a calm zombie's report shows nothing")
					local hunting = cueAt(c.state.shown.arcs, c.state.hunting)
					c:equal("claw", hunting and hunting.kind, "a hunting zombie's report still shows claw marks")
					local banging = cueAt(c.state.shown.arcs, c.state.banging)
					c:equal("bang", banging and banging.mark, "a banging zombie still shows with its mark")
				end,
			},
		},
		{
			-- Both are too far to be heard by their voices, so nothing repairs the arc afterwards.
			id = "features.reported-calm-shares-hunter",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.hunting, c.state.calm = huntingZombie(34, 0), stillZombie(33, 0)
					return Wait.ticks(10)
				end,
				function(c)
					groan(c.state.hunting)
					return Wait.seconds(0.7)
				end,
				function(c)
					local arc = cueAt(c.state.shown.arcs, c.state.hunting)
					if not c:check(arc ~= nil, "setup: the hunting zombie has an arc") then return end
					c.state.before = arc.alpha
					groan(c.state.calm)
					return Wait.seconds(0.4)
				end,
				function(c)
					local arc = cueAt(c.state.shown.arcs, c.state.hunting)
					c:equal(1, arcs(c), "the two share one arc")
					c:equal("claw", arc and arc.kind, "it keeps its claw marks")
					c:near(c.state.before or 0, arc and arc.alpha or 0, 0.05, "and its strength")
				end,
			},
		},
		{
			-- A noise can find the arc of an older one while that is still fading out. Hard of Hearing
			-- puts every voice out of earshot here, so only the reported noises draw arcs.
			id = "features.reported-after-expiry",
			steps = {
				watch,
				openGround,
				function(c)
					setOption("linger", 1)
					Kit.addTrait(CharacterTrait.HARD_OF_HEARING)
					c.state.hunting, c.state.calmEast = huntingZombie(11, 0), stillZombie(10, 0)
					c.state.banging = thumpingZombie(-11, 0, build("shelves", -11, 0))
					c.state.calmWest = stillZombie(-10, 0)
					return untilBanging({ c.state.banging })
				end,
				function(c)
					c:check(not c.timedOut, "setup: the zombie bangs on the shelves")
					hail(c.state.hunting)
					hail(c.state.banging)
					return Wait.seconds(0.4)
				end,
				function(c)
					local east = cueAt(c.state.shown.arcs, c.state.hunting)
					local west = cueAt(c.state.shown.arcs, c.state.banging)
					if not c:check(east ~= nil and west ~= nil, "setup: both zombies have arcs") then return end
					c:equal("claw", east.kind, "setup: the hunting one has claw marks")
					c:equal("bang", west.mark, "setup: the banging one has its mark")
					local eastPeak, westPeak = east.alpha, west.alpha
					return Wait.untilTrue(function()
						local e = cueAt(c.state.shown.arcs, c.state.hunting)
						local w = cueAt(c.state.shown.arcs, c.state.banging)
						if not (e and w and e.alpha < eastPeak * 0.8 and w.alpha < westPeak * 0.8) then return false end
						hail(c.state.calmEast)
						hail(c.state.calmWest)
						return true
					end, 3)
				end,
				function(c)
					c:check(not c.timedOut, "setup: the calm ones groan while the old arcs fade")
					return Wait.seconds(0.35)
				end,
				function(c)
					local east = cueAt(c.state.shown.arcs, c.state.calmEast)
					local west = cueAt(c.state.shown.arcs, c.state.calmWest)
					if not c:check(east ~= nil and west ~= nil, "both calm noises get arcs") then return end
					c:equal("smooth", east.kind, "no claw marks are left over from the hunting zombie")
					c:equal(nil, west.mark, "no mark is left over from the banging zombie")
				end,
			},
		},
		{
			id = "features.hide-seen",
			steps = {
				watch,
				openGround,
				function(c)
					local player = getPlayer()
					local function face() player:faceLocationF(player:getX() + 10, player:getY()) end
					Kit.listen("OnTick", face)
					-- Within the ground that openGround found clear.
					local seen, unseen = stillZombie(4, 0), stillZombie(-4, 0)
					c.state.seen, c.state.unseen = seen, unseen
					-- The game works out what the player sees in its own time.
					return Wait.untilTrue(function()
						local front, back = seen:getCurrentSquare(), unseen:getCurrentSquare()
						return front ~= nil and back ~= nil and seen:isOnScreen() and unseen:isOnScreen()
							and front:isCanSee(0) and not back:isCanSee(0)
					end, 10)
				end,
				function(c)
					local seen, unseen = c.state.seen, c.state.unseen
					c:check(seen:isOnScreen() and unseen:isOnScreen(), "setup: both zombies are on screen")
					c:check(getPlayer():getForwardDirectionX() > 0.9, "setup: the player faces the zombie in front")
					c:check(seen:getCurrentSquare():isCouldSee(0), "setup: nothing blocks the view of it")
					c:check(seen:getCurrentSquare():isCanSee(0), "setup: the player sees it")
					c:check(not unseen:getCurrentSquare():isCanSee(0), "setup: the one behind is out of sight")
					groan(seen)
					groan(unseen)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(cueAt(c.state.shown.arcs, c.state.seen) ~= nil, "a visible zombie has an arc by default")
					c:check(cueAt(c.state.shown.arcs, c.state.unseen) ~= nil, "so does one out of sight")
					setOption("hideSeen", true)
					-- Long enough for both arcs to go.
					return Wait.seconds(2.5)
				end,
				function(c)
					groan(c.state.seen)
					groan(c.state.unseen)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(cueAt(c.state.shown.arcs, c.state.seen) == nil, "the option removes the visible zombie's arc")
					c:check(cueAt(c.state.shown.arcs, c.state.unseen) ~= nil, "and keeps the one out of sight")
				end,
			},
		},
		{
			id = "features.sneak-only",
			steps = {
				watch,
				openGround,
				function(c)
					Kit.onCleanup(function() getPlayer():setSneaking(false) end)
					getPlayer():setSneaking(false)
					setOption("devices", true)
					c.state.radio = playingRadio(6, 0)
					-- The hunting one is too far for its voice, which would count it as calm. See huntingZombie.
					c.state.calm, c.state.hunting = stillZombie(-6, 0), huntingZombie(0, -23)
					-- One round of noise from both zombies and something loud.
					c.state.noise = function()
						groan(c.state.calm)
						groan(c.state.hunting)
						Kit.sound(0, 10, LOUD)
						return Wait.seconds(0.6)
					end
					c.state.checkOthers = function(when)
						c:check(near(c.state.shown.waves, EAST, 8) ~= nil, when .. ": the radio has its soundwave")
						c:check(near(c.state.shown.icons, SOUTH, 5) ~= nil, when .. ": the loud noise has its icon")
					end
					return Wait.untilTrue(function() return near(c.state.shown.waves, EAST, 8) ~= nil end, 10)
				end,
				function(c) return c.state.noise() end,
				function(c)
					c:check(not getPlayer():isSneaking(), "setup: the player is standing")
					c:check(cueAt(c.state.shown.arcs, c.state.calm) ~= nil, "option off, standing: the calm zombie has an arc")
					c:check(cueAt(c.state.shown.arcs, c.state.hunting) ~= nil, "option off, standing: so does the hunting one")
					setOption("sneakOnly", true)
					-- Long enough for both arcs to go.
					return Wait.seconds(2.5)
				end,
				function(c) return c.state.noise() end,
				function(c)
					c:check(not getPlayer():isSneaking(), "setup: the player is still standing")
					c:equal(0, arcs(c), "option on, standing: no zombie has an arc")
					c.state.checkOthers("standing")
					getPlayer():setSneaking(true)
					return c.state.noise()
				end,
				function(c)
					c:check(getPlayer():isSneaking(), "setup: the player is crouched")
					c:check(cueAt(c.state.shown.arcs, c.state.calm) ~= nil, "option on, crouched: the calm zombie has an arc")
					local hunting = cueAt(c.state.shown.arcs, c.state.hunting)
					c:equal("claw", hunting and hunting.kind, "option on, crouched: the hunting one has claw marks")
					c.state.checkOthers("crouched")
					getPlayer():setSneaking(false)
					return Wait.seconds(2.5)
				end,
				function(c) return c.state.noise() end,
				function(c)
					c:equal(0, arcs(c), "standing up again removes the arcs")
					c.state.checkOthers("standing again")
				end,
			},
		},
		{
			id = "features.soundwave",
			steps = {
				watch,
				openGround,
				function(c)
					-- watch turns the option off.
					setOption("devices", true)
					c.state.radio = playingRadio(6, 0)
					return Wait.untilTrue(function() return near(c.state.shown.waves, EAST, 8) ~= nil end, 10)
				end,
				function(c)
					local emitter = c.state.radio:getDeviceData():getEmitter()
					c:check(emitter ~= nil and not emitter:isEmpty(), "setup: the radio is playing")
					return Wait.seconds(0.5)
				end,
				function(c)
					c:check(near(c.state.shown.waves, EAST, 8) ~= nil, "a playing radio gives a soundwave towards it")
					c:equal(0, arcs(c), "and no arc")
					c:equal(0, icons(c), "and no icon")
					return Kit.screenshot("soundwave")
				end,
				function()
					setOption("devices", false)
					return Wait.seconds(3)
				end,
				function(c) c:equal(0, #c.state.shown.waves, "turning the option off removes it") end,
			},
		},
		{
			id = "features.hidden-interface",
			steps = {
				watch,
				openGround,
				function()
					Kit.sound(10, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(1, icons(c), "setup: an icon is showing before the interface is hidden")
					hideInterface()
					Kit.sound(-10, -10, LOUD)
					-- Past the 2.5 seconds an icon holds, for both noises.
					return Wait.seconds(2.6)
				end,
				function()
					Kit.sound(0, 10, LOUD)
					return Wait.seconds(0.3)
				end,
				function(c)
					showInterface(c)
					return Wait.seconds(1)
				end,
				function(c)
					local first, old = nil, 0
					for _, frame in ipairs(c.state.frames) do
						if #frame.icons > 0 then first = first or frame end
						if near(frame.icons, EAST, 5) or near(frame.icons, NORTHWEST, 5) then old = old + 1 end
					end
					c:equal(0, old, "no frame shows a noise that ended while the interface was hidden")
					local current = first and near(first.icons, SOUTH, 5)
					if not c:check(current ~= nil, "a noise still going shows when the interface returns") then return end
					c:evidence("firstAlpha", current.alpha)
					c:check(current.alpha > 0.7, "it is solid in the first frame it is drawn")
				end,
			},
		},
		{
			id = "features.hidden-interface-radio",
			steps = {
				watch,
				openGround,
				function(c)
					setOption("devices", true)
					c.state.radio = playingRadio(6, 0)
					return Wait.untilTrue(function() return near(c.state.shown.waves, EAST, 8) ~= nil end, 10)
				end,
				function() return Wait.seconds(0.5) end,
				function(c)
					local wave = near(c.state.shown.waves, EAST, 8)
					if not c:check(wave ~= nil, "setup: the radio has a soundwave") then return end
					c.state.steady = wave.alpha
					hideInterface()
					return Wait.seconds(3)
				end,
				function(c)
					showInterface(c)
					return Wait.seconds(0.5)
				end,
				function(c)
					local first = nil
					for _, frame in ipairs(c.state.frames) do
						if #frame.waves > 0 then first = first or frame end
					end
					local wave = first and near(first.waves, EAST, 8)
					if not c:check(wave ~= nil, "the radio still has a soundwave when the interface returns") then return end
					c:near(c.state.steady or 0, wave.alpha, 0.05, "at full strength from the first frame it is drawn")
				end,
			},
		},
		{
			id = "features.breach-takes-priority",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.window = build("window", -20, 20)
					return Wait.seconds(0.5)
				end,
				-- The breach is the farthest sound, so only its urgency can save it.
				function(c)
					Kit.sound(8, 0, LOUD)
					Kit.sound(0, 11, LOUD)
					Kit.sound(-10, -10, LOUD)
					c.state.window:smashWindow(false, false)
					return Wait.seconds(1.2)
				end,
				function(c)
					c:equal("glass,loud,loud", iconNames(c), "a breach takes the place of a loud noise")
					c:check(near(c.state.shown.icons, NORTHWEST, 5) == nil, "the farthest noise is left out")
					return untilBlank(c)
				end,
				-- A window can't break twice, so another one stands in for the other order.
				function(c)
					c.state.second = build("window", -18, 18)
					return Wait.seconds(0.5)
				end,
				function(c)
					c.state.second:smashWindow(false, false)
					Kit.sound(8, 0, LOUD)
					Kit.sound(0, 11, LOUD)
					Kit.sound(-10, -10, LOUD)
					return Wait.seconds(1.2)
				end,
				function(c)
					c:equal("glass,loud,loud", iconNames(c), "closer noises don't push out a breach already showing")
				end,
			},
		},
	},
}

------------------------------------------------------------------ sounds without a source

--- Imitates a sound the way a multiplayer client gets it, without a source, on a tile offset.
local function report(dx, dy, radius, volume)
	local player = getPlayer()
	addSound(nil, math.floor(player:getX()) + dx, math.floor(player:getY()) + dy, math.floor(player:getZ()),
		radius, volume)
end

--- A sourceless sound on the tile at a vehicle's centre, where a vehicle's own sounds come from.
local function reportAt(car, radius, volume)
	addSound(nil, math.floor(car:getX()), math.floor(car:getY()), math.floor(car:getZ()), radius, volume)
end

local function parkedCar(kind)
	local car = searchAround(8, 20, function(square)
		if not square:isOutside() or not square:isFree(false) then return nil end
		return addVehicleDebug(kind or "Base.CarNormal", IsoDirections.E, nil, square)
	end)
	assert(car, "no room for a car nearby")
	Kit.onCleanup(function() car:permanentlyRemove() end)
	return car
end

local function jukebox(dx, dy)
	local square = squareAt(dx, dy)
	return addObject(square, IsoJukebox.new(getCell(), square, getSprite("recreational_01_0")))
end

--- Waits a step and then checks which icons are showing.
local function expectIcons(expected, text)
	return function(c) c:equal(expected, iconNames(c), text) end
end

ZomboidDevTests.batch {
	id = "sourceless",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{
			-- Gunfights are imitated far enough out that their tiles aren't loaded, like real ones.
			id = "sourceless.gunfights-stay-guns",
			steps = {
				watch,
				function()
					report(300, 0, 600, 600)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("gun", iconNames(c), "a single report is a gun")
					-- The nearer one second, so it takes over the cue the farther one is using.
					report(280, 0, 600, 600)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("gun", iconNames(c), "two gunfights in one direction are not an alarm")
					-- Long enough for the first tile to be forgotten.
					return Wait.seconds(2)
				end,
				function()
					report(300, 0, 600, 600)
					return Wait.seconds(0.6)
				end,
				expectIcons("gun", "the same tile again after a while is a gun"),
			},
		},
		{
			id = "sourceless.house-alarm",
			steps = {
				watch,
				function()
					report(0, 300, 600, 600)
					return Wait.ticks(2)
				end,
				function(c)
					report(0, 300, 600, 600)
					return Wait.seconds(0.3)
				end,
				function(c)
					c:equal("alarm", iconNames(c), "a repeat from the same tile turns the gun into an alarm")
					report(300, 0, 600, 600)
					report(0, 300, 600, 600)
					return Wait.seconds(0.6)
				end,
				expectIcons("alarm,gun", "a gunfight elsewhere doesn't interrupt it"),
			},
		},
		{
			id = "sourceless.vehicles",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.car = parkedCar()
					return Wait.seconds(1)
				end,
				function(c)
					reportAt(c.state.car, 150, 150)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("vehicle", iconNames(c), "a horn or car alarm on a car's tile is a vehicle")
					return untilBlank(c)
				end,
				function(c)
					reportAt(c.state.car, 100, 60)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("vehicle", iconNames(c), "so is a siren")
					return untilBlank(c)
				end,
				function()
					report(8, -8, 150, 150)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("loud", iconNames(c), "with no vehicle on a loaded tile it is only a loud noise")
					return untilBlank(c)
				end,
				function(c)
					c:check(squareAt(-120, 0) == nil, "setup: the far tile isn't loaded")
					report(-120, 0, 150, 150)
					return Wait.seconds(0.6)
				end,
				expectIcons("vehicle", "on a tile that isn't loaded, radius and volume decide"),
			},
		},
		{
			id = "sourceless.own-vehicle",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.car = parkedCar()
					return Wait.seconds(1)
				end,
				-- Three tiles from the car's centre, as for one that has moved on since it made the sound.
				function(c)
					report(math.floor(c.state.car:getX()) - math.floor(getPlayer():getX()) - 3,
						math.floor(c.state.car:getY()) - math.floor(getPlayer():getY()), 100, 60)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(1, icons(c), "setup: it is heard while the player is on foot")
					return untilBlank(c)
				end,
				function(c)
					getIn(c.state.car)
					return Wait.seconds(0.5)
				end,
				function(c)
					local car = c.state.car
					c:check(getPlayer():getVehicle() == car, "setup: the player is in the car")
					local x, y, z = math.floor(car:getX()) - 3, math.floor(car:getY()), math.floor(car:getZ())
					addSound(nil, x, y, z, 100, 60)
					addSound(nil, x, y, z, 150, 150)
					car:onAlarmStart()
					car:onAlarmStop()
					return Wait.seconds(0.6)
				end,
				function(c) c:check(isBlank(c), "the player's own vehicle gets no icon") end,
			},
		},
		{
			id = "sourceless.real-car-alarm",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.car = parkedCar()
					return Wait.seconds(1)
				end,
				function(c)
					hearReal(c, function(radius) return radius == 150 end)
					-- Only the alarm's first report, whose source is the alarm and not the car.
					c.state.car:onAlarmStart()
					return Wait.seconds(0.6)
				end,
				function(c)
					c.state.car:onAlarmStop()
					checkRealIcon(c, "vehicle")
				end,
			},
		},
		{
			id = "sourceless.jukebox",
			steps = {
				watch,
				openGround,
				function()
					jukebox(6, 0)
					report(6, 0, 70, 70)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(isBlank(c), "a jukebox shows nothing with the machine option off")
					setOption("machines", true)
					report(6, 0, 70, 70)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("machine", iconNames(c), "it gets a machine icon once the option is on")
					return untilBlank(c)
				end,
				function()
					report(0, 8, 70, 70)
					return Wait.seconds(0.6)
				end,
				expectIcons("loud", "with no jukebox on a loaded tile it is only a loud noise"),
			},
		},
		{
			-- NPC mods can fire guns that carry exactly as far as a horn or a jukebox.
			id = "sourceless.npc-gunshot",
			steps = {
				watch,
				function(c)
					c.state.body = stillZombie(25, -25)
					c.state.body:setVariable("SurvivorNPC", true)
					return Wait.seconds(1)
				end,
				function(c)
					c:check(not c.state.body:isOnScreen(), "setup: the NPC is off screen")
					soundAt(c.state.body, 70, nil)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("gun", iconNames(c), "a 70 shot from an NPC gets a gun icon")
					return untilBlank(c)
				end,
				function(c)
					soundAt(c.state.body, 150, nil)
					return Wait.seconds(0.6)
				end,
				expectIcons("gun", "and so does a 150 one"),
			},
		},
	},
}

------------------------------------------------------------------ whose doing a break is

--- Counts the noises of something giving way, so that a case showing nothing knows something broke.
local function countBreaks(c)
	c.state.breaks = 0
	Kit.listen("OnWorldSound", function(x, y, z, radius, volume, source)
		if source == nil and radius == 10 and volume == 20 then c.state.breaks = c.state.breaks + 1 end
	end)
end

--- The player's own hit, with an axe. Health 1 breaks what it lands on.
local function hit(object, health)
	object:setHealth(health)
	object:WeaponHit(getPlayer(), instanceItem("Base.Axe"))
end

--- The player fires a pistol this way. A real shot can't be made from Lua.
local function fire(dx, dy)
	getPlayer():setForwardDirection(dx, dy)
	triggerEvent("OnWeaponSwingHitPoint", getPlayer(), instanceItem("Base.Pistol"))
end

local function smash(window) window:smashWindow(false, false) end

--- Another player for a sound to come from. Single-player has none, so this makes one.
local function otherPlayer(dx, dy)
	local square = squareAt(dx, dy)
	local other = IsoPlayer.new(getCell(), SurvivorFactory.CreateSurvivor(), square:getX(), square:getY(), square:getZ())
	Kit.onCleanup(function()
		other:removeFromWorld()
		other:removeFromSquare()
	end)
	return other
end

--- Checks that nothing shows although this many things gave way.
local function expectQuiet(breaks, text)
	return function(c)
		c:equal(breaks, c.state.breaks, "setup: the game reported the break")
		c:check(isBlank(c), text)
		c.state.breaks = 0
	end
end

--- Checks for one glass icon, pointing at the window. The player can drift over a tile's edge, so
--- tiles come from what was built rather than from offsets taken again.
local function expectGlass(c, window, text)
	local square = window:getSquare()
	c:equal("glass", iconNames(c), text)
	c:check(near(c.state.shown.icons, angleTo(square:getX() + 0.5, square:getY() + 0.5), 5) ~= nil,
		text .. ", and points at it")
end

--- A sourceless noise, or the given character's, on the tile something was built on.
local function noiseOn(object, radius, volume, source)
	local square = object:getSquare()
	addSound(source, square:getX(), square:getY(), square:getZ(), radius, volume)
end

ZomboidDevTests.batch {
	id = "breaches",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{
			id = "breaches.own-hit",
			steps = {
				watch,
				openGround,
				function(c)
					countBreaks(c)
					c.state.window, c.state.door = build("window", 10, 0), build("door", 0, 10)
					return Wait.seconds(0.5)
				end,
				function(c)
					hit(c.state.window, 1)
					return Wait.seconds(0.6)
				end,
				expectQuiet(1, "a window the player's hit breaks from a distance shows nothing"),
				function(c)
					hit(c.state.door, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(c.state.door:getObjectIndex() == -1 or c.state.door:isDestroyed(), "setup: the door broke")
					c:check(isBlank(c), "nor does a door")
				end,
			},
		},
		{
			id = "breaches.elsewhere",
			steps = {
				watch,
				openGround,
				function(c)
					countBreaks(c)
					-- A weapon smashes any window it hits, so only a door can take a hit and stand.
					c.state.mine, c.state.other = build("door", 0, 8), build("window", 8, 0)
					return Wait.seconds(0.5)
				end,
				function(c)
					hit(c.state.mine, 100000)
					smash(c.state.other)
					return Wait.seconds(0.6)
				end,
				function(c)
					expectGlass(c, c.state.other, "a break elsewhere shows while the player hits something else")
					return untilBlank(c)
				end,
				-- Long after the hit, something else breaks on the same tile. A door broken by a zombie or
				-- another player reports this.
				function(c)
					noiseOn(c.state.mine, 10, 20)
					return Wait.seconds(0.6)
				end,
				expectIcons("door", "something hit a while ago shows when it gives way"),
			},
		},
		{
			id = "breaches.zombie",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.banged, c.state.shared = build("window", 8, 0), build("window", 0, 8)
					c.state.close = build("window", 1, 0)
					c.state.first, c.state.second = stillZombie(9, 0), stillZombie(1, 8)
					c.state.third = stillZombie(2, 0)
					return Wait.seconds(0.5)
				end,
				function(c)
					c.state.first:setThumpTarget(c.state.banged)
					c.state.banged:setHealth(0)
					c.state.banged:Thump(c.state.first, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(c.state.banged:isDestroyed(), "setup: the zombie broke the window")
					expectGlass(c, c.state.banged, "a window a zombie breaks shows")
					c.state.first:setThumpTarget(nil)
					return untilBlank(c, function() return icons(c) == 0 end)
				end,
				function(c)
					c.state.second:setThumpTarget(c.state.shared)
					hit(c.state.shared, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					expectGlass(c, c.state.shared, "a window a zombie was banging on shows even when the player's hit breaks it")
					c.state.second:setThumpTarget(nil)
					return Wait.seconds(5.5)
				end,
				function(c)
					c.state.third:setThumpTarget(c.state.close)
					c.state.close:setHealth(0)
					c.state.close:Thump(c.state.third, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("glass", iconNames(c), "a zombie breaking in right beside the player shows")
					c.state.third:setThumpTarget(nil)
				end,
			},
		},
		{
			id = "breaches.shot",
			steps = {
				watch,
				openGround,
				function(c)
					countBreaks(c)
					c.state.inAim, c.state.aside = build("window", 6, 0), build("window", 8, 0)
					c.state.late = build("window", 10, 0)
					c.state.door = build("door", 0, -6)
					return Wait.seconds(0.5)
				end,
				function(c)
					fire(1, 0)
					smash(c.state.inAim)
					return Wait.seconds(0.6)
				end,
				expectQuiet(1, "a window that breaks in the line of a shot shows nothing"),
				function(c)
					fire(0, 1)
					smash(c.state.aside)
					return Wait.seconds(0.6)
				end,
				function(c)
					expectGlass(c, c.state.aside, "one that breaks away from the aim shows")
					return Wait.seconds(5.5)
				end,
				function()
					fire(1, 0)
					return Wait.seconds(0.7)
				end,
				function(c)
					smash(c.state.late)
					return Wait.seconds(0.6)
				end,
				function(c)
					expectGlass(c, c.state.late, "one that breaks well after the shot shows")
					return Wait.seconds(5.5)
				end,
				function(c)
					fire(0, -1)
					noiseOn(c.state.door, 10, 20)
					return Wait.seconds(0.6)
				end,
				expectIcons("door", "a door in the line of a shot still shows"),
			},
		},
		{
			-- A multiplayer client gets the noises alone, and can hear of its hit after the break.
			id = "breaches.client-order",
			steps = {
				watch,
				openGround,
				function(c)
					countBreaks(c)
					c.state.mine, c.state.banged = build("window", 8, 0), build("window", 0, 8)
					c.state.elsewhere = build("window", 14, 0)
					c.state.zombie = stillZombie(1, 8)
					return Wait.seconds(0.5)
				end,
				function(c)
					noiseOn(c.state.mine, 10, 20)
					noiseOn(c.state.mine, 20, 20, getPlayer())
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal(1, c.state.breaks, "setup: the game reported the break")
					-- The zombie has an arc of its own by now or soon.
					c:equal("", iconNames(c), "a break followed by the player's hit on its tile shows nothing")
				end,
				function(c)
					c.state.zombie:setThumpTarget(c.state.banged)
					noiseOn(c.state.banged, 10, 20)
					noiseOn(c.state.banged, 20, 20, getPlayer())
					return Wait.seconds(0.6)
				end,
				function(c)
					expectGlass(c, c.state.banged, "unless a zombie was banging there")
					c.state.zombie:setThumpTarget(nil)
					return untilBlank(c, function() return icons(c) == 0 end)
				end,
				-- Someone else breaks a window, then the player one in front of it.
				function(c)
					noiseOn(c.state.elsewhere, 10, 20)
					return Wait.seconds(0.6)
				end,
				function(c)
					noiseOn(c.state.mine, 10, 20)
					noiseOn(c.state.mine, 20, 20, getPlayer())
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("glass", iconNames(c), "a break already showing stays when the player's own shares its icon")
				end,
			},
		},
		{
			-- A door or built object sounds the player's hit and, only if it gives way, the same again.
			id = "breaches.own-finishes-banged",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.stands, c.state.door = build("door", -8, 0), build("door", 8, 0)
					c.state.shelves, c.state.alone = build("shelves", 0, 8), build("shelves", 0, -8)
					thumpingZombie(-9, 0, c.state.stands)
					thumpingZombie(9, 0, c.state.door)
					thumpingZombie(0, 9, c.state.shelves)
					return Wait.seconds(0.5)
				end,
				function(c)
					hit(c.state.stands, 100000)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("", iconNames(c), "a hit that a banged door stands up to is no breach")
					hit(c.state.door, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					local square = c.state.door:getSquare() or squareAt(8, 0)
					c:equal("door", iconNames(c), "a banged door the player finishes off is a breach, shown once")
					c:check(near(c.state.shown.icons, angleTo(square:getX() + 0.5, square:getY() + 0.5), 8) ~= nil,
						"and the icon points at it")
					return Wait.seconds(5.5)
				end,
				function(c)
					hit(c.state.shelves, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(c.state.shelves:getObjectIndex() == -1, "setup: the shelves broke")
					c:equal("loud", iconNames(c), "so is a banged built object")
					return Wait.seconds(5.5)
				end,
				function(c)
					hit(c.state.alone, 1)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(c.state.alone:getObjectIndex() == -1, "setup: the other shelves broke")
					c:equal("", iconNames(c), "with no zombie banging, the player's own break shows nothing")
				end,
			},
		},
		{
			-- A multiplayer client can hear of its hit after the break, when the break has taken over the
			-- icon of another noise.
			id = "breaches.own-takes-over-noise",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.window = build("window", 8, 0)
					return Wait.seconds(0.5)
				end,
				function()
					Kit.sound(10, 0, LOUD)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("loud", iconNames(c), "setup: a noise shows past the window")
					noiseOn(c.state.window, 10, 20)
					noiseOn(c.state.window, 20, 20, getPlayer())
					-- The icon was already showing, so it takes its 0.7 seconds to fade out.
					return Wait.seconds(1.2)
				end,
				function(c)
					c:check(not string.find(iconNames(c), "glass", 1, true), "the player's own break is taken back")
				end,
			},
		},
		{
			-- A pistol reaches 15 tiles.
			id = "breaches.beyond-range",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.window = build("window", 22, 0)
					return Wait.seconds(0.5)
				end,
				function(c)
					fire(1, 0)
					smash(c.state.window)
					return Wait.seconds(0.6)
				end,
				function(c) expectGlass(c, c.state.window, "a window farther than the shot reaches shows") end,
			},
		},
		{
			-- In multiplayer, a door another player hits sounds once, and twice when it gives way.
			id = "breaches.other-player",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.me = getPlayer()
					c.state.door, c.state.gone = build("door", 8, 0), build("door", 0, 8)
					c.state.other = otherPlayer(9, 0)
					c:check(getPlayer() == c.state.me and c.state.other ~= c.state.me, "setup: there is a second player")
					return Wait.seconds(0.5)
				end,
				function(c)
					noiseOn(c.state.door, 20, 20, c.state.other)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(isBlank(c), "one hit noise from another player is no breach")
					noiseOn(c.state.door, 20, 20, c.state.other)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:check(isBlank(c), "nor are two a swing apart")
					noiseOn(c.state.door, 20, 20, c.state.other)
					return Wait.ticks(2)
				end,
				function(c)
					noiseOn(c.state.door, 20, 20, c.state.other)
					return Wait.seconds(0.6)
				end,
				function(c)
					local square = c.state.door:getSquare()
					c:equal("door", iconNames(c), "two at once are a broken door")
					c:check(near(c.state.shown.icons, angleTo(square:getX() + 0.5, square:getY() + 0.5), 5) ~= nil,
						"and the icon points at it")
					return untilBlank(c)
				end,
				-- The door can be gone by the second noise.
				function(c)
					local square = c.state.gone:getSquare()
					noiseOn(c.state.gone, 20, 20, c.state.other)
					square:transmitRemoveItemFromSquare(c.state.gone)
					addSound(c.state.other, square:getX(), square:getY(), square:getZ(), 20, 20)
					return Wait.seconds(0.6)
				end,
				function(c)
					c:equal("door", iconNames(c), "it is still a door when it has already gone")
					return untilBlank(c)
				end,
				function(c)
					setOption("danger", false)
					noiseOn(c.state.door, 20, 20, c.state.other)
					noiseOn(c.state.door, 20, 20, c.state.other)
					return Wait.seconds(0.6)
				end,
				function(c) c:check(isBlank(c), "the danger option turns it off") end,
			},
		},
		{
			id = "breaches.car-window",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.car = parkedCar()
					return Wait.seconds(1)
				end,
				function(c)
					hearReal(c, function(radius, source) return source == nil and radius == 10 end)
					c.state.car:setAlarmed(false)
					c.state.car:getPartById("WindowFrontLeft"):getWindow():hit(getPlayer())
					return Wait.seconds(0.6)
				end,
				function(c) checkRealIcon(c, "glass") end,
			},
		},
	},
}

------------------------------------------------------------------ sources the mod finds by itself

--- The angle to something beside the player, after checking it is closer than the 1.5 tiles at which
--- a noise with nobody behind it counts as the player's own.
local function angleBeside(c, object)
	local x, y = object:getSquare():getX() + 0.5, object:getSquare():getY() + 0.5
	local dx, dy = x - getPlayer():getX(), y - getPlayer():getY()
	c:check(math.sqrt(dx * dx + dy * dy) < 1.5, "setup: it is within 1.5 tiles")
	return angleTo(x, y)
end

ZomboidDevTests.batch {
	id = "nearby",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{
			id = "nearby.radio",
			steps = {
				watch,
				openGround,
				function(c)
					setOption("devices", true)
					c.state.radio = playingRadio(-1, 0)
					return Wait.untilTrue(function() return #c.state.shown.waves > 0 end, 10)
				end,
				function() return Wait.seconds(0.5) end,
				function(c)
					local angle = angleBeside(c, c.state.radio)
					c:check(near(c.state.shown.waves, angle, 8) ~= nil,
						"a radio playing beside the player has a soundwave towards it")
				end,
			},
		},
		{
			id = "nearby.generator",
			steps = {
				watch,
				openGround,
				function(c)
					-- The generator places itself on its tile.
					local square = squareAt(-1, 0)
					local generator = IsoGenerator.new(instanceItem("Base.Generator"), getCell(), square)
					Kit.onCleanup(function()
						generator:setActivated(false)
						square:transmitRemoveItemFromSquare(generator)
					end)
					generator:setCondition(100)
					generator:setFuel(10)
					generator:setConnected(true)
					generator:setActivated(true)
					c.state.generator = generator
					return Wait.seconds(1.5)
				end,
				function(c)
					c:check(c.state.generator:isActivated(), "setup: the generator is running")
					c:check(isBlank(c), "it shows nothing with the machine option off")
					setOption("machines", true)
					return Wait.seconds(2)
				end,
				function(c)
					local angle = angleBeside(c, c.state.generator)
					c:equal("machine", iconNames(c), "a generator running beside the player gets a machine icon")
					c:check(near(c.state.shown.icons, angle, 8) ~= nil, "it points at the generator")
				end,
			},
		},
		{
			id = "nearby.ringing-watch",
			steps = {
				watch,
				openGround,
				function(c)
					local zombie = stillZombie(6, 0)
					local item = zombie:getInventory():AddItem("Base.WristWatch_Left_DigitalBlack")
					getCell():addToProcessItems(item)
					Kit.onCleanup(function()
						item:stopRinging()
						getCell():addToProcessItemsRemove(item)
					end)
					item:setHour(getGameTime():getHour())
					item:setMinute(getGameTime():getMinutes())
					item:setAlarmSet(true)
					c.state.zombie, c.state.item = zombie, item
					return Wait.untilTrue(function() return item:isRinging() end, 5)
				end,
				function() return Wait.seconds(2) end,
				function(c)
					c:check(c.state.item:isRinging(), "setup: the watch is ringing")
					local arc = cueAt(c.state.shown.arcs, c.state.zombie)
					c:equal("ring", arc and arc.mark, "a zombie carrying a ringing watch has a watch beside its arc")
				end,
			},
		},
	},
}

------------------------------------------------------------------ cue limits

--- Moves a zombie to exactly this far from the player.
local function moveTo(zombie, dx, dy)
	zombie:setX(getPlayer():getX() + dx)
	zombie:setY(getPlayer():getY() + dy)
end

--- A still zombie exactly this far from the player, so distances can be compared.
local function placedZombie(dx, dy)
	local zombie = stillZombie(math.floor(dx), math.floor(dy))
	moveTo(zombie, dx, dy)
	return zombie
end

--- A direction, as tile steps, with no wall or fence for `tiles` tiles. The game has a zombie that is
--- moved across a fence climb back over it, which isn't calm.
local function clearDirection(tiles)
	for _, step in ipairs({ { 0, 1 }, { 0, -1 }, { -1, 0 } }) do
		local clear = true
		for i = 1, tiles do
			local from, to = squareAt(step[1] * (i - 1), step[2] * (i - 1)), squareAt(step[1] * i, step[2] * i)
			if from:isBlockedTo(to) or from:isHoppableTo(to) then clear = false end
		end
		if clear then return step[1], step[2] end
	end
	error("no direction without a wall or fence")
end

--- A placed zombie banging on a "window" or on "shelves" built beside it.
local function bangingZombie(kind, dx, dy)
	local zombie = thumpingZombie(dx, dy, build(kind, dx, dy))
	moveTo(zombie, dx, dy)
	zombie:faceThisObject(zombie:getThumpTarget())
	return zombie
end

--- Has every zombie in c.state.noisy groan a few times a second, in the order listed.
local function keepGroaning(c)
	local last = 0
	Kit.listen("OnTick", function()
		if getTimestampMs() - last < 250 then return end
		last = getTimestampMs()
		for _, zombie in ipairs(c.state.noisy) do groan(zombie) end
	end)
end

--- Checks that there are arcs for exactly these zombies, given as name and zombie pairs.
local function checkArcs(c, expected, others, text)
	local names = {}
	for name, zombie in pairs(expected) do
		c:check(cueAt(c.state.shown.arcs, zombie) ~= nil, text .. ": " .. name .. " has an arc")
		table.insert(names, name)
	end
	for name, zombie in pairs(others) do
		c:check(cueAt(c.state.shown.arcs, zombie) == nil, text .. ": " .. name .. " has none")
	end
	c:equal(#names, arcs(c), text .. ": no other arcs")
end

--- Checks that these zombies are still banging, since one that stops rightly ranks as calm.
local function checkBanging(c, zombies)
	for _, zombie in ipairs(zombies) do
		c:equal("thump", zombie:getActionStateName(), "setup: still banging")
	end
end

--- The second choice of the limit option would be 3. It has to be set before any noise.
local function limitToTwo() setOption("max", 1) end

ZomboidDevTests.batch {
	id = "urgency",
	-- Shamblers with sharp eyes, so one notices the player from far off and takes a while to arrive.
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1, ["ZombieLore.Speed"] = 3,
		["ZombieLore.Sight"] = 1 },
	cases = {
		{
			-- The less urgent a zombie is here, the closer it stands.
			id = "urgency.order",
			steps = {
				watch,
				openGround,
				function(c)
					limitToTwo()
					local hunting = Kit.zombie(-12, 0)
					hunting:faceThisObject(getPlayer())
					c.state.hunting = hunting
					return Wait.untilTrue(function() return hunting:getTarget() ~= nil end, 10)
				end,
				function(c)
					c.state.calm, c.state.farCalm = placedZombie(7, 0), placedZombie(0, 9.5)
					c.state.alert = bangingZombie("shelves", -7, -7)
					c.state.breaking = bangingZombie("window", -8, 8)
					return untilBanging({ c.state.alert, c.state.breaking })
				end,
				function(c)
					c:check(not c.timedOut, "setup: two zombies bang on things")
					-- The calm ones are last, so they get the final word.
					c.state.noisy = { c.state.breaking, c.state.hunting, c.state.alert, c.state.farCalm, c.state.calm }
					keepGroaning(c)
					return Wait.seconds(1.5)
				end,
				function(c)
					local s = c.state
					c:check(s.hunting:getTarget() ~= nil, "setup: the hunting zombie has a target")
					local dx, dy = s.hunting:getX() - getPlayer():getX(), s.hunting:getY() - getPlayer():getY()
					c:check(math.sqrt(dx * dx + dy * dy) > 5.5, "setup: it is still far off")
					checkArcs(c, { breaking = s.breaking, hunting = s.hunting },
						{ alert = s.alert, calm = s.calm, farCalm = s.farCalm }, "breaking in, then hunting")
					s.noisy = { s.hunting, s.alert, s.farCalm, s.calm }
					remove(s.breaking)
					return Wait.seconds(2.5)
				end,
				function(c)
					local s = c.state
					checkArcs(c, { hunting = s.hunting, alert = s.alert },
						{ calm = s.calm, farCalm = s.farCalm }, "hunting, then alert")
					s.noisy = { s.alert, s.farCalm, s.calm }
					remove(s.hunting)
					return Wait.seconds(2.5)
				end,
				function(c)
					local s = c.state
					checkArcs(c, { alert = s.alert, calm = s.calm },
						{ farCalm = s.farCalm }, "alert, then the closest calm one")
				end,
			},
		},
		{
			id = "urgency.near",
			steps = {
				watch,
				openGround,
				function(c)
					limitToTwo()
					c.state.dx, c.state.dy = clearDirection(7)
					c.state.near = placedZombie(c.state.dx * 3, c.state.dy * 3)
					c.state.first = bangingZombie("shelves", 7, 0)
					c.state.second = bangingZombie("shelves", -7, -7)
					return untilBanging({ c.state.first, c.state.second })
				end,
				function(c)
					c:check(not c.timedOut, "setup: two zombies bang on things")
					c.state.noisy = { c.state.first, c.state.second, c.state.near }
					keepGroaning(c)
					return Wait.seconds(1.5)
				end,
				function(c)
					local s = c.state
					checkArcs(c, { calmWithin4 = s.near, closestAlert = s.first }, { fartherAlert = s.second },
						"a calm zombie 3 tiles away")
					moveTo(s.near, s.dx * 4.6, s.dy * 4.6)
					return Wait.seconds(2)
				end,
				function(c)
					local s = c.state
					checkArcs(c, { calmAt4point6 = s.near, closestAlert = s.first }, { fartherAlert = s.second },
						"having stepped just past 4 tiles, it keeps its arc")
					moveTo(s.near, s.dx * 6.5, s.dy * 6.5)
					return Wait.seconds(2.5)
				end,
				function(c)
					local s = c.state
					checkBanging(c, { s.first, s.second })
					c:equal("idle", s.near:getActionStateName(), "setup: the calm zombie stands still")
					checkArcs(c, { closestAlert = s.first, fartherAlert = s.second }, { calmAt6point5 = s.near },
						"farther off, it ranks as calm")
				end,
			},
		},
		{
			-- The arc points at the calm zombie in front, and ranks by the one behind it.
			id = "urgency.shared-arc",
			steps = {
				watch,
				openGround,
				function(c)
					limitToTwo()
					c.state.front = placedZombie(8, 0)
					c.state.breaking = bangingZombie("window", 10, 0)
					-- The gap between these two is more than the lead an arc keeps, so it doesn't matter which is heard first.
					c.state.south, c.state.northwest = placedZombie(0, 5), placedZombie(-5, -5)
					return untilBanging({ c.state.breaking })
				end,
				function(c)
					c:check(not c.timedOut, "setup: the zombie behind bangs on the window")
					c.state.noisy = { c.state.south, c.state.northwest, c.state.breaking, c.state.front }
					keepGroaning(c)
					return Wait.seconds(2)
				end,
				function(c)
					local s = c.state
					checkArcs(c, { shared = s.front, closestElsewhere = s.south }, { northwest = s.northwest },
						"a break-in behind a calm zombie")
					local arc = cueAt(c.state.shown.arcs, s.front)
					c:equal("window", arc and arc.mark, "the shared arc has the window mark")
				end,
			},
		},
		{
			-- A calm zombie in front shares its arc with an alert one far behind. The arc ranks as alert,
			-- at the distance of the alert one.
			id = "urgency.shared-arc-distance",
			steps = {
				watch,
				openGround,
				function(c)
					limitToTwo()
					c.state.front = placedZombie(6, 0)
					c.state.back = bangingZombie("shelves", 13, 0)
					c.state.south = bangingZombie("shelves", 0, 8)
					c.state.northwest = bangingZombie("shelves", -7, -7)
					return untilBanging({ c.state.back, c.state.south, c.state.northwest })
				end,
				function(c)
					c:check(not c.timedOut, "setup: three zombies bang on things")
					c.state.noisy = { c.state.south, c.state.northwest, c.state.back, c.state.front }
					keepGroaning(c)
					return Wait.seconds(2)
				end,
				function(c)
					local s = c.state
					checkBanging(c, { s.back, s.south, s.northwest })
					checkArcs(c, { south = s.south, northwest = s.northwest }, { sharedEast = s.front },
						"the closer alert zombies win")
				end,
			},
		},
		{
			id = "urgency.no-turn-taking",
			steps = {
				watch,
				openGround,
				function(c)
					limitToTwo()
					c.state.east, c.state.south = placedZombie(9.5, 0), placedZombie(0, 9.5)
					c.state.noisy = { c.state.east, c.state.south }
					keepGroaning(c)
					return Wait.seconds(1)
				end,
				function(c)
					local s = c.state
					-- A little closer than the two with arcs.
					s.third = placedZombie(-6.2, -6.2)
					table.insert(s.noisy, 1, s.third)
					s.frames, s.wrong = 0, 0
					Kit.listen("OnPostUIDraw", function()
						s.frames = s.frames + 1
						if arcs(c) ~= 2 or not cueAt(c.state.shown.arcs, s.east)
								or not cueAt(c.state.shown.arcs, s.south) then
							s.wrong = s.wrong + 1
						end
					end)
					return Wait.seconds(2)
				end,
				function(c)
					local s = c.state
					c:evidence("frames", s.frames)
					c:check(s.frames > 20, "setup: frames were watched")
					c:equal(0, s.wrong, "a slightly closer zombie never takes a place")
					s.most = 0
					Kit.listen("OnPostUIDraw", function() s.most = math.max(s.most, arcs(c)) end)
					-- Now clearly closer than both.
					s.third:setX(getPlayer():getX() - 4.5)
					s.third:setY(getPlayer():getY() - 4.5)
					return Wait.seconds(2)
				end,
				function(c)
					local s = c.state
					c:check(cueAt(c.state.shown.arcs, s.third) ~= nil, "a clearly closer zombie takes a place")
					c:equal(2, arcs(c), "and there are still two arcs")
					c:evidence("mostArcsDuringSwap", s.most)
					c:check(s.most <= 3, "no more than one extra arc shows while places change hands")
				end,
			},
		},
	},
}

------------------------------------------------------------------ colours

-- The colour option's choices, by position.
local BY_DISTANCE, WHITE, COLOUR_BLIND = 1, 2, 3

--- Checks the colour a cue was drawn in. Arcs blend between colours by distance, and a zombie's exact
--- distance varies a little, so they get some slack.
local function checkColour(c, cue, expected, tolerance, text)
	if not c:check(cue ~= nil, text .. ": it is drawn") then return end
	c:evidence(text, string.format("%.3f %.3f %.3f", cue.r, cue.g, cue.b))
	c:near(expected[1], cue.r, tolerance, text .. ", red")
	c:near(expected[2], cue.g, tolerance, text .. ", green")
	c:near(expected[3], cue.b, tolerance, text .. ", blue")
end

-- A zombie 4 tiles off, one 30 tiles off, a window breaking and a playing radio, under each choice.
-- The arcs' values are worked out by hand from how far off they are.
local PALETTES = {
	{ choice = BY_DISTANCE, name = "by distance", near = { 1, 0.626, 0.361 }, far = { 0.898, 0.882, 0.845 },
		breach = { 1.00, 0.36, 0.26 }, wave = { 0.36, 0.78, 1.00 } },
	{ choice = WHITE, name = "white", near = { 1, 1, 1 }, far = { 1, 1, 1 }, breach = { 1, 1, 1 },
		wave = { 1, 1, 1 } },
	{ choice = COLOUR_BLIND, name = "colour-blind", near = { 0.962, 0.609, 0.259 }, far = { 0.435, 0.598, 0.842 },
		breach = { 1.00, 0.40, 0.00 }, wave = { 1.00, 0.94, 0.35 } },
}

local function colourSteps()
	local steps = {
		watch,
		openGround,
		function(c)
			-- watch turns the option off.
			setOption("devices", true)
			c.state.near, c.state.far = placedZombie(4, 0), placedZombie(0, 30)
			c.state.noisy = { c.state.near, c.state.far }
			keepGroaning(c)
			playingRadio(-6, 0)
			c.state.window = build("window", -20, 20)
			return Wait.seconds(0.5)
		end,
		function(c)
			c.state.window:smashWindow(false, false)
			return Wait.untilTrue(function()
				return #c.state.shown.waves > 0 and icons(c) > 0 and arcs(c) == 2
			end, 10)
		end,
	}
	for _, palette in ipairs(PALETTES) do
		table.insert(steps, function()
			setOption("colour", palette.choice)
			return Wait.seconds(0.3)
		end)
		table.insert(steps, function(c)
			local shown, name = c.state.shown, palette.name
			checkColour(c, cueAt(shown.arcs, c.state.near), palette.near, 0.03, name .. " near arc")
			checkColour(c, cueAt(shown.arcs, c.state.far), palette.far, 0.03, name .. " far arc")
			checkColour(c, shown.icons[1], palette.breach, 0.005, name .. " breach icon")
			checkColour(c, shown.waves[1], palette.wave, 0.005, name .. " soundwave")
		end)
	end
	return steps
end

ZomboidDevTests.batch {
	id = "palette",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{ id = "palette.colours", steps = colourSteps() },
	},
}

-- Screenshots to judge the palette by eye. Not in runAll: it checks no more than that the cues are there.
local function shotSteps()
	local steps = {
		watch,
		openGround,
		function(c)
			Kit.wearOutfit()
			setOption("devices", true)
			c.state.noisy = { placedZombie(2.5, 0), placedZombie(-7, -7), placedZombie(0, 28) }
			keepGroaning(c)
			playingRadio(-6, 0)
			return Wait.seconds(0.5)
		end,
	}
	local grounds = {
		{ name = "grass", windowX = -20, prepare = function() getGameTime():setTimeOfDay(12) end },
		{ name = "night", windowX = -18, prepare = function() getGameTime():setTimeOfDay(1) end },
		{ name = "snow", windowX = -16, prepare = function()
			getGameTime():setTimeOfDay(12)
			getCore():setForceSnow(true)
			Kit.onCleanup(function() getCore():setForceSnow(false) end)
		end },
	}
	for _, ground in ipairs(grounds) do
		table.insert(steps, function()
			ground.prepare()
			-- Time for the light or the snow to settle.
			return Wait.seconds(8)
		end)
		for _, shot in ipairs({ { BY_DISTANCE, "distance" }, { COLOUR_BLIND, "blind" } }) do
			table.insert(steps, function(c)
				setOption("colour", shot[1])
				-- A window can't break twice, so each shot gets its own.
				c.state.window = build("window", ground.windowX - shot[1], -ground.windowX + shot[1])
				return Wait.seconds(0.3)
			end)
			table.insert(steps, function(c)
				c.state.window:smashWindow(false, false)
				-- Past the breach's pulses, and well within the time it holds.
				return Wait.seconds(2)
			end)
			table.insert(steps, function(c)
				local name = ground.name .. "-" .. shot[2]
				c:equal(3, arcs(c), name .. ": three arcs")
				c:equal(1, #c.state.shown.waves, name .. ": a soundwave")
				if c:equal("glass", iconNames(c), name .. ": a breach") then
					local icon = c.state.shown.icons[1]
					c:evidence(name .. "-icon", string.format("%d %d", icon.x, icon.y))
				end
				return Kit.screenshot(name)
			end)
			-- Lets the last breach end before the next one.
			table.insert(steps, function() return Wait.seconds(4) end)
		end
	end
	return steps
end

ZomboidDevTests.batch {
	id = "palette-shots",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{ id = "palette-shots.grounds", limit = 120, steps = shotSteps() },
	},
}

------------------------------------------------------------------ the vehicle mark

--- Puts a character beside the driver's door of a car.
local function moveToDriverDoor(zombie, car)
	local at = car:getAreaCenter(car:getPartById("DoorFrontLeft"):getArea())
	zombie:setX(at:getX())
	zombie:setY(at:getY())
end

--- A zombie that goes for the player in the car. It has to move by itself, or the game makes it
--- forget them at once.
local function attacker(car)
	local zombie = Kit.zombie(3, 3)
	moveToDriverDoor(zombie, car)
	zombie:faceThisObject(getPlayer())
	zombie:setTarget(getPlayer())
	return zombie
end

local function isAttackingVehicle(zombie) return zombie:getActionStateName() == "attackvehicle" end

local function markOf(c, zombie)
	local arc = cueAt(c.state.shown.arcs, zombie)
	return arc and arc.mark
end

--- A police car with its siren going, which is what draws zombies to an empty one.
local function sireningCar()
	local car = parkedCar("Base.CarLightsPolice")
	car:setLightbarSirenMode(1)
	Kit.onCleanup(function() car:setLightbarSirenMode(0) end)
	return car
end

ZomboidDevTests.batch {
	id = "vehicle-mark",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{
			-- No noise is made for the zombie, so the mod has to hear it by itself.
			id = "vehicle-mark.player-inside",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.car = parkedCar()
					return Wait.seconds(1)
				end,
				function(c)
					getIn(c.state.car)
					return Wait.seconds(0.5)
				end,
				function(c)
					c:check(getPlayer():getVehicle() == c.state.car, "setup: the player is in the car")
					c.state.zombie = attacker(c.state.car)
					return Wait.untilTrue(function() return isAttackingVehicle(c.state.zombie) end, 20)
				end,
				function(c)
					c:evidence("state", c.state.zombie:getActionStateName())
					c:check(not c.timedOut, "setup: the zombie attacks the car")
					return Wait.untilTrue(function() return markOf(c, c.state.zombie) == "vehicle" end, 10)
				end,
				function(c)
					c:equal("vehicle", markOf(c, c.state.zombie), "a zombie attacking the player's car gets the mark")
					c:equal(1, arcs(c), "it has one arc")
				end,
			},
		},
		{
			-- The game turns zombies on an empty car only when its siren is on, and only when one gets very
			-- close to its middle, which a case can't arrange. This sets the target the game would set.
			id = "vehicle-mark.siren",
			steps = {
				watch,
				openGround,
				function(c)
					c.state.car = sireningCar()
					return Wait.seconds(1)
				end,
				function(c)
					local car = c.state.car
					local dx = math.floor(car:getX()) - math.floor(getPlayer():getX())
					local dy = math.floor(car:getY()) - math.floor(getPlayer():getY())
					c.state.zombie = thumpingZombie(dx, dy + 2, car)
					return untilBanging({ c.state.zombie })
				end,
				function(c)
					c:check(not c.timedOut, "setup: the zombie bangs on the car")
					return Wait.untilTrue(function() return markOf(c, c.state.zombie) == "vehicle" end, 10)
				end,
				function(c)
					c:equal("vehicle", markOf(c, c.state.zombie), "a zombie attacking a sirening car gets the mark")
					c:equal(1, arcs(c), "it has one arc")
				end,
			},
		},
		{
			-- In each direction the zombie with the weaker mark stands closer, so the arc points at it.
			id = "vehicle-mark.order",
			steps = {
				watch,
				openGround,
				function(c)
					local car = parkedCar()
					c.state.vehicleNear = thumpingZombie(4, 0, car)
					c.state.door = thumpingZombie(7, 0, build("door", 7, 0))
					c.state.burst = thumpingZombie(0, 4, build("shelves", 0, 4))
					c.state.vehicleFar = thumpingZombie(0, 7, car)
					c.state.all = { c.state.vehicleNear, c.state.door, c.state.burst, c.state.vehicleFar }
					return untilBanging(c.state.all)
				end,
				function(c)
					c:check(not c.timedOut, "setup: four zombies bang on things")
					return Wait.untilTrue(function()
						for _, zombie in ipairs(c.state.all) do
							if zombie:getEmitter():isClear() then return false end
						end
						return true
					end, 30)
				end,
				function(c)
					c:check(not c.timedOut, "setup: all four can be heard")
					return Wait.seconds(0.5)
				end,
				function(c)
					c:equal(2, arcs(c), "setup: the zombies in each direction share an arc")
					c:equal("door", markOf(c, c.state.vehicleNear), "a door comes before a car")
					c:equal("vehicle", markOf(c, c.state.burst), "a car comes before a burst")
				end,
			},
		},
	},
}

-- Screenshots to judge the vehicle mark by eye. Not in runAll: it checks no more than that the mark is
-- there. One zombie attacks the car the player sits in, and one farther off stands for a distant attack.
local function markShotSteps()
	local steps = {
		watch,
		openGround,
		function(c)
			Kit.wearOutfit()
			c.state.car = parkedCar()
			return Wait.seconds(1)
		end,
		function(c)
			getIn(c.state.car)
			return Wait.seconds(0.5)
		end,
		function(c)
			c.state.near = attacker(c.state.car)
			c.state.far = thumpingZombie(-8, -8, c.state.car)
			return Wait.untilTrue(function() return isAttackingVehicle(c.state.near) end, 20)
		end,
	}
	local grounds = {
		{ name = "snow", prepare = function()
			getGameTime():setTimeOfDay(12)
			getCore():setForceSnow(true)
			Kit.onCleanup(function() getCore():setForceSnow(false) end)
		end },
		{ name = "night", prepare = function()
			getCore():setForceSnow(false)
			getGameTime():setTimeOfDay(1)
		end },
	}
	for _, ground in ipairs(grounds) do
		table.insert(steps, function()
			ground.prepare()
			-- Time for the light or the snow to settle.
			return Wait.seconds(8)
		end)
		table.insert(steps, function(c)
			return Wait.untilTrue(function()
				return markOf(c, c.state.near) == "vehicle" and markOf(c, c.state.far) == "vehicle"
			end, 15)
		end)
		table.insert(steps, function(c)
			c:check(not c.timedOut, ground.name .. ": both arcs have the car")
			return Kit.screenshot("vehicle-mark-" .. ground.name)
		end)
	end
	return steps
end

ZomboidDevTests.batch {
	id = "vehicle-mark-shots",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1 },
	cases = {
		{ id = "vehicle-mark-shots.grounds", limit = 90, steps = markShotSteps() },
	},
}

------------------------------------------------------------------ Workshop page captures

local ZOMBIES_OFF = 3 -- choice of the zombie sounds option

--- The closest doors and windows in the house's outer walls that are at least `from` tiles away, each with
--- the tile offset of the ground outside it.
local function outerOpenings(from)
	local found, player = {}, getPlayer()
	local x, y = math.floor(player:getX()), math.floor(player:getY())
	for dx = -14, 14 do
		for dy = -14, 14 do
			local square = squareAt(dx, dy)
			local object = square and (square:getIsoDoor() or square:getWindow())
			if object then
				-- It stands on the north or west edge of its square.
				local ox, oy = dx - (object:getNorth() and 0 or 1), dy - (object:getNorth() and 1 or 0)
				local other = squareAt(ox, oy)
				if other and square:isOutside() ~= other:isOutside() then
					if square:isOutside() then ox, oy = dx, dy end
					local away = math.sqrt(ox * ox + oy * oy)
					if away >= from then table.insert(found, { object = object, dx = ox, dy = oy, away = away }) end
				end
			end
		end
	end
	table.sort(found, function(a, b) return a.away < b.away end)
	return found
end

local function dress()
	Kit.wearOutfit()
	-- As close as the game's zoom goes. Farther, stronger cues then clear the character and show up when
	-- the capture is scaled down.
	for _ = 1, 8 do getCore():doZoomScroll(0, -1) end
	setOption("size", 4)
	setOption("strength", 3)
	getClimateManager():stopWeatherAndThunder()
	-- Clear weather. Fog and clouds are random, and wash the picture out.
	for _, id in ipairs({ ClimateManager.FLOAT_FOG_INTENSITY, ClimateManager.FLOAT_CLOUD_INTENSITY,
		ClimateManager.FLOAT_DESATURATION }) do
		local float = getClimateManager():getClimateFloat(id)
		float:setAdminValue(0)
		float:setEnableAdmin(true)
		Kit.onCleanup(function() float:setEnableAdmin(false) end)
	end
end

--- Two captures of the same moment, with the cues and without them.
local function pairSteps(name, prepare, expected)
	return {
		watch,
		function(c)
			dress()
			getGameTime():setTimeOfDay(12)
			return prepare(c)
		end,
		function(c)
			c:check(not c.timedOut, "setup: the zombies are ready")
			keepGroaning(c)
			return Wait.seconds(2)
		end,
		function(c)
			if c.state.window then c.state.window:smashWindow(false, false) end
			-- Past a breach's pulses, and well within the time it holds.
			return Wait.seconds(3)
		end,
		function(c)
			c:check(arcs(c) >= expected, name .. ": at least " .. expected .. " arcs, got " .. arcs(c))
			return Kit.screenshot(name .. "-with")
		end,
		function()
			setOption("zombieVoices", ZOMBIES_OFF)
			setOption("devices", false)
			setOption("danger", false)
			-- An icon already showing stays for its time.
			return Wait.seconds(6)
		end,
		function(c)
			c:check(isBlank(c), name .. ": no cues with the options off")
			return Kit.screenshot(name .. "-without")
		end,
	}
end

local function prepareHouse(c)
	local openings = outerOpenings(3)
	assert(#openings >= 2, "the house has too few doors and windows")
	c.state.noisy = {}
	-- Openings in different directions, so each gets its own arc.
	for _, at in ipairs(openings) do
		local clear = #c.state.noisy < 3
		for _, zombie in ipairs(c.state.noisy) do
			if gap(angleTo(zombie:getX(), zombie:getY()), angleTo(getPlayer():getX() + at.dx, getPlayer():getY() + at.dy)) < 50 then
				clear = false
			end
		end
		if clear then
			at.object:setHealth(100000)
			table.insert(c.state.noisy, thumpingZombie(at.dx, at.dy, at.object))
		end
	end
	return untilBanging(c.state.noisy)
end

local function prepareYard(c)
	setOption("devices", true)
	c.state.window = build("window", -16, 16)
	local hunting = Kit.zombie(-11, 0)
	hunting:faceThisObject(getPlayer())
	hunting:setUseless(false)
	c.state.noisy = { hunting, placedZombie(6, 6), placedZombie(5, -5) }
	playingRadio(0, 7)
	return Wait.untilTrue(function() return hunting:getTarget() ~= nil end, 10)
end

--- Opens the game's options at the Mods page, the way the pause menu does.
local function openModOptions()
	ToggleEscapeMenu(getCore():getKey(KeybindId.MAIN_MENU))
	local screen = MainScreen.instance
	screen.bottomPanel:setVisible(false)
	screen.mainOptions:toUI()
	screen.mainOptions:setVisible(true)
	-- Hides the world behind the window.
	local background = screen.mainOptions.backgroundColor
	screen.mainOptions.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 1 }
	screen.mainOptions.tabs:activateView(getText("UI_mainscreen_mods"))
	Kit.onCleanup(function()
		screen.mainOptions.backgroundColor = background
		screen.mainOptions:setVisible(false)
		screen.bottomPanel:setVisible(true)
		ToggleEscapeMenu(getCore():getKey(KeybindId.MAIN_MENU))
	end)
end

local yard = pairSteps("page-yard", prepareYard, 3)
table.insert(yard, 2, openGround)
table.insert(yard, 3, function()
	getCore():setForceSnow(true)
	Kit.onCleanup(function() getCore():setForceSnow(false) end)
	return Wait.seconds(8)
end)

-- Captures for the Workshop page, used by tools/make-workshop-images.py. Not in runAll.
ZomboidDevTests.batch {
	id = "page-shots",
	-- Shamblers, so the hunting one is still on its way when the captures are taken.
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1, ["ZombieLore.Speed"] = 3 },
	cases = {
		{ id = "page-shots.house", steps = pairSteps("page-house", prepareHouse, 2) },
		{ id = "page-shots.yard", steps = yard },
		{
			id = "page-shots.settings",
			steps = {
				function()
					openModOptions()
					return Wait.seconds(2)
				end,
				function(c)
					local options = MainScreen.instance.mainOptions
					c:check(options:isVisible(), "the options are open")
					c:evidence("window", string.format("%d %d %d %d", options:getAbsoluteX(), options:getAbsoluteY(),
						options:getWidth(), options:getHeight()))
					return Kit.screenshot("page-settings")
				end,
			},
		},
	},
}

------------------------------------------------------------------ Workshop clips

local FRAME_MS = 100
local MAX_STEP_MS = 100 -- as in Tracking.lua

--- The middle of a road in Muldraugh, with nothing in the way of the cues.
local function onRoad() return Kit.teleport(10676, 9363, 0) end

--- Saves a picture every FRAME_MS and prints where each cue is on it, so that
--- tools/make-workshop-clips.py can add labels. `events` are { seconds, function } pairs in order. `isOver` can end the clip early.
local function film(c, name, length, events, isOver)
	-- Saving a picture takes longer than a tick, and the mod's clock moves on by MAX_STEP_MS at most each
	-- tick. Going by the same clock makes the clip play at the speed a player sees.
	c.state.filmed = {}
	local elapsed, last, frame, nextEvent = 0, getTimestampMs(), 0, 1
	Kit.listen("OnTick", function()
		local now = getTimestampMs()
		elapsed = elapsed + math.min(now - last, MAX_STEP_MS)
		last = now
	end)
	return Wait.untilTrue(function()
		while events[nextEvent] and elapsed >= events[nextEvent][1] * 1000 do
			events[nextEvent][2]()
			nextEvent = nextEvent + 1
		end
		if elapsed >= frame * FRAME_MS then
			local line = { string.format("[film] %s %03d %d %dx%d", name, frame, elapsed,
				getCore():getScreenWidth(), getCore():getScreenHeight()) }
			for _, list in ipairs({ c.state.shown.arcs, c.state.shown.waves, c.state.shown.icons }) do
				for _, cue in ipairs(list) do
					local kind = cue.icon or cue.mark and "mark_" .. cue.mark or cue.kind
					c.state.filmed[kind] = true
					table.insert(line, string.format("%s,%.0f,%.0f,%.2f", kind, cue.x, cue.y, cue.alpha))
				end
			end
			print(table.concat(line, " "))
			getCore():TakeFullScreenshot(string.format("%s-%03d.png", name, frame))
			frame = frame + 1
		end
		return elapsed >= length * 1000 or isOver ~= nil and isOver()
	end, length * 8 + 10)
end

--- Zombies that come and go. Each is added when it starts and removed when it stops.
local function actors(c)
	c.state.noisy = {}
	keepGroaning(c)
	local cast = {}
	return {
		add = function(key, make)
			return function()
				cast[key] = make()
				table.insert(c.state.noisy, cast[key])
			end
		end,
		stop = function(key)
			return function()
				for i, zombie in ipairs(c.state.noisy) do
					if zombie == cast[key] then table.remove(c.state.noisy, i) break end
				end
				cast[key]:setThumpTarget(nil)
				cast[key]:setTarget(nil)
				remove(cast[key])
			end
		end,
	}
end

--- A zombie that notices the player by itself and comes closer.
local function chaser()
	local zombie = Kit.zombie(8, -8)
	zombie:faceThisObject(getPlayer())
	-- It doesn't always notice, and the game can make it forget.
	local isGone = false
	Kit.listen("OnTick", function()
		isGone = isGone or not zombie:getSquare()
		if not isGone and not zombie:getTarget() then zombie:setTarget(getPlayer()) end
	end)
	return zombie
end

--- Turns off what is already playing in the houses around, which would add cues of its own.
local function silenceDevices()
	local devices = getZomboidRadio():getDevices()
	for i = 0, devices:size() - 1 do
		local data = devices:get(i):getDeviceData()
		if data and data:getIsTurnedOn() then data:setIsTurnedOn(false) end
	end
end

local function clipSteps(play, expected, facing)
	return {
		watch,
		onRoad,
		function()
			dress()
			silenceDevices()
			getPlayer():setDir(facing or IsoDirections.SE)
			getGameTime():setTimeOfDay(12)
			-- The clips show the cues, not the game's windows.
			for _, window in ipairs({ getPlayerInventory(0), getPlayerLoot(0), getPlayerHotbar(0) }) do
				window:setVisible(false)
				Kit.onCleanup(function() window:setVisible(true) end)
			end
			-- The hotbar shows itself again on every update.
			Kit.replace(getPlayerHotbar(0), "prerender", function() end)
			Kit.replace(getPlayerHotbar(0), "render", function() end)
			return Wait.seconds(4)
		end,
		play,
		function(c)
			for _, kind in ipairs(expected) do c:check(c.state.filmed[kind] == true, "the clip shows " .. kind) end
		end,
	}
end

local function showOnly(zombies, electronics, others)
	return function()
		setOption("zombieVoices", zombies and 1 or ZOMBIES_OFF)
		setOption("devices", electronics)
		setOption("danger", others)
	end
end

--- A zombie comes up from behind. The arc points at it before the player turns round and sees it, so the
--- clip explains itself without labels.
local function filmPreview(c)
	local cast = actors(c)
	local player = getPlayer()
	local zombie, isHunting, hasTurned = nil, false, false
	Kit.listen("OnTick", function()
		if isHunting and not zombie:getTarget() then
			zombie:spotted(player, true)
			zombie:pathToCharacter(player)
		end
		hasTurned = hasTurned or isHunting and zombie:DistTo(player) < 4.2
		if hasTurned then
			player:faceThisObject(zombie)
		else
			-- To the left of the screen, away from the zombie.
			player:faceLocationF(player:getX() - 3, player:getY() + 3)
		end
	end)
	return film(c, "preview", 9, {
		{ 0.6, cast.add("zombie", function()
			zombie = placedZombie(3, -3)
			zombie:faceThisObject(player)
			return zombie
		end) },
		{ 1.7, function()
			zombie:setUseless(false)
			isHunting = true
		end },
	}, function() return isHunting and zombie:DistTo(player) < 1.6 end)
end

local function filmZombies(c)
	local cast = actors(c)
	showOnly(true, false, false)()
	return film(c, "zombies", 7, {
		{ 0.3, cast.add("calm", function() return placedZombie(-4.5, 4.5) end) },
		{ 1.4, cast.add("hunting", chaser) },
		{ 2.5, cast.add("door", function() return thumpingZombie(-7, -7, build("door", -7, -7)) end) },
		{ 5.0, cast.stop("calm") },
		{ 5.0, cast.stop("hunting") },
		{ 5.0, cast.stop("door") },
	})
end

local function filmElectronics(c)
	showOnly(false, true, false)()
	local radio, tv
	return film(c, "electronics", 6, {
		{ 0.3, function() radio = playingRadio(-7, 7) end },
		{ 1.5, function()
			local square = squareAt(7, -7)
			tv = addObject(square, IsoTelevision.new(getCell(), square, getSprite("appliances_television_01_0")))
			local data = tv:getDeviceData()
			data:setIsBatteryPowered(true)
			data:setHasBattery(true)
			data:setPower(1)
			data:setDeviceVolume(0.8)
			data:setIsTurnedOn(true)
		end },
		{ 4.2, function()
			radio:getDeviceData():setIsTurnedOn(false)
			tv:getDeviceData():setIsTurnedOn(false)
			tv:getDeviceData():cleanSoundsAndEmitter()
		end },
	})
end

local function filmOthers(c)
	showOnly(false, false, true)()
	local window = build("window", -16, -9)
	local events = {
		{ 0.3, function() report(-9, -20, 600, 600) end }, -- a gunshot
		{ 1.3, function() report(80, 60, 150, 150) end }, -- a car horn, on a tile that isn't loaded
		{ 2.6, function() window:smashWindow(false, false) end },
		{ 5.2, function() report(-30, -40, 500, 500) end }, -- a helicopter
	}
	return film(c, "others", 10, events)
end

-- Clips for the Workshop page, used by tools/make-workshop-clips.py. Not in runAll.
ZomboidDevTests.batch {
	id = "page-clips",
	sandbox = { Zombies = 6, Helicopter = 1, MetaEvent = 1, Alarm = 1, ["ZombieLore.Speed"] = 3 },
	cases = {
		{ id = "page-clips.preview", limit = 120, steps = clipSteps(filmPreview, { "smooth", "claw" }, IsoDirections.SW) },
		{ id = "page-clips.zombies", limit = 120, steps = clipSteps(filmZombies, { "smooth", "claw", "mark_door" }) },
		{ id = "page-clips.electronics", limit = 120, steps = clipSteps(filmElectronics, { "wave" }) },
		{ id = "page-clips.others", limit = 120, steps = clipSteps(filmOthers, { "gun", "vehicle", "glass", "helicopter" }) },
	},
}
