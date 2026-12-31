// FONDO sand simulation core: disc-based Position-Based Dynamics with sleeping,
// spatial hashing and budgeted wake-up propagation. No Godot dependency.
//
// Coordinates: world units, +x right, +y DOWN (screen convention). The well is a
// closed box [0,width] x [0,height]. One unit is roughly one density-independent pixel.
#pragma once
#include <cstdint>
#include <cmath>
#include <vector>

namespace fondo {

struct SandParams {
	float width = 432.0f;
	float r_base = 1.0f;       // mean grain radius
	float r_var = 0.08f;       // +-8% radius variation (keeps valley-locked packing compact)
	float gravity = 1000.0f;   // units / s^2
	int substeps = 3;
	int iterations = 4;
	float mu_static = 0.22f;
	float mu_kinetic = 0.16f;
	float damping = 0.997f;    // per substep velocity damping
	float contact_damping = 0.91f; // per-substep velocity factor for grains in contact (bulk friction / rolling resistance)
	float max_speed = 250.0f;  // units / s (keeps displacement per substep < one diameter)
	float wake_speed = 12.0f;  // moving faster than this wakes touching sleepers above/beside
	float sleep_speed = 8.0f;  // slower than this for sleep_frames => sleep
	int sleep_frames = 10;
	int awake_budget = 10000;  // max simultaneously simulated grains
	float headroom = 1000.0f;  // empty space above the pile
};

struct SandStats {
	int64_t total = 0;
	int awake = 0;
	int pending_wake = 0;
	double step_ms = 0.0;
};

class SandWorld {
public:
	enum State : uint8_t { SLEEP = 0, AWAKE = 1, HELD = 2, REMOVED = 3 };

	void init(int64_t count, const SandParams &params, uint32_t seed);
	void step(float dt);

	// Gravity (units/s^2). Large direction changes re-evaluate sleeping grains near the active region.
	void set_gravity(float gx, float gy);
	// Region (world y range) in which sleepers are re-evaluated after a gravity change.
	void set_active_region(float y0, float y1);

	// Picks exactly the grain nearest to (x,y) within max_dist. Returns id or -1.
	int64_t pick(float x, float y, float max_dist);
	void move_held(float x, float y);
	void release(float vx, float vy);
	// Permanently removes the held grain from the simulation (it was delivered to the jar).
	void discard_held();
	int64_t held_id() const { return held_; }

	// Removes up to max_count nearest grains within radius of (x, y) and wakes neighbours. Returns removed count.
	int scoop_at(float x, float y, float radius, int max_count);
	// Returns true if (x, y) is near exposed surface/open air (not buried deep under solid compacted sand).
	bool is_point_exposed(float x, float y, float radius) const;
	// Removes up to max_count grains near the current top of the pile (used by off-screen machines). Returns removed count.
	int take_surface_grains(int max_count);
	// Counts live grains inside world rectangle [x0,x1] x [y0,y1] (used to check if a buried relic is uncovered).
	int count_grains_in_rect(float x0, float y0, float x1, float y1) const;
	// Configures the solid buried pyramid at the bottom of the shaft (carves interior grains and blocks entry).
	void set_pyramid_solid(bool enabled, float apex_x, float apex_y, float base_half_w, float base_y);
	// Counts live grains still covering the exterior slopes and apex of the pyramid.
	int count_grains_covering_pyramid() const;
	// Configures solid disc obstacles (buried relics & wedged jar). Optional carving removes sleeping grains inside discs.
	void set_obstacles(const float *xyr, int count, bool carve_sleeping);
	// Wakes sleeping grains around (x, y) within radius (e.g. when pulling out a relic or lifting the wedged jar).
	void wake_at(float x, float y, float radius) { wake_around(x, y, radius); }
	// Returns the topmost live grain Y inside [x - half_w, x + half_w], or height_ if empty.
	float get_column_surface_y(float x, float half_w) const;
	int64_t remaining_count() const { return remaining_; }

	void set_pusher(bool active, float x, float y, float radius);

	// Spawns a new (awake) grain, used by tests. Returns id or -1 when capacity is exhausted.
	int64_t add_grain(float x, float y, float vx, float vy);

	template <class F>
	void for_each_visible(float y0, float y1, F &&f) const {
		int cy0 = cell_y(y0 - 2.0f), cy1 = cell_y(y1 + 2.0f);
		for (int cy = cy0; cy <= cy1; ++cy) {
			const int32_t *row = &head1_[(size_t)cy * gw_];
			for (int cx = 0; cx < gw_; ++cx) {
				for (int32_t i = row[cx]; i >= 0; i = next1_[i]) {
					f(x_[i], y_[i], r_[i], variant_[i], (uint8_t)0);
				}
			}
		}
		for (int32_t i : awake_) {
			if (y_[i] >= y0 - 2.0f && y_[i] <= y1 + 2.0f) f(x_[i], y_[i], r_[i], variant_[i], (uint8_t)1);
		}
		if (held_ >= 0) f(x_[held_], y_[held_], r_[held_], variant_[held_], (uint8_t)2);
	}

	const SandParams &params() const { return p_; }
	const SandStats &stats() const { return stats_; }
	float height() const { return height_; }
	float width() const { return p_.width; }
	int64_t count() const { return n_; }
	float x(int64_t i) const { return x_[i]; }
	float y(int64_t i) const { return y_[i]; }
	float radius(int64_t i) const { return r_[i]; }
	uint8_t state(int64_t i) const { return state_[i]; }
	float surface_y() const { return pile_top_; }
	size_t memory_bytes() const;
	uint64_t hash() const;

private:
	int cell_x(float x) const { int c = (int)(x * inv_cs_); return c < 0 ? 0 : (c >= gw_ ? gw_ - 1 : c); }
	int cell_y(float y) const { int c = (int)(y * inv_cs_); return c < 0 ? 0 : (c >= gh_ ? gh_ - 1 : c); }
	size_t cell_of(float x, float y) const { return (size_t)cell_y(y) * gw_ + cell_x(x); }

	void insert_sleeper(int32_t i);
	void remove_sleeper(int32_t i);
	void enqueue_wake(int32_t i);
	void wake_around(float x, float y, float radius);
	void flush_wake();
	void scan_region();
	void substep(float h);
	void solve_contacts(int32_t i, float h2inv_unused);
	void solve_bounds(int32_t i);
	void solve_pyramid(int32_t i);
	void solve_obstacles(int32_t i);
	void solve_pusher(int32_t i);
	void apply_friction(int32_t i, int32_t j, float nx, float ny, float pen, float si, float sj);
	void update_sleep();
	uint32_t rnd();

	struct ObstacleDisc {
		float x = 0.0f;
		float y = 0.0f;
		float r = 0.0f;
	};

	SandParams p_;
	SandStats stats_;
	int64_t n_ = 0;
	int64_t remaining_ = 0;
	int64_t capacity_ = 0;
	int top_scan_row_ = 0;
	float height_ = 0, pile_top_ = 0;
	float cs_ = 2.7f, inv_cs_ = 1.0f / 2.7f;
	int gw_ = 0, gh_ = 0;
	float gx_ = 0, gy_ = 1000.0f;
	float epoch_gx_ = 0, epoch_gy_ = 1000.0f;
	uint16_t epoch_ = 0;
	float region_y0_ = 0, region_y1_ = 0;
	int scan_row_ = 0;

	std::vector<float> x_, y_, vx_, vy_, ox_, oy_, r_, spd2_;
	std::vector<uint8_t> state_, flags_, sleep_cnt_, variant_;
	std::vector<uint16_t> epoch_of_;
	std::vector<int32_t> next1_, next2_, apos_;
	std::vector<int32_t> head1_, head2_;
	std::vector<int32_t> awake_;
	std::vector<int32_t> wake_queue_;
	std::vector<size_t> touched2_;
	std::vector<ObstacleDisc> obstacles_;

	int64_t held_ = -1;
	bool pusher_on_ = false;
	float pusher_x_ = 0, pusher_y_ = 0, pusher_r_ = 0;
	bool pyramid_on_ = false;
	float pyr_ax_ = 0, pyr_ay_ = 0, pyr_hw_ = 0, pyr_by_ = 0;
	uint32_t rng_ = 1;
};

} // namespace fondo
