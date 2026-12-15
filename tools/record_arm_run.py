"""Writes test/fixtures/arm_run_b3.json: the position reports the MaixCAM2 bridge really sends during a
whole B3 sort (MOVE_TO_BIN, DROP, HOME), played off the board with a simulated clock and the bin's tag in
view. Run again after changing bin_sequences.json:  python3 tools/record_arm_run.py"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "firmware/maixcam2"))
import arm_bridge as ab  # noqa: E402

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
play("MOVE_TO_BIN", 0.5, bin="b3")
arm.on_tags(seen + [{"id": i, "cx": 320} for i in [ab.BIN_TAG_IDS["b3"]] if i not in [x["id"] for x in seen]])
play("DROP")
play("HOME")
(ROOT / "test/fixtures/arm_run_b3.json").write_text(
    "[\n" + ",\n".join(json.dumps(r) for r in reports) + "\n]\n")
print(len(reports), "reports,", round(reports[-1]["t"] - reports[0]["t"], 1), "s")
