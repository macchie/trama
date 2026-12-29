extends "res://tests/trama_test.gd"
## TramaBackground's reduced-quality mode (off-screen viewport).


func test_quality_switch() -> void:
	var bg := TramaBackground.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(bg)
	bg.size = Vector2(1000, 500)
	# "fog" is a flat 2D style, so only render_scale applies here
	bg.apply({"style": "fog"}, true)
	bg.set_quality(0.5, 30)
	check(bg._vp != null, "reduced quality draws off screen")
	eq(bg._vp.size, Vector2i(500, 250), "at half resolution")
	eq(bg._a.get_parent(), bg._vp, "layers moved into the viewport")
	bg.size = Vector2(800, 400)
	eq(bg._vp.size, Vector2i(400, 200), "follows resizes")
	bg.apply({"style": "gradient"}, true)
	check(bg._a.material != null, "still applies moods")
	bg.set_quality(1.0, 0)
	check(bg._vp == null, "full quality draws directly again")
	eq(bg._a.get_parent(), bg, "layers back on the control")
	bg.queue_free()


func test_3d_reduced_resolution() -> void:
	var bg := TramaBackground.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(bg)
	bg.size = Vector2(1000, 500)
	# a flat 2D style at full quality draws directly on screen
	bg.apply({"style": "fog"}, true)
	check(bg._vp == null, "2D style draws directly at full quality")
	# a raymarched 3D style forces the off-screen viewport even at full quality
	bg.apply({"style": "peaks"}, true)
	check(bg._vp != null, "3D style renders off screen")
	eq(bg._vp.size, Vector2i(600, 300), "3D style at 0.6 resolution")
	eq(bg._a.get_parent(), bg._vp, "layers moved into the viewport")
	# switching back to a 2D style restores full-resolution direct drawing
	bg.apply({"style": "fog"}, true)
	check(bg._vp == null, "2D style restores direct drawing")
	eq(bg._a.get_parent(), bg, "layers back on the control")
	bg.queue_free()


func test_audio_chunks() -> void:
	eq(TramaAudio.frames_to_render(100), 0, "waits for a worthwhile chunk")
	eq(TramaAudio.frames_to_render(1000), 1000, "renders what is free")
	eq(TramaAudio.frames_to_render(100000), TramaAudio.MAX_CHUNK, "caps a catch-up")
