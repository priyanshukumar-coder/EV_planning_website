"""
EV Grid Intelligence API — Quick Test Script
=============================================
Tests all endpoints. Run AFTER starting the API server:
    uvicorn ev_api:app --port 8000

Then in a second terminal:
    python test_api.py
"""

import requests, json

BASE = "http://localhost:8000"

def section(title): print(f"\n{'─'*55}\n  {title}\n{'─'*55}")
def ok(label, data): print(f"  ✓ {label}: {json.dumps(data, indent=4)[:300]}...")
def fail(label, r):  print(f"  ✗ {label}: {r.status_code} — {r.text[:200]}")

section("GET /health")
r = requests.get(f"{BASE}/health")
(ok if r.ok else fail)("health", r.json())

section("GET /zones")
r = requests.get(f"{BASE}/zones")
if r.ok:
    zones = r.json()["zones"]
    print(f"  ✓ {len(zones)} zones returned")
    for z in zones:
        status_icon = "🔴" if z["status"]=="critical" else "🟠" if z["status"]=="warning" else "🟢"
        print(f"    {status_icon} {z['zone']:20s}  loading={z['loading_pct']*100:.0f}%")

section("POST /predict")
r = requests.post(f"{BASE}/predict", json={
    "zone": "Koramangala", "adoption_rate": 0.6,
    "horizon_hours": 4, "extra_evs": 0
})
if r.ok:
    d = r.json()
    print(f"  ✓ Peak load    : {d['peak_load_kw']} kW")
    print(f"  ✓ Loading      : {d['peak_loading_pct']*100:.1f}%")
    print(f"  ✓ Violations   : {d['violation_slots']} slots")
    print(f"  ✓ Top SHAP     : {list(d['shap_top_features'].items())[:3]}")
    print(f"  ✓ Slots returned: {len(d['slots'])}")
else:
    fail("predict", r)

section("POST /schedule")
r = requests.post(f"{BASE}/schedule", json={
    "zone": "Koramangala", "adoption_rate": 0.6,
    "horizon_hours": 8, "max_delay_hours": 4.0,
    "inconvenience_weight": 0.4, "extra_evs": 0
})
if r.ok:
    d = r.json()
    print(f"  ✓ Solver       : {d['solver']}")
    print(f"  ✓ Peak before  : {d['peak_unmanaged_kw']} kW")
    print(f"  ✓ Peak after   : {d['peak_scheduled_kw']} kW")
    print(f"  ✓ Reduction    : {d['peak_reduction_pct']}%")
    print(f"  ✓ Violations   : {d['violations_before']} → {d['violations_after']}")
    print(f"  ✓ PAR          : {d['par_before']} → {d['par_after']}")
    print(f"  ✓ Rationale    : {d['rationale'][:120]}...")
else:
    fail("schedule", r)

section("POST /locations")
r = requests.post(f"{BASE}/locations", json={
    "adoption_rate": 0.5, "budget_sites": 5,
    "coverage_radius_km": 2.0, "headroom_threshold": 0.20,
    "grid_resolution": 25
})
if r.ok:
    d = r.json()
    print(f"  ✓ Coverage     : {d['demand_coverage_pct']}%")
    print(f"  ✓ Grid-safe    : {d['grid_safe_pct']}%")
    print(f"  ✓ Sites found  : {len(d['sites'])}")
    for s in d["sites"][:3]:
        print(f"    #{s['rank']} {s['site_id']}  suit={s['suitability_score']:.3f}  "
              f"zone={s['nearest_zone']}  {s['charger_type']}")
else:
    fail("locations", r)

section("POST /whatif — safe scenario")
r = requests.post(f"{BASE}/whatif", json={
    "zone": "Jayanagar", "extra_evs": 100, "adoption_rate": 0.4
})
if r.ok:
    d = r.json()
    print(f"  ✓ Extra EVs    : {d['extra_evs']}")
    print(f"  ✓ Peak (unm)  : {d['peak_unmanaged_kw']} kW  ({d['loading_unmanaged_pct']*100:.1f}%)")
    print(f"  ✓ Breach?      : {d['transformer_breach']}")
    print(f"  ✓ Upgrade?     : {d['infrastructure_upgrade_needed']}")
    print(f"  ✓ Rec          : {d['recommendation']}")

section("POST /whatif — breach scenario")
r = requests.post(f"{BASE}/whatif", json={
    "zone": "Whitefield", "extra_evs": 1500, "adoption_rate": 0.9
})
if r.ok:
    d = r.json()
    print(f"  ✓ Peak (unm)  : {d['peak_unmanaged_kw']} kW  ({d['loading_unmanaged_pct']*100:.1f}%)")
    print(f"  ✓ Breach?      : {d['transformer_breach']}")
    print(f"  ✓ Upgrade?     : {d['infrastructure_upgrade_needed']}")
    print(f"  ✓ Rec          : {d['recommendation'][:120]}...")

print("\n  All tests complete.\n")
