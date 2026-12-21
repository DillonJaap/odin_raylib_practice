package main

import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:strings"
import rl "vendor:raylib"

// math consts
HALF_SQRT_TWO: f32 : math.SQRT_TWO / 2

// array sizes
MAX_BULLETS :: 128
MAX_ENEMIES :: 128

// player
PLAYER_SPEED :: 4
BULLET_SPEED :: 45
BULLET_SIZE :: 4.5
DAMAGE_COOLDOWN_TIME :: 90 // 3 seconds
DAMAGE_FLASH_RATE :: 15
RELOAD_RATE :: 8 // timed in frames
PLAYER_SIZE_RATE :: 80

// Controller Deadzones
DEADZONE :: 0.1

// Extra gamepad mappings, embedded at compile time. Used to update GLFW's
// mappings at runtime (see the SetGamepadMappings call in main).
GAMEPAD_MAPPINGS :: #load("gamepad_mappings.txt", string)

// enemy consts
ENEMY_SWITCH_DIRECTION_TIME :: 5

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
	direction: rl.Vector2,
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
	.Basic = {health = 5, size = 16, speed = 2, color = rl.VIOLET},
	.Evil = {health = 10, size = 20, speed = 4, color = rl.RED},
}

PlayerState :: enum {
	Normal,
	Damaged,
}

Player :: struct {
	state              : PlayerState,
	health             : int,
	position           : rl.Vector2,
	rotation           : f32,
	size               : f32,
	color              : rl.Color,

	// tickers/timers
	damage_cooldown    : TimerHandle,
	can_shoot_ticker   : TickerHandle,
	size_ticker        : TickerHandle,
	damage_flash_ticker: TickerHandle,
	is_growing         : bool,
}

GameState :: struct {
	game_over: bool,
	controls : Controls,
	player   : Player,

	// other entities
	bullets  : [MAX_BULLETS]Bullet,
	enemies  : [MAX_ENEMIES]Enemy,
}

// Game state is statically allocated
game: GameState

main :: proc() {
	context.allocator = context.temp_allocator

	// Raylib setup
	rl.InitWindow(1280, 700, "Odin + Raylib")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)

	// Load extra gamepad mappings (see gamepad_mappings.txt). Some controllers
	// are not in GLFW's built-in database: they still show up in
	// IsGamepadAvailable, but every button/axis reads as 0 because GLFW has no
	// mapping for them. Mappings can only be updated after InitWindow.
	rl.SetGamepadMappings(strings.clone_to_cstring(GAMEPAD_MAPPINGS))

	// init assets
	gucky := new_sprite("./GuckyDownLeftAnimated.png", 10, 6)

	{ 	// initialize game state
		game = GameState {
			player = Player {
				health              = 7,
				position            = {
					f32(rl.GetScreenWidth() / 2),
					f32(rl.GetScreenHeight() / 2),
				},
				size                = 20,
				color               = rl.GOLD,
				is_growing          = true,
				// tickers/timers
				damage_cooldown     = new_timer(0),
				size_ticker         = new_ticker(PLAYER_SIZE_RATE),
				can_shoot_ticker    = new_ticker(RELOAD_RATE),
				damage_flash_ticker = new_ticker(DAMAGE_FLASH_RATE),
			},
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
	}


	for !rl.WindowShouldClose() {
		free_all(context.temp_allocator)

		rl.BeginDrawing()
		defer rl.EndDrawing()

		if game.game_over {
			rl.ClearBackground(rl.BLUE)
			game_over_text := strings.clone_to_cstring("Game Over")
			width := rl.MeasureText(game_over_text, 24)
			rl.DrawText(
				text = game_over_text,
				posX = rl.GetScreenWidth() / 2 - width / 2,
				posY = rl.GetScreenHeight() / 2,
				fontSize = 24,
				color = rl.RED,
			)
			continue
		}

		{ 	// Handle Input

			// swap controls
			if rl.IsKeyPressed(.TAB) {
				game.controls = Controls {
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

			// Keyboard
			if !rl.IsGamepadAvailable(0) {
				// movement
				switch {
				// Ordinals
				case rl.IsKeyDown(game.controls.move_east) &&
					 rl.IsKeyDown(game.controls.move_north):
					game.player.position += direction_vectors[.NorthEast] * PLAYER_SPEED
				case rl.IsKeyDown(game.controls.move_east) &&
					 rl.IsKeyDown(game.controls.move_south):
					game.player.position += direction_vectors[.SouthEast] * PLAYER_SPEED
				case rl.IsKeyDown(game.controls.move_west) &&
					 rl.IsKeyDown(game.controls.move_north):
					game.player.position += direction_vectors[.NorthWest] * PLAYER_SPEED
				case rl.IsKeyDown(game.controls.move_west) &&
					 rl.IsKeyDown(game.controls.move_south):
					game.player.position += direction_vectors[.SouthWest] * PLAYER_SPEED

				// Cardinals
				case rl.IsKeyDown(game.controls.move_east):
					game.player.position += direction_vectors[.East] * PLAYER_SPEED
				case rl.IsKeyDown(game.controls.move_west):
					game.player.position += direction_vectors[.West] * PLAYER_SPEED
				case rl.IsKeyDown(game.controls.move_north):
					game.player.position += direction_vectors[.North] * PLAYER_SPEED
				case rl.IsKeyDown(game.controls.move_south):
					game.player.position += direction_vectors[.South] * PLAYER_SPEED

				}

				// shoot a bullet
				if ticked(game.player.can_shoot_ticker) {
					// determin direction
					shoot_direction: Maybe(Direction)
					switch {
					// ordinal
					case rl.IsKeyDown(game.controls.shoot_north) &&
						 rl.IsKeyDown(game.controls.shoot_west):
						shoot_direction = .NorthWest
					case rl.IsKeyDown(game.controls.shoot_north) &&
						 rl.IsKeyDown(game.controls.shoot_east):
						shoot_direction = .NorthEast
					case rl.IsKeyDown(game.controls.shoot_south) &&
						 rl.IsKeyDown(game.controls.shoot_west):
						shoot_direction = .SouthWest
					case rl.IsKeyDown(game.controls.shoot_south) &&
						 rl.IsKeyDown(game.controls.shoot_east):
						shoot_direction = .SouthEast

					// cardinal
					case rl.IsKeyDown(game.controls.shoot_west): shoot_direction = .West
					case rl.IsKeyDown(game.controls.shoot_east): shoot_direction = .East
					case rl.IsKeyDown(game.controls.shoot_north): shoot_direction = .North
					case rl.IsKeyDown(game.controls.shoot_south): shoot_direction = .South

					}

					// shoot the bullet
					if dir, ok := shoot_direction.?; ok {
						for &bullet in game.bullets {
							if bullet.is_firing do continue
							bullet = Bullet{game.player.position, direction_vectors[dir], true}
							break
						}
					}
				}
			}

			// Controller
			if rl.IsGamepadAvailable(0) {
				// get axis values
				stick_left_x := rl.GetGamepadAxisMovement(0, .LEFT_X)
				stick_left_y := rl.GetGamepadAxisMovement(0, .LEFT_Y)
				stick_right_x := rl.GetGamepadAxisMovement(0, .RIGHT_X)
				stick_right_y := rl.GetGamepadAxisMovement(0, .RIGHT_Y)

				{ 	// move

					// radial deadzone: ignore small stick movement and scale the rest so
					// that a half-tilted stick moves at half speed
					stick := rl.Vector2{stick_left_x, stick_left_y}
					strength := magnitude(stick)
					if strength > DEADZONE {
						speed := PLAYER_SPEED * min((strength - DEADZONE) / (1 - DEADZONE), 1)
						game.player.position += normalize(stick) * speed
					}
				}

				{ 	// shoot
					stick := rl.Vector2{stick_right_x, stick_right_y}
					if magnitude(stick) > DEADZONE && ticked(game.player.can_shoot_ticker) {
						shoot_direction := normalize(stick)
						for &bullet in game.bullets {
							if bullet.is_firing do continue
							bullet = Bullet{game.player.position, shoot_direction, true}
							break
						}
					}
				}

				// debug info
				rl.DrawText(
					fmt.ctprintf("Controller On: %s", rl.GetGamepadName(0)),
					5,
					5,
					10,
					rl.BLACK,
				)
				rl.DrawText(
					fmt.ctprintf(
						"L: %.2f, %.2f  R: %.2f, %.2f",
						stick_left_x,
						stick_left_y,
						stick_right_x,
						stick_right_y,
					),
					5,
					18,
					10,
					rl.BLACK,
				)
			}
		}

		{ 	// handle bullets
			count := 0

			// do collision detection 8 times per frame to avoid bullets passing through enemies
			for _ in 0 ..< 8 {
				// move bullets
				for &bullet in game.bullets {
					count += 1
					if !bullet.is_firing {
						continue
					}

					if is_outside_bounds(bullet.position) {
						bullet.is_firing = false
						continue
					}
					bullet.position += bullet.direction * (BULLET_SPEED / 8)
				}

				// handle collisions with enemies
				for &bullet in game.bullets {
					bullet.is_firing or_continue
					for &enemy in game.enemies {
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
			for &enemy in game.enemies {
				enemy.is_active or_continue
				enemy.position += enemy.direction * enemy.speed

				if is_outside_or_touching_bounds(enemy.position) {
					reset_ticker(enemy.switch_direction_ticker)
					enemy.direction *= -1
				}

				if ticked(enemy.switch_direction_ticker) {
					turn_amount := rand.float32_range(-0.05, 0.05)
					enemy.direction = normalize(rotate_vector(enemy.direction, turn_amount))
				}

			}
		}

		{ 	// handle player
			game.player.rotation += 0.3
			if game.player.rotation > 360 do game.player.rotation = 0


			// size
			if game.player.is_growing {
				game.player.size += 0.05
			} else {
				game.player.size -= 0.05
			}
			if ticked(game.player.size_ticker) {
				game.player.is_growing = !game.player.is_growing
			}

			switch game.player.state {
			case .Normal: for &enemy in game.enemies {
						enemy.is_active or_continue
						if is_colliding(
							enemy.position,
							game.player.position,
							enemy.size,
							game.player.size,
						) {
							set_timer(game.player.damage_cooldown, DAMAGE_COOLDOWN_TIME)
							game.player.state = .Damaged
							game.player.health -= 1
							if game.player.health == 0 do game.game_over = true
						}
					}
			case .Damaged:
				// handle damage
				if ticked(game.player.damage_flash_ticker) {
					if game.player.color == rl.RED {
						game.player.color = rl.GOLD
					} else {
						game.player.color = rl.RED
					}
				}

				if done(game.player.damage_cooldown) {
					game.player.color = rl.GOLD
					game.player.state = .Normal
				}
			}
		}

		{ 	// draw
			rl.ClearBackground(rl.BLUE)

			// draw bullets
			for bullet in game.bullets {
				bullet.is_firing or_continue
				rl.DrawCircleV(bullet.position, BULLET_SIZE, rl.GREEN)
			}

			// draw player
			draw_frame(&gucky, game.player.position, tint = game.player.color)
			// rl.DrawPoly(
			// 	center = game.player.position,
			// 	sides = 5,
			// 	radius = game.player.size,
			// 	rotation = game.player.rotation,
			// 	color = game.player.color,
			// )

			// draw enemies
			for enemy in game.enemies {
				enemy.is_active or_continue
				rl.DrawCircleV(enemy.position, enemy.size, enemy.color)
			}

			// UI
			rl.DrawText(
				text = strings.clone_to_cstring(fmt.tprintf("Health: %d", game.player.health)),
				posX = 10,
				posY = 10,
				fontSize = 24,
				color = rl.BLACK,
			)
		}

		// timers
		tick_timers()
	}
}

spawn_enemy :: proc(type: EnemyType) {
	for &enemy in game.enemies {
		(!enemy.is_active) or_continue

		enemy = Enemies[type]
		enemy.direction = direction_vectors[rand.choice_enum(Direction)]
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

magnitude :: proc(v: rl.Vector2) -> f32 {
	return math.sqrt((v.x * v.x) + (v.y * v.y))
}

normalize :: proc(v: rl.Vector2) -> rl.Vector2 {
	mag := magnitude(v)
	if mag == 0 do return {0, 0}

	return {v.x / mag, v.y / mag}
}

rotate_vector :: proc(v: rl.Vector2, turns: f32) -> rl.Vector2 {
	return {
		(v.x * math.cos(turns * math.TAU)) - (v.y * math.sin(turns * math.TAU)),
		(v.x * math.sin(turns * math.TAU)) + (v.y * math.cos(turns * math.TAU)),
	}
}
