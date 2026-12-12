extends SceneTree
## The dummy renderer has no real MultiMesh readback. Compare the serialized
## bytes *before* upload using nontrivial, deterministic transforms instead.
const Chunks := preload("res://scripts/world/city_render_chunks.gd")


func _initialize() -> void:
	var packets := []
	var expected := []
	var tasks := []
	var count := 0
	var failures := 0
	for size in [1, 27, 511, 512, 513, 1007, 2258, 8567]:
		var packet := Chunks.FacadePacket.new()
		var reference := PackedFloat32Array()
		for i in size:
			var basis := Basis(Vector3.UP, i * 0.015).rotated(Vector3.RIGHT, i * 0.37)
			basis = basis.scaled_local(Vector3(-1.5, i * 0.25 + 0.01, .45))
			var pose := Transform3D(basis, Vector3(-8 - i * 0.5, i * 0.2, 17.95))
			packet.poses.append(pose)
			for row in 3:
				reference.append(pose.basis.x[row])
				reference.append(pose.basis.y[row])
				reference.append(pose.basis.z[row])
				reference.append(pose.origin[row])
		count += size
		packets.append(packet)
		expected.append(reference.to_byte_array())
		if size < Chunks.PACK_MIN:
			packet.pack()
			tasks.append(-1)
		else:
			tasks.append(WorkerThreadPool.add_task(packet.pack))
	for i in packets.size():
		if tasks[i] >= 0 and WorkerThreadPool.wait_for_task_completion(tasks[i]) != OK:
			failures += 1
		if packets[i].buffer.to_byte_array() != expected[i]:
			failures += 1
	print("CITY STREAM BUFFERS: %d transforms, %d failures" % [count, failures])
	quit(int(failures > 0))
