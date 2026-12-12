extends Node
signal received(message: Dictionary)
signal disconnected
var session := "test"
var origin := "http://test"
var sent: Array[Dictionary] = []
func send_action(kind: String, data := {}) -> String:
	sent.append({"type": kind, "payload": data})
	return str(sent.size())
func close_socket() -> void:
	pass
