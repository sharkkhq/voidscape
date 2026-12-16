-- content/quests/rune_mysteries/script.lua
-- Voidscape Quest Script: Rune Mysteries (Kahlua Lua 5.5 + Static Typing)

type QuestStage = integer

local STAGE_NOT_STARTED: QuestStage = 0
local STAGE_TO_MIKASI: QuestStage = 1
local STAGE_TO_SAGE: QuestStage = 2
local STAGE_RETURN_MIKASI: QuestStage = 3
local STAGE_COMPLETE: QuestStage = 4

local REWARD_RC_XP: integer = 250

-- flags: 0 = Duke Horacio, 1 = Mikasi w/ Air talisman, 2 = Lumbridge Sage w/ Research package, 3 = Mikasi w/ Research notes
local function on_step(stage: QuestStage, flags: integer): QuestStage
	if flags == 0 then
		if stage == STAGE_NOT_STARTED then
			return STAGE_TO_MIKASI, "Take this strange Air talisman to Mikasi, the Magic instructor in Lumbridge Courtyard.", 0
		elseif stage == STAGE_COMPLETE then
			return STAGE_COMPLETE, "Thank you for uncovering the mystery of that talisman!", 0
		end
		return stage, "Have you shown that Air talisman to Mikasi yet?", 0
	elseif flags == 1 then
		if stage == STAGE_TO_MIKASI then
			return STAGE_TO_SAGE, "Fascinating! Please carry this sealed Research package to the Lumbridge Sage.", 0
		end
		return stage, "Bring me the Air talisman from Duke Horacio.", 0
	elseif flags == 2 then
		if stage == STAGE_TO_SAGE then
			return STAGE_RETURN_MIKASI, "Remarkable runes! Take these Research notes straight back to Mikasi.", 0
		end
		return stage, "Bring me Mikasi's Research package when you have it.", 0
	elseif flags == 3 then
		if stage == STAGE_RETURN_MIKASI then
			return STAGE_COMPLETE, "Eureka! The secret of Runecrafting is unlocked! Keep the Air talisman and these Air runes!", REWARD_RC_XP
		end
		return stage, "Have you brought the Research notes from the Lumbridge Sage?", 0
	end
	return stage, "May the runes guide you.", 0
end

return {
	stage_not_started = STAGE_NOT_STARTED,
	stage_complete = STAGE_COMPLETE,
	on_step = on_step,
}
