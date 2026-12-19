extends Node
class_name Inventory

## The items picked up this run, as stack counts. Cleared when a run starts.

signal changed

var counts := {}
## Pickup order, for the HUD row.
var order: Array[String] = []


func add(id: String) -> void:
	if not counts.has(id):
		order.append(id)
	counts[id] = int(counts.get(id, 0)) + 1
	changed.emit()


func count(id: String) -> int:
	return int(counts.get(id, 0))


func reset() -> void:
	counts.clear()
	order.clear()
	changed.emit()
