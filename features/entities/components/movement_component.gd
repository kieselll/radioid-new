extends BaseComponent
class_name MovementComponent
## Component of [BaseEntity], manages movement, path following and position

#region private vars

var _path: PackedVector4Array = []
var _current_step: int = 0
var _target_position: Vector2i
var _direction: Vector2
var _local_position: Vector4i
var _previous_position: Vector4i

var _parent: BaseEntity
var _astar: GlobalPathfinder

#endregion

#region public vars

@export var speed: float = 75
@export var movement_smoothness: float = 10
@export var approach_threshold: float = 2

#endregion

#region signals

signal chunk_changed(previous_chunk: Vector2i, current_chunk: Vector2i)
signal arrived_at_destination

#endregion

#region init


func setup(parent: CharacterBody2D) -> void:
	tick_type = tick_types.physics
	_parent = parent
	_astar = parent.get_node(GlobalRef.get_handler(GlobalRef.handlers_enum.pathfinder))
	_local_position = GridUtils.world_coord_to_chunk_coord(_parent.position)
	_previous_position = _local_position


#endregion

#region lifecycle


func tick(delta: float) -> void:
	_local_position = GridUtils.world_coord_to_chunk_coord(_parent.position)

	if _previous_position.x != _local_position.x or _previous_position.y != _local_position.y:
		chunk_changed.emit(
			Vector2i(_previous_position.x, _previous_position.y),
			Vector2i(_local_position.x, _local_position.y)
		)
	_previous_position = _local_position

	if _path.is_empty() or _current_step >= _path.size():
		_parent.velocity = Vector2.ZERO
		ticking = false
		return

	_target_position = (
		Vector2i(GridUtils.chunk_coord_to_world_coord(_path[_current_step])) + Vector2i(16, 16)
	)

	# Recalculate path if obstacle appears
	if _astar.is_tile_solid(_path[_current_step]):
		_update_path(_local_position, _path[-1])
		_parent.velocity = Vector2.ZERO
		return

	_direction = (Vector2(_target_position) - _parent.position).normalized()

	_parent.velocity = lerp(_parent.velocity, _direction * speed, 100 * delta / movement_smoothness)

	if _parent.position.distance_to(_target_position) <= approach_threshold:
		_parent.position = (
			GridUtils.chunk_coord_to_world_coord(_path[_current_step]) + Vector2i(16, 16)
		)
		_current_step += 1

		if _current_step >= _path.size():
			GlobalLogger.write_to_logs(
				_parent, "Arrived at %v. Stopping..." % _path[_current_step - 1]
			)
			_parent.velocity = Vector2.ZERO
			_path.clear()
			arrived_at_destination.emit()
			ticking = false
			return

	if _parent.velocity != Vector2.ZERO:
		_parent.move_and_slide()
		_parent.rotate_sprite(_direction)


#endregion

#region API


#region Chain functions
## Sets the speed of the entity it's attached to (in px/s) [br]
## The default speed is 75 px
func set_speed(value: float) -> MovementComponent:
	speed = value
	return self


## Sets the movement smoothness of the entity it's attached to [br]
## The default movement smoothness is 10
func set_smoothness(value: float) -> MovementComponent:
	movement_smoothness = value
	return self


## Sets the approach threshold of the entity it's attached to [br]
## The default approach threshold is 2 px
func set_approach_threshold(value: float) -> MovementComponent:
	approach_threshold = value
	return self


#endregion


func move_to_coord(to: Vector4i) -> void:
	GlobalLogger.write_to_logs(_parent, "Moving to coords %v..." % to)
	var from: Vector4i = (
		_local_position if ticking else GridUtils.world_coord_to_chunk_coord(_parent.position)
	)
	_update_path(from, to)
	ticking = true


func stop_moving() -> void:
	GlobalLogger.write_to_logs(_parent, "Stopped moving")
	ticking = false
	_parent.velocity = Vector2.ZERO

## Returns the local ([Vector4i]) position of its [BaseEntity] owner
func get_local_position() -> Vector4i:
	return GridUtils.world_coord_to_chunk_coord(_parent.position)


func is_moving() -> bool:
	return _parent.velocity != Vector2.ZERO


func set_path(path: PackedVector4Array) -> void:
	GlobalLogger.write_to_logs(_parent, "Set path as " + str(path))
	_path = path
	_current_step = 0
	var current_position := GridUtils.world_coord_to_chunk_coord(_parent.position)
	if not _path.is_empty() and Vector4i(_path[0]) == current_position:
		_current_step = 1

	if _path.is_empty():
		push_warning("No path found for %s to target" % [_parent.name])
		return

	if _current_step >= _path.size():
		_path.clear()
		_parent.velocity = Vector2.ZERO
		arrived_at_destination.emit()
		ticking = false
		return

	ticking = true


#endregion

#region helpers


func _update_path(from: Vector4i, to: Vector4i) -> void:
	_astar.request_path(from, to, set_path)

#endregion
