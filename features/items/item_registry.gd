@icon("res://shared/editor_icons/stack.svg")
extends Node
class_name ItemRegistry

var item_managers: Dictionary[Vector2i, ItemManager]
var render_distance: int

class GlobalItemGroup:
	extends ItemManager.ItemGroup

	var chunk: Vector2i

	func _init(_id: int, _data: Dictionary[String, Variant], _count: int, _position: Vector2i, _chunk: Vector2i) -> void:
		super._init(_id, _data, _count, _position)
		self.chunk = _chunk

	static func from_item_group(item_group: ItemManager.ItemGroup, _chunk: Vector2i) -> GlobalItemGroup:
		return GlobalItemGroup.new(item_group.id, item_group.data, item_group.count, item_group.position, _chunk)

func _ready() -> void:
	@warning_ignore("unsafe_call_argument")
	render_distance = int(GlobalCfg.get_setting("graphics", "render_distance", render_distance))


func chunk_loaded(coords: Vector2i) -> void:
	var chunk: Chunk = GlobalRef.get_chunk(coords)
	item_managers[coords] = chunk.item_manager


func chunk_unloaded(coords: Vector2i) -> void:
	item_managers.erase(coords)


func get_items(center: Vector2i, item_id: int, count: int) -> Array[ItemManager.ItemPile]:
	var half: int = render_distance / 2
	var total_count: int = 0
	var result: Array[ItemManager.ItemPile] = []

	for offset_x in range(-half, render_distance - half):
		for offset_y in range(-half, render_distance - half):
			var coords := center + Vector2i(offset_x, offset_y)

			if not item_managers.has(coords):
				continue

			var item_manager := item_managers[coords]
			var piles := item_manager.get_item_piles_by_id(item_id)

			for pile: ItemManager.ItemPile in piles:
				var remaining: int = count - total_count
				var amount: int = mini(pile.total_count, remaining)
				if amount <= 0:
					continue
				var collected := ItemManager.ItemPile.new(pile.position, item_id)
				var groups := item_manager.get_items_by_position(pile.position)
				for group: ItemManager.ItemGroup in groups:
					collected.add_items(group)

				result.append(collected)
				total_count += amount

				if total_count >= count:
					return result
	return result


func get_item_specific(
	center: Vector2i, item_id: int, data: Dictionary[String, Variant], exclusive: bool
) -> Array[ItemManager.ItemGroup]:
	var half := render_distance / 2

	# Set of rings around the character
	for offset_x in range(-half, render_distance - half):
		for offset_y in range(-half, render_distance - half):
			var coords := center + Vector2i(offset_x, offset_y)
			# If the chunk has items
			if item_managers.has(coords):
				var item_manager := item_managers[coords]
				var piles := item_manager.get_items_by_id(item_id, data, exclusive)
				if piles:
					# Chunk with desired item found!
					return piles
	# No items found
	return []


func get_items_area(
	start: Vector4i, end: Vector4i, item_id: int, data: Dictionary[String, Variant], exclusive: bool
) -> Array[GlobalItemGroup]:
	var result : Array[GlobalItemGroup]

	for offset_x in range(min(start.x, end.x), max(start.x, end.x) + 1):
		for offset_y in range(min(start.y, end.y), max(start.y, end.y) + 1):
			var coords := Vector2i(offset_x, offset_y)
			if item_managers.has(coords):
				var item_manager := item_managers[coords]
				var piles := item_manager.get_items_by_id(item_id, data, exclusive)
				if piles:
					# Chunk with desired item found!
					result.append_array(piles.map(
						func(element: ItemManager.ItemGroup) -> GlobalItemGroup:
						return GlobalItemGroup.from_item_group(element, coords)
						))
	return result
