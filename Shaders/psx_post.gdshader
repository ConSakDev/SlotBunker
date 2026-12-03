shader_type canvas_item;

// Full-screen retro post effect: low render resolution + reduced colour depth + ordered dithering.
// Put this on a ColorRect that covers the whole screen, inside a CanvasLayer.
//
// Areas listed in readable_rects skip the effect completely, so text on the screens you are
// interacting with stays sharp. psx_post_controller.gd fills them in; with no rects the whole
// picture gets the retro look.

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest, repeat_disable;

// The "fake" resolution the game is rendered at. Keep the same aspect ratio as your window (16:9 here).
uniform vec2 virtual_resolution = vec2(480.0, 270.0);

// Colour steps per channel. 32 = 5 bits per channel, like the original PlayStation.
uniform float color_levels : hint_range(2.0, 64.0, 1.0) = 32.0;

// 0 = no dithering (visible banding), 1 = strong dither pattern.
uniform float dither_strength : hint_range(0.0, 1.0) = 0.6;

// 1 = unchanged. Lower is more washed out, higher is more punchy.
uniform float saturation : hint_range(0.0, 2.0) = 1.0;

// Screen areas that stay sharp: x, y, width, height, all in 0..1 screen coordinates.
// Set by psx_post_controller.gd (up to 16).
uniform int readable_count = 0;
uniform vec4 readable_rects[16];

// 4x4 Bayer matrix (values 0..15).
const float BAYER_4X4[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void fragment() {
	// Is this pixel inside one of the areas that must stay readable?
	bool readable = false;
	for (int i = 0; i < 16; i++) {
		if (i >= readable_count) {
			break;
		}
		vec4 r = readable_rects[i];
		vec2 offset = SCREEN_UV - r.xy;
		if (offset.x >= 0.0 && offset.y >= 0.0 && offset.x <= r.z && offset.y <= r.w) {
			readable = true;
			break;
		}
	}

	vec3 col;
	if (readable) {
		// Full resolution, full colour: just the saturation setting so it blends in.
		col = texture(screen_texture, SCREEN_UV).rgb;
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma), col, saturation);
	} else {
		// 1) Pixelate: snap this screen pixel to the centre of a big "virtual pixel".
		vec2 cell = floor(SCREEN_UV * virtual_resolution);
		vec2 snapped_uv = (cell + 0.5) / virtual_resolution;
		col = texture(screen_texture, snapped_uv).rgb;

		// 2) Saturation.
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma), col, saturation);

		// 3) Ordered dither: nudge each virtual pixel by a tiny pattern-based amount before rounding.
		int x = int(mod(cell.x, 4.0));
		int y = int(mod(cell.y, 4.0));
		float bayer = BAYER_4X4[y * 4 + x] / 16.0 - 0.5;
		float steps = color_levels - 1.0;
		col += bayer * dither_strength / steps;

		// 4) Reduce colour depth.
		col = floor(clamp(col, 0.0, 1.0) * steps + 0.5) / steps;
	}

	COLOR = vec4(col, 1.0);
}
