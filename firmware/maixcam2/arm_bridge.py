"""MaixCAM2 -> ESP32 arm bridge (decision 0235). Plain Python, no Maix imports, so it runs
off the board in test_arm_bridge.py.

The app plans manual moves (0234) and sends ARM_POSE paths in servo degrees. This module checks
each path again (joint ranges and the tank, a last line of defence), plays it like
robotic_hand_sim arm-hil-toolkit-2.py ProfiledMotion (all joints start and arrive together; each
axis ramps up, cruises at its max speed and ramps down, 0240) and streams one frame per tick to the ESP32 running
slave_code/6-axis-esp32-twoway-tmc2208 in stream mode:

    "F0,F1,F2,F3,F4,F5,CC\\n"  Gripper, Wrist Yaw, Wrist Pitch, Arm B, Arm A, Base (wire degrees,
                              trim and invert applied), CC = CRC-8 poly 0x07 of the text before it.

It also plays the owner's bin sequences (bin_sequences.json, 0233) and guards DROP: only at the
bin's state point with that bin's AprilTag seen in the last BIN_TAG_FRESH_S, near its saved
line (DROP_TOL_DEG, #159).

AprilTag centring (0240 section 5, the sim's _align_done / _slipped): the MaixCAM2 is the hand
camera (rides on Arm A, turns with Arm Base). When a sequence step saved with a tag arrives, Arm
Base alone steers the live tag back onto its saved vertical line, then the step's hold starts. The
correction found is kept in base_corr (the open-loop base slipped) and added to every later step
HOME included (0248), until STOP or an ESP32 reset.

Every field is always filled: an empty field releases (limps) that servo.
"""
import json
import math
import re
import os
import time

TICK_S = 0.05                 # hil/config.py TICK_MS: one frame per tick (20 Hz)
REPORT_S = 0.1                # live position to the app while the arm moves (10 Hz, 0247)
SPEED_MARGIN = 0.8            # hil/config.py: moves timed at 80 % of each axis' limit
MIN_LEG_S = 0.15
WATCHDOG_S = 1.0              # 0026: no app message this long -> arm holds
# 0240 lag guard: a bin sequence or HOME carrying on when the app is only late (video lag, Wi-Fi) is
# better than an arm frozen over the tank with the item. Silent > WATCHDOG_S: the sequence PAUSES where
# it is (same pose streamed); app back within SEQ_GRACE_S: it carries on from the same point; longer:
# the old watchdog (freeze, error). Below the app's own 8 s stale-link timeout. Manual moves keep 1 s.
SEQ_GRACE_S = 5.0
SEQ_KINDS = ("MOVE_TO_BIN", "DROP", "HOME")
MANUAL_KINDS = ("ARM_POSE", "HOME")   # 0241: like the sim's go_home / _set_axis, each replaces the other
ESP32_SILENT_S = 3.0          # the ESP32 sends STAT every second: nothing for this long = not on the cable
BIN_TAG_FRESH_S = 2.0         # DROP guard
DROP_TOL_DEG = 8.0            # #159: ...and the tag within this of its saved line, not just in view
UNKNOWN_HOME_S = 6.0          # HOME after an ESP32 reset: the slowest full travel
TANK_Z_MM = 167.0
WIRE_MIN, WIRE_MAX = -15.0, 195.0

# name, sim joint (None = gripper), home, servo lo, servo hi, speed deg/s, wire lo, wire hi (hil/config.py)
AXES = (
    ("Gripper", None, 180.0, 60.0, 180.0, 90.0, WIRE_MIN, WIRE_MAX),
    ("Wrist Yaw", 4, 90.0, 0.0, 180.0, 45.0, WIRE_MIN, WIRE_MAX),
    ("Wrist Pitch", 3, 0.0, 0.0, 180.0, 45.0, WIRE_MIN, 200.0),   # B3 drop tilts to 199.75 (owner, 1 Dec); ESP32 takes 216
    ("Arm B", 2, 180.0, 0.0, 180.0, 30.0, WIRE_MIN, WIRE_MAX),
    ("Arm A", 1, 90.0, 0.0, 180.0, 30.0, WIRE_MIN, WIRE_MAX),
    ("Arm Base", 0, 90.0, -90.0, 270.0, 40.0, -120.0, 300.0),   # wire: + room for centring (#159), ESP32 -120..300
)
HOME = [a[2] for a in AXES]
# Effective sim limits (hil/config.py joint_limits()), J1..J5.
SIM_LIMITS = ((-180.0, 180.0), (-50.0, 50.0), (-180.0, 0.0), (0.0, 180.0), (-90.0, 90.0))
# The app's CONFIG lists trims / inverted as Base, Arm A, Arm B, Wrist Pitch, Wrist Yaw (0232).
CONFIG_FIELDS = (5, 4, 3, 2, 1)
BIN_TAG_IDS = {"anorganik": 2, "organik": 3, "b3": 4}
BASE = 5                      # Arm Base in AXES

# Tag centring, robotic_hand_sim arm-hil-toolkit-2.py fce805d (0240 section 5).
CAM_HFOV_DEG = 81.1           # robotic_hand_sim calibration/camera_model.json (958b185): 2*atan(644 / fx 752.9)
AZ_SIGN = 1.0                 # tag right of its line -> Arm Base plus: it turns clockwise from above (0249); flipped live if wrong (#159)
TAG_MAX_AGE_S = 1.0           # detection at most this old
TAG_SETTLE_S = 0.4            # ...and taken this long after the arm stopped
ALIGN_TOL_DEG = 1.0
ALIGN_GAIN = 0.8
ALIGN_MAX_STEP_DEG = 10.0
ALIGN_MAX_MOVES = 8
ALIGN_WAIT_S = 4.0            # no usable tag this long -> carry on uncentred
ALIGN_RETRIGGER_DEG = 2.0     # a centred step drifting this far while it holds is centred again
NEIGHBOUR_TOL_DEG = 4.0       # 0254: how well another bin's tag tells where this one is
ALIGN_MAX_CORR_DEG = 30.0       # also how far centring may take the base past its -90..270 ends (#159)
_D = ((0.0, 5.0, 35.5), (0.0, -47.5, 194.5), (0.0, 0.0, -140.0), (0.0, -24.5, 0.0))


def base_range_centred():
    """Arm Base range for tag centring only (#159). The base slips and stops short while its step count
    says it arrived; at the bins by the -90 / 270 ends the count must go past the end to reach the bin.
    The camera stops the turn on the tag's recorded line, so the real angle stays at the bin's."""
    lo, hi = servo_range(BASE)
    return lo - ALIGN_MAX_CORR_DEG, hi + ALIGN_MAX_CORR_DEG


def servo_range(i):
    _, joint, home, lo, hi = AXES[i][:5]
    return (lo, hi) if joint is None else (home + SIM_LIMITS[joint][0], home + SIM_LIMITS[joint][1])


# ── Frames ────────────────────────────────────────────────────────────────────

def crc8(text):
    crc = 0
    for b in text.encode("ascii"):
        crc ^= b
        for _ in range(8):
            crc = ((crc << 1) ^ 0x07) & 0xFF if crc & 0x80 else (crc << 1) & 0xFF
    return crc


def _fmt(v):
    s = "{:.1f}".format(round(v, 1))
    return s[:-2] if s.endswith(".0") else s


def make_frame(wire):
    payload = ",".join(_fmt(v) for v in wire)
    return "{},{:02X}\n".format(payload, crc8(payload))


def to_wire(servo, trims, inverted):
    """hil/config.py Axis.wire: trim, then invert, then clamp."""
    out = []
    for i, v in enumerate(servo):
        w = v + trims[i]
        w = 180.0 - w if inverted[i] else w
        out.append(min(AXES[i][7], max(AXES[i][6], w)))
    return out


# ── Kinematics (hil/kinematics.py: FK, tank check, planner) ───────────────────

def to_sim(servo):
    j = [0.0] * 5
    for i, a in enumerate(AXES):
        if a[1] is not None:
            j[a[1]] = servo[i] - a[2]
    return j


def from_sim(j, gripper):
    return [gripper if a[1] is None else a[2] + j[a[1]] for a in AXES]


def _rot(base, tilt, v):
    ct, st = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
    x, y, z = v[0], ct * v[1] - st * v[2], st * v[1] + ct * v[2]
    cb, sb = math.cos(math.radians(base)), math.sin(math.radians(base))
    return (cb * x - sb * y, sb * x + cb * y, z)


def joint_points(a):
    def add(p, q):
        return (p[0] + q[0], p[1] + q[1], p[2] + q[2])
    j2 = _rot(a[0], 0.0, _D[0])
    j3 = add(j2, _rot(a[0], a[1], _D[1]))
    j4 = add(j3, _rot(a[0], a[1] + a[2], _D[2]))
    j5 = add(j4, _rot(a[0], a[1] + a[2] + a[3], _D[3]))
    return [(0.0, 0.0, 0.0), j2, j3, j4, j5]


def unsafe(a):
    """Elbow, end effector or wrist behind the base (y > 0) and below the tank top."""
    return any(p[1] > 1e-3 and p[2] < TANK_Z_MM for p in joint_points(a)[2:])


def path_unsafe(a, b, step=2.0):
    n = max(1, int(math.ceil(max(abs(y - x) for x, y in zip(a, b)) / step)))
    return any(unsafe([x + (y - x) * k / n for x, y in zip(a, b)]) for k in range(n + 1))


def plan(a, b):
    """Joint-space waypoints a -> b clear of the tank (straight, arm first, base first), or None."""
    if unsafe(b):
        return None
    if not path_unsafe(a, b):
        return [b]
    for via in ([a[0]] + list(b[1:]), [b[0]] + list(a[1:])):
        if not unsafe(via) and not path_unsafe(a, via) and not path_unsafe(via, b):
            return [via, b]
    return None


# ── Per-joint speed profile (0240 section 1, robotic_hand_sim arm-hil-toolkit-2.py) ──
# {axis name: {"vmax": deg/s, "accel": 0..1, "decel": 0..1}}: speed ramps up over the first `accel`
# share of a leg, cruises at `vmax`, ramps down over the last `decel` share. The same dict is a
# sequence step's "motion". Only the defaults are used for now; CONFIG and steps come later (0240).
FRAC_MIN, FRAC_MAX, FRAC_DEFAULT = 0.05, 0.95, 0.33


def vmax_cap(i):
    """Fastest allowed peak speed of axis i: firmware limit x SPEED_MARGIN."""
    return math.floor(AXES[i][5] * SPEED_MARGIN * 10) / 10


def clean_axis(i, vmax, accel, decel):
    vmax, accel, decel = float(vmax), float(accel), float(decel)
    if not all(math.isfinite(v) for v in (vmax, accel, decel)):
        raise ValueError("not a number")
    vmax = min(max(vmax, 1.0), vmax_cap(i))
    accel = min(max(accel, FRAC_MIN), FRAC_MAX)
    decel = min(max(decel, FRAC_MIN), FRAC_MAX)
    if accel + decel > 1.0:                # the ramps cannot overlap
        k = 1.0 / (accel + decel)
        accel, decel = accel * k, decel * k
    return {"vmax": round(vmax, 1), "accel": round(accel, 3), "decel": round(decel, 3)}


def complete_profile(d=None):
    """Any stored / partial / bad profile -> a full, clamped one (missing or bad axes get defaults)."""
    out = {}
    for i, a in enumerate(AXES):
        g = d.get(a[0]) if isinstance(d, dict) else None
        try:
            out[a[0]] = clean_axis(i, g["vmax"], g["accel"], g["decel"])
        except (TypeError, KeyError, ValueError):
            out[a[0]] = clean_axis(i, vmax_cap(i), FRAC_DEFAULT, FRAC_DEFAULT)
    return out


DEFAULT_PROFILE = complete_profile()

# 0252: sorts turn the base like HOME. On video HOME (up to 32 deg/s) did not slip and the slow sort turn
# (15 deg/s cap, #159) stalled at about 10 deg/s. This is how hard HOME speeds up and brakes from Anorganik.
BASE_TURN_ACCEL = 10.0   # deg/s2


def home_turn(profile, degrees):
    """[profile] with Arm Base turning [degrees] like HOME; a shorter turn peaks lower, not harder."""
    p = complete_profile(profile)
    peak = math.sqrt(BASE_TURN_ACCEL * abs(degrees) * FRAC_DEFAULT / (1.0 - FRAC_DEFAULT))
    p[AXES[BASE][0]] = clean_axis(BASE, min(vmax_cap(BASE), peak), FRAC_DEFAULT, FRAC_DEFAULT)
    return p


def _axes(profile):
    p = complete_profile(profile)
    return [(p[a[0]]["vmax"], p[a[0]]["accel"], p[a[0]]["decel"]) for a in AXES]


def leg_seconds(a, b, profile=None):
    """Leg time: the slowest axis at its own peak speed (peak = mean / (1 - (accel + decel) / 2))."""
    t = max(abs(y - x) / (1.0 - (ta + td) / 2.0) / vmax
            for (x, y, (vmax, ta, td)) in zip(a, b, _axes(profile)))
    return max(t, MIN_LEG_S) if t > 1e-9 else 0.0


def ramp(u, ta, td):
    """Share of the leg done at time share u (0..1) for one axis: trapezoid speed, ramps ta and td."""
    vp = 1.0 / (1.0 - (ta + td) / 2.0)
    if u < ta:
        return vp * u * u / (2.0 * ta)
    if u > 1.0 - td:
        return 1.0 - vp * (1.0 - u) ** 2 / (2.0 * td)
    return vp * (ta / 2.0 + u - ta)


def h_angle(u, w):
    """Horizontal angle (deg) of image column u off the vertical centre line, + = right (pinhole)."""
    return math.degrees(math.atan2(u - w / 2.0, (w / 2.0) / math.tan(math.radians(CAM_HFOV_DEG) / 2.0)))


def saved_offset_deg(norm):
    """A step's saved tag offset_norm as an angle in the live picture. The sequences were saved in the sim's
    sense, where the base turns the other way than on the robot, so left and right swap (0249)."""
    return -math.degrees(math.atan(norm * math.tan(math.radians(CAM_HFOV_DEG) / 2.0)))


def ramp_time(share, ta, td):
    """The time share at which ramp() has done [share] of the way."""
    lo, hi = 0.0, 1.0
    for _ in range(30):
        mid = (lo + hi) / 2.0
        lo, hi = (mid, hi) if ramp(mid, ta, td) < share else (lo, mid)
    return hi


def through(at, via, goal, prof_via, prof_goal):
    """0256: (profile, [(starts at s, lasts s) per axis]) to go at -> via -> goal with one turn of the base, or None.
    The arm moves only while the base is on the home side of [via], in front of the tank: it rises first and the
    base joins so that it passes [via] as the arm is up, or the base goes first and the arm folds from [via] on."""
    rises = all(abs(a - b) < 0.05 for a, b in zip(via[:BASE], goal[:BASE]))
    folds = all(abs(a - b) < 0.05 for a, b in zip(at[:BASE], via[:BASE]))
    turn = goal[BASE] - at[BASE]
    near, share = (at, goal)[folds], (via[BASE] - at[BASE]) / turn if turn else 0.0
    if rises == folds or not 0.0 < share < 1.0 or max(abs(p[BASE] - HOME[BASE]) for p in (near, via)) >= 90.0:
        return None
    prof = dict(prof_via if rises else prof_goal)
    prof[AXES[BASE][0]] = home_turn(prof, turn)[AXES[BASE][0]]
    base_s = leg_seconds([0.0] * BASE + [at[BASE]], [0.0] * BASE + [goal[BASE]], prof)
    arm_s = leg_seconds(list(at[:BASE]) + [0.0], list(goal[:BASE]) + [0.0], prof)
    _, ta, td = _axes(prof)[BASE]
    passes = base_s * ramp_time(share, ta, td)
    if rises and passes > arm_s:
        return None
    arm, base = ((0.0, arm_s), (arm_s - passes, base_s)) if rises else ((passes, arm_s), (0.0, base_s))
    return prof, [arm] * BASE + [base]


def _step_tag(s):
    """(tag id, offset_norm) a step was saved with, or None."""
    try:
        t = s["tag"]["tags"][0]
        return int(t["id"]), float(t["offset_norm"])
    except (KeyError, IndexError, TypeError, ValueError):
        return None


def load_sequences(path):
    """{bin: (move legs, drop legs)}; a leg is (servo pose, hold s, speed profile, tag). The profile is
    the step's saved "motion", completed; a step without one plays at the defaults, as in the sim (0240).
    tag is (id, offset_norm) for steps saved with one, else None. Bins without a sequence are left out.
    A step with hold 0 is passed without stopping the base (0256, through())."""
    with open(path) as f:
        data = json.load(f)
    seqs = {q["name"]: q["steps"] for q in data["sequences"]}
    out = {}
    for name, b in data["bins"].items():
        if not (b.get("sequence") and b.get("state_point") and b.get("release")):
            continue
        steps = seqs[b["sequence"]]
        names = [s["name"] for s in steps]
        at, rel = names.index(b["state_point"]), names.index(b["release"])
        legs = [([float(s["servo"][a[0]]) for a in AXES], float(s.get("hold", 0.5)),
                 complete_profile(s.get("motion")), _step_tag(s)) for s in steps]
        out[name] = (legs[:at + 1], legs[rel:])
    return out


# ── Bridge ────────────────────────────────────────────────────────────────────

class ArmBridge:
    """handle() each app command, tick() every TICK_S, on_line() each ESP32 line, on_tags() each
    tag frame. Replies are 0023 dicts; tick() returns (owner, reply) for motion_done / errors."""

    def __init__(self, write, sequences=None, config_path=None, clock=time.monotonic, log=print):
        self.write, self.sequences, self.config_path = write, sequences or {}, config_path
        self.clock, self.log = clock, log
        self.cmd = list(HOME)
        self.known = True             # False after an ESP32 BOOT: only HOME until home again
        self.streaming = False        # nothing is sent before the first move (the servos stay as they boot)
        self.trims, self.inverted = [0.0] * 6, [False] * 6
        self.legs = []                # [(goal, hold[, profile])] still to play after the current one
        self.leg = None               # (start, goal, t0, dur, hold, per-axis (vmax, accel, decel))
        self.profile = DEFAULT_PROFILE  # speed profile for the next legs (0240)
        self.motion = None            # (owner, data, kind)
        self.pending_bin = None       # the bin MOVE_TO_BIN is going to
        self.at_bin = None            # bin whose state point the arm is at (MOVE_TO_BIN done, no move since)
        self.lining_up = False        # over a bin since MOVE_TO_BIN, only manual moves since (#159)
        self.tag_seen = None          # when that bin's tag was last seen
        self.tag_frame = None         # (time, {id: cx px}, frame width) of the last tag search
        self.tag_at = {}              # id -> (time, cx px, frame width) where that tag was last seen
        self.base_corr = 0.0          # Arm Base slip correction (servo deg) found by tag centring
        self.az_sign = AZ_SIGN        # centring direction; flipped once a turn pushes the tag further off
        self.align = None             # centring state of the tagged step the arm is at
        self.align_log = []           # what centring did in this motion, for motion_done
        self.paused_at = None         # lag guard: when a sequence paused for a quiet app
        self.paused_s = 0.0           # how long this motion has been paused in all
        self.last_app = clock()
        self.started = clock()
        self.boot, self.stat = None, None
        self.esp32_at = None          # when the ESP32 last sent a line (BOOT, STAT, anything)
        self.esp32_rx = None          # frames it had received at its last STAT (0250)
        self.silent_logged = False
        self.report_at = None         # when the position was last reported in this motion
        self._load_config()

    # -- app commands --

    def handle(self, data, owner=None):
        self.last_app = self.clock()
        cmd = data.get("cmd")
        h = getattr(self, "_cmd_" + str(cmd).lower(), None)
        if cmd in ("HEARTBEAT", None) or h is None:
            return []
        return h(data, owner)

    def _reply(self, event, data, **extra):
        r = {"event": event, "seq": data.get("seq")}
        r.update(extra)
        return r

    def _cmd_status(self, data, owner):
        return [self._reply("ack", data, at_home=self.known and self._at(self._home()),
                            servo=self.cmd if self.known else None, esp32_boot=self.boot, esp32_stat=self.stat,
                            trims=self.trims, inverted=self.inverted,
                            profile=self.profile, base_corr=round(self.base_corr, 2), esp32_age_s=self.esp32_age())]

    def _cmd_lock_drive(self, data, owner):
        return [self._reply("ack", data)]   # ponytail: wheels are a later task; only the 0023 ack

    _cmd_unlock_drive = _cmd_lock_drive

    def _cmd_pick(self, data, owner):
        return [self._reply("error", data, reason="not_implemented")]   # owner: picking is manual (gripper)

    def _cmd_config(self, data, owner):
        try:
            trims = [float(v) for v in data["trims"]]
            inverted = [v is True for v in data["inverted"]]
            assert len(trims) == len(inverted) == 5 and all(abs(t) <= 15 for t in trims)
        except (KeyError, TypeError, ValueError, AssertionError):
            return [self._reply("error", data, reason="invalid_config")]
        self.trims, self.inverted = [0.0] * 6, [False] * 6
        for k, field in enumerate(CONFIG_FIELDS):
            self.trims[field], self.inverted[field] = trims[k], inverted[k]
        self.inverted[0] = data.get("gripInverted") is True   # 0241: the gripper's own switch (sim: invert per axis)
        # 0240: clamped per axis; missing or bad axes get the defaults, never a rejected CONFIG.
        # The leg already playing keeps its profile; the next leg uses this one.
        self.profile = complete_profile(data.get("profile"))
        self._save_config()
        self.log("[Arm] CONFIG trims={} inverted={} profile={}".format(self.trims, self.inverted, self.profile))
        return [self._reply("ack", data)]

    def _cmd_hold(self, data, owner):
        self._freeze()
        return [self._reply("ack", data), self._reply("motion_done", data, servo=self.cmd)]

    def _cmd_stop(self, data, owner):
        self._freeze()
        if data.get("limp") is True:
            # The student's STOP button (owner, 26 Nov): every field empty releases every servo and the
            # base driver (ESP32 EMPTY_MEANS_NO_SIGNAL). The arm may sag: pose unknown, HOME first, as after BOOT.
            payload = "," * (len(AXES) - 1)
            self.write("{},{:02X}\n".format(payload, crc8(payload)))
            self.streaming = False
            self.known = False
            self.base_corr = 0.0
            self.log("[Arm] STOP: arm released (limp), HOME first")
        return [self._reply("ack", data)]

    def _cmd_arm_pose(self, data, owner):
        path = data.get("path")
        try:
            path = [[float(v) for v in p] for p in path]
            assert path and all(len(p) == 6 and all(math.isfinite(v) for v in p) for p in path)
        except (TypeError, ValueError, AssertionError):
            return [self._reply("error", data, reason="invalid_path")]
        if not self.known:
            return [self._reply("error", data, reason="pose_unknown")]
        if self.motion is not None and self.motion[2] not in MANUAL_KINDS:
            return [self._reply("error", data, reason="busy")]
        # #159: over a bin the student lines the base up by eye, like centring by the tag: it may pass the ends
        rng = [base_range_centred() if i == BASE and self.lining_up else servo_range(i) for i in range(len(AXES))]
        for p in path:
            if any(not (rng[i][0] - 1e-6 <= v <= rng[i][1] + 1e-6) for i, v in enumerate(p)):
                return [self._reply("error", data, reason="out_of_range")]
        at = to_sim(self.cmd)
        for p in path:
            if path_unsafe(at, to_sim(p)):
                # 0241: the app planned from its last goal while the arm is still on its way there; the sim's
                # _request plans from where the arm is now, so do that before refusing.
                way = plan(to_sim(self.cmd), to_sim(path[-1]))
                if way is None:
                    return [self._reply("error", data, reason="tank")]
                path = [from_sim(w, path[-1][0]) for w in way]
                break
            at = to_sim(p)
        return [self._reply("ack", data, motion_s=self._start(owner, data, "ARM_POSE", [(p, 0.0) for p in path]))]

    def _cmd_home(self, data, owner):
        if self.motion is not None and self.motion[2] not in MANUAL_KINDS:
            return [self._reply("error", data, reason="busy")]
        home = self._home()
        if not self.known:
            # After an ESP32 reset the arm's pose is unknown: home directly; the ESP32 limits the speed.
            self.cmd = list(home)
            self.known = True
            # ponytail: motion_done after the slowest full travel (Arm B 180 deg at 30 deg/s), not a measured arrival.
            return [self._reply("ack", data, motion_s=self._start(owner, data, "HOME", [(home, UNKNOWN_HOME_S)]))]
        way = self._plan(self.cmd, home)
        if way is None:
            return [self._reply("error", data, reason="tank")]
        # motion_s: the app waits that long (+5 s) for motion_done before calling HOME failed (0241)
        return [self._reply("ack", data, motion_s=self._start(owner, data, "HOME", [(w, 0.0) for w in way]))]

    def _cmd_move_to_bin(self, data, owner):
        name = data.get("bin")
        if name not in BIN_TAG_IDS:
            return [self._reply("error", data, reason="invalid_bin")]
        if name not in self.sequences:
            return [self._reply("error", data, reason="no_sequence")]
        return self._play_steps(data, owner, "MOVE_TO_BIN", self.sequences[name][0], at_bin=name)

    def _neighbour_confirms(self):
        """0257: the bin's own tag can't be read, but the nearest other bin's tag, seen just now, sits where it
        should with the base at this bin (within NEIGHBOUR_TOL_DEG)."""
        now, best = self.clock(), None
        for name, (move, _) in self.sequences.items():
            pose, tag = move[-1][0], move[-1][3]
            seen = self.tag_at.get(tag[0]) if tag is not None and name != self.at_bin else None
            if seen is None or now - seen[0] > BIN_TAG_FRESH_S:
                continue
            away = (self.cmd[BASE] - self.base_corr - pose[BASE] + 180.0) % 360.0 - 180.0
            off = h_angle(seen[1], seen[2]) - saved_offset_deg(tag[1]) + away
            best = min(best or (999.0, 0.0, 0), (abs(away), off, tag[0]))
        if best is None:
            return False
        ok = abs(best[1]) <= NEIGHBOUR_TOL_DEG
        self.log("[Arm] {} tag not read, tag {} puts the base {:+.1f} deg off: {}".format(
            self.at_bin, best[2], best[1], "confirmed" if ok else "not confirmed"))
        return ok

    def _cmd_drop(self, data, owner):
        if self.at_bin is None:
            return [self._reply("error", data, reason="not_at_bin")]
        fresh = self.tag_seen is not None and self.clock() - self.tag_seen <= BIN_TAG_FRESH_S
        if not fresh and not self._neighbour_confirms():
            self.log("[Arm] DROP refused: {} tag {} not seen".format(self.at_bin, BIN_TAG_IDS[self.at_bin]))
            return [self._reply("error", data, reason="bin_not_confirmed")]
        # #159: the tag in view is not enough (take 3 dropped into B3 with the tag ~30 deg off): it must sit
        # near the line the state point was saved with. Refused, the app asks the student to line up and RELEASE.
        tag = next((s[3] for s in reversed(self.sequences[self.at_bin][0]) if s[3] is not None), None)
        # Where the tag was last seen, not only in the last search: it flickers in and out between frames,
        # and a search that missed it let a drop 26.6 deg off through (robot test 30 Nov).
        seen = self.tag_at.get(tag[0]) if tag is not None else None
        if seen is not None and self.clock() - seen[0] <= BIN_TAG_FRESH_S:
            off = h_angle(seen[1], seen[2]) - saved_offset_deg(tag[1])
            if abs(off) > DROP_TOL_DEG:
                self.log("[Arm] DROP refused: {} tag {} is {:+.1f} deg off its line".format(self.at_bin, tag[0], off))
                return [self._reply("error", data, reason="bin_not_aligned")]
        return self._play_steps(data, owner, "DROP", self.sequences[self.at_bin][1])

    def _play_steps(self, data, owner, kind, steps, at_bin=None):
        if not self.known:
            return [self._reply("error", data, reason="pose_unknown")]
        if self.motion is not None and self.motion[2] != "ARM_POSE":
            return [self._reply("error", data, reason="busy")]
        legs, at = [], self.cmd
        lo, hi = base_range_centred()   # later steps keep the correction, even past the ends
        for goal, hold, prof, tag in steps:   # each step through the planner, as the sim plays a sequence
            goal = list(goal)
            goal[BASE] = min(hi, max(lo, goal[BASE] + self.base_corr))   # every later step keeps the slip correction
            prof = home_turn(prof, goal[BASE] - at[BASE])
            way = self._plan(at, goal)
            if way is None:
                return [self._reply("error", data, reason="tank")]
            # the planner's extra legs (arm first / base first) move at the step's profile too
            legs += [(w, 0.0, prof, None) for w in way[:-1]] + [(goal, hold, prof, tag)]
            at = goal
        at, k = self.cmd, 0
        while k < len(legs) - 1:   # 0256: every stop and start of the base is a chance to slip
            (via, held, prof, tag), (goal, hold, prof2, tag2) = legs[k][:4], legs[k + 1][:4]
            one = through(at, via, goal, prof, prof2) if held == 0.0 and tag is None else None
            if one is not None:
                legs[k:k + 2] = [(goal, hold, one[0], tag2, one[1])]
            at, k = legs[k][0], k + 1
        self._start(owner, data, kind, legs)
        self.pending_bin = at_bin
        return [self._reply("ack", data)]

    # -- motion --

    def _start(self, owner, data, kind, legs):
        """Plays [legs]; returns their planned seconds (moves + holds, no centring or pauses)."""
        total, at = 0.0, self.cmd
        for goal, hold, *rest in legs:
            total += leg_seconds(at, goal, rest[0] if rest else self.profile) + hold
            at = goal
        self.at_bin = self.tag_seen = None
        self.pending_bin = None
        self.lining_up = self.lining_up and kind == "ARM_POSE"
        self.motion = (owner, data, kind)
        self.align_log = []
        self.paused_at, self.paused_s = None, 0.0
        self.legs = list(legs)
        self.leg = None
        self.streaming = True
        self._next_leg(self.clock())
        return round(total, 2)

    def _next_leg(self, now):
        goal, hold, *rest = self.legs.pop(0)   # a sequence step's own profile, else the live one
        prof = rest[0] if rest else self.profile
        tag = rest[1] if len(rest) > 1 else None
        self.align = None if tag is None else {"tag": tag, "moves": 0, "deadline": None, "done": False}
        self._leg_to(goal, hold, prof, now, rest[2] if len(rest) > 2 else None)

    def _leg_to(self, goal, hold, prof, now, spans=None):
        # (start, goal, t0, duration, hold, per-axis ramps, profile, hold starts at; None until it arrives)
        dur = leg_seconds(self.cmd, goal, prof) if spans is None else max(t + s for t, s in spans)
        self.spans = spans or [(0.0, dur)] * len(AXES)   # when each axis starts and how long it moves (0256)
        self.leg = (list(self.cmd), list(goal), now, dur, hold, _axes(prof), prof, None)

    def _freeze(self):
        self.legs, self.leg, self.motion, self.align = [], None, None, None
        self.paused_at = None
        self.at_bin = self.tag_seen = None

    # -- tag centring (0240 section 5) --

    def _tag_err(self, tag, arrived, now):
        """Live horizontal error (deg) of the step's tag, az_sign applied; None when not usable yet."""
        f = self.tag_frame
        if f is None or f[0] < arrived + TAG_SETTLE_S or now - f[0] > TAG_MAX_AGE_S or tag[0] not in f[1]:
            return None
        return self.az_sign * (h_angle(f[1][tag[0]], f[2]) - saved_offset_deg(tag[1]))

    def _neighbour_err(self, arrived, now):
        """0254: on the way to a bin whose own tag is out of view, the error read off another bin's tag; None
        without one. Rough (a few degrees): it only brings the own tag into view, which then takes over.
        ponytail: a tag moves 1 deg in the picture per base degree (tags 2, 3 and 4 in the robot's pictures of
        16 Dec fit within 3 deg); measure it per bin if the own tag ever stays out of view."""
        if self.pending_bin is None or self.tag_frame is None:
            return None
        goal = self.leg[1][BASE] - self.base_corr
        errs = []
        for name, (move, _) in self.sequences.items():
            pose, tag = move[-1][0], move[-1][3]
            if name == self.pending_bin or tag is None or tag[0] not in self.tag_frame[1]:
                continue
            away = (goal - pose[BASE] + 180.0) % 360.0 - 180.0
            err = self._tag_err(tag, arrived, now)
            if err is not None:
                errs.append((abs(away), err + self.az_sign * away, tag[0]))
        if not errs:
            return None
        _, err, tid = min(errs)
        if abs(err) <= NEIGHBOUR_TOL_DEG:   # about right by this tag, the own one still unseen: never "centred"
            return None
        self.log("[Arm] tag {} not in view, tag {} says {:+.1f}".format(self.align["tag"][0], tid, err))
        return err

    def _shift(self, delta, now):
        """Turn the step being held (and every later leg) by delta on Arm Base; False if it can't go."""
        _, goal, _, _, hold, _, prof, _ = self.leg
        lo, hi = base_range_centred()
        moved = [list(goal)] + [list(l[0]) for l in self.legs]
        for p in moved:
            p[BASE] += delta
            if not lo <= p[BASE] <= hi:
                return False
        at = to_sim(self.cmd)
        for p in moved:   # base turns over the tank are re-checked like any move
            if path_unsafe(at, to_sim(p)):
                return False
            at = to_sim(p)
        self.base_corr += delta
        self.legs = [(p,) + tuple(l[1:]) for p, l in zip(moved[1:], self.legs)]
        self._leg_to(moved[0], hold, home_turn(prof, delta), now)
        return True

    def _align_end(self, a, note, err=None):
        a["done"] = True
        self.align_log.append({"tag": a["tag"][0], "note": note, "err_deg": None if err is None else round(err, 2),
                               "base_corr": round(self.base_corr, 2)})
        self.log("[Arm] tag {} {} (err {}), base slip correction {:+.1f}".format(
            a["tag"][0], note, "-" if err is None else "{:+.1f}".format(err), self.base_corr))
        return True

    def _aligned(self, arrived, now):
        """One centring tick for a tagged step that has arrived. True when its hold may run."""
        a = self.align
        if a["deadline"] is None:
            a["deadline"] = now + ALIGN_WAIT_S
        err = self._tag_err(a["tag"], arrived, now)
        if err is not None:
            a["own"] = True   # from here on only the own tag counts, also when it flickers
        elif not a["done"] and not a.get("own"):
            err = self._neighbour_err(arrived, now)
        if a["done"]:
            if a.get("centred") and err is not None and abs(err) > ALIGN_RETRIGGER_DEG:
                self.log("[Arm] tag {} drifted {:+.1f}, centring again".format(a["tag"][0], err))
                a.update(done=False, centred=False, moves=0, deadline=now + ALIGN_WAIT_S)
                return False
            return True
        if err is None:
            return self._align_end(a, "no_tag") if now > a["deadline"] else False
        if abs(err) <= ALIGN_TOL_DEG:
            a["centred"] = True
            return self._align_end(a, "centred", err)
        if a["moves"] and abs(err) > abs(a["last_err"]) + ALIGN_TOL_DEG:
            self._shift(-a["last_step"], now)   # the turn pushed the tag further off: undo it (AZ_SIGN / FOV wrong)
            if a.get("flipped"):
                return self._align_end(a, "diverged", err)
            # #159: the sign is wrong on this robot: turn the other way from here on, instead of giving up
            self.az_sign = -self.az_sign
            a.update(flipped=True, moves=0, deadline=now + ALIGN_WAIT_S)
            self.log("[Arm] tag {} went further off ({:+.1f}): centring turns the other way".format(a["tag"][0], err))
            return False
        if a["moves"] >= ALIGN_MAX_MOVES:
            return self._align_end(a, "max_moves", err)
        step = max(-ALIGN_MAX_STEP_DEG, min(ALIGN_MAX_STEP_DEG, ALIGN_GAIN * err))
        new = max(-ALIGN_MAX_CORR_DEG, min(ALIGN_MAX_CORR_DEG, self.base_corr + step))
        lo, hi = base_range_centred()   # 0250: near an end, turn as far as it goes instead of not at all
        bases = [g[BASE] for g in [self.leg[1]] + [l[0] for l in self.legs]]
        new = max(self.base_corr + min(0.0, lo - min(bases)), min(self.base_corr + max(0.0, hi - max(bases)), new))
        if abs(new - self.base_corr) < 0.05:
            return self._align_end(a, "corr_limit", err)
        old = self.base_corr
        if not self._shift(new - old, now):
            return self._align_end(a, "blocked", err)
        a.update(moves=a["moves"] + 1, last_err=err, last_step=new - old, deadline=now + ALIGN_WAIT_S)
        return False

    def _home(self):
        """HOME with the base's slip correction (0248): the step count is off by it at home too, so going
        back to a plain 90 turned a correctly returned base away from home after every sort."""
        home = list(HOME)
        home[BASE] += self.base_corr
        return home

    def _plan(self, start, goal):
        """plan() for servo poses that carry base_corr (0248): the tank stands where the base really points, so
        it is checked without the correction. With it, a 14 deg slip refused every next sort ("tank")."""
        true = [list(start), list(goal)]
        for p in true:
            p[BASE] -= self.base_corr
        way = plan(to_sim(true[0]), to_sim(true[1]))
        if way is None:
            return None
        way = [from_sim(w, goal[0]) for w in way]
        for p in way:
            p[BASE] += self.base_corr
        return way

    def _at(self, pose):
        return all(abs(a - b) < 0.05 for a, b in zip(self.cmd, pose))

    def tick(self):
        now = self.clock()
        out = []
        silent = now - self.last_app
        if self.leg is not None and silent > WATCHDOG_S:
            owner, data, kind = self.motion
            if kind in SEQ_KINDS and silent <= SEQ_GRACE_S:
                if self.paused_at is None:
                    self.paused_at = now
                    self.log("[Arm] app quiet {:.1f} s: {} paused where it is".format(silent, kind))
            else:
                self.log("[Arm] watchdog: no app message for {:.1f} s, arm holds".format(silent))
                self._freeze()
                out.append((owner, self._reply("error", data, reason="watchdog")))
        elif self.paused_at is not None:
            # the app is back: carry on from the same point (the leg's clock skips the pause)
            gap = now - self.paused_at
            start, goal, t0, dur, hold, axes, prof, hold_from = self.leg
            self.leg = (start, goal, t0 + gap, dur, hold, axes, prof, None if hold_from is None else hold_from + gap)
            if self.align is not None and self.align.get("deadline") is not None:
                self.align["deadline"] += gap
            self.paused_at, self.paused_s = None, self.paused_s + gap
            self.log("[Arm] app back after {:.1f} s: {} carries on".format(gap, self.motion[2]))
        if self.leg is not None and self.paused_at is None:
            start, goal, t0, dur, hold, axes, _, hold_from = self.leg
            u = 1.0 if dur <= 0 else (now - t0) / dur
            if u < 1.0:
                self.cmd = [a + (b - a) * ramp(min(1.0, max(0.0, (now - t0 - wait) / span)), ta, td)
                            for a, b, (_, ta, td), (wait, span) in zip(start, goal, axes, self.spans)]
            else:
                self.cmd = list(goal)
                arrived = t0 + dur
                if self.align is not None and not self._aligned(arrived, now):
                    hold_from = None   # centring (or re-centring): the hold waits
                elif hold_from is None:
                    hold_from = arrived if self.align is None else now
                if self.leg[1] == goal:   # still the same leg (a correction starts a new one)
                    self.leg = self.leg[:7] + (hold_from,)
                if hold_from is not None and now - hold_from >= hold:
                    if self.legs:
                        self._next_leg(now)
                    else:
                        owner, data, kind = self.motion
                        self.leg, self.motion = None, None
                        if kind == "MOVE_TO_BIN":
                            self.at_bin = self.pending_bin
                            self.lining_up = True
                        extra = {"base_corr": round(self.base_corr, 2), "align": self.align_log} if self.align_log else {}
                        if self.paused_s:
                            extra["paused_s"] = round(self.paused_s, 2)
                        out.append((owner, self._reply("motion_done", data, servo=self.cmd, **extra)))
        if self.streaming:
            # 0250: an arm at rest whose ESP32 went quiet gets no frames: it may be off, and on power-up the old
            # pose would turn the base at full speed before its first STAT tells of the restart.
            age = self.esp32_age()
            if self.motion is not None or age is None or age <= ESP32_SILENT_S:
                self.write(make_frame(to_wire(self.cmd, self.trims, self.inverted)))
            if (age is None or age > ESP32_SILENT_S) and not self.silent_logged and now - self.started > ESP32_SILENT_S:
                self.silent_logged = True
                self.log("[Arm] ESP32 silent on its UART ({}): arm frames go out, nothing comes back. "
                         "Check ESP32 TX0/RX0 to the MaixCAM2, GND, power, and that no PC holds its USB.".format(
                             "never heard" if age is None else "{:.0f} s".format(age)))
        return out

    def report(self):
        """(owner, message) with the pose commanded by the last tick while a motion plays, at most every
        REPORT_S; else None. Commanded, not measured: the servos send no angle back. [t] is this board's
        clock, so the app can work out speeds without the network's jitter. It has no seq: it is no reply."""
        if self.motion is None or self.motion[2] == "HOME" and self.leg[4] == UNKNOWN_HOME_S:
            self.report_at = None     # homing from an unknown pose: where the arm is, nobody knows
            return None
        now = self.clock()
        if self.report_at is not None and now - self.report_at < REPORT_S - TICK_S / 2:
            return None
        self.report_at = now
        return self.motion[0], {"event": "arm_pose", "t": round(now, 3), "servo": [round(v, 3) for v in self.cmd]}

    def esp32_age(self):
        """Seconds since the ESP32's last line, or None if it never sent one."""
        return None if self.esp32_at is None else round(self.clock() - self.esp32_at, 1)

    # -- inputs --

    @property
    def wants_tags(self):
        """main.py searches for tags while a bin sequence plays: centring and the DROP guard need them."""
        return self.motion is not None and self.motion[2] in ("MOVE_TO_BIN", "DROP") or self.at_bin is not None

    def on_tags(self, tags, width=640, now=None):
        """One tag search: main.py arm_tags dicts (id, cx) on a [width]-px frame, or bare ids. An empty
        list counts too (the tag is out of view). Feeds the DROP guard and the centring."""
        now = self.clock() if now is None else now
        self.tag_frame = (now, {t["id"]: t["cx"] for t in tags if isinstance(t, dict)}, float(width))
        self.tag_at.update((i, (now, cx, float(width))) for i, cx in self.tag_frame[1].items())
        ids = [t["id"] if isinstance(t, dict) else t for t in tags]
        if self.at_bin is not None and BIN_TAG_IDS[self.at_bin] in ids:
            self.tag_seen = now

    def on_line(self, line):
        line = line.strip()
        if line:
            self.esp32_at, self.silent_logged = self.clock(), False
        if line.startswith("BOOT"):
            self._esp32_restarted(line)
            self.boot, self.esp32_rx = line[5:], None
        elif line.startswith("STAT"):
            self.stat = line[5:]
            rx = re.match(r"rx=(\d+)", self.stat)
            if rx:
                # 0250: rx counts frames since power-up, so a lower one is a restart whose BOOT line was lost
                rx, last = int(rx.group(1)), self.esp32_rx
                self.esp32_rx = rx
                if last is not None and rx < last:
                    self._esp32_restarted("restarted (rx {} -> {})".format(last, rx))

    def _esp32_restarted(self, why):
        """Its servos are released until the next frame, the arm may have dropped and the base's step count is
        back at home. Stop streaming; only HOME moves it again."""
        self.log("[Arm] ESP32 " + why + ": arm pose unknown, HOME first")
        self._freeze()
        self.streaming = False
        self.known = False
        self.base_corr = 0.0

    def client_gone(self):
        """The app disconnected: the arm holds where it is (0023)."""
        self._freeze()

    # -- CONFIG persistence --

    def _load_config(self):
        if not self.config_path:
            return
        try:
            with open(self.config_path) as f:
                c = json.load(f)
            self.trims = [float(v) for v in c["trims"]]
            self.inverted = [v is True for v in c["inverted"]]
            assert len(self.trims) == len(self.inverted) == 6
            self.profile = complete_profile(c.get("profile"))   # files from before 0240 have none
        except (OSError, ValueError, KeyError, TypeError, AssertionError):
            self.trims, self.inverted = [0.0] * 6, [False] * 6

    def _save_config(self):
        if not self.config_path:
            return
        tmp = self.config_path + ".tmp"
        with open(tmp, "w") as f:
            json.dump({"trims": self.trims, "inverted": self.inverted, "profile": self.profile}, f)
        os.replace(tmp, self.config_path)
