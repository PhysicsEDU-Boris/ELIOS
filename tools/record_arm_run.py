"""Plays whole sorts (MOVE_TO_BIN, DROP, HOME) through the real MaixCAM2 bridge, off the board, with a
simulated clock and the bin's tag in view, and writes the position reports it really sends:
- assets/control/sorts/<bin>.json: the app's five example sorts (0251), rows of [seconds, six servo degrees]
- test/fixtures/arm_run_b3.json: the B3 one as arm_pose messages
Run again after changing bin_sequences.json:  python3 tools/record_arm_run.py"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "firmware/maixcam2"))
import arm_bridge as ab  # noqa: E402

def record(name):
    t = [100.0]
    arm = ab.ArmBridge(lambda frame: None, clock=lambda: t[0], log=lambda s: None,
                       sequences=ab.load_sequences(ROOT / "firmware/maixcam2/bin_sequences.json"))
    reports, seen = [], []

    def play(cmd, wait=0.0, keep=True, **args):
        reply = arm.handle({"cmd": cmd, "seq": 1, **args}, "app")[0]
        assert reply["event"] == "ack", reply
        for _ in range(4000):
            t[0] += ab.TICK_S
            arm.handle({"cmd": "HEARTBEAT"})
            if arm.align is not None:   # the tag exactly where it was recorded
                tag, saved = arm.align["tag"][0], ab.saved_offset_deg(arm.align["tag"][1])
                seen[:] = [{"id": tag, "cx": min(range(641), key=lambda x: abs(ab.h_angle(x, 640) - saved))}]
            if arm.wants_tags:
                arm.on_tags(seen)
            out = arm.tick()
            r = arm.report()
            if r is not None and keep:
                reports.append({k: r[1][k] for k in ("event", "t", "servo")})
            if out:
                assert out[0][1]["event"] == "motion_done", out
                t[0] += wait
                return
        raise AssertionError(cmd + " never finished")

    closed = list(ab.HOME)
    closed[0] = 75.0
    play("ARM_POSE", keep=False, path=[closed])
    play("MOVE_TO_BIN", 0.5, bin=name)
    tag = ab.BIN_TAG_IDS[name]
    arm.on_tags(seen + [{"id": tag, "cx": 320}] * (tag not in [x["id"] for x in seen]))
    play("DROP")
    play("HOME")
    return reports


assets = ROOT / "assets/control/sorts"
assets.mkdir(parents=True, exist_ok=True)
for name in ("organik", "anorganik", "b3"):
    runs = record(name)
    start = runs[0]["t"]
    rows = [[round(r["t"] - start, 2), *(round(v, 2) for v in r["servo"])] for r in runs]
    (assets / (name + ".json")).write_text("[\n" + ",\n".join(json.dumps(r, separators=(",", ":")) for r in rows) + "\n]\n")
    if name == "b3":
        (ROOT / "test/fixtures/arm_run_b3.json").write_text("[\n" + ",\n".join(json.dumps(r) for r in runs) + "\n]\n")
    print(name, len(rows), "reports,", rows[-1][0], "s")
