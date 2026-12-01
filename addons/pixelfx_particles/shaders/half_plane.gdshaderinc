uniform vec3 pfx_clip_plane = vec3(0.0);
varying vec2 pfx_world_point;

bool pfx_is_clipped() {
	return dot(vec3(pfx_world_point, 1.0), pfx_clip_plane) < 0.0;
}
