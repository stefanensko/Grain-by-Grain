#!/usr/bin/env python3
"""Headless economy & pacing simulator for FONDO Layer 1 (Build #9 branching tree).

Reads game/data/layer1_economy.json and simulates an active player collecting
5,000,000 real grains across 5 sectors with manual drag-to-Furnace, Strato 2
wedged Giara batching, and 1-level-per-node branching upgrades.
"""

import argparse
import json
from pathlib import Path


def group_lv(nodes: list, lv: dict, grp: str) -> int:
    return sum(lv.get(n["id"], 0) for n in nodes if n.get("group") == grp)


def compute_stats(data: dict, lv: dict) -> dict:
    nodes = data["nodes"]
    tools = data["tools"]
    t_idx = 0
    for i, nid in enumerate(["t1", "t2", "t3", "t4", "t5"], start=1):
        if lv.get(nid, 0) > 0:
            t_idx = i
    tool = tools[t_idx]

    grani = group_lv(nodes, lv, "grani")
    manico = group_lv(nodes, lv, "manico")
    svelte = group_lv(nodes, lv, "svelte")
    risalita = group_lv(nodes, lv, "risalita")
    serie = group_lv(nodes, lv, "serie")
    setaccio = group_lv(nodes, lv, "setaccio")
    oro = group_lv(nodes, lv, "oro")
    pepita = group_lv(nodes, lv, "pepita")
    giara = group_lv(nodes, lv, "giara")

    cap = max(1, round((tool["cap"] + grani) * (1.0 + 0.25 * manico)))
    rate = tool["rate"] * (1.22 ** svelte)
    mantice = group_lv(nodes, lv, "mantice")
    crogiolo = group_lv(nodes, lv, "crogiolo")
    scorie = group_lv(nodes, lv, "scorie")
    vena = group_lv(nodes, lv, "vena")
    mercato = group_lv(nodes, lv, "mercato")
    value = (1.0 + 0.35 * setaccio) * (1.0 + 0.18 * mantice) * (1.0 + 0.25 * mercato) * (1.0 + 0.10 * vena)
    gold_p = 0.025 * oro + 0.02 * scorie
    gold_x = 10.0 + 6.0 * pepita
    serie_mult = 1.0 + 0.12 * serie + 0.10 * crogiolo

    jar_caps = [0, 45, 160, 550, 2000]
    jar_cap = jar_caps[min(giara, len(jar_caps) - 1)]

    ants = group_lv(nodes, lv, "formica")
    ant_trip = 3.8 / (1.0 + 0.32 * group_lv(nodes, lv, "zampe"))
    ant_carry = 1 + 2 * group_lv(nodes, lv, "zaino")
    ant_gps = ants * (ant_carry / ant_trip)

    mr = data.get("machine_rates", {})
    mole_gps = group_lv(nodes, lv, "talpa") * float(mr.get("mole_base", 5.0)) * (1.0 + 0.55 * group_lv(nodes, lv, "artigli"))
    pulley_gps = (
        group_lv(nodes, lv, "carrucola")
        * float(mr.get("pulley_base", 12.0))
        * (1.0 + 0.45 * group_lv(nodes, lv, "carrucola_vel"))
        * (1.0 + 0.65 * group_lv(nodes, lv, "carrucola_sec"))
        / 3.2
    )
    conveyor_gps = group_lv(nodes, lv, "nastro") * float(mr.get("conveyor_per_lv", 42.0))
    pump_gps = group_lv(nodes, lv, "pompa") * float(mr.get("pump_per_lv", 120.0))
    excavator_gps = group_lv(nodes, lv, "escavatore") * float(mr.get("excavator_per_lv", 340.0))

    # Manual drag-to-furnace overhead: reduced dramatically once Giara batches multiple scoops into 1 trip!
    drag_trip_t = 0.85 / (1.0 + 0.38 * risalita)
    if jar_cap > cap:
        trips_saved = max(1.0, jar_cap / max(1, cap))
        cycle_grains = jar_cap
        cycle_t = (jar_cap / max(0.1, rate)) + trips_saved * 0.18 + drag_trip_t
    else:
        cycle_grains = cap
        cycle_t = (cap / max(0.1, rate)) + drag_trip_t

    manual_gps = 0.75 * (cycle_grains / max(0.1, cycle_t))
    auto_gps = ant_gps + mole_gps + pulley_gps + conveyor_gps + pump_gps + excavator_gps
    expected_grain_value = value * ((1.0 - gold_p) + gold_p * gold_x) * serie_mult

    return {
        "tool_id": tool["id"],
        "cap": cap,
        "jar_cap": jar_cap,
        "manual_gps": manual_gps,
        "auto_gps": auto_gps,
        "total_gps": manual_gps + auto_gps,
        "ev": expected_grain_value,
    }


def cost_of(node: dict, lv: dict) -> int:
    return round(node["base_cost"] * (node["cost_mul"] ** lv.get(node["id"], 0)))


def unlocked(node: dict, lv: dict, max_stratum: int) -> bool:
    p = node["parent"]
    if p and lv.get(p, 0) <= 0:
        return False
    if max_stratum < int(node.get("req_stratum", 1)):
        return False
    return True


def simulate(data_dir: Path) -> int:
    econ_path = data_dir / "layer1_economy.json"
    data = json.loads(econ_path.read_text(encoding="utf-8"))
    total_grains = data["layer"]["total_grains"]
    grains_per_sector = data["layer"]["grains_per_sector"]
    nodes = data["nodes"]

    lv = {"mano": 1}
    coins = 0.0
    sold = 0.0
    t = 0.0
    dt = 1.0
    max_stratum = 1

    purchases = []
    max_gap = 0.0
    last_buy_t = 0.0

    while sold < total_grains and t < 36000:
        # Reaching 16% of Sector 1 (~160k grains, or crater digging down ~25k grains) exposes Strato 2 (Ochre)
        if sold >= 25000 and max_stratum < 2:
            max_stratum = 2
        if sold >= grains_per_sector * 0.36:
            max_stratum = max(max_stratum, 3)

        st = compute_stats(data, lv)
        g = min(total_grains - sold, st["total_gps"] * dt)
        sold += g
        coins += g * st["ev"]
        t += dt

        while True:
            cands = []
            for n in nodes:
                if n["branch"] == "arch":
                    continue
                if lv.get(n["id"], 0) >= n["max_level"]:
                    continue
                # Tutorial free upgrade unlocked right after first furnace burn (sold >= 1)
                if n["id"] == "svelte_1" and sold < 1.0:
                    continue
                if not unlocked(n, lv, max_stratum):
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
    print(f"Total branching nodes unlocked: {len(purchases)} | Max gap between purchases: {max_gap/60.0:.2f} min")
    print("Key milestones:")
    watch = {"svelte_1", "grani_1", "t1", "giara_1", "t2", "talpa_1", "carrucola_1", "t3", "nastro_1", "t4", "pompa_1", "t5", "escavatore_1"}
    for pt, nid, _nlv, cost, psold in purchases:
        if nid in watch:
            print(f"  {pt/60.0:6.1f} min | {nid:14s} | cost {cost:9,d} | sold {psold:9,d}")

    ok = True
    for n in nodes:
        if n["max_level"] != 1:
            print(f"FAIL: node {n['id']} has max_level={n['max_level']} (expected 1 per branching node)")
            ok = False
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
