package main

import rl "vendor:raylib"

main :: proc() {
	rl.InitWindow(1280, 700, "Odin + Raylib")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)

	for !rl.WindowShouldClose() {
		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(rl.BLUE)
	}
}
