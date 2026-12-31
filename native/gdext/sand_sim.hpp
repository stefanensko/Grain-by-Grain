#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include "sand_world.hpp"

namespace godot {

// GDScript-facing wrapper around fondo::SandWorld.
class SandSim : public RefCounted {
	GDCLASS(SandSim, RefCounted)

public:
	static constexpr int kFloatsPerInstance = 12; // 2D transform (8) + custom data (4)

	void init(int64_t count, float width, int64_t seed, float headroom);
	void step(double dt);
	void set_gravity(Vector2 g);
	void set_active_region(float y0, float y1);
	int64_t pick(Vector2 pos, float max_dist);
	void move_held(Vector2 pos);
	void release(Vector2 vel);
	void discard_held();
	int64_t get_held_id() const;
	int scoop_at(Vector2 pos, float radius, int max_count);
	bool is_point_exposed(Vector2 pos, float radius) const;
	int take_surface_grains(int max_count);
	int count_grains_in_rect(float x0, float y0, float x1, float y1) const;
	void set_pyramid_solid(bool enabled, float apex_x, float apex_y, float base_half_w, float base_y);
	int count_grains_covering_pyramid() const;
	void set_obstacles(const PackedFloat32Array &xyr, bool carve_sleeping);
	void wake_at(Vector2 pos, float radius);
	float get_column_surface_y(float x, float half_w) const;
	int64_t get_remaining_count() const;
	void set_pusher(bool active, Vector2 pos, float radius);
	void set_awake_budget(int budget);
	void set_substeps(int substeps);

	// Fills the internal MultiMesh buffer with every grain whose y is in [y0, y1]; returns the instance count.
	int64_t collect_visible(float y0, float y1, int64_t max_instances);
	PackedFloat32Array get_buffer() const { return buffer_; }

	float get_world_height() const;
	float get_world_width() const;
	float get_surface_y() const;
	Dictionary get_stats() const;

protected:
	static void _bind_methods();

private:
	fondo::SandWorld world_;
	PackedFloat32Array buffer_;
	int64_t last_visible_ = 0;
	int64_t buffer_capacity_ = 0;
};

} // namespace godot
