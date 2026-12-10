@tool
extends Resource

enum Ornament { LINTEL, ARCH, PEDIMENT, SEGMENTAL }

@export var id: StringName
@export var ornament := Ornament.LINTEL
@export var rusticated := false
@export var pilasters := false
@export var brackets := false
@export var weathering := 0.7
