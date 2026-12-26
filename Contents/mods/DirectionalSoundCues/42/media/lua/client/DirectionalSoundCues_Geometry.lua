-- Directions on screen and distances in tiles.

local FLOOR_TILES = 3        -- the game counts a floor as this many tiles when judging sounds
local OVERHEAD_TILES = 0.6   -- closer than this on another floor, only up or down matters

local Geometry = {}

function Geometry.lerp(a, b, t) return a + (b - a) * t end

--- Screen angle from one world position to another. East is 0 and south is a quarter turn.
--- Tiles are drawn twice as wide as they are tall, so up-screen distances count for half.
local function screenAngle(fromX, fromY, toX, toY)
	local dx, dy = toX - fromX, toY - fromY
	return math.atan2((dx + dy) * 0.5, dx - dy)
end

function Geometry.angleBetween(from, to)
	local d = (to - from) % (2 * math.pi)
	if d > math.pi then d = d - 2 * math.pi end
	return d
end

--- Straight-line distance in tiles, and the part of it along the ground.
function Geometry.distancesTo(player, x, y, z)
	local dx, dy = x - player:getX(), y - player:getY()
	local dz = (z - player:getZ()) * FLOOR_TILES
	local flat = dx * dx + dy * dy
	return math.sqrt(flat + dz * dz), math.sqrt(flat)
end

--- 1 when the sound is on a floor above, -1 below, 0 on the player's floor.
function Geometry.floorSide(player, z)
	local floors = math.floor(z) - math.floor(player:getZ())
	return floors > 0 and 1 or floors < 0 and -1 or 0
end

--- Where a sound's cue belongs on the ring. Straight above goes to the top, straight below to
--- the bottom, so neither merges with a sound that has a real direction.
function Geometry.cueAngle(player, x, y, side, flat)
	if side ~= 0 and flat < OVERHEAD_TILES then return -side * math.pi / 2 end
	return screenAngle(player:getX(), player:getY(), x, y)
end

return Geometry
