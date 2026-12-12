-- content/quests/cook_assistant/script.lua
-- Voidscape Quest Script: Cook's Assistant (Kahlua Lua 5.5 + Static Typing)

type QuestStage = integer
type ItemId = integer

local STAGE_NOT_STARTED: QuestStage = 0
local STAGE_STARTED: QuestStage = 1
local STAGE_COMPLETE: QuestStage = 2

local ITEM_EGG: ItemId = 1944
local ITEM_BUCKET_OF_MILK: ItemId = 1927
local ITEM_POT_OF_FLOUR: ItemId = 1933

local REWARD_COOKING_XP: integer = 300
local REWARD_QUEST_POINTS: integer = 1

local function has_all_ingredients(has_egg: boolean, has_milk: boolean, has_flour: boolean): boolean
	return has_egg and has_milk and has_flour
end

local function on_talk_cook(stage: QuestStage, has_egg: boolean, has_milk: boolean, has_flour: boolean): (QuestStage, string, integer)
	if stage == STAGE_NOT_STARTED then
		return STAGE_STARTED, "What am I to do? I need an egg, a bucket of milk, and a pot of flour for the Duke's birthday cake!", 0
	elseif stage == STAGE_STARTED then
		if has_all_ingredients(has_egg, has_milk, has_flour) then
			return STAGE_COMPLETE, "You've brought me everything I need! I am saved! Thank you!", REWARD_COOKING_XP
		end
		return STAGE_STARTED, "Please hurry! I still need an egg, a bucket of milk, and a pot of flour.", 0
	end
	return STAGE_COMPLETE, "Thanks again for helping me bake the Duke's cake!", 0
end

local function quest_meta_summary(): (integer, integer, integer, integer)
	return ITEM_EGG, ITEM_BUCKET_OF_MILK, ITEM_POT_OF_FLOUR, REWARD_QUEST_POINTS
end

return {
	stage_not_started = STAGE_NOT_STARTED,
	stage_started = STAGE_STARTED,
	stage_complete = STAGE_COMPLETE,
	has_all_ingredients = has_all_ingredients,
	on_talk_cook = on_talk_cook,
	quest_meta_summary = quest_meta_summary,
}
