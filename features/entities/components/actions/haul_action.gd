extends BaseAction
class_name HaulAction
## Action that makes a pawn collect x resources and bring them somewhere else
##
## [s]The action is intentionally split into resumable steps so it can later be
## serialized and restarted from an intermediate state.[/s] [b]WIP[/b]
##
## Uses greedy for now, might later change it to a depth-based algo if the guy freaks out


#region Fields

## Reserved for batch tracking; current candidate requests do not update this yet.
var pending_path_calls: int = 0

## Reserved for future lookahead; the current planner is greedy.
@export var exploring_depth: int
var owner: BaseEntity
var registry: ItemRegistry
var pathfinder: GlobalPathfinder
var potential_heap := BinaryHeap.new()
var item_graph: Dictionary[Vector4i, MyGraphNode]

#endregion


#region Graph node

## One pile location and its available count; connection costs are reserved for planning.
class MyGraphNode:
	var position: Vector4i
	var count: int
	var connections: Dictionary[Vector4i, float]
	## Reserved score field; current heap comparisons calculate scores directly.
	var potential: float

	func _init(_position: Vector4i, _count: int, _connections: Dictionary[Vector4i, float] = {}) -> void:
		self.position = _position
		self.count = _count
		self.connections = _connections

	func add_connection(_position: Vector4i, distance: float) -> void:
		connections[_position] = distance

#endregion


#region Setup

## Caches the owning pawn, item registry, and pathfinder.
func setup(action_machine: ActionMachine) -> void:
	action_type = ActionMachine.action_types.haul
	owner = action_machine.owner
	registry = owner.get_node(
		GlobalRef.get_handler(GlobalRef.handlers_enum.item_registry)
	) as ItemRegistry
	pathfinder = owner.get_node(
		GlobalRef.get_handler(GlobalRef.handlers_enum.pathfinder)
	) as GlobalPathfinder

#endregion


#region Action lifecycle

## Validates the requested item and gathers matching loaded piles.
## WIP: planning, movement, pickup, and delivery are not started here yet.
func start(args: Dictionary = {}) -> void:
	assert(args.has("item"), "Item field not found")
	assert(args["item"] is ItemManager.ItemGroup, "Item field must be of type ItemManager.ItemGroup, but is %s" % typeof(args["item"]))
	assert(args["item"].count > 0)
	var item: ItemManager.ItemGroup = args["item"]
	var items: Array[ItemRegistry.PickupCandidate] = registry.get_items_rendered(item.id, item.data, args.get("exclusive", false))
	find_best_path(items, item.count)

## WIP: cancellation and movement cleanup still need implementation.
func stop() -> void:
	pass

#endregion


#region Greedy planning

## Rebuilds the graph and priority heap, then requests candidate selections.
## WIP: the local path stores pickup destinations, not tile-by-tile walking waypoints.
## This does not yet return or execute a complete collection route.
func find_best_path(items: Array[ItemRegistry.PickupCandidate], desired_count: int) -> void:
	item_graph.clear()
	potential_heap.clear()
	var _start: Vector4i = owner.movement_component.get_local_position()
	var _position: Vector4i = _start
	var path: PackedVector4Array = []
	item_graph[_start] = MyGraphNode.new(_start, -1)
	for item_idx in items.size():
		var item: ItemRegistry.PickupCandidate = items[item_idx]
		var node := MyGraphNode.new(item.position, item.matching_count)
		item_graph[item.position] = node
		potential_heap.append(node.position)
		bubble_up_potential_heap(_position, desired_count)
	_append_best(_position, desired_count, func(_path: PackedVector4Array, element: Vector4i) -> void:
		print(_path)
		print(element)) #path.append(element))

#endregion


#region Candidate selection

## Attempts to select a position by estimated priority; reachability is checked later.
func pick_best(_position: Vector4i, desired_count: int) -> Variant:
	var candidate: Variant = null
	while candidate == null and not potential_heap.is_empty():
		candidate = request_potential_candidate(_position, desired_count)
	return candidate

## Removes the highest-priority position and restores heap order; returns null if empty.
func request_potential_candidate(_position: Vector4i, desired_count: int) -> Variant:
	if potential_heap.is_empty(): return null
	@warning_ignore("unsafe_cast")
	var candidate: Vector4i = potential_heap.get_front() as Vector4i
	potential_heap.move_last_to_front()
	potential_heap.pop_back()
	bubble_down_potential_heap(_position, desired_count)
	return candidate

#endregion


#region Path requests and callbacks

## Requests a walking path to the selected position.
## A failed path defers another attempt with the next candidate.
func _append_best(_position: Vector4i, desired_count: int, append_callback: Callable) -> void:
	var best: Variant = pick_best(_position, desired_count)
	if not best == null:
		@warning_ignore("unsafe_cast")
		pathfinder.request_path(
			_position, best as Vector4i,
			check_if_reachable_and_append.bind(
				append_callback.bind(best),
				_append_best.bind(_position, desired_count, append_callback)))

## Calls append_callback on success, or defers fail_callback for an empty path.
## Currently forwards no arguments; the caller binds the selected destination.
func check_if_reachable_and_append(path: PackedVector4Array, append_callback: Callable, fail_callback: Callable) -> void:
	if not path.is_empty():
		append_callback.call(path)
	else:
		fail_callback.call_deferred()

#endregion


#region Heap ordering

## Restores priority after insertion for the current position and remaining need.
## Scores use useful count squared / distance squared: higher is better.
## A positive useful count at zero distance has infinite priority.
func bubble_up_potential_heap(_position: Vector4i, desired_count: int) -> void:
	potential_heap.bubble_up_heap_custom(
		func(e1: Vector4i, e2: Vector4i) -> bool:
		return pow(clampf(item_graph[e1].count, 0, desired_count), 2)/GridUtils.distance_tiles_squared(_position, e1) >\
		pow(clampf(item_graph[e2].count, 0, desired_count), 2)/GridUtils.distance_tiles_squared(_position, e2)
	)

## Restores the same priority after replacing the root during extraction.
## Rebuild the heap if the scoring position or desired count changes.
func bubble_down_potential_heap(_position: Vector4i, desired_count: int) -> void:
	potential_heap.bubble_down_heap_custom(
		func(e1: Vector4i, e2: Vector4i) -> bool:
		return pow(clampf(item_graph[e1].count, 0, desired_count), 2)/GridUtils.distance_tiles_squared(_position, e1) >\
		pow(clampf(item_graph[e2].count, 0, desired_count), 2)/GridUtils.distance_tiles_squared(_position, e2)
	)

#endregion


#region WIP reference snippets

#pathfinder.request_path(_position, candidate, check_if_reachable_and_append.bind(append_callback.bind(candidate)))
#func(candidate: Vector4i) -> void: candidates.append(candidate)

#func _on_received_path(path: PackedVector4Array, position: Vector4i, target: Vector4i, count: int) -> void:
#	pass

#endregion
