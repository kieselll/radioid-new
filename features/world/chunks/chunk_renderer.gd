extends Node2D
class_name ChunkRenderer

## Renders the visual content belonging to a [Chunk].
##
## Tile state remains owned by the parent chunk. This node owns only the
## generated [MultiMeshInstance2D] nodes and visual autotiling state.

## Base shader material duplicated for every rendered tile type and layer.
@export var base_material: ShaderMaterial

## Chunk whose logical tile state is represented by this renderer.
@onready var chunk: Chunk = get_parent() as Chunk

## Tile multimeshes keyed by tile ID and layer.
var _tile_multimesh_instances: Dictionary[Vector2i, MultiMeshInstance2D] = {}
var _item_multimesh_instances: Dictionary[int, MultiMeshInstance2D] = {}

## Neighbor offsets ordered to match the autotile bitmask layout.
const OFFSETS: Array[Vector2i] = [
	Vector2i(-1, 1),
	Vector2i(0, 1),
	Vector2i(1, 1),
	Vector2i(-1, 0),
	Vector2i(0, 0),
	Vector2i(1, 0),
	Vector2i(-1, -1),
	Vector2i(0, -1),
	Vector2i(1, -1),
]

## Shader selection colors keyed by logical tile layer.
const LAYER_COLORS: Dictionary[GlobalRef.tilemap_layers_enum, Color] = {
	GlobalRef.tilemap_layers_enum.ground: Color.WHITE,
	GlobalRef.tilemap_layers_enum.terrain: Color.WHITE,
	GlobalRef.tilemap_layers_enum.walls: Color.WHITE,
	GlobalRef.tilemap_layers_enum.terrain_queued: Color(0.418, 0.72, 0.705, 0.702),
	GlobalRef.tilemap_layers_enum.walls_queued: Color(0.418, 0.72, 0.705, 0.702),
	GlobalRef.tilemap_layers_enum.terrain_queued_d: Color(0.69, 0.276, 0.276, 0.7),
	GlobalRef.tilemap_layers_enum.walls_queued_d: Color(0.69, 0.276, 0.276, 0.7),
}


## Displays a tile and refreshes its visual autotile neighborhood.
func render_cell(
	id: int,
	layer: GlobalRef.tilemap_layers_enum,
	coords: Vector2i,
) -> void:
	var multimesh_key := Vector2i(id, layer)
	if not _tile_multimesh_instances.has(multimesh_key):
		_create_tile_multimesh(id, layer)

	var instance: MultiMeshInstance2D = _tile_multimesh_instances[multimesh_key]
	var index := coords.y * Chunk.CHUNK_SIZE + coords.x
	(
		instance
		. multimesh
		. set_instance_transform_2d(
			index,
			(
				Transform2D(PI, 32 * coords + BuildableDB.get_tile(id).texture_params.offset)
				* Transform2D.FLIP_X
			),
		)
	)
	if BuildableDB.get_tile(id).texture_params.can_autotile:
		_set_tile_region(layer, coords)
	else:
		_set_single_tile_region(layer, coords)


## Builds initial chunk visuals in two passes. Transforms are uploaded first,
## then each occupied tile's autotile region is calculated exactly once.
func rebuild_from_cells() -> void:
	for instance: MultiMeshInstance2D in _tile_multimesh_instances.values():
		instance.queue_free()
	_tile_multimesh_instances.clear()

	for layer: GlobalRef.tilemap_layers_enum in LAYER_COLORS:
		for x: int in Chunk.CHUNK_SIZE:
			for y: int in Chunk.CHUNK_SIZE:
				var id := chunk.get_cell(layer, Vector2i(x, y))
				if id == -1:
					continue
				_set_tile_transform(id, layer, Vector2i(x, y))

	for layer: GlobalRef.tilemap_layers_enum in LAYER_COLORS:
		for x: int in Chunk.CHUNK_SIZE:
			for y: int in Chunk.CHUNK_SIZE:
				var coords := Vector2i(x, y)
				if chunk.get_cell(layer, coords) != -1:
					_set_single_tile_region(layer, coords)

	_refresh_adjacent_chunk_borders()


func _set_tile_transform(id: int, layer: GlobalRef.tilemap_layers_enum, coords: Vector2i) -> void:
	var multimesh_key := Vector2i(id, layer)
	if not _tile_multimesh_instances.has(multimesh_key):
		_create_tile_multimesh(id, layer)
	var instance: MultiMeshInstance2D = _tile_multimesh_instances[multimesh_key]
	var index := coords.y * Chunk.CHUNK_SIZE + coords.x
	(
		instance
		. multimesh
		. set_instance_transform_2d(
			index,
			(
				Transform2D(PI, 32 * coords + BuildableDB.get_tile(id).texture_params.offset)
				* Transform2D.FLIP_X
			),
		)
	)


## Hides a tile instance and refreshes the remaining neighboring visuals.
func erase_cell(
	id: int,
	layer: GlobalRef.tilemap_layers_enum,
	coords: Vector2i,
) -> void:
	var multimesh_key := Vector2i(id, layer)
	if _tile_multimesh_instances.has(multimesh_key):
		var instance: MultiMeshInstance2D = _tile_multimesh_instances[multimesh_key]
		var index := coords.y * Chunk.CHUNK_SIZE + coords.x
		instance.multimesh.set_instance_transform_2d(
			index, Transform2D(PI, Vector2.ZERO) * Transform2D.FLIP_X
		)
		instance.multimesh.set_instance_custom_data(index, Color(0.0, 0.0, 0.0, 0.0))

	_refresh_neighbor_regions(layer, coords)


func render_item_pile(id: int, coords: Vector2i, _count: int) -> void:
	if not _item_multimesh_instances.has(id):
		_create_item_multimesh(id)

	var instance: MultiMeshInstance2D = _item_multimesh_instances[id]

	var index := coords.y * Chunk.CHUNK_SIZE + coords.x
	(
		instance
		. multimesh
		. set_instance_transform_2d(
			index,
			Transform2D(PI, 32 * coords) * Transform2D.FLIP_X,
		)
	)
	instance.multimesh.set_instance_custom_data(index, Color(0, 0, 1, 1))


## Hides the visual for one item type at [param coords]. Other item types at
## the same position remain untouched because each type owns a multimesh.
func erase_item_pile(id: int, coords: Vector2i) -> void:
	if not _item_multimesh_instances.has(id):
		return
	var instance: MultiMeshInstance2D = _item_multimesh_instances[id]
	var index := coords.y * Chunk.CHUNK_SIZE + coords.x
	instance.multimesh.set_instance_transform_2d(
		index, Transform2D(PI, Vector2.ZERO) * Transform2D.FLIP_X
	)
	instance.multimesh.set_instance_custom_data(index, Color(0.0, 0.0, 0.0, 0.0))


# CRITICAL REPLACE THAT WITH A TEXTURE ID ONCE ITEM ATLASES ARE IMPLEMENTED
func _create_item_multimesh(id: int) -> void:
	assert(base_material != null, "ChunkRenderer requires a base material.")
	var instance := MultiMeshInstance2D.new()
	instance.texture = ItemDB.get_item(id).texture_params.texture
	instance.z_index = 1

	instance.multimesh = MultiMesh.new()
	instance.multimesh.use_custom_data = true
	instance.multimesh.instance_count = Chunk.CHUNK_SIZE * Chunk.CHUNK_SIZE

	var _material: ShaderMaterial = base_material.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_material.set_shader_parameter("selection_color", Color.WHITE)
	instance.material = _material

	var mesh := QuadMesh.new()
	mesh.size = Vector2i(32, 32)
	instance.multimesh.mesh = mesh

	_item_multimesh_instances[id] = instance
	add_child(instance)


## Creates the tile multimesh for the indicated tile ID and layer.
func _create_tile_multimesh(id: int, layer: GlobalRef.tilemap_layers_enum) -> void:
	assert(base_material != null, "ChunkRenderer requires a base material.")
	var instance := MultiMeshInstance2D.new()
	instance.texture = BuildableDB.get_tile(id).texture_params.texture

	instance.multimesh = MultiMesh.new()
	instance.multimesh.use_custom_data = true
	instance.multimesh.instance_count = Chunk.CHUNK_SIZE * Chunk.CHUNK_SIZE

	var _material: ShaderMaterial = base_material.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_material.set_shader_parameter("selection_color", LAYER_COLORS[layer])
	instance.material = _material

	var mesh := QuadMesh.new()
	mesh.size = BuildableDB.get_tile(id).texture_params.cell_size
	instance.multimesh.mesh = mesh

	_tile_multimesh_instances[Vector2i(id, layer)] = instance
	add_child(instance)


## Refreshes the autotile regions surrounding an erased cell.
func _refresh_neighbor_regions(
	layer: GlobalRef.tilemap_layers_enum,
	coords: Vector2i,
) -> void:
	for offset: Vector2i in OFFSETS:
		var location := _resolve_chunk_location(coords + offset)
		var neighbor_chunk: Chunk = location.chunk
		var neighbor_coords: Vector2i = location.coords
		if neighbor_chunk == null or neighbor_chunk.get_cell(layer, neighbor_coords) == -1:
			continue

		var renderer := neighbor_chunk.get_node_or_null("ChunkRenderer") as ChunkRenderer
		if renderer != null:
			renderer._set_tile_region(layer, neighbor_coords)


## Returns the autotile neighbor mask for a logical chunk cell.
func _detect_neighbors(layer: GlobalRef.tilemap_layers_enum, coords: Vector2i) -> int:
	var result: int = 0b000010000
	var target_id := chunk.get_cell(layer, coords)

	for index in OFFSETS.size():
		var location := _resolve_chunk_location(coords + OFFSETS[index])
		var neighbor_chunk: Chunk = location.chunk
		var neighbor_coords: Vector2i = location.coords
		if neighbor_chunk != null and neighbor_chunk.get_cell(layer, neighbor_coords) == target_id:
			result |= 1 << index

	if not ((result & (1 << 1)) and (result & (1 << 3))):
		result &= ~(1 << 0)
	if not ((result & (1 << 1)) and (result & (1 << 5))):
		result &= ~(1 << 2)
	if not ((result & (1 << 7)) and (result & (1 << 3))):
		result &= ~(1 << 6)
	if not ((result & (1 << 7)) and (result & (1 << 5))):
		result &= ~(1 << 8)

	return result


## Updates the texture region for a tile and any affected neighbors.
func _set_tile_region(layer: GlobalRef.tilemap_layers_enum, coords: Vector2i) -> void:
	var tile_id := chunk.get_cell(layer, coords)
	if tile_id == -1:
		return

	var offsets: Array[Vector2i] = OFFSETS
	if not BuildableDB.get_tile(tile_id).texture_params.can_autotile:
		offsets = [Vector2i.ZERO]
	for offset: Vector2i in offsets:
		var location := _resolve_chunk_location(coords + offset)
		var target_chunk: Chunk = location.chunk
		var target_coords: Vector2i = location.coords
		if target_chunk == null:
			continue

		var renderer := target_chunk.get_node_or_null("ChunkRenderer") as ChunkRenderer
		if renderer == null:
			continue
		renderer._set_single_tile_region(layer, target_coords)


## Calculates one tile's region without recursively refreshing its neighbors.
func _set_single_tile_region(layer: GlobalRef.tilemap_layers_enum, coords: Vector2i) -> void:
	var id := chunk.get_cell(layer, coords)
	if id == -1:
		return

	var multimesh_key := Vector2i(id, layer)
	if not _tile_multimesh_instances.has(multimesh_key):
		return

	var rect: Rect2 = BuildableDB.get_tile(id).texture_params.get_terrain_tile_rect(
		_detect_neighbors(layer, coords)
	)
	var instance_index := coords.y * Chunk.CHUNK_SIZE + coords.x
	(
		_tile_multimesh_instances[multimesh_key]
		. multimesh
		. set_instance_custom_data(
			instance_index,
			Color(rect.position.x, rect.position.y, rect.size.x, rect.size.y),
		)
	)


## A newly available chunk can change autotiling on already-rendered neighbor
## borders. Only those border cells need to be recalculated.
func _refresh_adjacent_chunk_borders() -> void:
	for layer: GlobalRef.tilemap_layers_enum in LAYER_COLORS:
		for index: int in Chunk.CHUNK_SIZE:
			for outside_coords: Vector2i in [
				Vector2i(-1, index),
				Vector2i(Chunk.CHUNK_SIZE, index),
				Vector2i(index, -1),
				Vector2i(index, Chunk.CHUNK_SIZE),
			]:
				var location := _resolve_chunk_location(outside_coords)
				var neighbor_chunk: Chunk = location.chunk
				if neighbor_chunk == null:
					continue
				var neighbor_renderer := (
					neighbor_chunk.get_node_or_null("ChunkRenderer") as ChunkRenderer
				)
				if neighbor_renderer != null:
					var neighbor_coords: Vector2i = location.coords
					neighbor_renderer._set_single_tile_region(layer, neighbor_coords)


## Resolves potentially out-of-bounds local coordinates to a chunk and local cell.
func _resolve_chunk_location(coords: Vector2i) -> Dictionary:
	var resolved_coords := coords
	var chunk_position := Vector2i(
		GridUtils.world_coord_to_chunk_coord(chunk.position).x,
		GridUtils.world_coord_to_chunk_coord(chunk.position).y,
	)

	if resolved_coords.x < 0:
		chunk_position.x -= 1
		resolved_coords.x = Chunk.CHUNK_SIZE - 1
	elif resolved_coords.x >= Chunk.CHUNK_SIZE:
		chunk_position.x += 1
		resolved_coords.x = 0
	if resolved_coords.y < 0:
		chunk_position.y -= 1
		resolved_coords.y = Chunk.CHUNK_SIZE - 1
	elif resolved_coords.y >= Chunk.CHUNK_SIZE:
		chunk_position.y += 1
		resolved_coords.y = 0

	return {
		"chunk": GlobalRef.get_chunk(chunk_position),
		"coords": resolved_coords,
	}
