#!/usr/bin/env python3
"""Headless economy & pacing simulator for FONDO Layer 1.

Reads game/data/layer1_economy.json and simulates an active player collecting
1,000,000 real grains, reporting first-purchase time, upgrade intervals, and
total minutes to clear Layer 1.
"""

import argparse
import json
import math
from pathlib import Path


def compute_stats(data: dict, lv: dict) -> dict:
    tools = data["tools"]
    t_idx = 0
    for i, nid in enumerate(["t1", "t2", "t3", "t4", "t5"], start=1):
        if lv.get(nid, 0) > 0:
            t_idx = i
    tool = tools[t_idx]
    cap = round((tool["cap"] + lv.get("grani", 0)) * (1.0 + 0.20 * lv.get("manico", 0)))
    rate = tool["rate"] * (1.15 ** lv.get("svelte", 0))
    value = 1.0 + 0.25 * lv.get("setaccio", 0)
    gold_p = 0.02 * lv.get("oro", 0)
    gold_x = 10.0 + 5.0 * lv.get("pepita", 0)
    auto_throw = lv.get("auto", 0) > 0
    flight = 0.55 * (0.80 ** lv.get("fionda", 0))
    serie_mult = 1.0 + (0.12 * lv.get("serie", 0) if auto_throw else 0.0)

    ants = lv.get("formica", 0)
    ant_trip = 4.5 / (1.0 + 0.25 * lv.get("zampe", 0))
    ant_carry = 1 + lv.get("zaino", 0)
    ant_gps = ants * (ant_carry / ant_trip)

    mr = data.get("machine_rates", {})
    mole_gps = lv.get("talpa", 0) * float(mr.get("mole_base", 3.5)) * (1.0 + 0.45 * lv.get("artigli", 0))
    pulley_gps = (
        lv.get("carrucola", 0)
        * float(mr.get("pulley_base", 6.0))
        * (1.0 + 0.35 * lv.get("carrucola_vel", 0))
        * (1.0 + 0.40 * lv.get("carrucola_sec", 0))
    )
    conveyor_gps = lv.get("nastro", 0) * float(mr.get("conveyor_per_lv", 14.0))
    pump_gps = lv.get("pompa", 0) * float(mr.get("pump_per_lv", 36.0))
    excavator_gps = lv.get("escavatore", 0) * float(mr.get("excavator_per_lv", 85.0))

    # Active player fills hand, then launches (flight*0.4 cooldown; manual adds 0.35s reaction)
    fill_t = cap / max(0.1, rate)
    throw_overhead = flight * 0.4 + (0.0 if auto_throw else 0.35)
    # Assume 75% active engagement duty cycle
    manual_gps = 0.75 * (cap / (fill_t + throw_overhead))
    auto_gps = ant_gps + mole_gps + pulley_gps + conveyor_gps + pump_gps + excavator_gps

    expected_grain_value = value * ((1.0 - gold_p) + gold_p * gold_x) * serie_mult
    return {
        "tool_id": tool["id"],
        "cap": cap,
        "manual_gps": manual_gps,
        "auto_gps": auto_gps,
        "total_gps": manual_gps + auto_gps,
        "ev": expected_grain_value,
    }


def cost_of(node: dict, lv: dict) -> int:
    return round(node["base_cost"] * (node["cost_mul"] ** lv.get(node["id"], 0)))


def unlocked(node: dict, lv: dict) -> bool:
    p = node["parent"]
    return (not p) or lv.get(p, 0) > 0


def simulate(data_dir: Path) -> int:
    econ_path = data_dir / "layer1_economy.json"
    data = json.loads(econ_path.read_text(encoding="utf-8"))
    total_grains = data["layer"]["total_grains"]
    nodes = data["nodes"]

    lv = {"mano": 1}
    coins = 0.0
    sold = 0.0
    t = 0.0
    dt = 1.0

    purchases = []
    max_gap = 0.0
    last_buy_t = 0.0

    while sold < total_grains and t < 36000:
        st = compute_stats(data, lv)
        g = min(total_grains - sold, st["total_gps"] * dt)
        sold += g
        coins += g * st["ev"]
        t += dt

        # Greedy purchase of cheapest affordable non-archeology upgrade (player optimizes progression)
        while True:
            cands = []
            for n in nodes:
                if n["branch"] == "arch":
                    continue
                if lv.get(n["id"], 0) >= n["max_level"]:
                    continue
                if not unlocked(n, lv):
                    continue
                c = cost_of(n, lv)
                if coins >= c:
                    cands.append((c, n))
            if not cands:
                break
            cands.sort(key=lambda x: x[0])
            c, best = cands[0]
            coins -= c
            lv[best["id"]] = lv.get(best["id"], 0) + 1
            gap = t - last_buy_t
            if purchases:
                max_gap = max(max_gap, gap)
            last_buy_t = t
            purchases.append((t, best["id"], lv[best["id"]], c, int(sold)))

    first_buy = purchases[0][0] if purchases else -1
    mins = t / 60.0
    print(f"Layer 1 ({total_grains:,} grains) cleared in {mins:.1f} min ({t:.0f} s)")
    print(f"First purchase at: {first_buy:.1f} s ({purchases[0][1]} lv {purchases[0][2]}, cost {purchases[0][3]})")
    print(f"Total upgrades bought: {len(purchases)} | Max gap between purchases: {max_gap/60.0:.2f} min")
    print("Key milestones:")
    for pt, nid, nlv, cost, psold in purchases:
        if nid in ("grani", "t1", "t2", "t3", "t4", "t5", "auto", "carrucola", "talpa", "nastro", "pompa", "escavatore") and nlv == 1:
            print(f"  {pt/60.0:6.1f} min | {nid:12s} | cost {cost:9,d} | sold {psold:9,d}")

    ok = True
    if first_buy <= 0 or first_buy > 30.0:
        print(f"WARN: first purchase ({first_buy:.1f}s) exceeds 30s target")
        ok = False
    if mins < 10.0 or mins > 360.0:
        print(f"WARN: layer 1 duration ({mins:.1f} min) outside reasonable bounds")
        ok = False
    return 0 if ok else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", type=Path, default=Path("game/data"))
    args = parser.parse_args()
    raise SystemExit(simulate(args.data))
