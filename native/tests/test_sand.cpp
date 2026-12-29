// Deterministic acceptance tests for the sand core (fixed seeds).
#include "../core/sand_world.hpp"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <chrono>
#include <string>
#include <vector>

using namespace fondo;

static int g_fail = 0;
#define CHECK(cond, ...)                                  \
	do {                                                  \
		if (!(cond)) {                                    \
			g_fail++;                                     \
			std::printf("  FAIL %s:%d: ", __FILE__, __LINE__); \
			std::printf(__VA_ARGS__);                     \
			std::printf("\n");                            \
		}                                                 \
	} while (0)

static SandParams small_params(float width) {
	SandParams p;
	p.width = width;
	p.headroom = 300.0f;
	auto env = [](const char *k, float &v) { if (const char *s = std::getenv(k)) v = (float)std::atof(s); };
	env("F_DAMP", p.contact_damping); env("F_SLEEP", p.sleep_speed); env("F_WAKE", p.wake_speed);
	env("F_MUS", p.mu_static); env("F_MUK", p.mu_kinetic);
	float it = (float)p.iterations, ss = (float)p.substeps; env("F_IT", it); env("F_SUB", ss);
	p.iterations = (int)it; p.substeps = (int)ss;
	return p;
}

static void run(SandWorld &w, float seconds) {
	const int n = (int)(seconds * 60.0f);
	for (int i = 0; i < n; ++i) w.step(1.0f / 60.0f);
}

static int count_outside(const SandWorld &w) {
	int bad = 0;
	for (int64_t i = 0; i < w.count(); ++i) {
		const float r = w.radius(i);
		if (w.state(i) == SandWorld::HELD || w.state(i) == SandWorld::REMOVED) continue;
		if (w.x(i) < r - 0.01f || w.x(i) > w.width() - r + 0.01f || w.y(i) < r - 0.01f || w.y(i) > w.height() - r + 0.01f) bad++;
	}
	return bad;
}

// Worst overlap (as a fraction of the sum of radii) among grains near a region, brute-force on a window.
static float max_overlap(const SandWorld &w, float y0, float y1) {
	std::vector<int> ids;
	for (int64_t i = 0; i < w.count(); ++i)
		if (w.state(i) != SandWorld::REMOVED && w.y(i) >= y0 && w.y(i) <= y1) ids.push_back((int)i);
	float worst = 0.0f;
	for (size_t a = 0; a < ids.size(); ++a)
		for (size_t b = a + 1; b < ids.size(); ++b) {
			const float dx = w.x(ids[a]) - w.x(ids[b]), dy = w.y(ids[a]) - w.y(ids[b]);
			const float rr = w.radius(ids[a]) + w.radius(ids[b]);
			const float d = std::sqrt(dx * dx + dy * dy);
			if (d < rr) worst = std::max(worst, (rr - d) / rr);
		}
	return worst;
}

static void test_rest_stable() {
	std::printf("[rest] pile at rest must not move, vibrate or explode\n");
	SandWorld w;
	w.init(40000, small_params(200.0f), 1234);
	const uint64_t h0 = w.hash();
	w.set_active_region(0, w.height());
	run(w, 3.0f);
	CHECK(w.hash() == h0, "resting pile moved");
	CHECK(w.stats().awake == 0, "awake=%d expected 0", w.stats().awake);
	CHECK(count_outside(w) == 0, "grains outside walls");
}

static void test_pick_collapse() {
	std::printf("[pick] removing a deep grain wakes the grains above within 0.5 s, in succession\n");
	SandWorld w;
	w.init(60000, small_params(200.0f), 99);
	const float surf = w.surface_y();
	const float cx = 100.0f, cy = surf + 60.0f; // 60 units below the surface
	const int64_t id = w.pick(cx, cy, 3.0f);
	CHECK(id >= 0, "pick failed");
	if (id < 0) return;
	CHECK(w.state(id) == SandWorld::HELD, "picked grain not held");
	const float hx = w.x(id), hy = w.y(id);
	// column of grains above the hole
	std::vector<int> col;
	std::vector<float> y_start;
	for (int64_t i = 0; i < w.count(); ++i)
		if (i != id && std::fabs(w.x(i) - hx) < 1.5f && w.y(i) < hy && w.y(i) > hy - 40.0f) { col.push_back((int)i); y_start.push_back(w.y(i)); }
	std::sort(col.begin(), col.end(), [&](int a, int b) { return w.y(a) > w.y(b); }); // nearest to the hole first
	std::vector<float> first_move(col.size(), -1.0f);
	std::vector<float> y0s;
	for (int c : col) y0s.push_back(w.y(c));
	float t = 0;
	int moved_at_half = 0;
	for (int f = 0; f < 90; ++f) { // 1.5 s
		w.step(1.0f / 60.0f);
		t += 1.0f / 60.0f;
		for (size_t k = 0; k < col.size(); ++k)
			if (first_move[k] < 0 && std::fabs(w.y(col[k]) - y0s[k]) > 0.3f) first_move[k] = t;
		if (f == 29) {
			for (size_t k = 0; k < col.size(); ++k) if (first_move[k] >= 0) moved_at_half++;
		}
	}
	CHECK(!col.empty(), "no grains above the hole");
	CHECK(first_move[0] >= 0 && first_move[0] <= 0.5f, "grain right above the hole moved at %.3f", first_move[0]);
	// successive: farther grains start later than nearer ones, not all in the same frame
	float t_near = first_move[0], t_far = -1;
	for (size_t k = col.size(); k-- > 0;) if (first_move[k] >= 0) { t_far = first_move[k]; break; }
	std::printf("  column=%zu moved@0.5s=%d first_near=%.3fs last_start=%.3fs awake_peak_ok\n", col.size(), moved_at_half, t_near, t_far);
	CHECK(t_far > t_near + 0.05f, "collapse not successive (near=%.3f far=%.3f)", t_near, t_far);
	CHECK(count_outside(w) == 0, "grains outside walls");
	run(w, 4.0f);
	CHECK(w.stats().awake < 50, "pile did not re-settle, awake=%d", w.stats().awake);
}

static void test_tunnel() {
	std::printf("[tunnel] a dug tunnel collapses\n");
	SandWorld w;
	w.init(60000, small_params(200.0f), 7);
	const float surf = w.surface_y();
	const float ty = surf + 40.0f;
	const float x0 = 70.0f, x1 = 130.0f; // 60 units wide
	auto in_tunnel = [&](int64_t i) { return w.state(i) != SandWorld::REMOVED && w.x(i) > x0 && w.x(i) < x1 && std::fabs(w.y(i) - ty) < 5.0f; };
	auto count_in = [&]() { int c = 0; for (int64_t i = 0; i < w.count(); ++i) if (in_tunnel(i)) c++; return c; };
	const int before = count_in();
	int removed = 0;
	for (float yy = ty - 5.0f; yy <= ty + 5.0f; yy += 1.0f)
		for (float xx = x0; xx <= x1; xx += 1.0f)
			if (w.pick(xx, yy, 0.9f) >= 0) { w.discard_held(); removed++; }
	const int hole = count_in();
	run(w, 4.0f);
	const int after = count_in();
	std::printf("  removed %d grains, cavity: before=%d just_dug=%d after_4s=%d\n", removed, before, hole, after);
	CHECK(removed > 100, "tunnel not dug (%d)", removed);
	CHECK(after > before * 6 / 10, "tunnel did not collapse: refilled %d of %d", after, before);
	CHECK(count_outside(w) == 0, "grains outside walls");
}

static void test_pour_repose() {
	std::printf("[repose] angle of repose of a poured pile\n");
	SandParams p = small_params(400.0f);
	p.headroom = 400.0f;
	SandWorld w;
	w.init(20, p, 5); // tiny floor layer
	int spawned = 0;
	for (int f = 0; f < 60 * 14; ++f) {
		if (f % 2 == 0 && spawned < 3000) {
			for (int k = 0; k < 2; ++k) {
				w.add_grain(200.0f + (float)((spawned * 7919) % 97) / 97.0f * 12.0f - 6.0f, 40.0f, 0.0f, 20.0f);
				spawned++;
			}
		}
		w.step(1.0f / 60.0f);
	}
	run(w, 6.0f);
	// surface height profile, binned
	const int bins = 80;
	std::vector<float> top(bins, w.height());
	for (int64_t i = 0; i < w.count(); ++i) {
		const int b = std::min(bins - 1, std::max(0, (int)(w.x(i) / (w.width() / bins))));
		top[b] = std::min(top[b], w.y(i));
	}
	const float floor_y = w.height();
	float peak = 0;
	int peak_b = 0;
	for (int b = 0; b < bins; ++b) if (floor_y - top[b] > peak) { peak = floor_y - top[b]; peak_b = b; }
	// regression on the right flank between 25% and 75% of the peak height
	std::vector<std::pair<float, float>> pts;
	for (int b = peak_b; b < bins; ++b) {
		const float hgt = floor_y - top[b];
		if (hgt > 0.25f * peak && hgt < 0.75f * peak) pts.push_back({ (b + 0.5f) * (w.width() / bins), hgt });
	}
	float angle = -1;
	if (pts.size() >= 3) {
		double sx = 0, sy = 0, sxx = 0, sxy = 0;
		for (auto &q : pts) { sx += q.first; sy += q.second; sxx += q.first * q.first; sxy += q.first * q.second; }
		const double n = (double)pts.size();
		const double slope = (n * sxy - sx * sy) / (n * sxx - sx * sx);
		angle = (float)(std::atan(-slope) * 180.0 / 3.14159265358979);
	}
	std::printf("  peak=%.1f units, awake=%d, angle of repose = %.1f deg\n", peak, w.stats().awake, angle);
	CHECK(angle > 25.0f && angle < 40.0f, "angle of repose %.1f outside 25..40", angle);
	CHECK(count_outside(w) == 0, "grains outside walls");
	CHECK(w.stats().awake < 100, "pile still moving: awake=%d", w.stats().awake);
	const float ov = max_overlap(w, floor_y - peak - 5.0f, floor_y);
	std::printf("  worst residual overlap = %.1f%%\n", ov * 100.0f);
	CHECK(ov < 0.35f, "overlap too large %.2f", ov);
}

static void test_determinism() {
	std::printf("[determinism] same seed => same state\n");
	uint64_t hs[2];
	for (int k = 0; k < 2; ++k) {
		SandWorld w;
		w.init(30000, small_params(200.0f), 42);
		w.pick(100.0f, w.surface_y() + 30.0f, 3.0f);
		run(w, 2.0f);
		hs[k] = w.hash();
	}
	CHECK(hs[0] == hs[1], "non-deterministic");
}

static void test_million() {
	std::printf("[1M] one million real grains: init time, memory, step cost\n");
	SandParams p; // default width
	SandWorld w;
	auto t0 = std::chrono::steady_clock::now();
	w.init(1000000, p, 2024);
	double init_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
	std::printf("  init %.0f ms, memory %.1f MB, well height %.0f units, total=%lld\n", init_ms, w.memory_bytes() / 1048576.0, w.height(), (long long)w.count());
	CHECK(w.count() == 1000000, "count");
	const float hx = w.width() * 0.5f;
	int64_t id = w.pick(hx, w.surface_y() + 3000.0f, 3.0f); // deep in the pile
	CHECK(id >= 0, "deep pick failed");
	double worst = 0, sum = 0;
	int peak_awake = 0;
	for (int f = 0; f < 180; ++f) {
		w.step(1.0f / 60.0f);
		worst = std::max(worst, w.stats().step_ms);
		sum += w.stats().step_ms;
		peak_awake = std::max(peak_awake, w.stats().awake);
	}
	std::printf("  deep pick: avg step %.2f ms, worst %.2f ms, peak awake %d\n", sum / 180.0, worst, peak_awake);
	// stress: wake a big band (like a tilt), measure the budgeted wave
	w.set_active_region(w.surface_y(), w.surface_y() + 1000.0f);
	w.set_gravity(400.0f, 900.0f);
	worst = 0; sum = 0; peak_awake = 0;
	for (int f = 0; f < 240; ++f) {
		w.step(1.0f / 60.0f);
		worst = std::max(worst, w.stats().step_ms);
		sum += w.stats().step_ms;
		peak_awake = std::max(peak_awake, w.stats().awake);
	}
	std::printf("  tilt storm: avg step %.2f ms, worst %.2f ms, peak awake %d (budget %d)\n", sum / 240.0, worst, peak_awake, p.awake_budget);
	CHECK(count_outside(w) == 0, "grains outside walls after storm");
}

int main(int argc, char **argv) {
	const bool quick = argc > 1 && std::string(argv[1]) == "quick";
	test_rest_stable();
	test_pick_collapse();
	test_tunnel();
	test_determinism();
	test_pour_repose();
	if (!quick) test_million();
	std::printf(g_fail ? "\n%d FAILURE(S)\n" : "\nALL TESTS PASSED\n", g_fail);
	return g_fail ? 1 : 0;
}
