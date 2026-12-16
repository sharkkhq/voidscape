-- content/quests/restless_ghost/script.lua
-- Voidscape Quest Script: The Restless Ghost (Kahlua Lua 5.5 + Static Typing)

type QuestStage = integer

local STAGE_NOT_STARTED: QuestStage = 0
local STAGE_TALK_SAGE: QuestStage = 1
local STAGE_INSPECT_GRAVE: QuestStage = 2
local STAGE_FIND_SKULL: QuestStage = 3
local STAGE_RETURN_SKULL: QuestStage = 4
local STAGE_COMPLETE: QuestStage = 5

local REWARD_PRAYER_XP: integer = 1125

-- flags: 0 = Father Aereck, 1 = Lumbridge Sage, 2 = Gravestone (with amulet), 3 = Altar/Crate, 4 = Return Skull
local function on_step(stage: QuestStage, flags: integer): QuestStage
	if flags == 0 then
		if stage == STAGE_NOT_STARTED then
			return STAGE_TALK_SAGE, "A restless ghost haunts our churchyard! Speak to the Lumbridge Sage for a Ghostspeak amulet.", 0
		elseif stage == STAGE_RETURN_SKULL then
			return STAGE_COMPLETE, "You returned the ghost's skull! The spirit is at peace at last. Saradomin bless you!", REWARD_PRAYER_XP
		elseif stage == STAGE_COMPLETE then
			return STAGE_COMPLETE, "Thank you again for laying the churchyard ghost to rest.", 0
		end
		return stage, "Please speak with the Lumbridge Sage and inspect the churchyard gravestones.", 0
	elseif flags == 1 then
		if stage == STAGE_TALK_SAGE then
			return STAGE_INSPECT_GRAVE, "Take this Ghostspeak amulet. Inspect the churchyard gravestones south of Father Aereck's church.", 0
		end
		return stage, "Keep that Ghostspeak amulet safe!", 0
	elseif flags == 2 then
		if stage == STAGE_INSPECT_GRAVE then
			return STAGE_FIND_SKULL, "The ghost wails that its skull was stolen! Search the church altar or castle crates.", 0
		end
		return stage, "The gravestone is silent.", 0
	elseif flags == 3 then
		if stage == STAGE_FIND_SKULL then
			return STAGE_RETURN_SKULL, "You discover the Ghost's skull! Return it to the churchyard gravestone or Father Aereck.", 0
		end
		return stage, "Nothing else is hidden here.", 0
	elseif flags == 4 then
		if stage == STAGE_RETURN_SKULL then
			return STAGE_COMPLETE, "You place the skull upon the grave. The ghost smiles and fades peacefully away!", REWARD_PRAYER_XP
		end
		return stage, "The spirit rests in peace.", 0
	end
	return stage, "Saradomin guide you.", 0
end

return {
	stage_not_started = STAGE_NOT_STARTED,
	stage_complete = STAGE_COMPLETE,
	on_step = on_step,
}
