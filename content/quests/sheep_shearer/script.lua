-- content/quests/sheep_shearer/script.lua
-- Voidscape Quest Script: Sheep Shearer (Kahlua Lua 5.5 + Static Typing)

type QuestStage = integer

local STAGE_NOT_STARTED: QuestStage = 0
local STAGE_STARTED: QuestStage = 1
local STAGE_COMPLETE: QuestStage = 2

local REWARD_CRAFTING_XP: integer = 150

local function on_step(stage: QuestStage, flags: integer): QuestStage
	local has_wool: boolean = (flags & 1) ~= 0
	if stage == STAGE_NOT_STARTED then
		return STAGE_STARTED, "Could you help shear the sheep in the pen northwest and spin 5 balls of wool for me?", 0
	elseif stage == STAGE_STARTED then
		if has_wool then
			return STAGE_COMPLETE, "Splendid! Five fine balls of wool! Here is 60 coins for your hard work.", REWARD_CRAFTING_XP
		end
		return STAGE_STARTED, "Grab the shears by the northwest sheep pen, shear sheep, and spin 5 balls of wool upstairs in the castle.", 0
	end
	return STAGE_COMPLETE, "Thanks again for all that wool, adventurer!", 0
end

return {
	stage_not_started = STAGE_NOT_STARTED,
	stage_started = STAGE_STARTED,
	stage_complete = STAGE_COMPLETE,
	on_step = on_step,
}
