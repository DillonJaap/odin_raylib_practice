package main

import "core:fmt"
import rl "vendor:raylib"

Sprite :: struct {
	texture      : rl.Texture2D,
	num_frames   : int,
	frame_counter: int,
	rate         : int,
	rate_counter : int,
	width        : int,
	height       : int,
}

new_sprite :: proc(file_name: string, num_frames, rate: int) -> Sprite {
	texture := rl.LoadTexture("./GuckyDownLeftAnimated.png")
	rl.SetTextureFilter(texture, .POINT)
	return Sprite {
		texture = texture,
		num_frames = num_frames,
		rate = rate,
		frame_counter = 0,
		rate_counter = 0,
		width = int(texture.width) / num_frames,
		height = int(texture.height),
	}

}

draw_frame :: proc(
	sprite: ^Sprite,
	position: rl.Vector2,
	centered: bool = true,
	tint: rl.Color = rl.WHITE,
) {
	position := position
	position.x = centered ? f32(int(position.x) - sprite.width / 2) : position.x
	position.y = centered ? f32(int(position.y) - sprite.height / 2) : position.y

	src := rl.Rectangle {
		x      = f32(sprite.width * sprite.frame_counter),
		y      = 0,
		width  = f32(sprite.width),
		height = f32(sprite.height),
	}

	// rl.DrawTextureRec(sprite.texture, src, position, tint)

	dest := rl.Rectangle {
		x      = position.x,
		y      = position.y,
		width  = f32(sprite.width) * 2,
		height = f32(sprite.height) * 2,
	}

	rl.DrawTexturePro(
		sprite.texture,
		src,
		dest,
		origin = {f32(sprite.width / 2), f32(sprite.height / 2)},
		rotation = 0.0,
		tint = tint,
	)

	sprite.rate_counter += 1
	if sprite.rate_counter >= sprite.rate {
		sprite.rate_counter = 0
	}

	if sprite.rate_counter == sprite.rate - 1 {
		sprite.frame_counter += 1
		if sprite.frame_counter >= sprite.num_frames {
			sprite.frame_counter = 0
		}
	}

}
