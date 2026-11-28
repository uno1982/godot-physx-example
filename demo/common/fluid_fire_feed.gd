extends Node
# Sets a liquid stream on fire: each physics step, feeds a PhysXFlowPointEmitter3D with the positions of a
# PhysXParticleFluid3D's particles (every Nth one, at most max_points), so Flow fire and smoke come off the liquid
# wherever it is -- along the arc while it flies, and where it lands and pools. The emitter's temperature and fuel
# make each point burn; put the emitter at the world origin (the fluid's positions are in world space).

@export var fluid_path: NodePath
@export var emitter_path: NodePath
## The most points handed to Flow per step (the stream is subsampled evenly to stay under it).
@export var max_points := 3000

var _fluid: PhysXParticleFluid3D
var _emitter: PhysXFlowPointEmitter3D
var _points := PackedVector3Array()


func _ready() -> void:
	_fluid = get_node(fluid_path)
	_emitter = get_node(emitter_path)


func _physics_process(_delta: float) -> void:
	var all := _fluid.get_particle_positions()
	var n := all.size()
	if n == 0:
		_emitter.clear_points()
		return
	var stride := maxi(1, ceili(float(n) / float(max_points)))
	_points.resize(ceili(float(n) / float(stride)))
	var j := 0
	for i in range(0, n, stride):
		_points[j] = all[i]
		j += 1
	_points.resize(j)
	_emitter.set_points(_points)
