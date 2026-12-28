extends RefCounted
class_name BinaryHeap
## A simple binary heap for quick selection of smallest/biggest/custom value

var heap: Array = []

## Adds an element to the heap, no bubbling down
func append(element: Variant) -> void:
	heap.append(element)

## Gets the first element of the heap. For example, if it's an int heap it gets the smallest number
func get_front() -> Variant:
	return heap[0]

## Same as [method get_front], but also deletes said item
func pop_front() -> Variant:
	return heap.pop_front()

## Gets the last element of the heap
func get_back() -> Variant:
	return heap[-1]

## Same as [method get_back], but also deletes said item
func pop_back() -> Variant:
	return heap.pop_back()

## Moves the last element of the heap to index 0 and vice versa
func move_last_to_front() -> void:
	if heap.is_empty():
		return
	heap[0] = heap[-1]

## Returns true if the heap has 0 elements
func is_empty() -> bool:
	return heap.is_empty()

## Returns the number of elements in the heap
func size() -> int:
	return heap.size()

## Erases all elements of the heap, making it empty
func clear() -> void:
	heap.clear()


## Sorts the heap using a custom Callable.[br][br]
## func is called as many times as necessary, receiving two heap elements as arguments.
## The function should return true if the first element should be bubbled up, otherwise it should return false.
## This is typically called after appending an element (see [method append])
func bubble_up_heap_custom(function: Callable) -> void:
	if is_empty():
		return
	var current_index: int = heap.size() - 1
	@warning_ignore_start("integer_division")
	while not current_index == 0:
		var parent_index: int = (current_index - 1) / 2
		if not function.call(heap[current_index], heap[parent_index]):
			break
		var temp_parent: Variant = heap[parent_index]
		heap[parent_index] = heap[current_index]
		heap[current_index] = temp_parent
		current_index = parent_index
	@warning_ignore_restore("integer_division")


## Sorts the heap using a custom Callable.[br][br]
## func is called as many times as necessary, receiving two heap elements as arguments.
## The function should return true if the first element should be bubbled up, otherwise it should return false.
## This is typically called after removing the first element (see [method pop_front])
func bubble_down_heap_custom(function: Callable) -> void:
	if is_empty():
		return
	var current_index: int = 0
	while current_index * 2 + 1 < heap.size():
		var left: int = current_index * 2 + 1
		var right: int = current_index * 2 + 2
		var has_right: bool = right < heap.size()
		var best_child_index := left
		if has_right and function.call(heap[right], heap[left]):
			best_child_index = right
		if not function.call(heap[best_child_index], heap[current_index]):
			break
		var temp_child: Variant = heap[best_child_index]
		heap[best_child_index] = heap[current_index]
		heap[current_index] = temp_child
		current_index = best_child_index

## Sorts the heap in ascending order, so that the smallest element ends up at index 0[br]
## This is typically called after appending an element (see [method append])
func bubble_up_heap() -> void:
	bubble_up_heap_custom(func(a: int, b: int) -> bool: return a < b)

## Sorts the heap in ascending order, so that the smallest element ends up at index 0[br]
## This is typically called after removing the first element (see [method pop_front])
func bubble_down_heap() -> void:
	bubble_down_heap_custom(func(a: int, b: int) -> bool: return a > b)
