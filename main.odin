package main

import "core:math"
import "core:math/rand"
import rl "vendor:raylib"

PLAYER_SPEED :: 4
BULLET_SPEED :: 30
BULLET_SIZE :: 4
MAX_BULLETS :: 64
MAX_ENEMIES :: 128
RELOAD_TIME :: 4 // timed in frames
PLAYER_SIZE_TIME :: 80
HALF_SQRT_TWO: f32 : math.SQRT_TWO / 2

// enemy consts
ENEMY_SWITCH_DIRECTION_TIME :: 20

Direction :: enum {
	North,
	South,
	East,
	West,
	NorthWest,
	NorthEast,
	SouthWest,
	SouthEast,
}

direction_vectors := [Direction]rl.Vector2 {
	.North     = {0, -1},
	.South     = {0, 1},
	.East      = {1, 0},
	.West      = {-1, 0},
	.NorthWest = {-HALF_SQRT_TWO, -HALF_SQRT_TWO},
	.NorthEast = {HALF_SQRT_TWO, -HALF_SQRT_TWO},
	.SouthWest = {-HALF_SQRT_TWO, HALF_SQRT_TWO},
	.SouthEast = {HALF_SQRT_TWO, HALF_SQRT_TWO},
}

Bullet :: struct {
	position : rl.Vector2,
	direction: Direction,
	is_firing: bool,
}

Controls :: struct {
	shoot_west : rl.KeyboardKey,
	shoot_east : rl.KeyboardKey,
	shoot_north: rl.KeyboardKey,
	shoot_south: rl.KeyboardKey,
	move_west  : rl.KeyboardKey,
	move_east  : rl.KeyboardKey,
	move_north : rl.KeyboardKey,
	move_south : rl.KeyboardKey,
}

Enemy :: struct {
	health                 : int,
	size                   : f32,
	color                  : rl.Color,
	is_active              : bool,
	position               : rl.Vector2,
	speed                  : f32,
	direction              : rl.Vector2,
	switch_direction_ticker: TickerHandle,
}

EnemyType :: enum {
	Basic,
	Evil,
}

Enemies := [EnemyType]Enemy {
	.Basic = {health = 5, size = 14, speed = 2, color = rl.VIOLET},
	.Evil = {health = 20, size = 10, speed = 6, color = rl.RED},
}

State :: struct {
	controls        : Controls,

	// player
	player_position : rl.Vector2,
	player_rotation : f32,
	player_size     : f32,
	player_color    : rl.Color,
	can_shoot_ticker: TickerHandle,
	size_ticker     : TickerHandle,
	is_growing      : bool,

	// other entities
	bullets         : [MAX_BULLETS]Bullet,
	enemies         : [MAX_ENEMIES]Enemy,
}

// Game state is statically allocated
state: State

main :: proc() {
	rl.InitWindow(1280, 700, "Odin + Raylib")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)


	// initialize game state
	state = State {
		player_position = {f32(rl.GetScreenWidth() / 2), f32(rl.GetScreenHeight() / 2)},
		player_size = 20,
		player_color = rl.GOLD,
		is_growing = true,
		size_ticker = new_ticker(PLAYER_SIZE_TIME),
		can_shoot_ticker = new_ticker(RELOAD_TIME),
		controls = Controls {
			move_west = .M,
			move_east = .K,
			move_north = .V,
			move_south = .C,
			shoot_west = .F,
			shoot_east = .H,
			shoot_north = .P,
			shoot_south = .D,
		},
	}

	spawn_enemy(.Basic)
	spawn_enemy(.Basic)
	spawn_enemy(.Basic)
	spawn_enemy(.Evil)


	for !rl.WindowShouldClose() {
		rl.BeginDrawing()
		defer rl.EndDrawing()

		{ 	// draw
			rl.ClearBackground(rl.BLUE)

			// draw bullets
			for bullet in state.bullets {
				bullet.is_firing or_continue
				rl.DrawCircleV(bullet.position, BULLET_SIZE, rl.GREEN)
			}

			// draw player
			rl.DrawPoly(
				center = state.player_position,
				sides = 5,
				radius = state.player_size,
				rotation = state.player_rotation,
				color = state.player_color,
			)

			// draw enemies
			for enemy in state.enemies {
				enemy.is_active or_continue
				rl.DrawCircleV(enemy.position, enemy.size, enemy.color)
			}
		}

		{ 	// Handle Input

			// swap controls
			if rl.IsKeyPressed(.TAB) {
				state.controls = Controls {
					shoot_west  = .LEFT,
					shoot_east  = .RIGHT,
					shoot_north = .UP,
					shoot_south = .DOWN,
					move_east   = .D,
					move_west   = .A,
					move_north  = .W,
					move_south  = .S,
				}
			}

			// movement
			switch {
			// Diagnals
			case rl.IsKeyDown(state.controls.move_east) && rl.IsKeyDown(state.controls.move_north):
				state.player_position += direction_vectors[.NorthEast] * PLAYER_SPEED
			case rl.IsKeyDown(state.controls.move_east) && rl.IsKeyDown(state.controls.move_south):
				state.player_position += direction_vectors[.SouthEast] * PLAYER_SPEED
			case rl.IsKeyDown(state.controls.move_west) && rl.IsKeyDown(state.controls.move_north):
				state.player_position += direction_vectors[.NorthWest] * PLAYER_SPEED
			case rl.IsKeyDown(state.controls.move_west) && rl.IsKeyDown(state.controls.move_south):
				state.player_position += direction_vectors[.SouthWest] * PLAYER_SPEED

			// Normal
			case rl.IsKeyDown(state.controls.move_east):
				state.player_position += direction_vectors[.East] * PLAYER_SPEED
			case rl.IsKeyDown(state.controls.move_west):
				state.player_position += direction_vectors[.West] * PLAYER_SPEED
			case rl.IsKeyDown(state.controls.move_north):
				state.player_position += direction_vectors[.North] * PLAYER_SPEED
			case rl.IsKeyDown(state.controls.move_south):
				state.player_position += direction_vectors[.South] * PLAYER_SPEED

			}

			// shoot a bullet
			if ticked(state.can_shoot_ticker) {
				// determin direction
				shoot_direction: Maybe(Direction)
				switch {
				// ordinal
				case rl.IsKeyDown(state.controls.shoot_north) &&
					 rl.IsKeyDown(state.controls.shoot_west):
					shoot_direction = .NorthWest
				case rl.IsKeyDown(state.controls.shoot_north) &&
					 rl.IsKeyDown(state.controls.shoot_east):
					shoot_direction = .NorthEast
				case rl.IsKeyDown(state.controls.shoot_south) &&
					 rl.IsKeyDown(state.controls.shoot_west):
					shoot_direction = .SouthWest
				case rl.IsKeyDown(state.controls.shoot_south) &&
					 rl.IsKeyDown(state.controls.shoot_east):
					shoot_direction = .SouthEast

				// cardinal
				case rl.IsKeyDown(state.controls.shoot_west): shoot_direction = .West
				case rl.IsKeyDown(state.controls.shoot_east): shoot_direction = .East
				case rl.IsKeyDown(state.controls.shoot_north): shoot_direction = .North
				case rl.IsKeyDown(state.controls.shoot_south): shoot_direction = .South

				}

				// shoot the bullet
				if dir, ok := shoot_direction.?; ok {
					for &bullet in state.bullets {
						if bullet.is_firing do continue
						bullet = Bullet{state.player_position, dir, true}
						break
					}
				}
			}
		}

		{ 	// handle bullets
			count := 0

			// do collision detection 8 times per frame to avoid bullets passing through enemies
			for _ in 0 ..< 8 {
				// move bullets
				for &bullet in state.bullets {
					count += 1
					if !bullet.is_firing {
						continue
					}

					if is_outside_bounds(bullet.position) {
						bullet.is_firing = false
						continue
					}
					bullet.position += direction_vectors[bullet.direction] * (BULLET_SPEED / 8)
				}

				// handle collisions with enemies
				for &bullet in state.bullets {
					bullet.is_firing or_continue
					for &enemy in state.enemies {
						enemy.is_active or_continue
						if is_colliding(enemy.position, bullet.position, enemy.size, BULLET_SIZE) {
							bullet.is_firing = false
							enemy.health -= 1
							if enemy.health <= 0 do enemy.is_active = false
						}
					}
				}

			}
		}

		{ 	// handle enemies
			for &enemy in state.enemies {
				enemy.is_active or_continue
				enemy.position += enemy.direction * enemy.speed

				if is_outside_or_touching_bounds(enemy.position) {
					reset(enemy.switch_direction_ticker)
					enemy.direction *= -1
				}

				if ticked(enemy.switch_direction_ticker) {
					enemy.direction = direction_vectors[rand.choice_enum(Direction)]
				}

			}
		}

		{ 	// handle player
			state.player_rotation += 0.3
			if state.player_rotation > 360 do state.player_rotation = 0


			// size
			if state.is_growing {
				state.player_size += 0.05
			} else {
				state.player_size -= 0.05
			}
			if ticked(state.size_ticker) {
				state.is_growing = !state.is_growing
			}
		}

		{ 	// handle collisions
			for &enemy in state.enemies {
				enemy.is_active or_continue
				if is_colliding(
					enemy.position,
					state.player_position,
					enemy.size,
					state.player_size,
				) {
					state.player_color = rl.RED
				}

				for &bullet in state.bullets {
					bullet.is_firing or_continue
					if is_colliding(enemy.position, bullet.position, enemy.size, BULLET_SIZE) {
						bullet.is_firing = false
						enemy.health -= 1
						if enemy.health <= 0 do enemy.is_active = false
					}
				}
			}
		}

		// timers
		tick_timers()
	}
}

spawn_enemy :: proc(type: EnemyType) {
	for &enemy in state.enemies {
		(!enemy.is_active) or_continue

		enemy = Enemies[type]
		enemy.is_active = true
		enemy.position = {
			rand.float32_range(5, f32(rl.GetScreenWidth()) - 5),
			rand.float32_range(5, f32(rl.GetScreenHeight()) - 5),
		}
		enemy.switch_direction_ticker = new_ticker(
			ENEMY_SWITCH_DIRECTION_TIME,
			ENEMY_SWITCH_DIRECTION_TIME,
		)
		return
	}
}

is_outside_bounds :: proc(v: rl.Vector2) -> bool {
	return v.x < 0 || v.x > f32(rl.GetScreenWidth()) || v.y < 0 || v.y > f32(rl.GetScreenHeight())
}

is_outside_or_touching_bounds :: proc(v: rl.Vector2) -> bool {
	return(
		v.x <= 0 ||
		v.x >= f32(rl.GetScreenWidth()) ||
		v.y <= 0 ||
		v.y >= f32(rl.GetScreenHeight()) \
	)
}

is_colliding :: proc(a, b: rl.Vector2, radius_a, radius_b: f32) -> bool {
	distance := math.sqrt(math.abs(math.pow(a.x - b.x, 2)) + math.abs(math.pow(a.y - b.y, 2)))
	return distance < (radius_a + radius_b)
}
