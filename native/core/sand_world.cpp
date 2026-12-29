#include "sand_world.hpp"

#include <algorithm>
#include <chrono>

namespace fondo {

static const int64_t kExtraCapacity = 20000;

uint32_t SandWorld::rnd() {
	// xorshift32: deterministic across platforms
	uint32_t s = rng_;
	s ^= s << 13;
	s ^= s >> 17;
	s ^= s << 5;
	rng_ = s;
	return s;
}

void SandWorld::init(int64_t count, const SandParams &params, uint32_t seed) {
	p_ = params;
	rng_ = seed ? seed : 1u;
	n_ = count;
	capacity_ = count + kExtraCapacity;
	{
		const size_t c = (size_t)capacity_;
		for (auto *v : {&x_, &y_, &vx_, &vy_, &ox_, &oy_, &r_, &spd2_}) v->assign(c, 0.0f);
		for (auto *v : {&state_, &flags_, &sleep_cnt_, &variant_}) v->assign(c, (uint8_t)0);
		epoch_of_.assign(c, 0);
		for (auto *v : {&next1_, &next2_, &apos_}) v->assign(c, -1);
		awake_.clear();
		wake_queue_.clear();
		touched2_.clear();
	}
	const float rmax = p_.r_base * (1.0f + p_.r_var);
	cs_ = 2.0f * rmax * 1.15f;
	inv_cs_ = 1.0f / cs_;

	// Hexagonal lattice with 4% slack so that no two grains overlap initially.
	const float s = 2.0f * rmax * 1.04f;
	const float row_h = s * 0.8660254f;
	const float margin = rmax + 0.05f;
	int cols_even = (int)std::floor((p_.width - 2.0f * margin) / s) + 1;
	int cols_odd = (int)std::floor((p_.width - 2.0f * margin - 0.5f * s) / s) + 1;
	int64_t rows = 0, placed = 0;
	while (placed < count) {
		placed += (rows & 1) ? cols_odd : cols_even;
		rows++;
	}
	// Pass 1: radii, columns and "resting" heights above the floor. Each grain is lowered until it touches
	// the grains supporting it, so the initial pile is a genuine equilibrium (no sagging, no wake-up storm).
	std::vector<float> yu((size_t)count, 0.0f); // height of the grain centre above the floor
	std::vector<int32_t> row_begin((size_t)rows + 1, 0);
	{
		int64_t id = 0;
		for (int64_t row = 0; row < rows && id < count; ++row) {
			row_begin[(size_t)row] = (int32_t)id;
			const int cols = (row & 1) ? cols_odd : cols_even;
			const float x0 = margin + ((row & 1) ? 0.5f * s : 0.0f);
			int64_t remaining = count - id;
			std::vector<uint8_t> use((size_t)cols, 1);
			if (remaining < cols) {
				std::fill(use.begin(), use.end(), 0);
				int64_t put = 0;
				while (put < remaining) {
					int c = (int)(rnd() % (uint32_t)cols);
					if (!use[(size_t)c]) { use[(size_t)c] = 1; put++; }
				}
			}
			for (int c = 0; c < cols && id < count; ++c) {
				if (!use[(size_t)c]) continue;
				const uint32_t a = rnd();
				const float u = (float)(a & 0xFFFF) / 65535.0f;
				const float ri = p_.r_base * (1.0f + p_.r_var * (2.0f * u - 1.0f));
				const float jx = ((float)((a >> 16) & 0xFF) / 255.0f * 2.0f - 1.0f) * 0.03f;
				x_[(size_t)id] = x0 + (float)c * s + jx;
				r_[(size_t)id] = ri;
				variant_[(size_t)id] = (uint8_t)(rnd() >> 11);
				float h = ri; // floor contact for the first row
				if (row > 0) {
					h = 0.0f;
					// supports: previous row grains within reach
					const int32_t pb = row_begin[(size_t)row - 1], pe = row_begin[(size_t)row];
					for (int32_t q = pb; q < pe; ++q) {
						const float dx = x_[(size_t)id] - x_[(size_t)q];
						const float rr = ri + r_[(size_t)q];
						if (std::fabs(dx) >= rr) continue;
						h = std::max(h, yu[(size_t)q] + std::sqrt(rr * rr - dx * dx));
					}
					if (h <= 0.0f) h = ri; // unsupported (cannot happen with full rows)
				}
				yu[(size_t)id] = h;
				id++;
			}
		}
		row_begin[(size_t)rows] = (int32_t)id;
		n_ = id;
	}
	float top = 0.0f;
	for (int64_t i = 0; i < n_; ++i) top = std::max(top, yu[(size_t)i] + r_[(size_t)i]);
	const float pile_h = top + 0.05f;
	height_ = pile_h + p_.headroom;
	pile_top_ = height_ - pile_h;
	gw_ = (int)std::ceil(p_.width * inv_cs_) + 1;
	gh_ = (int)std::ceil(height_ * inv_cs_) + 1;
	head1_.assign((size_t)gw_ * gh_, -1);
	head2_.assign((size_t)gw_ * gh_, -1);
	int64_t id = 0;
	for (; id < n_; ++id) {
		y_[(size_t)id] = height_ - yu[(size_t)id];
		insert_sleeper((int32_t)id);
	}
	n_ = id;
	stats_ = SandStats();
	stats_.total = n_;
}

void SandWorld::insert_sleeper(int32_t i) {
	const size_t c = cell_of(x_[i], y_[i]);
	next1_[i] = head1_[c];
	head1_[c] = i;
	state_[i] = SLEEP;
	epoch_of_[i] = epoch_;
	sleep_cnt_[i] = 0;
	apos_[i] = -1;
}

void SandWorld::remove_sleeper(int32_t i) {
	const size_t c = cell_of(x_[i], y_[i]);
	int32_t *link = &head1_[c];
	while (*link >= 0) {
		if (*link == i) {
			*link = next1_[i];
			next1_[i] = -1;
			return;
		}
		link = &next1_[*link];
	}
}

void SandWorld::enqueue_wake(int32_t i) {
	if (state_[i] != SLEEP || (flags_[i] & 1)) return;
	flags_[i] |= 1;
	wake_queue_.push_back(i);
}

void SandWorld::wake_around(float x, float y, float radius) {
	const int cx0 = cell_x(x - radius), cx1 = cell_x(x + radius);
	const int cy0 = cell_y(y - radius), cy1 = cell_y(y + radius);
	const float r2 = radius * radius;
	for (int cy = cy0; cy <= cy1; ++cy)
		for (int cx = cx0; cx <= cx1; ++cx)
			for (int32_t j = head1_[(size_t)cy * gw_ + cx]; j >= 0; j = next1_[j]) {
				const float dx = x_[j] - x, dy = y_[j] - y;
				if (dx * dx + dy * dy <= r2) enqueue_wake(j);
			}
}

void SandWorld::flush_wake() {
	size_t consumed = 0;
	while (consumed < wake_queue_.size() && (int)awake_.size() < p_.awake_budget) {
		const int32_t i = wake_queue_[consumed++];
		flags_[i] &= ~1;
		if (state_[i] != SLEEP) continue;
		remove_sleeper(i);
		state_[i] = AWAKE;
		sleep_cnt_[i] = 0;
		vx_[i] = vy_[i] = 0.0f;
		epoch_of_[i] = epoch_;
		apos_[i] = (int32_t)awake_.size();
		awake_.push_back(i);
	}
	if (consumed) wake_queue_.erase(wake_queue_.begin(), wake_queue_.begin() + (ptrdiff_t)consumed);
}

void SandWorld::set_gravity(float gx, float gy) {
	gx_ = gx;
	gy_ = gy;
	const float a = std::sqrt(gx * gx + gy * gy), b = std::sqrt(epoch_gx_ * epoch_gx_ + epoch_gy_ * epoch_gy_);
	if (a < 1e-3f || b < 1e-3f) return;
	const float cosang = (gx * epoch_gx_ + gy * epoch_gy_) / (a * b);
	if (cosang < 0.9986f) { // > ~3 degrees: grains must be re-evaluated
		epoch_++;
		epoch_gx_ = gx;
		epoch_gy_ = gy;
	}
}

void SandWorld::set_active_region(float y0, float y1) {
	region_y0_ = y0;
	region_y1_ = y1;
}

void SandWorld::scan_region() {
	if (region_y1_ <= region_y0_) return;
	const int cy0 = cell_y(region_y0_), cy1 = cell_y(region_y1_);
	if (scan_row_ < cy0 || scan_row_ > cy1) scan_row_ = cy0;
	int budget = 6000; // cells per step
	while (budget > 0) {
		const int32_t *row = &head1_[(size_t)scan_row_ * gw_];
		for (int cx = 0; cx < gw_; ++cx)
			for (int32_t j = row[cx]; j >= 0; j = next1_[j])
				if (epoch_of_[j] != epoch_) enqueue_wake(j);
		budget -= gw_;
		scan_row_++;
		if (scan_row_ > cy1) { scan_row_ = cy0; break; }
	}
}

int64_t SandWorld::pick(float px, float py, float max_dist) {
	if (held_ >= 0) return -1;
	int64_t best = -1;
	float best_d = max_dist * max_dist;
	const int cx0 = cell_x(px - max_dist), cx1 = cell_x(px + max_dist);
	const int cy0 = cell_y(py - max_dist), cy1 = cell_y(py + max_dist);
	for (int cy = cy0; cy <= cy1; ++cy)
		for (int cx = cx0; cx <= cx1; ++cx)
			for (int32_t j = head1_[(size_t)cy * gw_ + cx]; j >= 0; j = next1_[j]) {
				const float dx = x_[j] - px, dy = y_[j] - py;
				const float d = dx * dx + dy * dy;
				if (d < best_d) { best_d = d; best = j; }
			}
	for (int32_t j : awake_) {
		const float dx = x_[j] - px, dy = y_[j] - py;
		const float d = dx * dx + dy * dy;
		if (d < best_d) { best_d = d; best = j; }
	}
	if (best < 0) return -1;
	const int32_t i = (int32_t)best;
	if (state_[i] == SLEEP) {
		remove_sleeper(i);
	} else if (state_[i] == AWAKE) {
		const int32_t pos = apos_[i];
		const int32_t last = awake_.back();
		awake_[(size_t)pos] = last;
		apos_[last] = pos;
		awake_.pop_back();
		apos_[i] = -1;
	}
	state_[i] = HELD;
	held_ = i;
	vx_[i] = vy_[i] = 0;
	// The void starts exactly where the grain was: wake the neighbours and let gravity do the rest.
	wake_around(x_[i], y_[i], 7.0f * p_.r_base * (1.0f + p_.r_var));
	return best;
}

void SandWorld::move_held(float x, float y) {
	if (held_ < 0) return;
	x_[held_] = std::min(std::max(x, r_[held_]), p_.width - r_[held_]);
	y_[held_] = std::min(std::max(y, r_[held_]), height_ - r_[held_]);
}

void SandWorld::release(float vx, float vy) {
	if (held_ < 0) return;
	const int32_t i = (int32_t)held_;
	held_ = -1;
	state_[i] = AWAKE;
	vx_[i] = vx;
	vy_[i] = vy;
	sleep_cnt_[i] = 0;
	apos_[i] = (int32_t)awake_.size();
	awake_.push_back(i); // may exceed the budget by one grain, intentionally
}

void SandWorld::discard_held() {
	if (held_ < 0) return;
	state_[(size_t)held_] = REMOVED;
	held_ = -1;
}

void SandWorld::set_pusher(bool active, float x, float y, float radius) {
	pusher_on_ = active;
	pusher_x_ = x;
	pusher_y_ = y;
	pusher_r_ = radius;
}

int64_t SandWorld::add_grain(float x, float y, float vx, float vy) {
	if (n_ >= capacity_) return -1;
	const int32_t i = (int32_t)n_++;
	const uint32_t a = rnd();
	const float u = (float)(a & 0xFFFF) / 65535.0f;
	x_[i] = x; y_[i] = y; vx_[i] = vx; vy_[i] = vy;
	r_[i] = p_.r_base * (1.0f + p_.r_var * (2.0f * u - 1.0f));
	variant_[i] = (uint8_t)(a >> 16);
	state_[i] = AWAKE;
	apos_[i] = (int32_t)awake_.size();
	awake_.push_back(i);
	stats_.total = n_;
	return i;
}

void SandWorld::apply_friction(int32_t i, int32_t j, float nx, float ny, float pen, float si, float sj) {
	// Coulomb friction on the displacement accumulated during this substep (Macklin et al.).
	float rx = (x_[i] - ox_[i]);
	float ry = (y_[i] - oy_[i]);
	if (j >= 0 && state_[j] == AWAKE) {
		rx -= (x_[j] - ox_[j]);
		ry -= (y_[j] - oy_[j]);
	}
	const float dn = rx * nx + ry * ny;
	const float tx = rx - dn * nx, ty = ry - dn * ny;
	const float tl = std::sqrt(tx * tx + ty * ty);
	if (tl < 1e-7f) return;
	const float c = (tl < p_.mu_static * pen) ? 1.0f : std::min(1.0f, p_.mu_kinetic * pen / tl);
	x_[i] -= tx * c * si;
	y_[i] -= ty * c * si;
	if (j >= 0 && sj > 0.0f) {
		x_[j] += tx * c * sj;
		y_[j] += ty * c * sj;
	}
}

void SandWorld::solve_contacts(int32_t i, float) {
	const int cx = cell_x(x_[i]), cy = cell_y(y_[i]);
	const int cx0 = cx > 0 ? cx - 1 : 0, cx1 = cx < gw_ - 1 ? cx + 1 : gw_ - 1;
	const int cy0 = cy > 0 ? cy - 1 : 0, cy1 = cy < gh_ - 1 ? cy + 1 : gh_ - 1;
	const bool waker = spd2_[i] > p_.wake_speed * p_.wake_speed;
	const float wi = 1.0f / (r_[i] * r_[i]);
	for (int yy = cy0; yy <= cy1; ++yy) {
		for (int xx = cx0; xx <= cx1; ++xx) {
			const size_t c = (size_t)yy * gw_ + xx;
			// awake neighbours (each pair handled once through j > i)
			for (int32_t j = head2_[c]; j >= 0; j = next2_[j]) {
				if (j <= i) continue;
				float dx = x_[i] - x_[j], dy = y_[i] - y_[j];
				const float rr = r_[i] + r_[j];
				const float d2 = dx * dx + dy * dy;
				if (d2 >= rr * rr) continue;
				float d = std::sqrt(d2);
				float nx, ny;
				if (d < 1e-6f) { nx = 0.0f; ny = -1.0f; d = 0.0f; } else { nx = dx / d; ny = dy / d; }
				const float pen = rr - d;
				flags_[i] |= 2; flags_[j] |= 2;
				const float wj = 1.0f / (r_[j] * r_[j]);
				const float si = wi / (wi + wj), sj = wj / (wi + wj);
				x_[i] += nx * pen * si; y_[i] += ny * pen * si;
				x_[j] -= nx * pen * sj; y_[j] -= ny * pen * sj;
				apply_friction(i, j, nx, ny, pen, si, sj);
			}
			// sleeping neighbours act as static colliders
			for (int32_t j = head1_[c]; j >= 0; j = next1_[j]) {
				float dx = x_[i] - x_[j], dy = y_[i] - y_[j];
				const float rr = r_[i] + r_[j];
				const float d2 = dx * dx + dy * dy;
				if (waker && d2 < (rr + 0.4f) * (rr + 0.4f)) enqueue_wake(j);
				if (d2 >= rr * rr) continue;
				float d = std::sqrt(d2);
				float nx, ny;
				if (d < 1e-6f) { nx = 0.0f; ny = -1.0f; d = 0.0f; } else { nx = dx / d; ny = dy / d; }
				const float pen = rr - d;
				flags_[i] |= 2;
				x_[i] += nx * pen; y_[i] += ny * pen;
				apply_friction(i, -1, nx, ny, pen, 1.0f, 0.0f);
			}
		}
	}
}

void SandWorld::solve_bounds(int32_t i) {
	const float r = r_[i];
	float pen;
	if ((pen = r - x_[i]) > 0.0f) { x_[i] += pen; apply_friction(i, -1, 1.0f, 0.0f, pen, 1.0f, 0.0f); }
	if ((pen = x_[i] - (p_.width - r)) > 0.0f) { x_[i] -= pen; apply_friction(i, -1, -1.0f, 0.0f, pen, 1.0f, 0.0f); }
	if ((pen = r - y_[i]) > 0.0f) { y_[i] += pen; apply_friction(i, -1, 0.0f, 1.0f, pen, 1.0f, 0.0f); }
	if ((pen = y_[i] - (height_ - r)) > 0.0f) { y_[i] -= pen; apply_friction(i, -1, 0.0f, -1.0f, pen, 1.0f, 0.0f); }
}

void SandWorld::solve_pusher(int32_t i) {
	const float dx = x_[i] - pusher_x_, dy = y_[i] - pusher_y_;
	const float rr = r_[i] + pusher_r_;
	const float d2 = dx * dx + dy * dy;
	if (d2 >= rr * rr) return;
	const float d = std::sqrt(d2);
	float nx = 0.0f, ny = -1.0f;
	if (d > 1e-6f) { nx = dx / d; ny = dy / d; }
	x_[i] = pusher_x_ + nx * rr;
	y_[i] = pusher_y_ + ny * rr;
}

void SandWorld::substep(float h) {
	const float gx = gx_, gy = gy_;
	const float vmax2 = p_.max_speed * p_.max_speed;
	for (int32_t i : awake_) {
		spd2_[i] = vx_[i] * vx_[i] + vy_[i] * vy_[i]; // pre-gravity speed: used to decide waking
		float vx = vx_[i] + gx * h, vy = vy_[i] + gy * h;
		const float s2 = vx * vx + vy * vy;
		if (s2 > vmax2) { const float k = p_.max_speed / std::sqrt(s2); vx *= k; vy *= k; }
		vx_[i] = vx; vy_[i] = vy;
		ox_[i] = x_[i]; oy_[i] = y_[i];
		x_[i] += vx * h; y_[i] += vy * h;
	}
	// rebuild the awake grid
	for (int32_t i : awake_) {
		const size_t c = cell_of(x_[i], y_[i]);
		if (head2_[c] < 0) touched2_.push_back(c);
		next2_[i] = head2_[c];
		head2_[c] = i;
	}
	for (int it = 0; it < p_.iterations; ++it) {
		for (int32_t i : awake_) {
			solve_contacts(i, h);
			solve_bounds(i);
			if (pusher_on_) solve_pusher(i);
		}
	}
	for (int32_t i : awake_) solve_bounds(i); // walls always win
	const float inv_h = 1.0f / h;
	for (int32_t i : awake_) {
		const float dmp = (flags_[i] & 2) ? p_.contact_damping : p_.damping;
		flags_[i] &= ~2;
		vx_[i] = (x_[i] - ox_[i]) * inv_h * dmp;
		vy_[i] = (y_[i] - oy_[i]) * inv_h * dmp;
	}
	for (size_t c : touched2_) head2_[c] = -1;
	touched2_.clear();
}

void SandWorld::update_sleep() {
	const float s2 = p_.sleep_speed * p_.sleep_speed;
	for (int k = (int)awake_.size() - 1; k >= 0; --k) {
		const int32_t i = awake_[(size_t)k];
		const float sp = vx_[i] * vx_[i] + vy_[i] * vy_[i];
		bool near_pusher = false;
		if (pusher_on_) {
			const float dx = x_[i] - pusher_x_, dy = y_[i] - pusher_y_;
			const float rr = pusher_r_ + 4.0f;
			near_pusher = dx * dx + dy * dy < rr * rr;
		}
		if (sp < s2 && !near_pusher) {
			if (++sleep_cnt_[i] >= p_.sleep_frames) {
				const int32_t last = awake_.back();
				awake_[(size_t)k] = last;
				apos_[last] = k;
				awake_.pop_back();
				vx_[i] = vy_[i] = 0.0f;
				insert_sleeper(i);
			}
		} else {
			sleep_cnt_[i] = 0;
		}
	}
}

void SandWorld::step(float dt) {
	const auto t0 = std::chrono::steady_clock::now();
	if (dt > 1.0f / 30.0f) dt = 1.0f / 30.0f;
	if (pusher_on_) wake_around(pusher_x_, pusher_y_, pusher_r_ + 3.5f);
	scan_region();
	flush_wake();
	const float h = dt / (float)p_.substeps;
	for (int s = 0; s < p_.substeps; ++s) {
		substep(h);
		flush_wake(); // grains woken by contacts join the very next substep
	}
	update_sleep();
	stats_.awake = (int)awake_.size();
	stats_.pending_wake = (int)wake_queue_.size();
	stats_.total = n_;
	stats_.step_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
}

size_t SandWorld::memory_bytes() const {
	size_t b = 0;
	b += (spd2_.capacity() + x_.capacity() + y_.capacity() + vx_.capacity() + vy_.capacity() + ox_.capacity() + oy_.capacity() + r_.capacity()) * sizeof(float);
	b += state_.capacity() + flags_.capacity() + sleep_cnt_.capacity() + variant_.capacity();
	b += epoch_of_.capacity() * 2;
	b += (next1_.capacity() + next2_.capacity() + apos_.capacity() + head1_.capacity() + head2_.capacity() + awake_.capacity()) * 4;
	return b;
}

uint64_t SandWorld::hash() const {
	uint64_t h = 1469598103934665603ull;
	for (int64_t i = 0; i < n_; ++i) {
		uint32_t a, b;
		float fx = x_[(size_t)i], fy = y_[(size_t)i];
		static_assert(sizeof(float) == 4, "float size");
		__builtin_memcpy(&a, &fx, 4);
		__builtin_memcpy(&b, &fy, 4);
		h = (h ^ a) * 1099511628211ull;
		h = (h ^ b) * 1099511628211ull;
	}
	return h;
}

} // namespace fondo
