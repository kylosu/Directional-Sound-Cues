-- Shows zombies the player can hear as soft arcs around the character, or claw marks when they are
-- hunting. TVs, radios and ringing watches show as soundwaves, and other sounds as small icons near
-- the edge of the screen.
-- Inspired by Sound Direction Indicator by Nolan Ritchie. Shares no code or art with it.
--
-- This file ties the parts to the game's events. Sounds go through Listening, Classifying and Filtering
-- to Tracking, which keeps the cues. Drawing shows them.

local Options = require "DirectionalSoundCues/Options"
local Tracking = require "DirectionalSoundCues/Tracking"
local Drawing = require "DirectionalSoundCues/Drawing"

local FIRST_PLAYER = 0

local states = {}            -- by player index. Only the first player has one, and so gets cues.

-- With split-screen, getPlayer() can be any of the players during these events, so they ask by index.

local function onTick()
	for index, state in pairs(states) do
		Tracking.tick(state, getSpecificPlayer(index), Drawing.isShown())
	end
end

local function onWorldSound(x, y, z, radius, volume, source)
	for index, state in pairs(states) do
		Tracking.report(state, getSpecificPlayer(index), x, y, z, radius, volume, source)
	end
end

local function onHit(character, _, object)
	for index, state in pairs(states) do
		if character == getSpecificPlayer(index) then Tracking.noteHit(state, object) end
	end
end

local function onSwing(character, weapon)
	for index, state in pairs(states) do
		if character == getSpecificPlayer(index) then Tracking.noteSwing(state, character, weapon) end
	end
end

local function start()
	states = { [FIRST_PLAYER] = Tracking.newState() }
	Drawing.start(FIRST_PLAYER, states[FIRST_PLAYER])
end

Events.OnGameBoot.Add(Options.create)
Events.OnGameStart.Add(start)
Events.OnTick.Add(onTick)
Events.OnWorldSound.Add(onWorldSound)
Events.OnWeaponHitThumpable.Add(onHit)
Events.OnWeaponSwingHitPoint.Add(onSwing)
