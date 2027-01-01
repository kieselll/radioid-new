@icon("res://shared/editor_icons/stack.svg")
extends Node
class_name ItemRegistry

var item_managers: Dictionary[Vector2i, ItemManager]
var render_distance: int
var chunk_manager: ChunkManager

## Simple class for storing items queued for pickup. Only stores the position, id and count.
## Does not differentiate by data unless filters are applied in [method get_items_area]
class PickupCandidate:
	var position: Vector4i
	var item_id: int
	var matching_count: int

func _ready() -> void:
	@warning_ignore("unsafe_call_argument")
	chunk_manager = get_node(GlobalRef.get_handler(GlobalRef.handlers_enum.chunk_manager))


func chunk_loaded(coords: Vector2i) -> void:
	var chunk: Chunk = GlobalRef.get_chunk(coords)
	item_managers[coords] = chunk.item_manager

func chunk_unloaded(coords: Vector2i) -> void:
	item_managers.erase(coords)

func get_items_area(
	chunk_start: Vector2i, chunk_end: Vector2i, item_id: int, data: Dictionary[String, Variant], exclusive: bool
) -> Array[PickupCandidate]:
	var result : Array[PickupCandidate]
	for offset_x in range(min(chunk_start.x, chunk_end.x), max(chunk_start.x, chunk_end.x) + 1):
		for offset_y in range(min(chunk_start.y, chunk_end.y), max(chunk_start.y, chunk_end.y) + 1):
			var coords := Vector2i(offset_x, offset_y)
			if item_managers.has(coords):
				var item_manager := item_managers[coords]
				if not is_instance_valid(item_manager):
					push_warning("item_manager does not exist. Continuing...")
					continue
				var piles := item_manager.get_item_piles_by_id(item_id)
				if piles:
					# Chunk with desired item found!
					for pile in piles:
						var candidate := PickupCandidate.new()
						var variant_ids: Array[int] = pile.find_item(data, exclusive)
						for variant_id: int in variant_ids:
							var group: ItemManager.ItemGroup = pile.items[variant_id]
							if group.count == 0:
								push_warning("group_count is 0. Continuing...")
								continue
							candidate.matching_count += group.count
						if candidate.matching_count == 0: continue
						candidate.position = Vector4i(offset_x, offset_y, pile.position.x, pile.position.y)
						candidate.item_id = pile.id
						result.append(candidate)
	return result

func get_items_rendered(item_id: int, data: Dictionary[String, Variant], exclusive: bool) -> Array[PickupCandidate]:
	return get_items_area(
		chunk_manager.get_render_quad().position,
		chunk_manager.get_render_quad().position + chunk_manager.get_render_quad().size - Vector2i.ONE,
		item_id, data, exclusive
		)
