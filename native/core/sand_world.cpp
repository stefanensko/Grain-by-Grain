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
		obstacles_.clear();
	}
	const float rmax = p_.r_base * (1.0f + p_.r_var);
	cs_ = 2.0f * rmax * 1.15f;
	inv_cs_ = 1.0f / cs_;

	// Pass 1: valley-locked staggered hex equilibrium.
	// Every grain sits squarely in the valley between two grains below it, so waking a local area
	// NEVER triggers a self-sustaining sideways cascade across the rest of the pile.
	const float s = 2.0f * rmax * 1.005f;
	const float margin = rmax + 0.05f;
	const int cols_even = (int)std::floor((p_.width - 2.0f * margin) / s) + 1;
	const int cols_odd = (int)std::floor((p_.width - 2.0f * margin - 0.5f * s) / s) + 1;
	std::vector<float> yu((size_t)count, 0.0f);
	std::vector<int32_t> row_begin;
	row_begin.reserve((size_t)(count / std::max(1, cols_odd)) + 16);
	{
		int64_t id = 0;
		int64_t row = 0;
		while (id < count) {
			row_begin.push_back((int32_t)id);
			const int cols = (row & 1) ? cols_odd : cols_even;
			const float x0 = margin + ((row & 1) ? 0.5f * s : 0.0f);
			const int32_t pb = (row > 0) ? row_begin[(size_t)row - 1] : 0;
			const int32_t pe = row_begin[(size_t)row];
			int32_t q_hint = pb;
			for (int c = 0; c < cols && id < count; ++c) {
				const uint32_t a = rnd();
				const float u = (float)(a & 0xFFFF) / 65535.0f;
				const float ri = p_.r_base * (1.0f + p_.r_var * (2.0f * u - 1.0f));
				const float xi = x0 + (float)c * s;
				x_[(size_t)id] = xi;
				r_[(size_t)id] = ri;
				variant_[(size_t)id] = (uint8_t)(rnd() >> 11);
				float h = ri;
				if (row > 0) {
					h = 0.0f;
					while (q_hint < pe && x_[(size_t)q_hint] < xi - 2.2f * rmax) q_hint++;
					for (int32_t q = q_hint; q < pe; ++q) {
						const float dx = xi - x_[(size_t)q];
						const float rr = ri + r_[(size_t)q];
						if (dx < -rr) break;
						if (std::fabs(dx) >= rr) continue;
						h = std::max(h, yu[(size_t)q] + std::sqrt(rr * rr - dx * dx));
					}
					if (h <= 0.0f) h = ri;
				}
				yu[(size_t)id] = h;
				id++;
			}
			row++;
		}
		row_begin.push_back((int32_t)id);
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
	for (int64_t id = 0; id < n_; ++id) {
		y_[(size_t)id] = height_ - yu[(size_t)id];
		insert_sleeper((int32_t)id);
	}
	remaining_ = n_;
	top_scan_row_ = cell_y(pile_top_);
	held_ = -1;
	pyramid_on_ = false;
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
	if (remaining_ > 0) remaining_--;
}

int SandWorld::scoop_at(float px, float py, float radius, int max_count) {
	if (max_count <= 0 || radius <= 0.0f) return 0;
	const float r2 = radius * radius;
	struct Cand { float d2; int32_t id; };
	std::vector<Cand> cands;
	cands.reserve((size_t)std::min(max_count * 4, 2048));
	const int cx0 = cell_x(px - radius), cx1 = cell_x(px + radius);
	const int cy0 = cell_y(py - radius), cy1 = cell_y(py + radius);
	for (int cy = cy0; cy <= cy1; ++cy) {
		for (int cx = cx0; cx <= cx1; ++cx) {
			for (int32_t j = head1_[(size_t)cy * gw_ + cx]; j >= 0; j = next1_[j]) {
				const float dx = x_[j] - px, dy = y_[j] - py;
				const float d2 = dx * dx + dy * dy;
				if (d2 <= r2) cands.push_back({d2, j});
			}
		}
	}
	for (int32_t j : awake_) {
		const float dx = x_[j] - px, dy = y_[j] - py;
		const float d2 = dx * dx + dy * dy;
		if (d2 <= r2) cands.push_back({d2, j});
	}
	if (cands.empty()) return 0;
	if ((int)cands.size() > max_count) {
		std::nth_element(cands.begin(), cands.begin() + max_count, cands.end(),
			[](const Cand &a, const Cand &b) { return a.d2 < b.d2; });
		cands.resize((size_t)max_count);
	}
	int removed = 0;
	float avg_x = 0.0f, avg_y = 0.0f;
	for (const Cand &c : cands) {
		const int32_t i = c.id;
		if (state_[i] == SLEEP) {
			remove_sleeper(i);
		} else if (state_[i] == AWAKE) {
			const int32_t pos = apos_[i];
			const int32_t last = awake_.back();
			awake_[(size_t)pos] = last;
			apos_[last] = pos;
			awake_.pop_back();
			apos_[i] = -1;
		} else {
			continue;
		}
		avg_x += x_[i];
		avg_y += y_[i];
		state_[i] = REMOVED;
		removed++;
		if (remaining_ > 0) remaining_--;
	}
	if (removed > 0) {
		avg_x /= (float)removed;
		avg_y /= (float)removed;
		// Wake only the immediate neighbours around the actual void (no artificial shockwave for 1 grain)
		const float wake_r = std::min(radius + 3.0f * p_.r_base, (2.6f + 1.15f * std::sqrt((float)removed)) * p_.r_base);
		wake_around(avg_x, avg_y - 1.2f * p_.r_base, wake_r);
	}
	return removed;
}

int SandWorld::take_surface_grains(int max_count) {
	if (max_count <= 0 || remaining_ <= 0) return 0;
	int removed = 0;
	// Scan downward from top_scan_row_ through sleeping grid to remove real grains from the top of the pile
	while (removed < max_count && top_scan_row_ < gh_) {
		bool found_in_row = false;
		const int col_start = (int)(rnd() % (uint32_t)gw_);
		for (int step = 0; step < gw_ && removed < max_count; ++step) {
			const int cx = (col_start + step) % gw_;
			const size_t c = (size_t)top_scan_row_ * gw_ + cx;
			while (head1_[c] >= 0 && removed < max_count) {
				const int32_t i = head1_[c];
				found_in_row = true;
				remove_sleeper(i);
				state_[i] = REMOVED;
				removed++;
				if (remaining_ > 0) remaining_--;
				if (removed <= 8) wake_around(x_[i], y_[i], 4.0f * p_.r_base);
			}
		}
		if (!found_in_row) {
			top_scan_row_++;
		} else {
			break;
		}
	}
	// If sleepers are exhausted, take from awake grains
	while (removed < max_count && !awake_.empty()) {
		const int32_t i = awake_.back();
		awake_.pop_back();
		apos_[i] = -1;
		state_[i] = REMOVED;
		removed++;
		if (remaining_ > 0) remaining_--;
	}
	return removed;
}

int SandWorld::count_grains_in_rect(float x0, float y0, float x1, float y1) const {
	if (x1 <= x0 || y1 <= y0) return 0;
	int cnt = 0;
	const int cx0 = cell_x(x0), cx1 = cell_x(x1);
	const int cy0 = cell_y(y0), cy1 = cell_y(y1);
	for (int cy = cy0; cy <= cy1; ++cy) {
		for (int cx = cx0; cx <= cx1; ++cx) {
			for (int32_t j = head1_[(size_t)cy * gw_ + cx]; j >= 0; j = next1_[j]) {
				if (x_[j] >= x0 && x_[j] <= x1 && y_[j] >= y0 && y_[j] <= y1) cnt++;
			}
		}
	}
	for (int32_t j : awake_) {
		if (x_[j] >= x0 && x_[j] <= x1 && y_[j] >= y0 && y_[j] <= y1) cnt++;
	}
	return cnt;
}

bool SandWorld::is_point_exposed(float px, float py, float radius) const {
	// Near the top surface of the pile is always exposed
	if (py <= pile_top_ + std::max(22.0f, radius * 2.2f)) return true;
	// Check a probe window directly above (px, py): if solidly hex-packed, the point is buried in compact lower strata!
	const float hw = std::max(10.0f, radius * 0.9f);
	const float ph = std::max(24.0f, radius * 2.2f);
	const float x0 = std::max(2.0f, px - hw);
	const float x1 = std::min(p_.width - 2.0f, px + hw);
	const float y0 = std::max(0.0f, py - ph);
	const float y1 = std::min(height_, py);
	float area = (x1 - x0) * (y1 - y0);
	if (area <= 1.0f) return true;
	// Subtract any solid obstacle disc overlap inside the probe window so sand *under* a buried relic is not misclassified as open air
	for (const auto &obs : obstacles_) {
		const float ox0 = std::max(x0, obs.x - obs.r);
		const float ox1 = std::min(x1, obs.x + obs.r);
		const float oy0 = std::max(y0, obs.y - obs.r);
		const float oy1 = std::min(y1, obs.y + obs.r);
		if (ox1 > ox0 && oy1 > oy0) {
			area -= (ox1 - ox0) * (oy1 - oy0) * 0.82f;
		}
	}
	if (area <= 8.0f) return false;
	const float solid_density = 1.0f / (4.10f * p_.r_base * p_.r_base);
	const int expected_solid = (int)(area * solid_density);
	const int actual = count_grains_in_rect(x0, y0, x1, y1);
	return actual < (int)(expected_solid * 0.76f);
}

void SandWorld::set_obstacles(const float *xyr, int count, bool carve_sleeping) {
	obstacles_.clear();
	if (xyr == nullptr || count <= 0) return;
	obstacles_.reserve((size_t)count);
	for (int k = 0; k < count; ++k) {
		ObstacleDisc d;
		d.x = xyr[k * 3 + 0];
		d.y = xyr[k * 3 + 1];
		d.r = xyr[k * 3 + 2];
		if (d.r > 1.0f) obstacles_.push_back(d);
	}
	if (!carve_sleeping || obstacles_.empty()) return;

	std::vector<int32_t> to_remove;
	for (const auto &obs : obstacles_) {
		const int cx0 = cell_x(obs.x - obs.r - 2.0f), cx1 = cell_x(obs.x + obs.r + 2.0f);
		const int cy0 = cell_y(obs.y - obs.r - 2.0f), cy1 = cell_y(obs.y + obs.r + 2.0f);
		for (int cy = cy0; cy <= cy1; ++cy) {
			for (int cx = cx0; cx <= cx1; ++cx) {
				for (int32_t j = head1_[(size_t)cy * gw_ + cx]; j >= 0; j = next1_[j]) {
					const float dx = x_[j] - obs.x, dy = y_[j] - obs.y;
					const float rr = obs.r + r_[j] * 0.4f;
					if (dx * dx + dy * dy < rr * rr) to_remove.push_back(j);
				}
			}
		}
	}
	for (int32_t j : to_remove) {
		if (state_[j] == SLEEP) {
			remove_sleeper(j);
			state_[j] = REMOVED;
			if (remaining_ > 0) remaining_--;
		}
	}
}

float SandWorld::get_column_surface_y(float x, float half_w) const {
	const float x0 = std::max(0.0f, x - half_w);
	const float x1 = std::min(p_.width, x + half_w);
	const int cx0 = cell_x(x0), cx1 = cell_x(x1);
	float best_y = height_;
	for (int cy = std::max(0, top_scan_row_); cy < gh_; ++cy) {
		const int32_t *row = &head1_[(size_t)cy * gw_];
		for (int cx = cx0; cx <= cx1; ++cx) {
			for (int32_t j = row[cx]; j >= 0; j = next1_[j]) {
				if (x_[j] >= x0 && x_[j] <= x1 && y_[j] < best_y) {
					best_y = y_[j];
				}
			}
		}
		if (best_y < height_) break;
	}
	for (int32_t j : awake_) {
		if (x_[j] >= x0 && x_[j] <= x1 && y_[j] < best_y) {
			best_y = y_[j];
		}
	}
	return best_y;
}

void SandWorld::set_pyramid_solid(bool enabled, float apex_x, float apex_y, float base_half_w, float base_y) {
	pyramid_on_ = enabled;
	pyr_ax_ = apex_x;
	pyr_ay_ = apex_y;
	pyr_hw_ = base_half_w;
	pyr_by_ = base_y;
	if (!enabled || base_y <= apex_y || base_half_w <= 1.0f) return;

	// Carve out any grains spawned strictly inside the stone pyramid body so sand buries its exterior only.
	const float inv_h = 1.0f / (pyr_by_ - pyr_ay_);
	const int cy0 = cell_y(pyr_ay_ - 2.0f), cy1 = cell_y(pyr_by_ + 2.0f);
	const int cx0 = cell_x(pyr_ax_ - pyr_hw_ - 2.0f), cx1 = cell_x(pyr_ax_ + pyr_hw_ + 2.0f);
	std::vector<int32_t> to_remove;
	for (int cy = cy0; cy <= cy1; ++cy) {
		for (int cx = cx0; cx <= cx1; ++cx) {
			for (int32_t j = head1_[(size_t)cy * gw_ + cx]; j >= 0; j = next1_[j]) {
				if (y_[j] >= pyr_ay_ && y_[j] <= pyr_by_) {
					const float t = (y_[j] - pyr_ay_) * inv_h;
					const float hw = pyr_hw_ * t;
					if (std::fabs(x_[j] - pyr_ax_) <= hw) to_remove.push_back(j);
				}
			}
		}
	}
	for (int32_t j : to_remove) {
		if (state_[j] == SLEEP) {
			remove_sleeper(j);
			state_[j] = REMOVED;
			if (remaining_ > 0) remaining_--;
		}
	}
}

int SandWorld::count_grains_covering_pyramid() const {
	if (!pyramid_on_ || pyr_by_ <= pyr_ay_) return 0;
	const float inv_h = 1.0f / (pyr_by_ - pyr_ay_);
	const float shell = 26.0f;
	const float x0 = std::max(0.0f, pyr_ax_ - pyr_hw_ - shell);
	const float x1 = std::min(p_.width, pyr_ax_ + pyr_hw_ + shell);
	const float y0 = std::max(0.0f, pyr_ay_ - 34.0f);
	const float y1 = std::min(height_, pyr_by_);
	int cnt = 0;
	const int cx0 = cell_x(x0), cx1 = cell_x(x1);
	const int cy0 = cell_y(y0), cy1 = cell_y(y1);
	auto inside_shell = [&](float gx, float gy) -> bool {
		if (gy < y0 || gy > y1) return false;
		if (gy < pyr_ay_) {
			return std::fabs(gx - pyr_ax_) <= pyr_hw_ * 0.65f;
		}
		const float t = (gy - pyr_ay_) * inv_h;
		const float hw = pyr_hw_ * t;
		const float dx = std::fabs(gx - pyr_ax_);
		return dx >= hw - 2.0f && dx <= hw + shell;
	};
	for (int cy = cy0; cy <= cy1; ++cy) {
		for (int cx = cx0; cx <= cx1; ++cx) {
			for (int32_t j = head1_[(size_t)cy * gw_ + cx]; j >= 0; j = next1_[j]) {
				if (inside_shell(x_[j], y_[j])) cnt++;
			}
		}
	}
	for (int32_t j : awake_) {
		if (inside_shell(x_[j], y_[j])) cnt++;
	}
	return cnt;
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
	remaining_++;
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
				// Only wake sleepers above or beside the moving grain (never destabilize compact floor below)
				if (waker && dy >= -0.35f * rr && d2 < (rr + 0.45f) * (rr + 0.45f)) enqueue_wake(j);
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

void SandWorld::solve_pyramid(int32_t i) {
	if (!pyramid_on_ || pyr_by_ <= pyr_ay_) return;
	const float r = r_[i];
	if (y_[i] + r < pyr_ay_ || y_[i] - r > pyr_by_) return;
	const float H = pyr_by_ - pyr_ay_;
	const float t = std::min(1.0f, std::max(0.0f, (y_[i] - pyr_ay_) / H));
	const float hw = pyr_hw_ * t;
	const float dx = x_[i] - pyr_ax_;
	if (std::fabs(dx) >= hw + r) return;
	// Push grain outward along the nearest sloped face normal so sand slides cleanly off the pyramid exterior!
	const float sgn = (dx >= 0.0f) ? 1.0f : -1.0f;
	const float len = std::sqrt(H * H + pyr_hw_ * pyr_hw_);
	const float nx = sgn * (H / len);
	const float ny = -(pyr_hw_ / len);
	const float dist_signed = (x_[i] - pyr_ax_) * nx + (y_[i] - pyr_ay_) * ny;
	const float pen = r - dist_signed;
	if (pen > 0.0f) {
		x_[i] += nx * pen;
		y_[i] += ny * pen;
		flags_[i] |= 2;
		apply_friction(i, -1, nx, ny, pen, 1.0f, 0.0f);
	}
}

void SandWorld::solve_obstacles(int32_t i) {
	const float ri = r_[i];
	for (const auto &obs : obstacles_) {
		const float dx = x_[i] - obs.x;
		const float dy = y_[i] - obs.y;
		const float rr = obs.r + ri;
		if (std::fabs(dx) >= rr || std::fabs(dy) >= rr) continue;
		const float d2 = dx * dx + dy * dy;
		if (d2 >= rr * rr) continue;
		const float d = std::sqrt(d2);
		float nx = 0.0f, ny = -1.0f;
		if (d > 1e-6f) { nx = dx / d; ny = dy / d; }
		const float pen = rr - d;
		x_[i] += nx * pen;
		y_[i] += ny * pen;
		flags_[i] |= 2;
		apply_friction(i, -1, nx, ny, pen, 1.0f, 0.0f);
	}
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
	const bool has_obs = !obstacles_.empty();
	for (int it = 0; it < p_.iterations; ++it) {
		for (int32_t i : awake_) {
			solve_contacts(i, h);
			if (has_obs) solve_obstacles(i);
			if (pyramid_on_) solve_pyramid(i);
			solve_bounds(i);
			if (pusher_on_) solve_pusher(i);
		}
	}
	for (int32_t i : awake_) {
		if (has_obs) solve_obstacles(i);
		if (pyramid_on_) solve_pyramid(i);
		solve_bounds(i); // walls always win
	}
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
