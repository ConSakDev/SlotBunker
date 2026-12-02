shader_type spatial;
render_mode specular_disabled;

// PSX-style material for 3D objects: vertex snapping (wobble), affine texture warping,
// nearest-neighbour texture filtering.

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);

// Vertices snap to a grid of this size in screen space. Use the same value as
// virtual_resolution in psx_post.gdshader so everything lines up.
uniform vec2 snap_resolution = vec2(480.0, 270.0);
uniform bool vertex_snap_enabled = true;

// 0 = normal (perspective-correct) textures, 1 = full PS1 affine warping.
uniform float affine_amount : hint_range(0.0, 1.0) = 1.0;

varying vec2 uv_perspective;
varying vec3 uv_affine; // xy = uv * w, z = w

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);

	if (vertex_snap_enabled) {
		vec3 ndc = clip.xyz / clip.w;
		vec2 grid = snap_resolution * 0.5;
		ndc.xy = floor(ndc.xy * grid + 0.5) / grid;
		POSITION = vec4(ndc.xy * clip.w, clip.z, clip.w);
	}

	vec2 uv = UV * uv_scale;
	uv_perspective = uv;
	// Trick: interpolating (uv * w) and w separately, then dividing in the fragment
	// shader, cancels the hardware's perspective correction -> affine mapping.
	uv_affine = vec3(uv * clip.w, clip.w);
}

void fragment() {
	vec2 uv = mix(uv_perspective, uv_affine.xy / uv_affine.z, affine_amount);
	vec4 tex = texture(albedo_tex, uv);
	ALBEDO = tex.rgb * tint.rgb;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
