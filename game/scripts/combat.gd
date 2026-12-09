extends Node
## Melee and damage system.
##
## V10 gives M01 "low-pressure human encounter" and later missions "multi-stage combat, leverage strike".
## This provides the shared substrate: attacks with wind-up, an active window, and recovery; hit detection
## by distance and facing arc; stagger; and health with i-frames so one enemy cannot chain-stun the player.
##
## Deliberately not a physics raycast against animation notifies: the combat here is driven by explicit
## timers so it is deterministic and testable headlessly, which matters more at this stage than swing
## precision. Timing values are exported so they can be tuned without touching logic.

signal hit_landed(attacker: Node, target: Node, damage: int)
signal entity_died(entity: Node)

const ATTACK_WINDUP := 0.14
const ATTACK_ACTIVE := 0.12
const ATTACK_RECOVER := 0.26
const ATTACK_RANGE := 2.0
const ATTACK_ARC_DEG := 70.0
const IFRAMES := 0.35


## Attach as a child of any entity with `health` and `global_position`.
class Fighter:
	extends Node
	var health: int = 100
	var max_health: int = 100
	var damage: int = 18
	var staggered: float = 0.0
	var _iframe: float = 0.0
	var attacking: bool = false
	var _phase: String = ""
	var _t: float = 0.0
	var owner_node: Node3D
	var cb := {}

	func _init(owner_3d: Node3D, callbacks: Dictionary):
		owner_node = owner_3d
		cb = callbacks

	func _process(delta: float) -> void:
		if _iframe > 0.0:
			_iframe -= delta
		if staggered > 0.0:
			staggered -= delta
		if attacking:
			_t += delta
			match _phase:
				"windup":
					if _t >= ATTACK_WINDUP:
						_phase = "active"
						_t = 0.0
						_do_hit()
				"active":
					if _t >= ATTACK_ACTIVE:
						_phase = "recover"
						_t = 0.0
				"recover":
					if _t >= ATTACK_RECOVER:
						attacking = false
						_phase = ""

	func can_attack() -> bool:
		return not attacking and staggered <= 0.0 and health > 0

	func start_attack() -> bool:
		if not can_attack():
			return false
		attacking = true
		_phase = "windup"
		_t = 0.0
		if cb.has("on_attack_start"):
			cb["on_attack_start"].call()
		return true

	func _do_hit() -> void:
		if not cb.has("on_hit"):
			return
		cb["on_hit"].call(owner_node, damage, ATTACK_RANGE, ATTACK_ARC_DEG)

	func take_damage(amount: int) -> int:
		if _iframe > 0.0 or health <= 0:
			return 0
		health = max(0, health - amount)
		_iframe = IFRAMES
		staggered = 0.22
		attacking = false
		_phase = ""
		if cb.has("on_damaged"):
			cb["on_damaged"].call(amount, health)
		if health <= 0 and cb.has("on_died"):
			cb["on_died"].call()
		return amount

	func heal(amount: int) -> void:
		health = min(max_health, health + amount)

	func is_dead() -> bool:
		return health <= 0


## True when `target` is within `range` of `from` and inside the facing arc.
static func in_arc(from: Node3D, facing: Vector3, target: Node3D, range_m: float,
		arc_deg: float) -> bool:
	if from == null or target == null:
		return false
	var to := target.global_position - from.global_position
	var dist := to.length()
	if dist > range_m:
		return false
	if dist < 0.001:
		return true
	var f := facing
	f.y = 0.0
	var t := to
	t.y = 0.0
	if f.length() < 0.001 or t.length() < 0.001:
		return true
	return rad_to_deg(f.normalized().angle_to(t.normalized())) <= arc_deg * 0.5
