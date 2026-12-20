"""arm_bridge.py off the board (decision 0235): frames, kinematics vs the sim's golden values,
ARM_POSE, HOME, bin sequences, the DROP guard, the watchdog and an ESP32 reset."""
import json
import math
import tempfile
import unittest
from pathlib import Path

import arm_bridge as ab

HERE = Path(__file__).resolve().parent
GOLDEN = json.loads((HERE.parents[1] / "test/fixtures/arm_kinematics_golden.json").read_text())
PROFILE_GOLDEN = json.loads((HERE.parents[1] / "test/fixtures/arm_profile_golden.json").read_text())


class Clock:
    def __init__(self):
        self.t = 100.0

    def __call__(self):
        return self.t


def rig(**kw):
    clock, frames, logs = Clock(), [], []
    arm = ab.ArmBridge(frames.append, clock=clock, log=logs.append,
                       sequences=kw.get("sequences", ab.load_sequences(HERE / "bin_sequences.json")),
                       config_path=kw.get("config_path"))
    return arm, clock, frames, logs


def run(arm, clock, seconds, heartbeat=True):
    """Ticks for [seconds] with app heartbeats; returns the (owner, reply) the ticks gave."""
    out = []
    for _ in range(int(round(seconds / ab.TICK_S))):
        clock.t += ab.TICK_S
        if heartbeat:
            arm.handle({"cmd": "HEARTBEAT"})
        out += arm.tick()
    return out


def wire(frame):
    payload, crc = frame.rstrip("\n").rsplit(",", 1)
    assert int(crc, 16) == ab.crc8(payload), frame
    return [float(v) for v in payload.split(",")]


RAISED = [75.0, 90.0, 30.0, 120.0, 100.0, 90.0]


class Frames(unittest.TestCase):
    def test_frame_text_and_crc(self):
        self.assertEqual(ab.make_frame(ab.HOME), "180,90,0,180,90,90,{:02X}\n".format(ab.crc8("180,90,0,180,90,90")))
        self.assertEqual(ab.make_frame([75.04, 90, 12.36, 180, 90, -90]).split(",")[:6], ["75", "90", "12.4", "180", "90", "-90"])
        self.assertEqual(ab.crc8("123456789"), 0xF4, "CRC-8 poly 0x07 init 0 check value")

    def test_trim_invert_and_wire_clamp(self):
        trims = [0, 0, 0, 0, 2.5, -3]
        inverted = [False, False, False, True, False, False]
        self.assertEqual(ab.to_wire(ab.HOME, trims, inverted), [180, 90, 0, 0, 92.5, 87])
        self.assertEqual(ab.to_wire([180, 90, 0, 180, 90, 330], [0] * 6, [False] * 6)[5], 300)   # #159: room for centring


class Kinematics(unittest.TestCase):
    """The same golden values the app's Dart port is tested against (sim 75ab797)."""

    def test_joint_points_and_tank(self):
        for c in GOLDEN["fk"]:
            pts = ab.joint_points(c["angles"])
            for p, q in zip(pts, c["points"]):
                for a, b in zip(p, q):
                    self.assertAlmostEqual(a, b, places=4)
            self.assertEqual(ab.unsafe(c["angles"]), c["unsafe"])

    def test_planner(self):
        for c in GOLDEN["plan"]:
            got = ab.plan(c["from"], c["to"])
            if c["path"] is None:
                self.assertIsNone(got)
            else:
                self.assertEqual(len(got), len(c["path"]))
                for w, v in zip(got, c["path"]):
                    for a, b in zip(w, v):
                        self.assertAlmostEqual(a, b, places=6)

    def test_limits_match(self):
        self.assertEqual([list(l) for l in ab.SIM_LIMITS], GOLDEN["limits"])
        self.assertEqual(ab.TANK_Z_MM, GOLDEN["tank_z_mm"])


class ArmPose(unittest.TestCase):
    def test_nothing_is_sent_before_the_first_move(self):
        arm, clock, frames, _ = rig()
        run(arm, clock, 1)
        self.assertEqual(frames, [], "the servos stay as they booted until the app moves the arm")

    def test_plays_the_path_together_and_answers_motion_done_with_the_pose(self):
        arm, clock, frames, _ = rig()
        dur = ab.leg_seconds(ab.HOME, RAISED)
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 7, "path": [RAISED]}, "app"),
                         [{"event": "ack", "seq": 7, "motion_s": round(dur, 2)}])
        out = run(arm, clock, dur / 2)
        self.assertEqual(out, [])
        mid = wire(frames[-1])
        for i in range(6):   # all joints are half way at half time (equal accel and decel ramps are symmetric)
            self.assertAlmostEqual(mid[i], (ab.HOME[i] + RAISED[i]) / 2, delta=1.0)
        out = run(arm, clock, dur / 2 + 0.2)
        self.assertEqual(out, [("app", {"event": "motion_done", "seq": 7, "servo": RAISED})])
        self.assertEqual(wire(frames[-1]), RAISED)
        self.assertEqual(len(frames), len({id(f) for f in frames}), "one frame per tick")

    def test_reports_the_live_pose_only_while_it_moves(self):
        arm, clock, frames, _ = rig()
        self.assertIsNone(arm.report(), "at rest")
        arm.handle({"cmd": "ARM_POSE", "seq": 7, "path": [RAISED]}, "app")
        seen, frames_at = [], []
        for _ in range(20):           # 1 s
            clock.t += ab.TICK_S
            arm.handle({"cmd": "HEARTBEAT"})
            arm.tick()
            r = arm.report()
            if r is not None:
                seen.append(r)
                frames_at.append(wire(frames[-1]))
        self.assertEqual(len(seen), 10, "10 Hz")
        for (owner, msg), sent in zip(seen, frames_at):
            self.assertEqual(owner, "app")
            self.assertNotIn("seq", msg, "not a reply to a command")
            for a, b in zip(msg["servo"], sent):
                self.assertAlmostEqual(a, b, delta=0.06, msg="the pose the ESP32 got in that tick")
        self.assertAlmostEqual(seen[-1][1]["t"] - seen[0][1]["t"], 0.9, delta=0.01)
        run(arm, clock, 10)
        self.assertIsNone(arm.report(), "arrived")

    def test_no_report_while_homing_from_an_unknown_pose(self):
        arm, clock, _, _ = rig()
        arm.on_line("BOOT 1")
        arm.handle({"cmd": "HOME", "seq": 1}, "app")
        run(arm, clock, 1)
        self.assertIsNone(arm.report())
        run(arm, clock, 10)
        arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [RAISED]}, "app")
        run(arm, clock, 0.5)
        self.assertIsNotNone(arm.report(), "known again after HOME")

    def test_refuses_bad_paths_without_moving(self):
        arm, clock, frames, _ = rig()
        for path, why in (([[1, 2, 3]], "invalid_path"), ("x", "invalid_path"),
                          ([[180, 90, 0, 180, 90, 400]], "out_of_range"),
                          ([[180, 90, 0, 180, 141, 90]], "out_of_range"),    # Arm A only 40..140
                          ([[180, 90, 0, 180, 90, 270]], "tank")):           # base 180 with the arm low
            self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": path})[0]["reason"], why, path)
        run(arm, clock, 0.5)
        self.assertEqual(frames, [])

    def test_a_newer_arm_pose_replaces_the_one_in_flight(self):
        arm, clock, _, _ = rig()
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [RAISED]}, "app")
        run(arm, clock, 0.5)
        arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [ab.HOME]}, "app")
        out = run(arm, clock, 10)
        self.assertEqual([r["seq"] for _, r in out], [2])

    def test_home_is_planned_around_the_tank(self):
        arm, clock, frames, _ = rig()
        up = [75.0, 90.0, 0.0, 60.0, 60.0, 90.0]
        turned = up[:5] + [260.0]
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [up, turned]}, "app")
        run(arm, clock, 30)
        self.assertEqual(wire(frames[-1])[5], 260)
        arm.handle({"cmd": "HOME", "seq": 2}, "app")
        out = run(arm, clock, 60)
        self.assertEqual(out[-1][1]["event"], "motion_done")
        self.assertEqual(wire(frames[-1]), ab.HOME)
        for f in frames:
            self.assertFalse(ab.unsafe(ab.to_sim(wire(f))), f)

    def test_home_ack_says_how_long_and_home_or_a_move_replaces_home(self):
        """0241: the app's HOME timeout comes from motion_s; HOME twice or a slider during HOME replans
        (the sim's go_home / _set_axis) instead of answering busy."""
        arm, clock, frames, _ = rig()
        turned = [75.0, 90.0, 0.0, 60.0, 60.0, 260.0]
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [turned]}, "app")
        run(arm, clock, 20)
        ack = arm.handle({"cmd": "HOME", "seq": 2}, "app")[0]
        self.assertEqual(ack["event"], "ack")
        way = ab.plan(ab.to_sim(turned), ab.to_sim(ab.HOME))
        legs = [turned] + [ab.from_sim(w, ab.HOME[0]) for w in way]
        self.assertAlmostEqual(ack["motion_s"], sum(ab.leg_seconds(a, b) for a, b in zip(legs, legs[1:])), places=1)
        self.assertGreater(ack["motion_s"], 5, "longer than the app's old fixed 5 s HOME timeout")
        run(arm, clock, 1)
        self.assertEqual(arm.handle({"cmd": "HOME", "seq": 3}, "app")[0]["event"], "ack")
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 4, "path": [RAISED]}, "app")[0]["event"], "ack")
        self.assertEqual(arm.handle({"cmd": "HOME", "seq": 5}, "app")[0]["event"], "ack")
        out = run(arm, clock, 20)
        self.assertEqual([(r["event"], r["seq"]) for _, r in out], [("motion_done", 5)])
        self.assertEqual(wire(frames[-1]), ab.HOME)
        arm.on_line("BOOT reason=poweron")
        self.assertEqual(arm.handle({"cmd": "HOME", "seq": 6}, "app")[0]["motion_s"], ab.UNKNOWN_HOME_S)

    def test_a_path_planned_from_the_apps_goal_is_replanned_from_where_the_arm_is(self):
        """0241, the sim's _request plans from the command now, not from the last goal."""
        arm, clock, frames, _ = rig()
        low = [75.0, 90.0, 0.0, 180.0, 140.0, 90.0]   # leaning forward, low
        up = [75.0, 90.0, 0.0, 60.0, 60.0, 90.0]
        turned = up[:5] + [260.0]                       # high, behind the base over the tank
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [low]}, "app")
        run(arm, clock, 5)
        arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [up]}, "app")
        run(arm, clock, 0.1)                          # the app's goal is up; the arm is still low
        self.assertFalse(ab.path_unsafe(ab.to_sim(up), ab.to_sim(turned)), "the app's straight path from its goal")
        self.assertTrue(ab.path_unsafe(ab.to_sim(arm.cmd), ab.to_sim(turned)), "straight from here hits the tank")
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 3, "path": [turned]}, "app")[0]["event"], "ack")
        out = run(arm, clock, 30)
        self.assertEqual(out[-1][1]["servo"], turned)
        for f in frames:
            self.assertFalse(ab.unsafe(ab.to_sim(wire(f))), f)

    def test_status_pick_and_lock(self):
        arm, _, _, _ = rig()
        st = arm.handle({"cmd": "STATUS", "seq": 1})[0]
        self.assertEqual((st["event"], st["at_home"], st["servo"]), ("ack", True, ab.HOME))
        self.assertEqual(arm.handle({"cmd": "PICK", "seq": 2})[0]["reason"], "not_implemented")
        self.assertEqual(arm.handle({"cmd": "LOCK_DRIVE", "seq": 3}), [{"event": "ack", "seq": 3}])


class BinsAndDrop(unittest.TestCase):
    def at_bin(self):
        arm, clock, frames, logs = rig()
        self.assertEqual(arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"}, "app")[0]["event"], "ack")
        out = run(arm, clock, 60)
        self.assertEqual([r["event"] for _, r in out], ["motion_done"])
        move, _ = ab.load_sequences(HERE / "bin_sequences.json")["b3"]
        self.assertEqual(wire(frames[-1]), [round(v, 1) for v in move[-1][0]], "stops at the state point (Pose 2)")
        return arm, clock, frames, logs

    def test_a_bin_without_a_sequence(self):
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        del seqs["organik"]
        arm, _, _, _ = rig(sequences=seqs)
        self.assertEqual(arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "organik"})[0]["reason"], "no_sequence")
        self.assertEqual(arm.handle({"cmd": "MOVE_TO_BIN", "seq": 2, "bin": "x"})[0]["reason"], "invalid_bin")

    def test_every_bin_moves_and_drops(self):
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        self.assertEqual(set(seqs), set(ab.BIN_TAG_IDS))
        for name in sorted(seqs):
            arm, clock, frames, _ = rig()
            self.assertEqual(arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": name})[0]["event"], "ack", name)
            self.assertEqual([r["event"] for _, r in run(arm, clock, 60)], ["motion_done"], name)
            self.assertEqual(wire(frames[-1]), [round(v, 1) for v in seqs[name][0][-1][0]], name)
            arm.on_tags([ab.BIN_TAG_IDS[name]])
            self.assertEqual(arm.handle({"cmd": "DROP", "seq": 2})[0]["event"], "ack", name)
            self.assertEqual([r["event"] for _, r in run(arm, clock, 60)], ["motion_done"], name)
            self.assertIn(180.0, [wire(f)[0] for f in frames], name + " opens the gripper")

    def test_anorganik_turns_left_away_from_where_the_base_sticks(self):
        # 0253: on two videos the base stuck a quarter turn to the right, at 15 and at 32 deg/s
        arm, clock, frames, _ = rig()
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "anorganik"}, "app")
        run(arm, clock, 60)
        self.assertEqual(arm.cmd[ab.BASE], -83.0)
        arm.on_tags([ab.BIN_TAG_IDS["anorganik"]])
        arm.handle({"cmd": "DROP", "seq": 2}, "app")
        run(arm, clock, 60)
        arm.handle({"cmd": "HOME", "seq": 3}, "app")
        run(arm, clock, 60)
        self.assertLessEqual(max(wire(f)[ab.BASE] for f in frames), ab.HOME[ab.BASE])

    def test_sorts_turn_the_base_like_home(self):
        # 0252: HOME (32 deg/s, 10 deg/s2) did not slip on video; the 15 deg/s turn stalled, the recorded one braked at 45
        for name in ("anorganik", "organik", "b3"):
            arm, clock, frames, _ = rig()
            arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": name}, "app")
            run(arm, clock, 60)
            arm.on_tags([ab.BIN_TAG_IDS[name]])
            arm.handle({"cmd": "DROP", "seq": 2}, "app")
            run(arm, clock, 60)
            base = [wire(f)[ab.BASE] for f in frames]
            n = int(round(0.5 / ab.TICK_S))   # speed over half seconds: the wire rounds to 0.1 deg
            speed = [(b - a) / (n * ab.TICK_S) for a, b in zip(base, base[n:])]
            self.assertGreater(max(map(abs, speed)), 18, name + " is not the 15 deg/s turn again")   # 0255: shorter turns peak lower
            self.assertLessEqual(max(map(abs, speed)), 32.3, name)
            accel = max(abs(b - a) / (n * ab.TICK_S) for a, b in zip(speed, speed[n:]))
            self.assertLessEqual(accel, 11, name + " starts and brakes no harder than HOME")
            self.assertGreater(max(base) - min(base), 90, name + " really turned")

    def test_every_sequence_passes_well_over_the_tank(self):
        # 0250: the arm was still rising while the base reached the tank: 0.2 mm left at Anorganik, 1.8 at B3 (joints only; the fingertips hang about 40 mm lower)
        for name, (move, drop) in ab.load_sequences(HERE / "bin_sequences.json").items():
            at = ab.to_sim(ab.HOME)
            for goal, *_ in move + drop:
                for to in ab.plan(at, ab.to_sim(goal)):
                    for k in range(201):
                        pts = ab.joint_points([a + (b - a) * k / 200 for a, b in zip(at, to)])
                        for p in pts[2:]:
                            if p[1] > 1e-3:
                                self.assertGreater(p[2] - ab.TANK_Z_MM, 50, (name, goal))
                    at = to

    def test_the_raise_and_the_lowering_at_home_are_slow(self):
        # owner, 16 Dec: without the base to wait for, the wrist rose at 36 deg/s (20 before); halved
        for name in ("anorganik", "b3"):
            arm, clock, frames, _ = rig()
            arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": name}, "app")
            run(arm, clock, 60)
            arm.on_tags([ab.BIN_TAG_IDS[name]])
            arm.handle({"cmd": "DROP", "seq": 2}, "app")
            run(arm, clock, 60)
            pitch = [wire(f)[2] for f in frames]
            self.assertLessEqual(max(abs(b - a) for a, b in zip(pitch, pitch[1:])), 18 * ab.TICK_S + 0.11, name)

    def test_drop_needs_the_bin_and_its_tag(self):
        arm, clock, _, _ = rig()
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 1})[0]["reason"], "not_at_bin")
        arm, clock, frames, logs = self.at_bin()
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 2})[0]["reason"], "bin_not_confirmed")
        arm.on_tags([3])   # organik's tag at the B3 bin
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 3})[0]["reason"], "bin_not_confirmed")
        arm.on_tags([4])
        run(arm, clock, ab.BIN_TAG_FRESH_S + 0.1)
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 4})[0]["reason"], "bin_not_confirmed", "stale tag")
        arm.on_tags([4])
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 5}, "app"), [{"event": "ack", "seq": 5}])
        out = run(arm, clock, 60)
        self.assertEqual([(o, r["event"], r["servo"]) for o, r in out], [("app", "motion_done", ab.HOME)], "the last step is home")
        grips = [wire(f)[0] for f in frames]
        self.assertIn(180.0, grips, "the release step opens the gripper")

    def test_drop_needs_the_tag_near_its_saved_line(self):
        # #159 take 3: tag 2 in view but ~30 deg off (the base stopped short) still dropped, into B3
        arm, clock, _, _ = self.at_bin()
        _, (tid, norm) = ab.load_sequences(HERE / "bin_sequences.json")["b3"][0][-1][2:4]
        f = 320 / math.tan(math.radians(ab.CAM_HFOV_DEG) / 2)
        cx = lambda deg: 320 + f * math.tan(math.radians(ab.saved_offset_deg(norm) + deg))
        arm.on_tags([{"id": tid, "cx": cx(ab.DROP_TOL_DEG + 1)}], 640)
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 2})[0]["reason"], "bin_not_aligned")
        arm.on_tags([{"id": tid, "cx": cx(ab.DROP_TOL_DEG + 1)}], 640)
        arm.on_tags([], 640)   # robot test 30 Nov: the tag flickers out of the last search
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 3})[0]["reason"], "bin_not_aligned")
        arm.on_tags([{"id": tid, "cx": cx(ab.DROP_TOL_DEG - 1)}], 640)
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 4})[0]["event"], "ack")

    def test_over_a_bin_the_stick_may_pass_the_base_end_until_home(self):
        # #159: a base that stopped short must be able to turn on past its end (Anorganik is on the left, 0253)
        arm, clock, frames, _ = rig()
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "anorganik"}, "app")
        run(arm, clock, 60)
        past = list(arm.cmd)
        past[ab.BASE] = -110.0
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [past]})[0]["event"], "ack")
        run(arm, clock, 5)
        self.assertEqual(arm.cmd[ab.BASE], -110.0)
        past[ab.BASE] = -121.0
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 3, "path": [past]})[0]["reason"], "out_of_range")
        past[0] = 180.0   # RELEASE where it is
        past[ab.BASE] = -110.0
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 4, "path": [past]})[0]["event"], "ack")
        run(arm, clock, 5)
        arm.handle({"cmd": "HOME", "seq": 5})
        run(arm, clock, 30)
        away = list(ab.HOME)
        away[ab.BASE] = -91.0
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 6, "path": [away]})[0]["reason"], "out_of_range",
                         "after HOME the old limit is back")

    def test_any_other_move_leaves_the_bin(self):
        arm, clock, _, _ = self.at_bin()
        arm.on_tags([4])
        arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [RAISED]})
        arm.on_tags([4])
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 3})[0]["reason"], "not_at_bin")

    def test_busy_while_a_sequence_plays(self):
        arm, clock, _, _ = rig()
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"})
        run(arm, clock, 0.5)
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [RAISED]})[0]["reason"], "busy")


class Safety(unittest.TestCase):
    def test_watchdog_holds_the_arm(self):
        arm, clock, frames, _ = rig()
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [RAISED]}, "app")
        run(arm, clock, 0.5)
        out = run(arm, clock, ab.WATCHDOG_S + 0.2, heartbeat=False)
        self.assertEqual(out, [("app", {"event": "error", "seq": 1, "reason": "watchdog"})])
        held = wire(frames[-1])
        run(arm, clock, 1, heartbeat=True)
        self.assertEqual(wire(frames[-1]), held, "holds, never releases")
        self.assertNotEqual(held, RAISED)

    def test_a_late_app_pauses_a_bin_sequence_which_then_carries_on(self):
        """0240 lag guard: 3 s of silence mid MOVE_TO_BIN pauses it in place; it ends as without the gap."""
        ref, rclock, rframes, _ = rig()
        ref.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"}, "app")
        ref_out = run(ref, rclock, 60)
        arm, clock, frames, logs = rig()
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"}, "app")
        run(arm, clock, 2.0)
        self.assertEqual(run(arm, clock, 3.0, heartbeat=False), [], "no error inside the grace")
        self.assertIsNotNone(arm.paused_at)
        still = [wire(f) for f in frames[-10:]]
        self.assertTrue(all(f == still[0] for f in still), "paused: the same pose streamed")
        out = run(arm, clock, 60)
        self.assertEqual([r["event"] for _, r in out], ["motion_done"])
        self.assertEqual(out[0][1]["servo"], ref_out[0][1]["servo"], "same end point as without the pause")
        self.assertGreaterEqual(out[0][1]["paused_s"], 1.9)
        self.assertTrue(any("paused" in l for l in logs) and any("carries on" in l for l in logs))

    def test_a_long_silence_still_stops_the_sequence(self):
        arm, clock, _, _ = rig()
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"}, "app")
        run(arm, clock, 1.0)
        out = run(arm, clock, ab.SEQ_GRACE_S + 0.2, heartbeat=False)
        self.assertEqual([(r["event"], r.get("reason")) for _, r in out], [("error", "watchdog")])
        self.assertIsNone(arm.motion)

    def test_a_manual_move_keeps_the_one_second_watchdog(self):
        arm, clock, _, _ = rig()
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [RAISED]}, "app")
        out = run(arm, clock, ab.WATCHDOG_S + 0.2, heartbeat=False)
        self.assertEqual([r.get("reason") for _, r in out], ["watchdog"])

    def test_a_silent_esp32_is_reported_and_logged_once(self):
        arm, clock, _, logs = rig()
        self.assertIsNone(arm.handle({"cmd": "STATUS", "seq": 1})[0]["esp32_age_s"], "never heard")
        arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [RAISED]})
        run(arm, clock, ab.ESP32_SILENT_S + 1)
        self.assertEqual(sum("ESP32 silent" in l for l in logs), 1)
        arm.on_line("STAT rx=1 bad=0 i2c=0 fix=0 reinit=0 spike=0 out=-")
        run(arm, clock, 0.5)
        self.assertEqual(arm.handle({"cmd": "STATUS", "seq": 3})[0]["esp32_age_s"], 0.5)
        run(arm, clock, ab.ESP32_SILENT_S + 1)
        self.assertEqual(sum("ESP32 silent" in l for l in logs), 2, "silent again after it had spoken")

    def test_hold_and_stop_freeze(self):
        arm, clock, frames, _ = rig()
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [RAISED]}, "app")
        run(arm, clock, 0.5)
        self.assertEqual([r["event"] for r in arm.handle({"cmd": "HOLD", "seq": 2})], ["ack", "motion_done"])
        held = wire(frames[-1])
        run(arm, clock, 2)
        self.assertEqual(wire(frames[-1]), held)

    def test_plain_stop_holds_but_limp_stop_releases_until_home(self):
        arm, clock, frames, _ = rig()
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [RAISED]}, "app")
        run(arm, clock, 0.5)
        arm.handle({"cmd": "STOP", "seq": 2})   # a reconnect's STOP: the arm keeps holding
        held = wire(frames[-1])
        run(arm, clock, 1)
        self.assertEqual(wire(frames[-1]), held)
        self.assertEqual(arm.handle({"cmd": "STOP", "seq": 3, "limp": True})[0]["event"], "ack")
        payload = ",,,,,"
        self.assertEqual(frames[-1], "{},{:02X}\n".format(payload, ab.crc8(payload)), "every field empty")
        n = len(frames)
        run(arm, clock, 1)
        self.assertEqual(len(frames), n, "nothing streamed over the released arm")
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 4, "path": [RAISED]})[0]["reason"], "pose_unknown")
        arm.handle({"cmd": "HOME", "seq": 5}, "app")
        run(arm, clock, ab.UNKNOWN_HOME_S + 0.2)
        self.assertEqual(wire(frames[-1]), ab.HOME)

    def test_esp32_reset_stops_streaming_until_home(self):
        arm, clock, frames, logs = rig()
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [RAISED]}, "app")
        run(arm, clock, 20)
        arm.on_line("BOOT reason=brownout\r")
        n = len(frames)
        run(arm, clock, 1)
        self.assertEqual(len(frames), n, "no frame after a reset")
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [RAISED]})[0]["reason"], "pose_unknown")
        self.assertEqual(arm.handle({"cmd": "MOVE_TO_BIN", "seq": 3, "bin": "b3"})[0]["reason"], "pose_unknown")
        st = arm.handle({"cmd": "STATUS", "seq": 4})[0]
        self.assertEqual((st["servo"], st["esp32_boot"]), (None, "reason=brownout"))
        arm.handle({"cmd": "HOME", "seq": 5}, "app")
        out = run(arm, clock, ab.UNKNOWN_HOME_S + 0.2)
        self.assertEqual(out[-1][1]["event"], "motion_done")
        self.assertEqual(wire(frames[-1]), ab.HOME)
        self.assertEqual(arm.handle({"cmd": "ARM_POSE", "seq": 6, "path": [RAISED]})[0]["event"], "ack")

    def test_stat_lines_are_kept(self):
        arm, _, _, _ = rig()
        arm.on_line("STAT rx=10 bad=0 i2c=0 fix=0 reinit=0 spike=0 out=180,90,0,180,90,90")
        self.assertTrue(arm.handle({"cmd": "STATUS", "seq": 1})[0]["esp32_stat"].startswith("rx=10"))


class Config(unittest.TestCase):
    def test_config_maps_the_apps_order_and_persists(self):
        with tempfile.TemporaryDirectory() as d:
            path = str(Path(d) / "arm.json")
            arm, clock, frames, _ = rig(config_path=path)
            reply = arm.handle({"cmd": "CONFIG", "seq": 1, "trims": [1, 2, 3, 4, 5],
                                "inverted": [False, True, False, False, False], "baseRate": 40})
            self.assertEqual(reply, [{"event": "ack", "seq": 1}])
            self.assertEqual(arm.trims, [0, 5, 4, 3, 2, 1], "app order Base, Arm A, Arm B, Pitch, Yaw")
            self.assertEqual(arm.inverted, [False, False, False, False, True, False])
            again, _, _, _ = rig(config_path=path)
            self.assertEqual((again.trims, again.inverted), (arm.trims, arm.inverted))
            self.assertEqual(arm.handle({"cmd": "CONFIG", "seq": 2, "trims": [99, 0, 0, 0, 0],
                                         "inverted": [False] * 5})[0]["reason"], "invalid_config")

    def test_config_inverts_the_gripper_and_status_reports_the_config(self):
        """0241: Advanced settings' gripper invert reaches the wire; STATUS shows what the board uses."""
        arm, clock, frames, _ = rig()
        arm.handle({"cmd": "CONFIG", "seq": 1, "trims": [0, 0, 0, 0, 2], "inverted": [False] * 5, "gripInverted": True})
        st = arm.handle({"cmd": "STATUS", "seq": 2})[0]
        self.assertEqual((st["trims"], st["inverted"]), ([0, 2, 0, 0, 0, 0], [True] + [False] * 5))
        arm.handle({"cmd": "ARM_POSE", "seq": 3, "path": [ab.HOME]}, "app")
        run(arm, clock, 0.1)
        self.assertEqual(wire(frames[-1])[:2], [0, 92], "gripper 180 inverted, wrist yaw 90 + trim 2")
        arm.handle({"cmd": "CONFIG", "seq": 4, "trims": [0] * 5, "inverted": [False] * 5})
        run(arm, clock, 0.1)
        self.assertEqual(wire(frames[-1])[:2], [180, 90], "a trim change shows on the next frame, no move needed")

    def test_config_profile_is_applied_saved_and_reported(self):
        """0240: CONFIG.profile drives manual moves; bad values are clamped, not rejected."""
        with tempfile.TemporaryDirectory() as d:
            path = str(Path(d) / "arm.json")
            arm, clock, _, _ = rig(config_path=path)
            self.assertEqual(arm.profile, ab.DEFAULT_PROFILE, "no profile yet (or a file from before 0240)")
            prof = {"Arm Base": {"vmax": 500, "accel": 0.72, "decel": 0.18}, "Arm A": {"vmax": "x"}}
            reply = arm.handle({"cmd": "CONFIG", "seq": 1, "trims": [0] * 5, "inverted": [False] * 5, "profile": prof})
            self.assertEqual(reply, [{"event": "ack", "seq": 1}])
            self.assertEqual(arm.profile["Arm Base"], {"vmax": 32.0, "accel": 0.72, "decel": 0.18})
            self.assertEqual(arm.profile["Arm A"], ab.DEFAULT_PROFILE["Arm A"])
            self.assertEqual(arm.handle({"cmd": "STATUS", "seq": 2})[0]["profile"], arm.profile)
            arm.handle({"cmd": "ARM_POSE", "seq": 3, "path": [RAISED]})
            self.assertEqual(arm.leg[5], ab._axes(arm.profile))
            again, _, _, _ = rig(config_path=path)
            self.assertEqual(again.profile, arm.profile, "saved with the trims")
            arm.handle({"cmd": "CONFIG", "seq": 4, "trims": [0] * 5, "inverted": [False] * 5})
            self.assertEqual(arm.profile, ab.DEFAULT_PROFILE, "an app from before 0240 sends none: defaults")


class SpeedProfile(unittest.TestCase):
    """0240 section 1, against robotic_hand_sim's ProfiledMotion (test/fixtures/arm_profile_golden.json)."""

    def test_clamping_matches_the_sim(self):
        self.assertEqual(PROFILE_GOLDEN["axes"], [a[0] for a in ab.AXES])
        for name, p in PROFILE_GOLDEN["profiles"].items():
            self.assertEqual(ab.complete_profile(p["input"]), p["clean"], name)
        self.assertEqual([g["vmax"] for g in ab.DEFAULT_PROFILE.values()], [72.0, 36.0, 36.0, 24.0, 24.0, 32.0])

    def test_leg_time_and_positions_match_the_sim(self):
        for leg in PROFILE_GOLDEN["legs"]:
            prof = PROFILE_GOLDEN["profiles"][leg["profile"]]["input"]
            dur = ab.leg_seconds(leg["start"], leg["goal"], prof)
            self.assertAlmostEqual(dur, leg["seconds"], places=5, msg=leg["profile"])
            axes = ab._axes(prof)
            for s in leg["samples"]:
                u = s["u"]
                got = leg["goal"] if u >= 1.0 else [a + (b - a) * ab.ramp(u, ta, td)
                                                     for a, b, (_, ta, td) in zip(leg["start"], leg["goal"], axes)]
                for g, want in zip(got, s["cmd"]):
                    self.assertAlmostEqual(g, want, places=4, msg="{} u={}".format(leg["profile"], u))

    def test_ramp_is_smooth_and_never_faster_than_vmax(self):
        for leg in PROFILE_GOLDEN["legs"]:
            prof = PROFILE_GOLDEN["profiles"][leg["profile"]]["input"]
            dur = ab.leg_seconds(leg["start"], leg["goal"], prof)
            for (a, b, (vmax, ta, td)) in zip(leg["start"], leg["goal"], ab._axes(prof)):
                self.assertEqual(ab.ramp(0.0, ta, td), 0.0)
                self.assertAlmostEqual(ab.ramp(1.0, ta, td), 1.0, places=9)
                for edge in (ta, 1.0 - td):   # both formulas meet at the ramp ends
                    self.assertAlmostEqual(ab.ramp(edge - 1e-9, ta, td), ab.ramp(edge + 1e-9, ta, td), places=6)
                n, prev = 400, 0.0
                for k in range(1, n + 1):
                    s = ab.ramp(k / n, ta, td)
                    self.assertGreaterEqual(s, prev - 1e-12)
                    if dur > 0:
                        self.assertLessEqual(abs(b - a) * (s - prev) * n / dur, vmax + 1e-6)
                    prev = s

    def test_sequence_steps_keep_their_saved_profile(self):
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        for name, (move, drop) in seqs.items():
            for _, _, prof, _ in move + drop:
                self.assertEqual(prof["Arm Base"], {"vmax": 32.0, "accel": 0.72, "decel": 0.18}, name)
                self.assertEqual(prof["Arm A"], {"vmax": 24.0, "accel": 0.33, "decel": 0.33}, name)

    def test_a_step_without_motion_plays_at_the_defaults(self):
        data = {"bins": {"b3": {"sequence": "s", "state_point": "a", "release": "b"}},
                "sequences": [{"name": "s", "steps": [
                    {"name": "a", "servo": dict(zip([x[0] for x in ab.AXES], RAISED))},
                    {"name": "b", "servo": dict(zip([x[0] for x in ab.AXES], ab.HOME)), "motion": {"Arm Base": "x"}}]}]}
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "s.json"
            path.write_text(json.dumps(data))
            (move, drop) = ab.load_sequences(path)["b3"]
        self.assertEqual(move[0][2], ab.DEFAULT_PROFILE)
        self.assertEqual(drop[0][2], ab.DEFAULT_PROFILE, "a bad motion falls back too")

    def test_sequence_plays_each_steps_profile_then_the_live_one_again(self):
        slow = ab.complete_profile({a[0]: {"vmax": 5, "accel": 0.5, "decel": 0.5} for a in ab.AXES})
        step = ab.complete_profile({"Arm B": {"vmax": 12, "accel": 0.2, "decel": 0.6}})
        lifted = [75.0, 90.0, 138.1, 131.22, 76.37, 12.99]   # Right-Tank-New Pose 1 and 2:
        turned = [75.0, 90.0, 180.0, 86.66, 75.91, -82.0]    # the planner adds a leg between them
        self.assertEqual(len(ab.plan(ab.to_sim(lifted), ab.to_sim(turned))), 2)
        seqs = {"b3": ([(lifted, 0.2, step, None), (turned, 0.2, step, None)], [(list(ab.HOME), 0.0, step, None)])}
        arm, clock, _, _ = rig(sequences=seqs)
        arm.profile = slow                                 # the live (CONFIG) profile
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"})
        played = ab.home_turn(step, lifted[5] - ab.HOME[5])   # 0252: the step's profile, the base like HOME
        self.assertAlmostEqual(arm.leg[3], ab.leg_seconds(ab.HOME, lifted, played))
        self.assertEqual(arm.leg[5], ab._axes(played))
        turn = ab.home_turn(step, turned[5] - lifted[5])
        self.assertEqual([l[2] for l in arm.legs], [turn] * len(arm.legs), "planner legs keep the step's profile")
        self.assertEqual([r["event"] for _, r in run(arm, clock, 60)], ["motion_done"])
        arm.handle({"cmd": "ARM_POSE", "seq": 2, "path": [turned[:5] + [190.0]]})
        self.assertEqual(arm.leg[5], ab._axes(slow), "manual moves use the live profile again")

    def test_bad_values_fall_back_to_the_defaults(self):
        bad = {"Arm Base": {"vmax": float("nan"), "accel": 0.5, "decel": 0.5}, "Arm A": {"vmax": "fast"},
               "Arm B": "x", "Gripper": {"vmax": 10, "accel": None, "decel": 0.2}}
        self.assertEqual(ab.complete_profile(bad), ab.DEFAULT_PROFILE)
        self.assertEqual(ab.complete_profile(None), ab.DEFAULT_PROFILE)
        self.assertEqual(ab.complete_profile([1, 2]), ab.DEFAULT_PROFILE)

    def test_bridge_streams_the_profiled_leg(self):
        leg = next(l for l in PROFILE_GOLDEN["legs"] if l["profile"] == "default" and l["goal"] == RAISED)
        arm, clock, frames, _ = rig()
        arm.handle({"cmd": "ARM_POSE", "seq": 1, "path": [RAISED]})
        t0 = clock.t
        for s in leg["samples"][1:-1]:
            run(arm, clock, t0 + s["u"] * leg["seconds"] - clock.t)
            u = (clock.t - t0) / leg["seconds"]
            want = [a + (b - a) * ab.ramp(u, ta, td) for a, b, (_, ta, td) in zip(ab.HOME, RAISED, ab._axes(None))]
            self.assertEqual(wire(frames[-1]), [round(v, 1) for v in want], "u={:.2f}".format(u))


class TagCentring(unittest.TestCase):
    """0240 section 5: Arm Base steers a tagged step's live tag back onto its saved line."""
    TAG = (4, 0.1)

    def play(self, slip, sign=-1.0, seen=True, seconds=30, camera=None, pose=RAISED):
        """One tagged step to RAISED. The hand camera turns with the base: turning it plus (clockwise) moves
        the tag left in the image (sign=1: a camera that turns the other way, i.e. a wrong AZ_SIGN)."""
        seqs = {"b3": ([(list(pose), 0.2, ab.DEFAULT_PROFILE, self.TAG)], [(list(ab.HOME), 0.0, ab.DEFAULT_PROFILE, None)])}
        arm, clock, _, _ = rig(sequences=seqs)
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"}, "app")
        target = ab.saved_offset_deg(self.TAG[1])
        f = 320 / math.tan(math.radians(ab.CAM_HFOV_DEG) / 2)
        out = []
        for _ in range(int(seconds / ab.TICK_S)):
            clock.t += ab.TICK_S
            arm.handle({"cmd": "HEARTBEAT"})
            d = arm.cmd[ab.BASE] - (pose[ab.BASE] + slip)
            h = target + (sign * d if camera is None else camera(d))
            arm.on_tags([{"id": 4, "cx": 320 + f * math.tan(math.radians(h))}] if seen else [], 640)
            out += arm.tick()
            if out:
                break
        self.assertEqual([r["event"] for _, r in out], ["motion_done"])
        return arm, out[0][1]

    def test_a_slipped_base_is_centred_and_kept(self):
        arm, done = self.play(slip=6.0)
        self.assertEqual(done["align"][-1]["note"], "centred")
        self.assertAlmostEqual(done["base_corr"], 6.0, delta=ab.ALIGN_TOL_DEG)
        self.assertAlmostEqual(done["servo"][ab.BASE], RAISED[ab.BASE] + arm.base_corr, places=6)
        self.assertEqual(arm.handle({"cmd": "STATUS", "seq": 2})[0]["base_corr"], round(arm.base_corr, 2))

    def sort_home(self, slip):
        """A sort of a base that slipped, ended as the app ends it: DROP, then HOME."""
        arm, _ = self.play(slip=slip)
        corr = arm.base_corr
        arm.on_tags([4])
        arm.handle({"cmd": "DROP", "seq": 2}, "app")
        self.finish(arm)
        arm.handle({"cmd": "HOME", "seq": 3}, "app")
        self.finish(arm)
        return arm, corr

    def finish(self, arm):
        for _ in range(int(60 / ab.TICK_S)):
            arm.clock.t += ab.TICK_S
            arm.handle({"cmd": "HEARTBEAT"})
            if any(r["event"] == "motion_done" for _, r in arm.tick()):
                return
        self.fail("no motion_done")

    def test_the_small_line_up_turn_is_gentle_too(self):
        # 0252: 5 degrees at the step's own speed would start and brake far harder than HOME
        seqs = {"b3": ([(list(RAISED), 0.2, ab.DEFAULT_PROFILE, self.TAG)], [])}
        arm, clock, _, _ = rig(sequences=seqs)
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "b3"}, "app")
        run(arm, clock, arm.leg[3] + 0.1)
        self.assertTrue(arm._shift(5.0, clock.t))
        self.assertGreater(arm.leg[3], 1.4)

    def test_home_after_a_sort_keeps_the_correction(self):
        for slip in (6.0, -6.0):
            arm, corr = self.sort_home(slip)
            self.assertAlmostEqual(corr, slip, delta=ab.ALIGN_TOL_DEG)
            self.assertAlmostEqual(arm.cmd[ab.BASE], ab.HOME[ab.BASE] + corr, places=6, msg="the real home")
            self.assertEqual(arm.cmd[:ab.BASE], ab.HOME[:ab.BASE])
            st = arm.handle({"cmd": "STATUS", "seq": 4})[0]
            self.assertTrue(st["at_home"])
            self.assertEqual(st["base_corr"], round(corr, 2))

    def test_the_next_sort_starts_from_the_correction_without_adding_it_twice(self):
        arm, corr = self.sort_home(6.0)
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 5, "bin": "b3"}, "app")
        goal = arm.legs[-1][0] if arm.legs else arm.leg[1]
        self.assertAlmostEqual(goal[ab.BASE], RAISED[ab.BASE] + corr, places=6)

    def test_no_correction_makes_the_saved_sorts_refuse(self):
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        for name in seqs:
            for corr in range(-30, 31, 5):
                arm, clock, _, _ = rig(sequences=seqs)
                arm.base_corr = float(corr)
                arm.cmd = arm._home()
                for cmd in ("MOVE_TO_BIN", "DROP", "HOME"):
                    arm.on_tags([ab.BIN_TAG_IDS[name]])
                    r = arm.handle({"cmd": cmd, "seq": 1, "bin": name}, "app")[0]
                    self.assertEqual(r["event"], "ack", (name, corr, cmd, r))
                    self.finish(arm)
                self.assertAlmostEqual(arm.cmd[ab.BASE], ab.HOME[ab.BASE] + corr, places=6)

    def test_an_esp32_restart_without_its_boot_line_is_noticed(self):
        # 0250, robot test 16 Dec: the arm's power was cycled, no BOOT line came, the old +16.5 deg stayed
        arm, _ = self.sort_home(6.0)
        stat = "STAT rx={} bad=0 i2c=0 fix=0 reinit=0 spike=0 out=-,-,-,-,-,-"
        arm.on_line(stat.format(500))
        arm.on_line(stat.format(520))
        self.assertTrue(arm.known, "a rising count is no restart")
        frames = []
        arm.write = frames.append
        run(arm, arm.clock, ab.ESP32_SILENT_S + 1)
        n = len(frames)
        run(arm, arm.clock, 5)
        self.assertEqual(len(frames), n, "nothing sent to an arm that may be off")
        arm.on_line(stat.format(0))
        run(arm, arm.clock, 1)
        self.assertEqual(len(frames), n, "no jump to the old pose on power-up")
        self.assertEqual(arm.handle({"cmd": "MOVE_TO_BIN", "seq": 5, "bin": "b3"})[0]["reason"], "pose_unknown")
        arm.handle({"cmd": "HOME", "seq": 6}, "app")
        self.assertEqual((arm.base_corr, arm.cmd), (0.0, ab.HOME))

    def test_an_esp32_that_was_only_quiet_keeps_the_pose(self):
        arm, corr = self.sort_home(6.0)
        stat = "STAT rx={} bad=0 i2c=0 fix=0 reinit=0 spike=0 out=-,-,-,-,-,-"
        arm.on_line(stat.format(500))
        frames = []
        arm.write = frames.append
        run(arm, arm.clock, ab.ESP32_SILENT_S + 1)
        n = len(frames)
        arm.on_line(stat.format(500))
        run(arm, arm.clock, 1)
        self.assertGreater(len(frames), n, "streams again")
        self.assertEqual((arm.known, arm.base_corr), (True, corr))

    def test_an_esp32_reset_clears_the_correction(self):
        arm, _ = self.sort_home(6.0)
        arm.on_line("BOOT POWERON")
        arm.handle({"cmd": "HOME", "seq": 5}, "app")
        self.assertEqual((arm.base_corr, arm.cmd), (0.0, ab.HOME))

    def test_a_turn_the_wrong_way_is_undone_and_it_turns_the_other_way(self):
        # #159 take 3: a wrong AZ_SIGN turned the base away from the bin and centring gave up (diverged)
        arm, done = self.play(slip=6.0, sign=1.0)
        self.assertEqual(done["align"][-1]["note"], "centred")
        self.assertAlmostEqual(done["base_corr"], 6.0, delta=ab.ALIGN_TOL_DEG)
        self.assertEqual(arm.az_sign, -ab.AZ_SIGN, "the sign it learned is kept for the next steps")

    def test_centring_may_pass_the_base_end_but_no_further_than_its_limit(self):
        # #159 robot test 30 Nov: Anorganik (270) seen 26.6 deg short, centring "blocked" at the end
        bin_pose = [75.0, 90.0, 179.8, 75.9, 76.4]   # Mid-Tank's state point, over the bins
        end = bin_pose + [270.0]
        arm, done = self.play(slip=20.0, pose=end, seconds=60)
        self.assertEqual(done["align"][-1]["note"], "centred")
        self.assertAlmostEqual(done["servo"][ab.BASE], 290.0, delta=ab.ALIGN_TOL_DEG)
        arm, done = self.play(slip=-20.0, pose=bin_pose + [-90.0], seconds=60)
        self.assertAlmostEqual(done["servo"][ab.BASE], -110.0, delta=ab.ALIGN_TOL_DEG)
        arm, done = self.play(slip=50.0, pose=end, seconds=60)
        self.assertLessEqual(done["servo"][ab.BASE], 270.0 + ab.ALIGN_MAX_CORR_DEG)

    def test_every_tag_of_a_sort_finds_the_same_slip(self):
        # 0249, robot sort 15 Dec: the saved lines were read mirrored, so one Anorganik sort "found" a slip of
        # -20.1, +18.7 and +30 deg. The base turns clockwise: the room moves left in the picture as it goes up.
        for slip in (-10.0, 0.0, 10.0):
            seqs = ab.load_sequences(HERE / "bin_sequences.json")
            saved = {}   # tag -> [(base it was saved at, saved angle in the sim's sense)]
            for goal, _, _, tag in seqs["anorganik"][0] + seqs["anorganik"][1]:
                if tag is not None:
                    at = math.degrees(math.atan(tag[1] * math.tan(math.radians(ab.CAM_HFOV_DEG) / 2)))
                    saved.setdefault(tag[0], []).append((goal[ab.BASE], at))
            arm, clock, _, logs = rig(sequences=seqs)
            f = 320 / math.tan(math.radians(ab.CAM_HFOV_DEG) / 2)
            found = []
            for cmd in ("MOVE_TO_BIN", "DROP"):
                r = arm.handle({"cmd": cmd, "seq": 1, "bin": "anorganik"}, "app")[0]
                self.assertEqual(r["event"], "ack", (slip, r))
                out = []
                while not out:
                    clock.t += ab.TICK_S
                    arm.handle({"cmd": "HEARTBEAT"})
                    base, seen = arm.cmd[ab.BASE] - slip, []
                    for tid, views in saved.items():
                        b0, a0 = min(views, key=lambda v: abs(v[0] - base))
                        h = -(a0 + 1.22 * (base - b0))   # 1.22: how far a tag moves per base degree, from the saved poses
                        if abs(h) < ab.CAM_HFOV_DEG / 2:
                            seen.append({"id": tid, "cx": 320 + f * math.tan(math.radians(h))})
                    arm.on_tags(seen, 640)
                    out = arm.tick()
                self.assertEqual(out[0][1]["event"], "motion_done", out)
                arm.on_tags(seen, 640)   # the app looks at the bin once more before DROP
                found += [(a["tag"], a["note"], a["base_corr"]) for a in out[0][1]["align"]]
            self.assertEqual({n for _, n, _ in found}, {"centred"}, found)
            for tag, _, corr in found:
                self.assertAlmostEqual(corr, slip, delta=1.5, msg=str(found))
            self.assertEqual(arm.az_sign, ab.AZ_SIGN, "no turn went the wrong way")

    def anorganik(self, slip):
        """MOVE_TO_BIN Anorganik with a base [slip] deg short; tag 2 is under the gripper at a true base of -83."""
        arm, clock, _, _ = rig()
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "anorganik"}, "app")
        f, out = 320 / math.tan(math.radians(ab.CAM_HFOV_DEG) / 2), []
        while not out:
            clock.t += ab.TICK_S
            arm.handle({"cmd": "HEARTBEAT"})
            h = -17.0 - (arm.cmd[ab.BASE] - slip + 83.0)
            seen = [{"id": 2, "cx": 320 + f * math.tan(math.radians(h))}] if abs(h) < 40 else []
            arm.on_tags(seen, 640)
            out = arm.tick()
        arm.on_tags(seen, 640)   # the app looks at the bin once more before DROP
        return arm, h

    def test_anorganik_drops_with_its_tag_under_the_gripper(self):
        # 0250, robot sort 16 Dec 01:14: it opened with tag 2 16 deg right of centre, the gripper over B3's tag
        arm, h = self.anorganik(0.0)
        self.assertAlmostEqual(h, -17.0, delta=ab.ALIGN_TOL_DEG)
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 2}, "app")[0]["event"], "ack")

    def test_anorganik_has_room_to_line_up_after_a_slip(self):
        for slip in (17.0, -17.0):   # 17: the slip of that sort; at 297 only 3 were left to the end
            arm, _ = self.anorganik(slip)
            self.assertAlmostEqual(arm.base_corr, slip, delta=ab.ALIGN_TOL_DEG)
            self.assertEqual(arm.handle({"cmd": "DROP", "seq": 2}, "app")[0]["event"], "ack")
        arm, _ = self.anorganik(45.0)
        self.assertEqual(arm.handle({"cmd": "DROP", "seq": 2}, "app")[0]["reason"], "bin_not_aligned")

    def sort_with_all_tags(self, name, slip, per_deg=1.0, hide=()):
        """MOVE_TO_BIN with the three bin tags where the saved poses put them; only a whole tag is read."""
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        lines = {m[-1][3][0]: (m[-1][0][ab.BASE], ab.saved_offset_deg(m[-1][3][1])) for m, _ in seqs.values()}
        arm, clock, _, logs = rig(sequences=seqs)
        self.clock = clock
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": name}, "app")
        f, out = 320 / math.tan(math.radians(ab.CAM_HFOV_DEG) / 2), []
        while not out:
            clock.t += ab.TICK_S
            arm.handle({"cmd": "HEARTBEAT"})
            seen = []
            for tid, (at, line) in lines.items():
                h = line - per_deg * ((arm.cmd[ab.BASE] - slip - at + 180) % 360 - 180)
                if abs(h) < 37 and tid not in hide:
                    seen.append({"id": tid, "cx": 320 + f * math.tan(math.radians(h))})
            arm.on_tags(seen, 640)
            out = arm.tick()
        arm.on_tags(seen, 640)   # the app looks at the bin once more before DROP
        return arm, out[0][1]["align"]

    def test_a_neighbours_tag_brings_the_bins_own_tag_into_view(self):
        # 0254, robot sort 17 Dec 00:06: 20 deg short of Anorganik, tag 3 read, tag 2 cut off at the edge
        for per_deg in (0.9, 1.0, 1.22):
            for slip in (-28.0, -20.0):
                arm, align = self.sort_with_all_tags("anorganik", slip, per_deg)
                self.assertEqual(align[-1]["note"], "centred", (per_deg, slip, align))
                self.assertAlmostEqual(arm.base_corr, slip, delta=1.5)
                self.assertEqual(arm.handle({"cmd": "DROP", "seq": 2}, "app")[0]["event"], "ack")
        arm, align = self.sort_with_all_tags("organik", 28.0)
        self.assertEqual(align[-1]["note"], "centred", align)
        self.assertAlmostEqual(arm.base_corr, 28.0, delta=1.5)

    def test_once_the_own_tag_was_seen_a_neighbours_no_longer_turns_the_base(self):
        arm, clock, _, _ = rig(sequences=ab.load_sequences(HERE / "bin_sequences.json"))
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "anorganik"}, "app")
        while arm.align is None or arm.align["deadline"] is None:
            run(arm, clock, ab.TICK_S)
        run(arm, clock, ab.TAG_SETTLE_S + ab.TICK_S)
        arm.on_tags([{"id": 2, "cx": 150.0}], 640)   # about 7 deg off its line: one small turn
        run(arm, clock, ab.TICK_S)
        corr = arm.base_corr
        self.assertNotEqual(corr, 0.0)
        for _ in range(35):   # the turn itself takes about 2 s; the own tag flickers out, tag 3 still says "far off"
            run(arm, clock, 0.1)
            arm.on_tags([{"id": 3, "cx": 192.0}], 640)
        self.assertEqual(arm.base_corr, corr)

    def test_the_robots_own_picture_of_that_sort(self):
        arm, clock, _, _ = rig(sequences=ab.load_sequences(HERE / "bin_sequences.json"))
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": "anorganik"}, "app")
        while arm.align is None or arm.align["deadline"] is None:
            run(arm, clock, ab.TICK_S)
        arm.on_tags([{"id": 3, "cx": 192.0}], 640, now=clock.t + ab.TAG_SETTLE_S)
        self.assertAlmostEqual(arm._neighbour_err(clock.t, clock.t + ab.TAG_SETTLE_S), -21.0, delta=3.0)

    def drop_at(self, name, tags):
        """DROP at the bin with its own tag never read and [tags] (id, cx) in the picture."""
        arm, clock, _, _ = rig(sequences=ab.load_sequences(HERE / "bin_sequences.json"))
        arm.handle({"cmd": "MOVE_TO_BIN", "seq": 1, "bin": name}, "app")
        run(arm, clock, 60)
        arm.on_tags([{"id": i, "cx": cx} for i, cx in tags], 640)
        return arm, clock, lambda: arm.handle({"cmd": "DROP", "seq": 2}, "app")[0]

    def test_a_neighbours_tag_confirms_the_bin(self):
        # 0257, robot sort 17 Dec 11:56: over Organik, tag 2 read all the time at x 68, tag 3 only now and then
        self.assertEqual(self.drop_at("organik", [(2, 68.0)])[2]()["event"], "ack")
        # the opening step then waits for tag 3 in vain, opens anyway and ends at home
        arm, clock, drop = self.drop_at("organik", [(2, 68.0)])
        drop()
        self.assertEqual([r["event"] for _, r in run(arm, clock, 60)], ["motion_done"])

    def test_a_neighbours_tag_does_not_confirm_a_wrong_place(self):
        # 16 Dec: the gripper hung over Anorganik, 20 deg on: tag 2 under the gripper (x 206)
        self.assertEqual(self.drop_at("organik", [(2, 206.0)])[2]()["reason"], "bin_not_confirmed")
        # 17 Dec 11:57: B3 far short, no tag in the picture
        self.assertEqual(self.drop_at("b3", [])[2]()["reason"], "bin_not_confirmed")
        arm, clock, drop = self.drop_at("organik", [(2, 68.0)])
        run(arm, clock, ab.BIN_TAG_FRESH_S + 0.1)
        self.assertEqual(drop()["reason"], "bin_not_confirmed", "stale tag")
        # the own tag, when it is read, still decides
        self.assertEqual(self.drop_at("organik", [(2, 68.0), (3, 420.0)])[2]()["reason"], "bin_not_aligned")

    def test_near_its_end_the_base_goes_as_far_as_it_can(self):
        arm, _ = self.play(slip=17.0, pose=[75.0, 90.0, 179.8, 75.9, 76.4, 297.0], seconds=60)
        self.assertAlmostEqual(arm.base_corr, 3.0, places=6)

    def test_off_both_ways_is_undone_and_ends_diverged(self):
        arm, done = self.play(slip=0.0, camera=lambda d: -6.0 - 2 * abs(d))   # every turn pushes the tag off
        self.assertEqual(done["align"][-1]["note"], "diverged")
        self.assertAlmostEqual(arm.base_corr, 0.0, places=6)
        self.assertAlmostEqual(done["servo"][ab.BASE], RAISED[ab.BASE], places=6)

    def test_no_tag_carries_on_after_the_wait(self):
        arm, done = self.play(slip=6.0, seen=False)
        self.assertEqual(done["align"], [{"tag": 4, "note": "no_tag", "err_deg": None, "base_corr": 0.0}])

    def test_the_correction_never_passes_its_limit(self):
        arm, done = self.play(slip=60.0)
        self.assertLessEqual(abs(arm.base_corr), ab.ALIGN_MAX_CORR_DEG)
        self.assertIn(done["align"][-1]["note"], ("corr_limit", "max_moves"))

    def test_later_steps_get_the_correction_and_tags_are_wanted(self):
        arm, _ = self.play(slip=4.0)
        self.assertTrue(arm.wants_tags, "at the bin: the DROP guard needs tags")
        corr = arm.base_corr
        arm.on_tags([4])
        arm.handle({"cmd": "DROP", "seq": 2})
        self.assertAlmostEqual(arm.leg[1][ab.BASE], ab.HOME[ab.BASE] + corr)

    def test_the_bins_saved_tags_load(self):
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        self.assertEqual(seqs["b3"][0][-1][3], (4, 0.2229), "Left-Tank-New Pose 2")
        self.assertIsNone(seqs["b3"][0][0][3], "Pose 1 has no tag")

    def test_b3_does_not_undo_its_last_turn(self):
        # 0255, robot sort 17 Dec: the line saved for the release ignored the 15 deg turn, so centring turned back
        arm, align = self.sort_with_all_tags("b3", 0.0)
        self.assertEqual(align[-1]["note"], "centred")
        arm.handle({"cmd": "DROP", "seq": 2}, "app")
        at, line = (lambda m: (m[0][ab.BASE], ab.saved_offset_deg(m[3][1])))(arm.sequences["b3"][0][-1])
        f, out = 320 / math.tan(math.radians(ab.CAM_HFOV_DEG) / 2), []
        while not out:
            self.clock.t += ab.TICK_S
            arm.handle({"cmd": "HEARTBEAT"})
            h = line - (arm.cmd[ab.BASE] - at)
            arm.on_tags([{"id": 4, "cx": 320 + f * math.tan(math.radians(h))}] if abs(h) < 37 else [], 640)
            out = arm.tick()
        self.assertAlmostEqual(arm.base_corr, 0.0, delta=ab.ALIGN_TOL_DEG)

    def test_the_robots_own_picture_over_the_wrong_bin(self):
        # 0255, 17 Dec 00:54: the base at a true -102, the gripper over Anorganik, tags 4, 2 and 3 at these columns
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        for name, tid, x in (("organik", 3, 465.0), ("anorganik", 2, 308.0), ("b3", 4, 66.0)):
            goal, _, _, (tag, norm) = seqs[name][0][-1]
            self.assertEqual(tag, tid)
            err = ab.AZ_SIGN * (ab.h_angle(x, 640) - ab.saved_offset_deg(norm))
            off = (goal[ab.BASE] + 102.0 + 180) % 360 - 180
            self.assertAlmostEqual(err, off, delta=5.0, msg=name)

    def played(self, name, corr=0.0):
        """Every pose of a whole sort: to the bin, drop, HOME; the tag is always on its line."""
        arm, clock, _, _ = rig()
        arm.base_corr, arm.cmd = corr, [75.0] + list(ab.HOME[1:5]) + [ab.HOME[5] + corr]
        poses = []
        for cmd in ("MOVE_TO_BIN", "DROP", "HOME"):
            self.assertEqual(arm.handle({"cmd": cmd, "seq": 1, "bin": name}, "app")[0]["event"], "ack", (name, cmd))
            out = []
            while not out:
                clock.t += ab.TICK_S
                arm.handle({"cmd": "HEARTBEAT"})
                if arm.align is not None:
                    tid, norm = arm.align["tag"]
                    f = 320 / math.tan(math.radians(ab.CAM_HFOV_DEG) / 2)
                    arm.on_tags([{"id": tid, "cx": 320 + f * math.tan(math.radians(ab.saved_offset_deg(norm)))}], 640)
                out = arm.tick()
                poses.append(list(arm.cmd))
            self.assertEqual(out[0][1]["event"], "motion_done")
            if cmd == "MOVE_TO_BIN":   # the app looks at the bin once more before DROP
                tid, norm = arm.sequences[name][0][-1][3]
                arm.on_tags([{"id": tid, "cx": 320 + f * math.tan(math.radians(ab.saved_offset_deg(norm)))}], 640)
        return poses

    def test_the_base_starts_only_twice_in_a_sort(self):
        # 0256, owner: a base that turns, stops and turns again slips more often
        for name in ("anorganik", "organik", "b3"):
            for corr in (0.0, -20.0, 20.0):
                base = [p[ab.BASE] for p in self.played(name, corr)]
                moving = [abs(b - a) > 1.0 * ab.TICK_S for a, b in zip(base, base[1:])]   # under 1 deg/s is a stop
                starts = sum(b and not a for a, b in zip([False] + moving, moving))
                self.assertEqual(starts, 2, (name, corr))
                self.assertAlmostEqual(base[-1], ab.HOME[ab.BASE] + corr, places=6)

    def test_the_arm_is_up_whenever_the_fingertips_are_behind_the_base(self):
        # 0255, 0256: rising and folding overlap the turn, but only in front, also with the base 30 deg too far out.
        # 122 mm: pitch joint to fingertips, fitted to the gaps of 0250 (29 and -9 mm, robotic_hand_sim's gripper)
        for name in ("anorganik", "organik", "b3"):
            poses = self.played(name)
            together = sum(abs(b[ab.BASE] - a[ab.BASE]) > 0.05 and abs(b[3] - a[3]) > 0.05 for a, b in zip(poses, poses[1:]))
            self.assertGreater(together * ab.TICK_S, 4.0, name + ": base and arm move together")
            for p in poses:
                for extra in (0.0, 30.0):
                    j = ab.to_sim(p)
                    j[0] += math.copysign(extra, j[0]) if abs(j[0]) > 1e-6 else 0
                    v = ab._rot(j[0], j[1] + j[2] + j[3], (0.0, -122.0, 0.0))
                    tip = [a + b for a, b in zip(ab.joint_points(j)[3], v)]
                    if tip[1] > 1e-3:
                        self.assertGreater(tip[2] - ab.TANK_Z_MM, 10, (name, p, extra))

    def test_b3_tilts_the_wrist_before_the_gripper_opens(self):
        # owner, 1 Dec 2026: B3 only. 0256: the base goes straight to the release angle, no second start
        seqs = ab.load_sequences(HERE / "bin_sequences.json")
        check, (line_up, open_) = seqs["b3"][0][-1][0], seqs["b3"][1][:2]
        self.assertEqual(line_up[0][ab.BASE], check[ab.BASE])
        self.assertEqual(line_up[0][0], check[0], "still holding while it turns")
        self.assertEqual(line_up[0][2] - check[2], 20.0, "wrist pitch 20 the other way (owner, 1 Dec)")
        self.assertEqual(ab.to_wire(line_up[0], [0.0] * 6, [False] * 6)[2], 199.75, "past 180 reaches the ESP32")
        self.assertEqual(open_[0][2], line_up[0][2])
        self.assertEqual((open_[0][ab.BASE], open_[0][0]), (line_up[0][ab.BASE], 180.0), "opens there")
        for b in ("organik", "anorganik"):
            self.assertEqual(seqs[b][1][0][0][ab.BASE], seqs[b][0][-1][0][ab.BASE], b + " unchanged")


if __name__ == "__main__":
    unittest.main()
