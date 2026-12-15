-- content/regions/lumbridge/script.lua
-- Voidscape Region Script: Lumbridge (l50_50, region_id = 12850)
-- Kahlua Lua 5.5 + Static Typing

type EffectId = integer
type ObjId = integer
type NpcId = integer

local EFFECT_NONE: EffectId = 0
local EFFECT_TELEPORT: EffectId = 1
local EFFECT_TOGGLE_DOOR: EffectId = 2
local EFFECT_RECHARGE_PRAYER: EffectId = 3
local EFFECT_OPEN_BANK: EffectId = 4
local EFFECT_MESSAGE: EffectId = 5
local EFFECT_CHOP_TREE: EffectId = 6
local EFFECT_COOK_RANGE: EffectId = 7
local EFFECT_SMELT_FURNACE: EffectId = 8

local function on_loc_action(obj_id: ObjId, act_slot: integer, px: integer, py: integer, plane: integer): EffectId
	-- South Spiral Staircase (Lumbridge Castle)
	if obj_id == 36773 then
		return EFFECT_TELEPORT, 3205, 3209, 1, "You climb up the castle staircase."
	elseif obj_id == 36774 then
		if act_slot == 2 then
			return EFFECT_TELEPORT, 3205, 3209, 0, "You climb down the castle staircase."
		end
		return EFFECT_TELEPORT, 3205, 3209, 2, "You climb up the castle staircase."
	elseif obj_id == 36775 then
		return EFFECT_TELEPORT, 3205, 3209, 1, "You climb down the castle staircase."
	end

	-- North Spiral Staircase (Lumbridge Castle)
	if obj_id == 36776 then
		return EFFECT_TELEPORT, 3205, 3228, 1, "You climb up the north staircase."
	elseif obj_id == 36777 then
		if act_slot == 2 then
			return EFFECT_TELEPORT, 3205, 3228, 0, "You climb down the north staircase."
		end
		return EFFECT_TELEPORT, 3205, 3228, 2, "You climb up the north staircase."
	elseif obj_id == 36778 then
		return EFFECT_TELEPORT, 3205, 3228, 1, "You climb down the north staircase."
	end

	-- Guardhouse Ladders & Town Stairs (keep px, py)
	if obj_id == 36768 then
		return EFFECT_TELEPORT, px, py, 1, "You climb up the guardhouse ladder."
	elseif obj_id == 36769 then
		if act_slot == 2 then
			return EFFECT_TELEPORT, px, py, 0, "You climb down the guardhouse ladder."
		end
		return EFFECT_TELEPORT, px, py, 2, "You climb up the guardhouse ladder."
	elseif obj_id == 36770 then
		return EFFECT_TELEPORT, px, py, 1, "You climb down the guardhouse ladder."
	elseif obj_id == 45481 then
		return EFFECT_TELEPORT, px, py, 1, "You climb up the stairs."
	elseif obj_id == 45482 then
		return EFFECT_TELEPORT, px, py, 0, "You climb down the stairs."
	end

	-- Castle & Church Doors / Gates (including Duke Horacio door 36844, Church 37003, Gate 45208)
	if obj_id == 12348 or obj_id == 12349 or obj_id == 12350
		or obj_id == 36844 or obj_id == 36846 or obj_id == 37000 or obj_id == 37003
		or obj_id == 45206 or obj_id == 45208 then
		return EFFECT_TOGGLE_DOOR, px, py, plane, "You swing the door."
	end

	-- Lumbridge Church Altar
	if obj_id == 36972 then
		return EFFECT_RECHARGE_PRAYER, px, py, plane, "You recharge your Prayer points at the Lumbridge altar."
	end

	-- Lumbridge 2nd-floor Bank Booth & Deposit Box
	if obj_id == 36786 or obj_id == 36788 then
		return EFFECT_OPEN_BANK, px, py, plane, "Welcome to the Bank of Lumbridge."
	end

	-- Castle Kitchen Cooking Range
	if obj_id == 114 then
		return EFFECT_COOK_RANGE, px, py, plane, "You warm your hands by the Lumbridge Castle range."
	end

	-- Lumbridge Furnace
	if obj_id == 45310 then
		return EFFECT_SMELT_FURNACE, px, py, plane, "You smelt ore in the Lumbridge furnace."
	end

	-- Trees (Normal, Dead, Oak, Willow, Yew)
	if obj_id == 1276 or obj_id == 1278 or obj_id == 1281 or obj_id == 1282
		or obj_id == 1286 or obj_id == 1308 or obj_id == 1309 or obj_id == 1383
		or obj_id == 5551 or obj_id == 5552 or obj_id == 5553 then
		return EFFECT_CHOP_TREE, px, py, plane, "You swing your axe at the Lumbridge tree."
	end

	-- Signpost & Authentic Lumbridge Flavour Landmarks
	if obj_id == 2754 then
		return EFFECT_MESSAGE, px, py, plane, "North: Farm | East: Al Kharid | South: Swamp | West: Castle"
	elseif obj_id == 36970 then
		return EFFECT_MESSAGE, px, py, plane, "You give the Lumbridge spinning wheel a quick turn."
	elseif obj_id == 36976 then
		return EFFECT_MESSAGE, px, py, plane, "You pull the rope and the Lumbridge church bell tolls across the town."
	elseif obj_id == 36687 then
		return EFFECT_MESSAGE, px, py, plane, "The Lumbridge Castle cellar trapdoor is firmly bolted shut."
	elseif obj_id == 45246 then
		return EFFECT_MESSAGE, px, py, plane, "You browse the shelves filled with old histories of Misthalin."
	elseif obj_id == 6910 then
		return EFFECT_MESSAGE, px, py, plane, "You peek inside the wooden chest, but find nothing of value."
	elseif obj_id == 21806 then
		return EFFECT_MESSAGE, px, py, plane, "You search the crate, but it only holds dusty packing straw."
	elseif obj_id == 45305 then
		return EFFECT_MESSAGE, px, py, plane, "A weathered straw target riddled with bronze-tipped arrows."
	end

	return EFFECT_NONE, px, py, plane, ""
end

local function on_npc_talk(npc_id: NpcId, px: integer, py: integer, plane: integer): string
	if npc_id == 0 then
		return "Hello! Welcome to Lumbridge Castle — I've been patrolling this courtyard for years."
	elseif npc_id == 741 then
		return "Greetings, adventurer! Lumbridge is under my protection."
	elseif npc_id == 456 then
		return "Welcome to the church of Saradomin in Lumbridge."
	elseif npc_id == 2244 then
		return "Need directions? The Castle Bank is on the top floor, and the Bridge leads east."
	end
	return ""
end

return {
	EFFECT_NONE = EFFECT_NONE,
	EFFECT_TELEPORT = EFFECT_TELEPORT,
	EFFECT_TOGGLE_DOOR = EFFECT_TOGGLE_DOOR,
	EFFECT_RECHARGE_PRAYER = EFFECT_RECHARGE_PRAYER,
	EFFECT_OPEN_BANK = EFFECT_OPEN_BANK,
	EFFECT_MESSAGE = EFFECT_MESSAGE,
	EFFECT_CHOP_TREE = EFFECT_CHOP_TREE,
	EFFECT_COOK_RANGE = EFFECT_COOK_RANGE,
	on_loc_action = on_loc_action,
	on_npc_talk = on_npc_talk,
}
