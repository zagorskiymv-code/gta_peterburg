extends Resource

enum Kind { BREAKDOWN, COLLISION, PURSE, QUARREL, THEFT, CHASE, DOG, MERCHANT, HORSE, MUSICIAN, LETTER, FIRE }

@export var kind: Kind
@export var title: String
@export var action: String
@export var aid: String
@export var resolutions: PackedStringArray
@export var duration := 28
@export var public_notice := true
