extends Node

signal equipped_changed(definition: Definition, slot: int)
signal state_changed
signal weapon_attack_requested(definition: Definition, direction: Vector3)
signal ammunition_changed

const Definition = preload("res://scripts/items/weapon_definition.gd")
const Inventory = preload("res://scripts/items/weapon_inventory.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const SAVE_SECTION := "inventory"
const SAVE_VERSION := 2
const KNIFE_TRANSITION := 0.22
const SLOT_ACTIONS := [&"equip_fists", &"equip_pistol", &"equip_rifle", &"equip_knife", &"equip_rapier", &"equip_sword", &"equip_epee"]

var active_slot: int = Definition.Slot.FISTS
var equipped: Definition
var _inventory: Inventory
var _visual: Visual
var _model: Node3D
var _stowed: Dictionary[int, Node3D] = {}
var _suspended: Dictionary[StringName, bool] = {}
var _loading := false
var _knife_time := 0.0
var _knife_start := Transform3D.IDENTITY
var _knife_in_hand: Node3D
var _knife_lowering: Node3D


func configure(inventory: Inventory, visual: Visual) -> void:
	_inventory = inventory
	_visual = visual
	_inventory.contents_changed.connect(_refresh_inventory)
	_inventory.ammo_changed.connect(_on_ammo_changed)


func is_unarmed() -> bool:
	return equipped == null


func selection_enabled() -> bool:
	return _suspended.is_empty() and can_process()


func set_suspended(reason: StringName, suspended: bool) -> void:
	if suspended:
		_suspended[reason] = true
	else:
		_suspended.erase(reason)
	if _model:
		_model.visible = _suspended.is_empty()
	_update_stowed_visibility()


func handle_selection(event: InputEvent) -> bool:
	for slot in SLOT_ACTIONS.size():
		if event.is_action_pressed(SLOT_ACTIONS[slot]):
			if selection_enabled() and slot >= Definition.Slot.RAPIER:
				for item in _inventory.catalog:
					if item and item.slot == slot:
						_inventory.grant(item.id)
						break
			select_slot(slot)
			return true
	if event.is_action_pressed(&"equip_next"):
		cycle(1)
		return true
	if event.is_action_pressed(&"equip_previous"):
		cycle(-1)
		return true
	# macOS can deliver Shift + vertical scroll as horizontal wheel events.
	if event is InputEventMouseButton and event.pressed and not event.canceled \
			and (event.shift_pressed or Input.is_action_pressed(&"sprint")):
		if event.button_index in [MOUSE_BUTTON_WHEEL_RIGHT, MOUSE_BUTTON_WHEEL_LEFT]:
			cycle(1 if event.button_index == MOUSE_BUTTON_WHEEL_RIGHT else -1)
			return true
	return false


func select_slot(slot: int) -> bool:
	if not selection_enabled() or slot < Definition.Slot.FISTS or slot >= SLOT_ACTIONS.size():
		return false
	var definition := _inventory.weapon_in(slot)
	if slot != Definition.Slot.FISTS and definition == null:
		return false
	if _equip(definition):
		state_changed.emit()
	return true


func cycle(direction: int) -> void:
	if not selection_enabled() or direction == 0:
		return
	var step := 1 if direction > 0 else -1
	for offset in range(1, SLOT_ACTIONS.size()):
		if select_slot(posmod(active_slot + offset * step, SLOT_ACTIONS.size())):
			return


## Returns true when the equipped item owns primary input, even if its attack
## has yet to be implemented. The caller only falls back to fists on false.
func request_weapon_attack(direction: Vector3) -> bool:
	if is_unarmed():
		return false
	if selection_enabled():
		weapon_attack_requested.emit(equipped, direction)
	return true


func held_model() -> Node3D:
	return _model


func animate_knife(delta: float) -> void:
	if _knife_time <= 0.0:
		return
	_knife_time = maxf(0.0, _knife_time - delta)
	var weight := smoothstep(KNIFE_TRANSITION, 0.0, _knife_time)
	if is_instance_valid(_knife_in_hand):
		var destination := _visual.weapon_grip_transform() * equipped.grip
		_knife_in_hand.transform = _visual.weapon_grip_transform().affine_inverse() * _knife_start.interpolate_with(destination, weight)
	elif is_instance_valid(_knife_lowering):
		var socket := _knife_lowering.get_parent() as Node3D
		_knife_lowering.transform = socket.global_transform.affine_inverse() * _knife_start.interpolate_with(socket.global_transform, weight)


func align_knife(facing: Vector3, aim: float) -> void:
	if _knife_time <= 0.0:
		_model.basis = knife_ready_basis(_visual.weapon_grip_transform().basis, facing, aim)


func knife_ready_basis(wrist: Basis, facing: Vector3, aim: float) -> Basis:
	var blade_direction := (facing + Vector3.UP * lerpf(-0.58, 0.43, aim)).normalized()
	return wrist.inverse() * Basis.looking_at(blade_direction).rotated(blade_direction, -0.22)


func align_firearm(orientation: Basis) -> void:
	if _model:
		_model.basis = _visual.elbows[1].global_basis.orthonormalized().inverse() * orientation * equipped.grip.basis


func restore_from(file: ConfigFile) -> void:
	var version: Variant = file.get_value(SAVE_SECTION, "version", 0)
	_loading = true
	var valid: bool = version is int and version in [1, SAVE_VERSION]
	_inventory.restore_ids(file.get_value(SAVE_SECTION, "owned", PackedStringArray()) if valid else PackedStringArray())
	_inventory.restore_ammo(file.get_value(SAVE_SECTION, "ammo", {}) if valid else {})
	var slot: Variant = file.get_value(SAVE_SECTION, "active_slot", 0) if valid else 0
	_equip(_inventory.weapon_in(slot) if slot is int else null)
	_refresh_stowed()
	_loading = false


func write_to(file: ConfigFile) -> bool:
	var version: Variant = file.get_value(SAVE_SECTION, "version", 0)
	if not version is int or version not in [0, 1, SAVE_VERSION]:
		return false
	file.set_value(SAVE_SECTION, "version", SAVE_VERSION)
	file.set_value(SAVE_SECTION, "owned", _inventory.owned_ids())
	file.set_value(SAVE_SECTION, "active_slot", active_slot)
	file.set_value(SAVE_SECTION, "ammo", _inventory.ammo_snapshot())
	return true


func _refresh_inventory() -> void:
	if not _loading:
		_equip(_inventory.weapon_in(active_slot))
		_refresh_stowed()
		state_changed.emit()


func _on_ammo_changed() -> void:
	ammunition_changed.emit()
	if not _loading:
		state_changed.emit()


func _equip(definition: Definition) -> bool:
	if equipped == definition:
		return false
	var knife := _stowed.get(Definition.Slot.KNIFE) as Node3D
	var was_holding_knife := equipped and equipped.slot == Definition.Slot.KNIFE and _model and _model.has_node("BladeTip")
	_knife_time = 0.0
	_knife_in_hand = null
	_knife_lowering = null
	if knife:
		knife.transform = Transform3D.IDENTITY
		if was_holding_knife:
			_knife_start = _model.global_transform
			_knife_lowering = knife
			_knife_time = KNIFE_TRANSITION
	equipped = definition
	active_slot = definition.slot if definition else Definition.Slot.FISTS
	if _model:
		_model.get_parent().remove_child(_model)
		_model.queue_free()
		_model = null
	if definition != null and definition.model != null and definition.model.can_instantiate():
		var socket := _visual.right_hand_equipment_socket()
		if socket != null:
			var instance := definition.model.instantiate()
			_model = instance as Node3D
			if _model:
				_model.transform = definition.grip
				_model.visible = _suspended.is_empty()
				socket.add_child(_model)
			else:
				instance.free()
	if knife and active_slot == Definition.Slot.KNIFE and _model and _model.has_node("BladeTip"):
		_knife_start = knife.global_transform
		_knife_in_hand = _model
		_knife_time = KNIFE_TRANSITION
	_update_stowed_visibility()
	animate_knife(0.0)
	equipped_changed.emit(equipped, active_slot)
	return true


func _refresh_stowed() -> void:
	for slot in range(1, Definition.Slot.KNIFE + 1):
		var definition := _inventory.weapon_in(slot)
		var current := _stowed.get(slot) as Node3D
		if current and (definition == null or current.get_meta(&"weapon_id") != definition.id):
			current.hide()
			current.queue_free()
			_stowed.erase(slot)
			current = null
		if current == null and definition and definition.model and definition.model.can_instantiate():
			var socket := _visual.stowed_equipment_socket(slot)
			if socket:
				var instance := definition.model.instantiate()
				var prop := instance as Node3D
				if not prop:
					instance.free()
					continue
				prop.set_meta(&"weapon_id", definition.id)
				socket.add_child(prop)
				_stowed[slot] = prop
	_visual.set_sidearm_carriers(_inventory.weapon_in(Definition.Slot.PISTOL) != null,
			_inventory.weapon_in(Definition.Slot.KNIFE) != null)
	_update_stowed_visibility()


func _update_stowed_visibility() -> void:
	for slot in _stowed:
		_stowed[slot].visible = _suspended.is_empty() and slot != active_slot
