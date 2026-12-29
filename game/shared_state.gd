class_name SharedState
extends RefCounted
## Keeps everything that the SyncedNodes list in synced() the same for every player.
##
## The host only sends what has changed. An update can get lost on the way, so a change is
## sent three times in a row. Besides that every property gets its turn every few seconds,
## changed or not.

## How many more times a change is sent.
const REPEATS := 2
## Stands behind the last property of an update.
const END := 255

var _nodes: Array[SyncedNode] = []
var _names: Array[StringName] = []
var _types := PackedInt32Array()
## Host only: the value that was sent last, and how many more times it has to be sent.
var _sent: Array[PackedByteArray] = []
var _left := PackedByteArray()
var _turn := 0


func _init(nodes: Array[SyncedNode]) -> void:
	for node in nodes:
		for property in node.synced():
			_nodes.append(node)
			_names.append(property)
			_types.append(typeof(node.get(property)))
			_sent.append(PackedByteArray())
	_left.resize(_names.size())


## Host: adds everything that the others do not know yet.
func write_changes(news: Message) -> void:
	_turn = (_turn + 1) % _names.size()
	var value := Message.new()
	for i in _names.size():
		value.clear()
		value.put_value(_nodes[i].get(_names[i]))
		if value.data_array != _sent[i]:
			_sent[i] = value.data_array
			_left[i] = REPEATS + 1
		if _left[i] > 0 or i == _turn:
			_left[i] = maxi(_left[i] - 1, 0)
			news.put_u8(i)
			news.put_data(_sent[i])
	news.put_u8(END)


## Host: everything, for somebody who has just arrived.
func write_all(news: Message) -> void:
	for i in _names.size():
		news.put_u8(i)
		news.put_value(_nodes[i].get(_names[i]))
	news.put_u8(END)


func write_nothing(news: Message) -> void:
	news.put_u8(END)


## Everyone else.
func read(news: Message) -> void:
	var i := news.get_u8()
	while i < _names.size() and news.get_available_bytes() > 0:
		var value: Variant = news.get_value(_types[i])
		if _names[i] not in _nodes[i].known_here():
			_nodes[i].set(_names[i], value)
		i = news.get_u8()
