#include "sand_sim.hpp"

#include <godot_cpp/godot.hpp>

using namespace godot;

void SandSim::init(int64_t count, float width, int64_t seed, float headroom) {
	fondo::SandParams p;
	p.width = width;
	p.headroom = headroom;
	world_.init(count, p, (uint32_t)seed);
	last_visible_ = 0;
}

void SandSim::step(double dt) { world_.step((float)dt); }
void SandSim::set_gravity(Vector2 g) { world_.set_gravity(g.x, g.y); }
void SandSim::set_active_region(float y0, float y1) { world_.set_active_region(y0, y1); }
int64_t SandSim::pick(Vector2 pos, float max_dist) { return world_.pick(pos.x, pos.y, max_dist); }
void SandSim::move_held(Vector2 pos) { world_.move_held(pos.x, pos.y); }
void SandSim::release(Vector2 vel) { world_.release(vel.x, vel.y); }
void SandSim::discard_held() { world_.discard_held(); }
int64_t SandSim::get_held_id() const { return world_.held_id(); }
int SandSim::scoop_at(Vector2 pos, float radius, int max_count) { return world_.scoop_at(pos.x, pos.y, radius, max_count); }
bool SandSim::is_point_exposed(Vector2 pos, float radius) const { return world_.is_point_exposed(pos.x, pos.y, radius); }
int SandSim::take_surface_grains(int max_count) { return world_.take_surface_grains(max_count); }
int SandSim::count_grains_in_rect(float x0, float y0, float x1, float y1) const { return world_.count_grains_in_rect(x0, y0, x1, y1); }
void SandSim::set_pyramid_solid(bool enabled, float apex_x, float apex_y, float base_half_w, float base_y) { world_.set_pyramid_solid(enabled, apex_x, apex_y, base_half_w, base_y); }
int SandSim::count_grains_covering_pyramid() const { return world_.count_grains_covering_pyramid(); }
void SandSim::set_obstacles(const PackedFloat32Array &xyr, bool carve_sleeping) {
	const int n = (int)(xyr.size() / 3);
	world_.set_obstacles(n > 0 ? xyr.ptr() : nullptr, n, carve_sleeping);
}
void SandSim::wake_at(Vector2 pos, float radius) { world_.wake_at(pos.x, pos.y, radius); }
float SandSim::get_column_surface_y(float x, float half_w) const { return world_.get_column_surface_y(x, half_w); }
int64_t SandSim::get_remaining_count() const { return world_.remaining_count(); }
void SandSim::set_pusher(bool active, Vector2 pos, float radius) { world_.set_pusher(active, pos.x, pos.y, radius); }
void SandSim::set_awake_budget(int budget) { const_cast<fondo::SandParams &>(world_.params()).awake_budget = budget; }
void SandSim::set_substeps(int substeps) { const_cast<fondo::SandParams &>(world_.params()).substeps = substeps < 1 ? 1 : substeps; }

int64_t SandSim::collect_visible(float y0, float y1, int64_t max_instances) {
	if (max_instances != buffer_capacity_) {
		buffer_.resize(max_instances * kFloatsPerInstance);
		buffer_capacity_ = max_instances;
	}
	float *out = buffer_.ptrw();
	int64_t n = 0;
	world_.for_each_visible(y0, y1, [&](float x, float y, float r, uint8_t variant, uint8_t state) {
		if (n >= max_instances) return;
		float *o = out + n * kFloatsPerInstance;
		// 2D transform, row-major 2x4: [xx, yx, 0, ox, xy, yy, 0, oy]. Slight 1.08x visual scale keeps compact look.
		const float vr = r * 1.08f;
		o[0] = vr; o[1] = 0.0f; o[2] = 0.0f; o[3] = x;
		o[4] = 0.0f; o[5] = vr; o[6] = 0.0f; o[7] = y;
		o[8] = (float)variant * (1.0f / 255.0f);
		o[9] = (float)state;
		o[10] = r;
		o[11] = 0.0f;
		n++;
	});
	last_visible_ = n;
	return n;
}

float SandSim::get_world_height() const { return world_.height(); }
float SandSim::get_world_width() const { return world_.width(); }
float SandSim::get_surface_y() const { return world_.surface_y(); }

Dictionary SandSim::get_stats() const {
	Dictionary d;
	const fondo::SandStats &s = world_.stats();
	d["total"] = s.total;
	d["remaining"] = world_.remaining_count();
	d["awake"] = s.awake;
	d["pending_wake"] = s.pending_wake;
	d["step_ms"] = s.step_ms;
	d["visible"] = last_visible_;
	d["memory_mb"] = (double)world_.memory_bytes() / 1048576.0;
	return d;
}

void SandSim::_bind_methods() {
	ClassDB::bind_method(D_METHOD("init", "count", "width", "seed", "headroom"), &SandSim::init);
	ClassDB::bind_method(D_METHOD("step", "dt"), &SandSim::step);
	ClassDB::bind_method(D_METHOD("set_gravity", "gravity"), &SandSim::set_gravity);
	ClassDB::bind_method(D_METHOD("set_active_region", "y0", "y1"), &SandSim::set_active_region);
	ClassDB::bind_method(D_METHOD("pick", "pos", "max_dist"), &SandSim::pick);
	ClassDB::bind_method(D_METHOD("move_held", "pos"), &SandSim::move_held);
	ClassDB::bind_method(D_METHOD("release", "velocity"), &SandSim::release);
	ClassDB::bind_method(D_METHOD("discard_held"), &SandSim::discard_held);
	ClassDB::bind_method(D_METHOD("get_held_id"), &SandSim::get_held_id);
	ClassDB::bind_method(D_METHOD("scoop_at", "pos", "radius", "max_count"), &SandSim::scoop_at);
	ClassDB::bind_method(D_METHOD("is_point_exposed", "pos", "radius"), &SandSim::is_point_exposed);
	ClassDB::bind_method(D_METHOD("take_surface_grains", "max_count"), &SandSim::take_surface_grains);
	ClassDB::bind_method(D_METHOD("count_grains_in_rect", "x0", "y0", "x1", "y1"), &SandSim::count_grains_in_rect);
	ClassDB::bind_method(D_METHOD("set_pyramid_solid", "enabled", "apex_x", "apex_y", "base_half_w", "base_y"), &SandSim::set_pyramid_solid);
	ClassDB::bind_method(D_METHOD("count_grains_covering_pyramid"), &SandSim::count_grains_covering_pyramid);
	ClassDB::bind_method(D_METHOD("set_obstacles", "xyr", "carve_sleeping"), &SandSim::set_obstacles);
	ClassDB::bind_method(D_METHOD("wake_at", "pos", "radius"), &SandSim::wake_at);
	ClassDB::bind_method(D_METHOD("get_column_surface_y", "x", "half_w"), &SandSim::get_column_surface_y);
	ClassDB::bind_method(D_METHOD("get_remaining_count"), &SandSim::get_remaining_count);
	ClassDB::bind_method(D_METHOD("set_pusher", "active", "pos", "radius"), &SandSim::set_pusher);
	ClassDB::bind_method(D_METHOD("set_awake_budget", "budget"), &SandSim::set_awake_budget);
	ClassDB::bind_method(D_METHOD("set_substeps", "substeps"), &SandSim::set_substeps);
	ClassDB::bind_method(D_METHOD("collect_visible", "y0", "y1", "max_instances"), &SandSim::collect_visible);
	ClassDB::bind_method(D_METHOD("get_buffer"), &SandSim::get_buffer);
	ClassDB::bind_method(D_METHOD("get_world_height"), &SandSim::get_world_height);
	ClassDB::bind_method(D_METHOD("get_world_width"), &SandSim::get_world_width);
	ClassDB::bind_method(D_METHOD("get_surface_y"), &SandSim::get_surface_y);
	ClassDB::bind_method(D_METHOD("get_stats"), &SandSim::get_stats);
}
