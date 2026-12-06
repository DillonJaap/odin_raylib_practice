package main

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

PLAYER_SPEED :: 2.5
BULLET_SPEED :: 5
MAX_BULLETS :: 256

Direction :: enum {
	North,
	South,
	East,
	West,
}

Bullet :: struct {
	position : rl.Vector2,
	direction: Direction,
	is_firing: bool,
}

State :: struct {
	player_position: rl.Vector2,
	bullets        : [MAX_BULLETS]Bullet,
}

HALF_SQRT_TWO: f32 : math.SQRT_TWO / 2


main :: proc() {
	rl.InitWindow(1280, 700, "Odin + Raylib")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)

	is_outside_bounds :: proc(v: rl.Vector2) -> bool {
		return(
			v.x < 0 ||
			v.x > f32(rl.GetScreenWidth()) ||
			v.y < 0 ||
			v.y > f32(rl.GetScreenHeight()) \
		)
	}

	state := State {
		player_position = {0, 0},
	}
	state.bullets[0] = Bullet {
		position  = state.player_position,
		direction = .South,
		is_firing = true,
	}

	for !rl.WindowShouldClose() {
		rl.BeginDrawing()
		defer rl.EndDrawing()

		{ 	// draw
			rl.ClearBackground(rl.BLUE)
			rl.DrawCircleV(state.player_position, 10, rl.GOLD)

			for bullet in state.bullets {
				if !bullet.is_firing {
					continue
				}

				rl.DrawCircleV(bullet.position, 2, rl.GREEN)
			}
		}

		{ 	// Handle Input
			switch {
			// Diagnals
			case rl.IsKeyDown(.LEFT) && rl.IsKeyDown(.UP):
				state.player_position += {-HALF_SQRT_TWO, -HALF_SQRT_TWO} * PLAYER_SPEED
				break
			case rl.IsKeyDown(.LEFT) && rl.IsKeyDown(.DOWN):
				state.player_position += {-HALF_SQRT_TWO, HALF_SQRT_TWO} * PLAYER_SPEED
				break
			case rl.IsKeyDown(.RIGHT) && rl.IsKeyDown(.UP):
				state.player_position += {HALF_SQRT_TWO, -HALF_SQRT_TWO} * PLAYER_SPEED
				break
			case rl.IsKeyDown(.RIGHT) && rl.IsKeyDown(.DOWN):
				state.player_position += {HALF_SQRT_TWO, HALF_SQRT_TWO} * PLAYER_SPEED
				break

			// Normal
			case rl.IsKeyDown(.LEFT): state.player_position += {-1, 0} * PLAYER_SPEED
			case rl.IsKeyDown(.RIGHT): state.player_position += {1, 0} * PLAYER_SPEED
			case rl.IsKeyDown(.UP): state.player_position += {0, -1} * PLAYER_SPEED
			case rl.IsKeyDown(.DOWN): state.player_position += {0, 1} * PLAYER_SPEED

			}

			// attack
			if rl.IsKeyPressed(.SPACE) {
				for &bullet in state.bullets {
					if bullet.is_firing {
						continue
					}
					bullet = Bullet{state.player_position, .West, true}
					break
				}
			}
		}

		// handle bullets
		count := 0
		for &bullet in state.bullets {
			count += 1
			if !bullet.is_firing {
				continue
			}

			if is_outside_bounds(bullet.position) {
				bullet.is_firing = false
				continue
			}

			switch bullet.direction {
			case .North: bullet.position += {0, -1} * BULLET_SPEED
			case .South: bullet.position += {0, 1} * BULLET_SPEED
			case .East: bullet.position += {1, 0} * BULLET_SPEED
			case .West: bullet.position += {-1, 0} * BULLET_SPEED
			}
		}
	}


}
