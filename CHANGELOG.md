# Changelog

All notable changes to ELIOS are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Milestones (M0 to M7) refer to the [Notion plan](https://app.notion.com/p/ELIOS-3f29675ed4f3800abef3fbb7daefe405).

Commit hashes below are from this repo's pushed history. The original local
history (which held committed API keys) was cleaned before the first push;
hashes updated after the history rewrite on 2026-10-08. The old-to-new map is
kept outside the repo.

## [Unreleased]
- Once the gripper holds an item, its green box stands still and stays until the sort is over (0259). It used to wander while the robot drove, and it vanished when the quiz ended.
- The arm simulation now shows the scanned kind of waste in the gripper, such as a bottle, a can or a battery, in place of one blue block (0258). The sentence with Gemini's mass no longer swaps the item and the number.
- Sorting positions corrected (0255, camera firmware 1.5.7): all three bins sit about 20 degrees further left, Organik no longer stops over the Anorganik bin, and B3 keeps its last turn before the drop. The arm now rises and folds while the base turns, as in the recorded movement, but stays up over the bins. The base makes one smooth turn to the bin and one back, without stopping in between (0256). If a bin's own tag can't be read, a clearly placed neighbouring tag now allows the drop (0257, firmware 1.5.8).
- If the arm stops short of a bin and only sees the tag of the bin next to it, it now uses that tag to turn the rest of the way (0254, camera firmware 1.5.5). It still drops only when it sees the right bin's own tag in the right place.
- The arm turns left to the Anorganik bin instead of right (0253, camera firmware 1.5.4). Turning right, the base got stuck a quarter of the way at any speed. The left turn is shorter and leaves more room to line up with the bin's tag.
- The arm's base turns during a sort the way it does on HOME (0252, camera firmware 1.5.3): faster, with even starts and stops. On video the slow turn got stuck a quarter of the way to the Anorganik bin, while HOME turned without slipping.
- Arm physics without the robot (0251): the Dashboard now has five example sorts (dry leaf, glass bottle, AA battery, banana peel, plastic bottle) that play without the robot or internet. Open them with the new button "Arm physics without the robot" on the ELIOS setup page. During every replay a green card says which of the six steps the arm is in and why the graph looks the way it does, with arrows to the next step. Examples are marked as simulated.
- New guide, "Physics of the Sorting Arm" (0251): weight, torque, kinematics, work and energy, and PWM, explained with what the robot does, its real numbers and things to try in the app. English and Bahasa Indonesia, light and dark, in Learn, PDF guides. It opens without internet.
- Safer sorting moves (0250, camera firmware 1.5.2): for Anorganik and B3 the arm now rises at home before the base turns, so it passes well above the bins. At Anorganik the gripper lines up with the bin's own tag, where it used to open on the B3 side. After the arm's power is switched off and on, the robot asks for HOME instead of using an old correction.
- The 3D arm turns the same way as the real one (0249): the robot's base turns clockwise, the drawing showed it the other way round. Camera firmware 1.5.1 fixes the same mix-up when the arm lines up with a bin's tag.
- LOCK and SCAN (the quiz) now sit in the bar under the camera on both the Wheels and Arm tabs (0246), so a sort can be started from either one; Connect moved into the same bar on Wheels. In Indonesian the unlock key now reads BUKA, so it is not confused with LEPAS (release).
- The arm returns to its real home after a base slip (0248): HOME keeps the correction measured at the bin's tag instead of turning back to a plain 90 degrees. Needs camera firmware 1.5.0.
- Physics Dashboard (0247): "Arm physics" has a Dashboard button that shows weight, torque, kinematics, potential energy, kinetic energy and PWM of a sort as graphs at once. Tap a graph for its equations and values, or tap a moment on it. "Replay" plays the last sort back with the arm, graphs and numbers in step; the real robot does not move. The drawn arm now follows the position the robot reports 10 times a second while it moves (needs camera firmware 1.5.0). Equations are typeset with LaTeX.
- New robot control screen on phones (0246): two tabs at the top, Wheels and Arm, with the camera in the middle and STOP always in the same place under it. Wheels has direction buttons as an alternative to the joystick, two Spin keys, and APPROACH, which drives to the item you locked and then opens the Arm tab. The Arm tab has a green "Arm physics" tab: a full-screen drawing of the arm in its current pose with an explanation and live numbers for weight, torque, inverse kinematics, work and PWM. It also works without the robot, as a simulation. Torque counts the waste and the arm's own weight, part by part, and compares the total with the most the two shoulder servos can give (11 kgf·cm each at 6 V). The shoulder, elbow and wrist motors each have a dial with a needle that follows the arm's pose. The waste's mass comes from Gemini for the item you locked; − and + change it. The arm is drawn with the real 3D parts from the robot simulator: drag to turn it, or use the 3D button. The PWM section shows the pulse of all five servos, calibration included. Advanced settings is now the SETTINGS key under the camera.
- Lining up the bin by hand (0245, #159): when the arm's base gear slips and the arm stops short of the bin, the robot no longer drops the item just because it can see the bin's tag. The tag must also be close to where it was when the sequence was recorded; if not, the arm waits over the bin and the bubble asks you to line the hand up with the BASIS joystick (left or right) and press RELEASE. Opening the gripper with the slider now counts as RELEASE too (it opens all the way), also on the phone layout, where RELEASE did not finish the sort before. If the camera's turn to centre the tag makes it worse, the robot now turns the other way instead of giving up. The arm now turns its base slowly (at most 15°/s, gentle start and stop) on the way to a bin and back, so the base motor has enough strength and slips less; a sort takes about 10 s longer each way. Fixed after the robot test: a bin tag that flickered in and out of the picture could still let the drop through when the hand was far off. MaixCAM2 firmware package 1.4.6 (plus an ESP32 update with gentler base acceleration). At the bins near the base's end of travel (Anorganik at 270°, Organik at -82°) the camera's centring may now turn the base up to 30° further to reach the bin when the gears slipped; while the robot waits for you to line up and press RELEASE, the BASIS joystick gets the same extra 30°. Everywhere else the joystick, HOME and the recorded moves keep the old limit. MaixCAM2 firmware 1.4.8 with an ESP32 update. At B3 only, the arm now turns its base 15° further right and tilts the hand 20° (wrist pitch) just before it opens the gripper, so the item lands in the middle of the bin (MaixCAM2 firmware 1.4.9).
- Module guides in your language and page style (0244): each guide's PDF now opens in English or Bahasa Indonesia and in a light or dark page style. A new "Reading options" card on the guide screen sets both, and the reader has the same two switches at the top; changing one reloads the PDF on the same page. Your choice is saved for every guide. New guide: Module 5, Hazardous & Toxic Waste (B3), in the Hazardous module. Daily Guides are unchanged.
- Sorting after the quiz (0243): the robot now sorts when you tap Done on the result page, not as soon as the last question is answered. A bubble on the camera picture shows the countdown, "Sorting in progress", and "Sorting successful" at the end. If the robot cannot drop the item at the bin, the bubble asks you to check the hand is over the bin, move it with the arm controls if needed, and press RELEASE; the arm then goes home and the bubble says "Sorting successful". You are asked at most 2 sorts in a row; after that a failed drop just goes home with a message.
- Robot screen buttons (0242): each button now does one job. Offline/Online only connects the robot's camera; going Online again after you pressed Offline no longer needs GO. STOP stops everything at once and the arm goes limp (it may sag, so press HOME before moving it again); STOP no longer pauses scanning. HOME and PICK UP no longer search for bin tags. After LOCK the key spins and reads LOCKING… until the AI answers, and the lock ends by itself when the quiz finishes, so the next scan starts unlocked. Messages on the robot screen now appear at the top instead of over the controls. MaixCAM2 firmware package 1.4.4.
- Robot arm controls like the PC test app (0241): Advanced settings now work like robotic_hand_sim's Joints tab: no PIN and no Save button, every change goes to the robot while you slide (settings changed while the robot is stopped or not connected are sent as soon as it is running again). The robot screen has two new sliders, YAW and PITCH, next to Height and Reach, to turn and tilt the wrist. HOME now always works: it waits as long as the move really takes, can be pressed again, and after the arm's controller restarts it uses the robot's own safe HOME instead of failing. A slider moved during HOME or while the arm is still moving is planned from where the arm really is, so it is no longer refused for the tank by mistake. The gripper's "inverted" switch now works, and a closed gripper follows a new close offset at once. The robot now uses the PC test app's calibration (Arm B +15°, gripper close −0.5°). After the quiz the robot now sorts by itself: 3 s after the last question it takes the item to the right bin, and the result page says when it is done or that it could not finish (no PICK UP needed). Fixed: the robot's camera app sometimes closed while looking for the bin's tag, so sorting ended "not done"; the bin tags are now found a safer way, on the full camera picture. The arm uses the PC test app's newest calibration (base direction reversed, wrist +8.5°, Arm B +15°). MaixCAM2 firmware package 1.4.3.
- Arm controller check (0240): the ARM card on the robot control screen now shows a small "ESP32" light: green when the robot's arm controller is answering, red "ESP32 off" when it is not. If the robot's camera board hears nothing from the arm's controller (ESP32), the arm keys also say so ("The arm controller (ESP32) is not answering the robot…") and name what to check, instead of looking like they worked. The message clears by itself once the controller answers.
- Smoother robot video and a steadier sort (0240): the robot camera now streams about 20 frames a second instead of 6–8, and arm replies arrive in milliseconds instead of up to half a second. On a slow Wi-Fi link the robot sends the newest picture and skips old ones instead of letting them pile up, so the video stays close to live and arm messages never wait behind it. If the app goes quiet for a moment during a sort (lag), the arm pauses where it is and carries on when the app is back (up to 5 s); after that it stops as before. After dropping the item the arm now always goes home, and if the robot does not answer within 60 s the app stops the arm, sends it home and says why. Firmware m2c-arm-v3 (package 1.4.0).
- Robot arm like the robot simulator, part 2 (0240): the arm now speeds up and slows down per joint like robotic_hand_sim, and teachers can set each joint's top speed and ramps in Advanced settings ▸ Speed & ramps. All three bins have the owner's newest arm sequences (Left-Tank-New = B3, Mid-Tank = Anorganik, Right-Tank-New = Organik), each step at its saved speed. After the bin check on the control screen, Got it starts the sort: the arm waits 3 s (or, if the gripper is open, 3 s after you close it with AMBIL), then carries the item to the right bin and drops it once the camera sees that bin's tag. STOP during the wait cancels it. When a recorded step had a bin tag in view, the camera now turns the arm base until the tag is back where it was recorded (the base can slip), and keeps that correction for the next steps until HOME. Fixed: the Gripper, Height and Reach sliders jumped back or stuck while dragged; the thumb now follows your finger and the arm follows the last value. The robot scan now ignores the robot's own gripper and arm in the picture and names the item held in the gripper. MaixCAM2 firmware m2c-arm-v2 (package 1.3.0): the arm's ESP32 is now on UART4; UART2 is left for the wheels' Arduino.
- Fixed: a skipped or timed-out question in History (and its PDF) showed "(waktu habis)" / "(dilewati)" in the English app. The placeholder now follows the app language.
- App tour (0238): new users see three Welcome pages, then a short tour of Home, Learn, Scan, History and Profile. The first time you open a screen inside the app (a lesson, the daily guide, the camera, a scan result, the answer review with ELIOS AI, the PDF export, the scan timeline and more) a short tour shows what each part does. Profile has a new App tour section: replay the whole tour or one tab, and turn the screen tours off. Tours never show on robot pages, so STOP stays reachable. Works in light and dark, English and Bahasa Indonesia.
- MaixCAM2 drives the wheels: `motor` → Arduino `codeMotorSlave.ino` on UART2 (`F/B/L/R/S`), stop when the app disconnects; arm frames off UART2 while the Arduino owns it (0237).
- Smoother arm sliders (0236): dragging the gripper, Height or Reach slider now sends the arm at most 10 moves a second instead of one for every finger movement (about 60 per drag before). The arm still ends exactly where the slider stops, and STOP drops any move that was waiting.
- Robot arm bridge (0235): the robot's camera board now passes the arm moves from the app to the arm's controller, so HOME, the gripper, Height, Reach and the base joystick will move the real arm once the new camera firmware is installed. It checks every move again so the arm never swings into the tank, holds the arm if the app goes quiet for a second, and only drops an item into a bin after it has seen that bin's tag. Picking stays manual with the gripper slider.
- Arm keys like the robot simulator (0234): on the robot control screen the arm now moves the way it does in the robot simulator. Height and Reach move the gripper straight up/down or forward/back, PICK closes the gripper to its set closed position, RELEASE opens it, and HOME goes home by a safe path. Every move is checked first: if the arm would hit the tank behind the robot, go past a joint's limit or can't reach, it does not move and a message says why. After STOP or a robot sort, press HOME before moving the arm by hand. The robot itself follows once its camera board firmware is updated.
- Bin tag check (0233): each bin now carries an AprilTag (id 2 Anorganik, 3 Organik, 4 B3; print sheet in `docs/print/`). When the arm reaches the bin it is sorting into, it holds still and the camera looks for that bin's tag. The right tag: the item is dropped. A wrong tag, or no tag within 3 s: it looks once more, then does not drop, goes home and asks you to take the item out of the gripper. The B3 bin uses the owner's Left-Tank-Throw arm sequence from the robot simulator (Pose 4 is where the tag is checked); Organik and Anorganik have no sequence yet.
- Advanced settings (0232): on the phone robot control screen, "Advanced" next to Guide opens the teacher's robot settings behind a 4-digit PIN (set the first time). Teachers can trim and reverse each arm joint, set the gripper's closed position, and tune the joysticks (dead zone, curve, turning, how fast the robot speeds up and stops, minimum wheel output, base speed and limit, reverse turning or base). Joystick changes work at once after Save; arm and gripper changes are saved and sent to the robot, which will use them once its firmware supports it. Connection and safety limits are shown read only. Settings can be copied to another phone, pasted back, or reset.
- Smooth joysticks (0231): on the robot control screen, how far you push the drive joystick now sets how fast ELIOS drives, in any direction including curves. A light push creeps, a full push drives at the speed slider's value, and the robot speeds up gently and stops quickly instead of jumping. The BASIS joystick works the same way: a small push turns the arm base slowly, a full push turns it fast, and letting go holds it where it is. Nothing moves while STOP is on, while the robot holds the drive lock or while the arm is sorting.
- Robot control on phones (0229): KUNCI, SCAN and the robot power button are now round keys under the speed slider in the KEMUDI card, and the 25/50/75/100 speed buttons are gone. STOP sits at the right end of the camera row at the top. The two "Offline" chips on the KEMUDI and LENGAN cards are removed (the camera row still shows the link). The LENGAN card has a new BASIS joystick: hold it left or right to turn the arm base, let go to stop.
- Robot arm sync (0230): the app now matches the latest robotic_hand_sim (75ab797). The arm's slowest joints move at 30 deg/s instead of 60, so the robot waits up to 30 s for one arm move (was 15 s) and up to 180 s for a whole sort (was 120 s), instead of stopping a slow but healthy pick as an error. The fake MaixCAM2 moves each joint at its real speed and uses the sim's new joint limits. Docs describe the new arm protocol and the proposed MaixCAM2 wiring.
- Quiz PDF redesign (0228): the quiz report now has a colourful cover (your item, score ring, XP, the scan photo as a polaroid, a summary ticket, a map of the questions and a tip) and one page per question with your answer next to the right one, why it is right, why yours fell short, the key idea, the steps and lines for your own notes. Essays show their score and rubric. The single-question export matches, and "Space for my notes" adds a notes page built from that question. Both export sheets have a PDF theme choice (Light or Dark, remembered). Fixed: explanations printed twice, an empty heading at the top of page 2, and essays saying their explanation was not saved.
- Essay answer review (0227): after an essay question, and in History, the review now shows a result banner ("Not quite", "Almost there!" or "Perfect!") with the robot, the question, and a score card: your total out of 10, a bar, and four rows (Accuracy, Key terms, Completeness, Clarity) each with a short hint from ELIOS AI. Below are your answer, the right answer, feedback on your answer, why it is so, the key idea and three tips for full marks. Sections with nothing to show are hidden. Export PDF is next to Next question. The cards rise in one after another, the score counts up, and a short sound and vibration mark a right, partly right or wrong result; Reduce motion and the mute button are respected.
- Quiz review fixes (0226): the speaker button in the answer review is now a mute button: it stops the voice at once, silences quiz sounds, and stays muted across quizzes and app restarts. The ELIOS AI coach answers in the language you wrote in (English or Bahasa Indonesia). Going back during a quiz (back button, back gesture or the close button) asks "Leave the quiz?" first, and "Keep going" returns to the same question with your answers. The explanation no longer changes after it appears: you see a loading block, then one final text, and the voice reads that text. If ELIOS AI cannot answer you get the question's own explanation, or "Explanation not available yet" with Retry. Skipped questions keep their explanation in History.
- Hazardous item result (0222): when a scan finds a hazardous (B3) item, you now see the normal result page instead of a red card: the photo with the red B3 bin buddy, "HANDLE WITH CARE", the item name, the Hazardous bin chip, a caution note ("Don't take it apart or put it in a normal bin. Ask a staff member to handle it safely.") and a ticket with Scan again and Continue quiz. Portrait and landscape, phone and robot.
- Essay answer review (0223): after an essay question the review page now shows a verdict card with your score, your own answer in quotes, the correct answer in a green leaf card, "Why it works this way" with the AI's feedback, the ELIOS AI coach and Next question. In landscape the review is on the left and the coach and Next question on the right, and the green curve at the top no longer runs over the content (also on the multiple-choice review).
- Robot bin check (0224): on the robot control screen, Quiz now starts with one question, "Where will this waste go? Pick the right bin.", with three big bars (Organik, Anorganik, B3). The result shows on the scan result page: the right bin gives +20 XP ("Nice sorting!"), a wrong one explains where the item belongs (+0 XP). Got it turns the ticket into "Your quiz is ready" and the quiz runs as before. STOP and the timer keep working. The phone scan is unchanged.
- Robot scan in the new style (0217): on the robot control screen a scan now opens full-screen pages instead of a popup card: "Robot scan" result, question, answer review with the ELIOS AI coach beside it, and quiz complete. The red STOP is in every page header, and the close button minimises the quiz so you can keep driving and reopen it from the Quiz button. Essay questions (phone and robot) are a full page with a word count; the essay review shows your score, your answer and the rubric. The pages open with a scan animation. With the keyboard open, the answer field and the coach's ask field stay visible.
- History translation fix (0218 follow-up): some robot scans were saved with English questions but marked as Indonesian, so they never switched language in History. They are now repaired when History loads and translate like the others, new scans get the right label, and History translates your 3 newest scans in the background when you open it or switch language, so they are usually ready when you tap them.
- Language switch (0218): a scan opened from History after changing the language now shows its saved text at once, with a small "Translating…" note while the translation loads (it used to stay on the grey loading page for up to 15 seconds). The explanation page does the same. Today's Guide on Learn now follows the app language when you switch it, also if you once picked a language inside a guide.
- Essay questions switch (0219): Profile → Quiz has a new "Essay questions" switch below Difficulty. Off means every quiz question is multiple choice; on brings back the written questions graded by ELIOS AI. It works for phone and robot scans, with ELIOS AI questions and the question bank.
- XP icon everywhere (0220): the trophy cup next to XP numbers is replaced by the XP sprout icon on Home, History, the scan timeline, Control, the quiz and the Daily Guide lab badge.
- Profile header (0221): the Profile page opens with a green curve behind the status bar, bubbles, confetti and a sparkle. Your picture is leaf-shaped with a white ring and a soft shadow, with a small ELIOS leaf badge. When the page opens the picture pops in and the settings sections rise in one after another (a simple fade when Reduce motion is on).
- Fix (0225): after you finished one scan's quiz and scanned the next item with the phone camera or the robot, the new quiz's explanations were also saved into the previous scan in History, so an old scan could show an explanation about a different item. New scans no longer do this. Explanations already mixed up in History stay as they are.
- Scan fixes after the owner's phone test (0216, 13 Nov): the Scan & quiz camera has zoom steps (1× 2× 3× 5×, as far as the camera goes) and pinch to zoom, and a gallery button that scans a photo you already have. The answer review shows one explanation, in the app's language, and the points pill shows the XP icon with "+10 XP" / "+0 XP". In Scan to contribute the bins are three coloured tiles (organic green, recyclable orange, B3 red), the result sheet reaches the bottom edge of the screen and scrolls on a short (landscape) screen. ELIOS setup no longer shows the ELIOS AI card or the Tester mode block. Closing the scan camera without taking a photo no longer throws an error.
- Scan in the new style (0216): Scan & quiz with the phone now uses full-screen pages instead of a popup over the camera. After a photo you see the result page (the photo as a polaroid, the bin buddy for that kind of waste, the item name and its bin, and a quiz ticket with Retake and Start quiz), then each question fills the screen with a progress bar, a timer and four coloured answers that show right or wrong before the answer review opens. The answer review, the ELIOS AI coach and the end-of-quiz score are full pages too, in portrait and landscape. The camera has a flash button. Select vehicle has the lit stage and leaf-shaped slots; the locked drone shakes and says "Coming soon". ELIOS setup animates its connection steps (the wire fills, the active step pulses, a failed step shakes), the status and camera bubbles float, and the quiz source switch has the new look and hides when the quiz is off. Scan to contribute shows a blinking REC chip, a checking state, and a result with a swinging medal, falling leaves and XP that counts up. These screens now give sounds and vibrations on taps and results, and their titles are bold as designed.
- History in the new style (0215): the History tab now matches the newest design in light and dark: a curved green header with your eco tree, level, level bar, XP sticker and a sync sticker (tap to sync), leaf-shaped bin tiles, the 3 latest scans as plain rows with a leaf photo, device cards with the phone, ELIOS and the locked drone, and a "Questions to review" card. Every time you open History the tree grows, the bar fills, the XP counts up and the tiles and bins pop in, with three quiet sounds; lower sections animate as you scroll to them. Tiles, rows, stickers and cards react when tapped (the locked drone shakes). Scan timeline, Scan detail, the explanation page and the photo viewer now have entrance animations, sounds and vibrations too. Scan detail also has the new look: the photo sits in a tilted polaroid with a date sticker, the three results are tilted leaf stickers, and questions are listed without cards, each with one result chip and the answer in a leaf quote. Scan timeline has leaf cards with a photo, the time above each name and a chevron, and the explanation page now shows the ELIO robot buddy and the new XP icon.

- Module progress and one streak (0214): each module card's % is now its clovers earned out of possible (finished videos and guides, quiz at 70 % and 100 %). Scanning is the only streak: the Daily Guides card now shows "Your reading this week" instead of a reading streak.

- Trophies are now called XP everywhere (0213): Home, History, quizzes, Control, contribute and the PDF export say XP, in English and Bahasa Indonesia (no more "trofi" / "piala"). Your level, History and saved scores are unchanged.

- Lessons give XP toward the level (0212): 15 per video finished, 10 per module guide finished, 10 per correct answer of a lesson quiz's best try (a retake only adds its improvement).

- Clovers count finished learning (0211): 1 per video, module guide and simulation finished, 1 for a quiz at 70 % (+1 at 100 %), and 1 each for a Daily Guide's reading, quiz and lab. Learn shows "12 of 40 clovers" and its overall % is now clovers earned / possible.

- Level counts Daily Guide XP (0210): the level total is now scan trophies + quest rewards + guide XP, and the level thresholds are 150 / 375 / 750 / 1500 (were 100 / 250 / 500 / 1000) so a student doing both keeps their level.
- Home in the new style (0209): Home now matches the newest design in light and dark: bolder titles, a Scan activity leaf panel, a new Recent scans card with your 3 latest scans and Open History, bins standing on a shelf, leaf cards for This week and Quiz accuracy, and medals hanging from a ribbon (tap "1 of 3" to see how to earn them). Every time you open Home the tree grows, the dial sweeps and the numbers count up with three quiet sounds; lower sections animate as you scroll to them. The tree, trophy sticker, pebbles, quest cards, bins and medals react when tapped. Search results and the selected day's scans show a small picture. "Did you know?" is gone from Home.
- Fix (0208): going back from a Daily Guide page to Learn no longer shows a red error screen; the guide photo flies back as intended.

- Daily Guides in the new style (0207): the guide feed, guide page, Quick quiz and Mini lab get the curved green header, leaf cards and the ELIO robot buddy. Continue squeezes and the guide photo flies into the guide page; quest stops, quiz cards, answers, results, recording, photos and the lab verdict all animate with their own sounds and vibrations.

- Learn L3 (0206): under Today's Guide your last 3 guides sit as a polaroid stack you swipe through or pull out to continue; Explore's module cards snap, and the one on the left picks what Discover more shows (videos, guides, simulations and quizzes pop in when you swipe). The module, lesson, simulation and physics quiz pages have the new curved-header look, the new ELIO robot buddy replaces the old quiz mascot, and every card has its sounds and vibrations. Light and dark, English and Bahasa Indonesia. Opening Learn again no longer flashes a loading layout or jumping numbers. Each time you open Learn the screen plays a short entrance: the progress ring sweeps and counts up, the clover drops in, Today's Guide rises and fills its stops, the archive photos are dealt out and the bubbles pop in, with three soft sounds.
- ELIOS 3 setup redesign (0205): ELIOS setup now shows the robot on a spotlight stage with Status and Camera bubbles, a three-step Connection cable (join the robot Wi-Fi, find ELIOS with the result inline, connect), and flat Video stream and Quiz sections with a Question bank | ELIOS AI switch. No battery value is shown because the robot does not report one.
- ELIOS 3 Robot Wi-Fi QR sheet (0204): new look from Figma (drag handle, QR badge, subtitle, round close, labels above the fields, QR on a white card in light and dark). The QR the robot reads is unchanged.

- ELIOS 3 motion part 2 (0203): circular dark-mode reveal, quiz answer shake/check, level-up and medal celebration with leaves, activity grid stagger, page fade-through and photo/robot morphs, idle hints, bin buddies jump.

- ELIOS 3 motion (0202): the tab underline slides, icons pop, selector pills slide, Scan hub cards and Home rise in (dial sweeps, numbers count up, trophy sticker drops in), loading placeholders shimmer, the clover sticker bounces and the contribute medal drops in. Reduce motion turns these into simple fades.

- ELIOS 3 sound and haptics (0201): one sound service with the S1–S10 palette (ticks, pops, toggles, chimes, robot blip, shutter, recording, trophy sparkle) that follows Profile → Sound effects and Master volume at once, everywhere (including robot control and quiz answers), and stays silent when the phone is on silent; a haptic map for taps, switches, results and errors.

- ELIOS 3 login (0200): sign in, sign up, forgot password, error and loading now sit under a curved green header with the ELIOS leaf logo, bin buddies and the robot, in light and dark.

- ELIOS 3 History (0199): the History tab is now compact (trophy strip, bin tiles, latest 3 scans, By device, Questions to review) with a new Scan timeline by device (All, Phone, ELIOS; drone coming soon). New scans remember whether the phone or ELIOS made them; older scans stay under All. Contributions are labelled.

- ELIOS 3 scan flows (0198): Scan & quiz with the phone is now a portrait camera with a viewfinder; new Scan to contribute (pick the bin, record, ELIOS AI checks it, +10 trophies saved to History when the bin is right); ELIOS setup gets Open control, inline video settings and its own quiz card (Quiz after each scan on/off, Question bank or ELIOS AI for robot scans). With the robot quiz off, scans are saved to History without a quiz.

- ELIOS 3 Home and Learn (0197): Home has the leaf logo and bell, a "Still connected · Continue" card while a robot is connected (leaving Control now keeps the robot connected; disconnect from ELIOS setup), a level dial hero with the trophy sticker, stat pebbles and pop-card daily quests. Learn shows the Daily Guides streak as clovers and the guide XP under the progress legend.

- ELIOS 3 navigation (0196): the bottom bar is now Home · Learn · Scan · History · Profile. Scan opens a hub with Scan & quiz (phone) and Robot scan (Select vehicle, ELIOS ready and the drone coming soon, then ELIOS setup, which connects and opens Control). Profile holds dark mode, language, sound and quiz settings and the account menu (switch account, sign out). The top bar and sidebar are gone; each page shows its own title. Robots always use MaixCAM2.

- Learn hub redesign L2 v3 (0195): curved green header with a module progress ring, Today's Guide as a ticket, Quiz / Mini lab / Archive / Progress bubbles, and Explore tabs (Modules, Videos, Simulations, PDF guides) with leaf-shaped cards. On Learn the sidebar shows Learn shortcuts (Continue dropdown, Explore, Practice, You) instead of app navigation; the top bar shows the guide streak and XP.

- G4 Daily Guides (0194): Today card, guides feed, issue page, quiz deck, mini lab, server-side guide XP and streaks (`/api/guides`), manifest v2 support.

- Learn: Daily Guide opens the bilingual elios-guides feed, newest issue and archive, with refresh, offline catalogue fallback and per-account reading position. Daily guides stay separate from course completion (decision 0193).

- Account-owned history: separate local records/photos per Firebase UID, durable Supabase sync through the existing backend, authenticated Cloudinary scan photos, bilingual sync status and explicit legacy import. Guide PDFs can select an English or Indonesian URL (decision 0191).

- Settings now work with both MaixCAM2 and the phone camera: Resolution and Show FPS also apply to the phone camera, Sound effects turns the Control click on/off, Timer counts down each multiple-choice question (time's up counts as skipped), and Difficulty is saved correctly in Bahasa Indonesia (decision 0189).
- Control: buttons, toggles, sliders, the joystick and STOP now give a short haptic tick and the system click when pressed (once per press, direction or drag; silent when disabled) (decision 0188).
- History cards: recent scans are now a grid of cards with the whole scan photo as a tilted polaroid (never cropped), a score bar and "Lihat hasil". Scan detail shows the photo uncropped in a frame, and a new full-screen viewer lets you pinch or double-tap to zoom, swipe down to close and share the photo (decision 0187).

- History redesign (newest Figma): a green trophy hero with your level art, category tiles with bin buddies to filter, scans grouped by day, result stats and difficulty tabs on the detail, and a playful explanation screen (result hero with the bottle buddy, answer tiles, learn cards, key idea and a "Misimu" step path). Light and dark, English and Bahasa Indonesia, switching live with the language picker. The History list now scrolls right up to the bottom bar like the other tabs, with no empty band above it (decision 0187).

- Phone Control: Indonesian arm captions now fit beside the sliders without truncation or vertical overflow (decision 0185).

- Languages (L2): one tap in the sidebar switches the whole app live, with no restart: History, Home, Learn, Control, Config, simulations, notifications, PDFs, dates and numbers. ELIOS AI answers in English and Bahasa Indonesia at once, so new scans switch language instantly; older History records are translated once when opened in the other language and kept, or shown in their original language with a note when offline. Read-aloud uses the voice of the chosen language. The quiz bank has an English version for review. "ELIO" is now "ELIOS" everywhere you can see it (decision 0185).

- History H3 now matches the Figma design in light and dark: Figma chip tints, 40 dp filter chips, trophy summary badge, scan rows with trophies on the right, Display score card, one answers panel per question card, Figma top bars, explanation sections with a "SEDANG DIBACAKAN" row, Key idea and Steps without their own listen button, a 48 dp actions bar and the Figma export sheet. Saved crops are cover-fit. A 390 dp harness renders all 18 Figma states with side-by-side images (decision 0184).

- Fonts: the whole app now uses the bundled Google Sans Flex (UI and headings) and Google Sans Code (code), both SIL OFL 1.1, instead of Inter and JetBrains Mono. Headings, overlines and chips are no longer monospaced. No runtime font download (decision 0091).

- H3 phone acceptance: History filters and empty action keep their rounded design, detail titles use the theme sans font, and question-PDF note lines stay with their heading across page breaks. Android Simpan PDF writes to the browsable Download/ELIOS folder. Verified over USB on Motorola Edge 60 Fusion (Android 16), including live Gemini, offline retry/cache, TTS and Android PDF save/share.

- History H3: Indonesian scan list and detail with saved photos, real trophy totals, category filters, light/dark palettes and reduced-motion skeletons. Each saved question opens its own explanation route with ELIOS AI or reviewed bank text, section listening, next question and configurable per-question A4 export. Explanations are validated and saved once; offline failures offer Coba lagi without local educational templates. Old records migrate to schema 4 while retaining answers and source metadata; source/module links are hidden on the new screens and question PDF (decision 0184).

- Language picker in the sidebar, under Dark mode: English or Bahasa Indonesia, remembered between starts (device language until you pick one). Labels that were mixed English and Indonesian now follow the chosen language. New languages come from `tools/l10n/translate_arb.py <lang>`, which fills the language file from English with the Gemini free tier (decision 0185).
- Phone Control: PICK UP and HOME now turn on the camera's arm-tag search for 5 seconds, also in builds without the R1 robot flow (before, only an R1 grip did). Debug builds show the tag and its distance over the video, for example "Tags: id 0 · 102 mm" (decision 0183).
- Camera firmware: when something covers the locked item, the green box now stays on the item instead of shrinking onto a patch of the floor. A box that gets much smaller is only taken once it keeps one size for about 1 s, the same rule as for a box that grows (decision 0182).
- Camera firmware (MaixCAM2): the video is now the camera's full wide view (16:9, 640x360, about 83° across like the robot simulator) instead of a 4:3 crop (about 67°), so hands and items at the sides stay in view. Arm tag distances use the camera's measured focal length and the real size of the small tag (6.17 mm), instead of a guess that read about 23 % short. Same speed as before (33 fps). The small arm3 tag keeps its 10 mm size but is printed with a thinner white border, so its black square grows from 6.2 to 8 mm and the wider view can find it (decision 0183).
- Camera firmware (MaixCAM2): the camera no longer runs the owner's waste model or draws masks, so the video is clean and faster (17 fps with nothing locked, was 10). A new `track_start` command makes the camera follow a box (for the LOCK box) with a track id; hands still show as `Human_Hand` so the arm keeps pausing; AprilTags on the arm are reported with a rough distance until the camera is calibrated. On the phone, LOCK now starts this tracking: the green box follows the item while it moves, stays still while it is still, and finds a lost item again; LOCK is the only ELIOS AI call. The name sits above the box. UNLOCK stops it. The camera video is now about twice as fast (about 30 fps, 17 fps while locked): the arm's AprilTags are only searched around a pick, the live video is sent at a lighter JPEG quality while ELIOS AI keeps full-quality pictures, and the camera's own screen turns off while a phone is connected (tap to wake) (decision 0182).
- Phone Control has LOCK and SCAN in the ARM card, above Online. LOCK: ELIOS AI finds and names the waste item in view, even when the camera's own model saw nothing, and draws a green box with its name until UNLOCK; it says so when there is no waste in view. SCAN: opens the quiz for the locked item (decision 0181).
- Live scan: when the camera calls something e-waste but ELIOS AI clearly names a non-hazardous item (an explicit organic, inorganic or residual bin, and no words like battery, phone or cable), the scan follows ELIOS AI and the "possibly hazardous" card no longer appears. Seen on the robot: a cardboard box with a printed camera picture (decision 0180, amends 0012).
- Live scan: ELIOS AI now also marks where the object is. The camera's crop is sent with extra room around it, Gemini answers with the item and a tight box in the same call, and the popup and History photo use that tighter crop. If Gemini gives no box, nothing changes (decision 0180).
- ELIOS AI now runs on the Gemini API instead of on-device Gemma: identify, quiz questions, essay grading and chat take about 2 to 4 s instead of 20 to 40 s, and need internet. The key stays in a new free Vercel function in Singapore (`ai-backend/`), which only answers signed-in users and tries five Gemini models in order when one is capped, busy or down, and reports which one answered. With no AI answer the quiz uses the question bank and says so. ELIOS AI is now the default question source in every build. The Gemma model, its download and loading, the thermal pause, and the Activate/Loading/Paused screens are removed (decision 0179).

- Robot Wi-Fi by QR: on the camera, tap Wi-Fi setup and show a Wi-Fi QR (from Config > Robot Wi-Fi QR, or Android's hotspot Share QR). After you confirm, the robot joins that hotspot. If it gets no IP within 45 seconds, it puts the old Wi-Fi back. The scan uses the camera's fast QR detector and darkens the picture step by step against phone-screen glare. Success returns to the dashboard with a green banner showing the IP; failure returns to scanning with the reason. Config also has Find ELIO, which finds the robot's new IP on the phone's network and fills it in (decision 0178).

- MaixCAM2 dashboard: the first row now shows the joined WiFi SSID with its mode (AP or STA) and the live IP, re-read every 3 seconds, instead of the hard-coded ELIOS / 192.168.4.1. With no IP it shows "--". Display-only; WiFi mode is still set by the OS (decision 0177).

- Q3: one quiz popup design everywhere (Control on phones and tablets, the phone camera scan, the Mac): the question, a loading popup with a real timer and steps (Minimise lights the Quiz button when the question is ready), a skeleton while the popup opens, and a new review with a scrolling explanation page (answer check, module quote with section and page, a table, takeaway, source) and a chat that keeps new messages at the bottom with Listen and Copy. Wrong answers show the right answer and all options; essays show the score and the scoring table, or "Waiting for grading". The explanation now uses the question bank's own quote and page and no longer adds made-up text. The phone camera scan screen was redesigned (ready, ELIOS AI loading, skeleton) with the same identify crop as before. Test builds keep their History photos apart (decision 0175).

- R3: Control for phones in landscape (shortest side under 600 dp) from Figma. STOP and GO are one round button: after STOP the same button turns into a green GO, which only clears STOPPED (it never sends a motion command); there is no "Resume" button or stopped banner, the top bar shows "Robot stopped · scanning paused". The ELIOS logo is gone from the top bar (it stays on the Quiz button and the quiz popup). Nothing is drawn on the live video; the chips sit above it. Offline shows the "Robot offline" view with Connect; the controls press normally and send nothing. New loading skeleton, quiz and review popups in English (right, wrong, essay), and a 5-step Guide that opens by itself the first time and from the Guide button. Tablets and the Mac keep R2. A `SCAN_RECORDS_FILE` build define lets test builds use a separate record file (decision 0174).

- R2: gamified Control screen from Figma in light and dark. A joystick replaces the D-pad for the same four drive commands (dead zone; letting go sends motor 0,0), with faders for speed, arm height, reach and gripper, gear chips (25/50/75/100), round STOP and a robot power button. The camera HUD shows floor bands, the pick zone and the item's distance only when the robot sends `dist_cm`. Waiting and disconnected states show the real retry countdown, Reconnect now and Wi-Fi settings, with motion controls dimmed and inert. The bottom row has the mission, the "This drive" bin tally (real scans from this visit, no mission reward), a rule-based ELIO tip, and Voice and Scan quiz toggles (Scan quiz pauses new quizzes for this visit only). Robot commands are unchanged (decision 0173).

- The sidebar Dark mode switch is in every build again (it was only in builds made with DARK_MODE_OPTION or TESTER_BUILD). On Android the launcher icon follows the theme: dark navy icon in dark mode, light icon in light mode, switched when you leave the app (decision 0146).

- Fix: leaving the Control screen with a scan quiz open now always disconnects from the robot; before, debug builds kept retrying in the background (decision 0145 follow-up).

- C1: Config screen and Settings sheet rebuilt from Figma in light and dark: robot hero with drag-to-rotate 3D model, ELIOS AI card (Off, Loading, Active, Error, Paused) with the leaf-orbit logo, camera and quiz-source tiles, Connection card with connecting/connected/failed states, a working Cancel, the real failure reason and timeout, and no fake battery value. The quiz source choice is saved; Show FPS overlay and Master volume now take effect (decision 0145).

- H1v4: gamified Home from Figma (level tree, stats, daily quests, 17-week scan activity with a month view, bin buddies with residu in Anorganik, week bars, quiz sparkline, medals, did-you-know, local search, loading and guest states), light and dark, real scan data only; done daily quests add their rewards to the trophy total and level everywhere, from 2 Nov 2026 on (decision 0144).

- L1: Learn tab redesigned to the L1 v2 Figma for all real content, light and dark: hub, module page, lesson page, quiz list and question screen, My progress, and all 9 simulation pages (Materi / Rumus / Simulasi tabs); module pages list Videos and Guides as separate sections; loading, error, offline, first-launch and empty states; bundled ELIO illustrations as thumbnail fallback; YouTube id parsed from `videoUrl` when missing. Data sources, quiz scoring and physics maths unchanged (decisions 0170-0172).

- N4: top bar with the profile avatar and page title on every tab; the avatar opens a new phone drawer (304 dp, 40% scrim, drag/Back/Escape close, focus returns to the avatar). The Home hamburger is gone (decision 0143).

- N3: new bottom nav (Home, Learn, centre Control, Config, History); the old Profile cell is gone (decision 0142).

- Sidebar drawer rebuilt from the N1 Figma with a Dark mode switch (behind the dark mode option); behaviour unchanged (decision 0141).

- Home screen restyled to the H1 Figma design in light and dark (tokens, 48 dp targets, two columns from 840 dp); behaviour unchanged (decision 0140).

### Changed
- Design file font (decision 0091, draft): `docs/design.md` switches from JetBrains Mono and Inter to Google Sans Flex (headings, UI) and Google Sans Code (code), and the Status Chip is redefined in the MUI style. The corner radii follow the Material 3 scale with continuous corners (buttons and chips pill, inputs 12, cards 16, dialogs 28). Design only; the app still bundles the old fonts and uses the old 4px radii.

### Added
- E1 (decision 0041): "Bukan ini?" picker to correct a misnamed object (quiz and History use the corrected item, the photo is kept, B3 still asks for confirmation); Gemma loads in the background when the phone scan screen opens in the tester build; the tester build keeps the model loaded after the scan screen closes (about 1.6 GB); the identify photo is capped at 512 px, the prompt is shorter and drops the can example; the tester log adds the photo size and `queryMs`.
- Accepted-only question banks (decision 0060, PR #53): release and profile builds serve accepted items only; debug builds also serve drafts. Rejected, missing and unknown statuses are never served; bundled assets still contain all statuses.
- Separate History/PDF photo crop (decision 0070, PR #52): use the paired clean frame with a 5% margin per side, native pixels and JPEG quality 100. The identification crop is unchanged; existing supplied crops are retained when a separate clean photo is unavailable, and legacy photos are not rewritten.
- Android tester build (decision 0040, A1): `--dart-define=TESTER_BUILD=true` shows a Bank/Gemma source switch and a log panel; the model is sideloaded with adb push (not in the APK); lazy Gemma load; thermal gate pauses at CRITICAL; system-kill notice on relaunch; phone camera reads the YUV image stream and encodes JPEG in an isolate.
- Debug history seeding now preserves existing disk records and avoids duplicate samples.
- U4b native acceptance: clarify that keyTerms is an integer score, and include essay questions in the completion-message denominator.
- U4b essay grading: strict Gemma JSON parsing for the Accuracy /4, Key terms /3,
  Completeness /2, Clarity /1 rubric; consistent totals drive trophies, saved review,
  and PDF export, with score-only or pending fallback and no generated rubric rows.
- U4 quiz explanation overlays, local review history, and PDF export (decision 0031):
  - Question-by-question explanation lifecycle: `Question -> Answer submitted -> Result -> Detailed explanation -> Next question`.
  - Full-screen multiple-choice explanation overlay matching Figma node 96:130 with result banner, scrollable explanation page, comparison table, learning takeaways, and companion assistant chat.
  - Full-screen essay explanation overlay matching Figma node 96:246 with student response, score out of 10, rubric breakdown table (`Table 1. Scoring breakdown`), and improvement feedback.
  - Backward-compatible persistent schema version 2 storing structured `QuizExplanation` inside `RecordQuestion` in local storage (`scan_records.json`).
  - Scan History review (Figma node 100:170): inline "Lihat Penjelasan" expand toggle to reopen original saved explanations without re-querying AI models; accurate "Tersimpan lokal" status indicator.
  - Multi-page A4 PDF export service (`QuizPdfService`): generates professional educational reports with session metadata, question breakdown, comparison tables, and essay rubric breakdowns; accessible via "Export PDF" buttons in quiz result card and history details.

### Added
- G2b arm HOME, height control and debug overlays (decision 0027):
  - `RobotController.home()` sends `{"cmd":"HOME","seq":n}`; `SimulatedRobot` models 2-second travel to `[0.0, -42.5, 90.0]` and ack/motion_done sequence.
  - Parsed `ee_mm` and `at_home` from `STATUS` reply into `RobotState` and Riverpod `robotControlProvider`.
  - Student screen ARM HEIGHT slider wired to `servo part=height` (hand ±Z) via MotionGate instead of elbow, with neutral 90. Lateral control disabled.
  - `HomeButton` widget with 1-second hold-to-confirm and visual progress feedback on student top bar; instant `HOME` button in Debug Scan sheet.
  - Routed through `MotionGate`: blocked while STOPPED (not in `_allowedWhileStopped`), ignored during R1 SORTING, and hand-pause applies (`Human_Hand` -> `HOLD`).
  - Debug overlay displays tag chips for AprilTag IDs 0 and 1 only when detected with distance in mm, and real-time end-effector XYZ coordinates from `ee_mm`.

### Fixed
- U4 acceptance: paginate long PDF answers/explanations, keep unavailable essay grading pending with zero trophies across review/export, and preserve merged G2c HOME/history fixes.
- G2c acceptance fix: STATUS can update EE coordinates or invalidate HOME, but cannot confirm HOME or reset sliders; matching successful HOME completion remains the only confirmation path.
- G2c: HOME completion semantics, STATUS polling, and ScanRecordStore persistence:
  - Strict HOME completion: slider cache reset (reach=90, height=90, gripper=0) and `atHome: true` only occur upon matching successful `motion_done` sequence. `ack` alone marks accepted but does not claim completion. Handled errors, STOP, disconnects, and timeouts without claiming home completion.
  - Send debounced STATUS requests (~300 ms) after reach/height drag ends and immediately upon `motion_done` to keep `ee_mm` and EE xyz overlay display current; properly cleared stale coordinates on null/unavailable `ee_mm` or link loss.
  - Fixed `ScanRecordStore` persistence and serialized concurrent operations (`load`, `addRecord`, `clearRecords`, and disk writes) to prevent race conditions and data loss across rapid writes and app restarts.
  - Scan History UI fixes: changed sync badge and card subtitle to "Tersimpan lokal" and ensured difficulty chips display dynamic question count (e.g. `Easy · 2Q`).
- G1c: STOPPED never shrinks camera. In `control_layout.dart`, camera retains a minimum width of at least 240 px and identical dimensions with and without STOPPED across all test viewports and Mac window heights (480–640 px). Banner height is absorbed by controls spacing and scrolling rather than squeezing the camera.

### Added
- U2 result card, trophies, "Scan lagi", and saving into Scan History (decision 0030):
  - Result card on quiz finish: item name, category badge, "x dari N benar", trophies earned (+20 Piala),
    grade badge (Sempurna, Hebat, Bagus, Belajar Lagi, Coba Lagi), cumulative level & progress bar,
    and action buttons ("Scan lagi" and "Tutup").
  - Persistent ScanRecord generation with JPEG crop photo saved to documents directory, added to
    `ScanRecordStore.instance` upon session completion. Updates HistoryPill live count and history screen.
  - Live scan state machine `waitingForRescan` state: pauses locking while result card is displayed;
    "Scan lagi" re-arms scanning while preserving decision 0020 absent-to-rearm cooldown on quizzed items.
  - Debug "forget everything" action in Debug Scan sheet resets quizzed memory and state immediately.
  - R1 drop gating: when `--dart-define=R1=true`, displays "Robot sedang membuang ke tempat sampah..."
    and disables "Scan lagi" until R1 DROP motion completes and returns to idle.
  - Log events: `session_result` `{correct, total, trophies}` and `rescan_tapped`.
- G2a arm protocol (decision 0027): HOME, Cartesian reach/height controls, disabled lateral axis,
  six-field ESP32 servo line, boot/home assumptions, STATUS pose fields, and measured arm-tag poses.
  The fake now homes all five joints, reports simulated `ee_mm`/commanded `at_home`, and applies
  the simulator's effective hardware limits.
- H1 scan history, trophy rules, and student levels (decision 0028, Figma 100:170):
  - Pure trophy rules (`lib/models/trophy_rules.dart`): 10 trophies per correct answer, essay score
    awarded directly, grade percentage thresholds (Sempurna, Hebat, Bagus, Belajar Lagi, Coba Lagi),
    and 5 student levels (Lv1 Eco Starter 0-99, Lv2 Waste Spotter 100-249, Lv3 Bin Expert 250-499,
    Lv4 Eco Sorter 500-999, Lv5 Planet Guardian 1000+) with fractional level progress.
  - ScanRecord model and local JSON store (`lib/services/scan_record_store.dart`) persisted to
    app documents directory with sample data seeder for debug mode.
  - Scan History screen (`lib/Screens/scan_history_screen.dart`): responsive layout (side-by-side on
    wide viewports >= 750 px, list then detail on mobile), trophy progression bar, "Lokal" sync chip,
    category filters (All, B3, Recyclable, Organic), photo thumbnails, difficulty chips, and detailed
    question cards highlighting student vs correct answers.
  - History pill on control screen wired to real trophy count and opens scan history screen.
- G1 manual arm controls: ARM REACH moves the hand along ±Y without turning J1 or panning the
  camera; a debug-only Base ◀ ▶ nudge remains available. Added 0–100 gripper-width control,
  with PICK UP closing and RELEASE opening. The opt-in `G1_PICKUP_QUIZ_FLOW` starts the quiz
  when PICK UP is pressed; the default live-scan lock behavior is unchanged.
- G1b fixes: PICK UP crops from the `CapturedFrame` paired with its lock, not a later preview
  frame, and compact desktop layouts preserve the camera's minimum width while STOPPED.
- L1 fake MaixCAM2 robot motion: simulator-backed PICK / MOVE_TO_BIN / DROP with IK and 60 deg/s
  joint stepping, carried-card/gripper behavior, motor-driven base motion, servo-driven arm
  motion, and five R1 scenarios.
- E1 emergency stop (decision 0026):
  - A large red STOP button, plus Escape (and space outside text fields). It sends 0023 STOP
    and motor 0,0 (repeated), and R1 takes its safe exit.
  - STOPPED blocks every motion until "Lanjutkan".
  - One `MotionGate` for the D-pad, the sliders and the gripper (STOPPED, drive lock, link, R1
    sorting), with a blocked count in the debug overlay.
  - Motor 0,0 on D-pad release, screen leave, app background and every disconnect.
  - A link loss means STOPPED, and STOP + 0,0 first on the reconnect.
  - The app sends HEARTBEAT at 4 Hz.
  - The firmware watchdog spec (MaixCAM2 1 s, Uno 500 ms, ESP32 hold, physical e-stop).
- J1 guard (0020): while the arm moves (the app's servo sends, or the new per-frame
  `arm_moving`) and for ARM_SETTLE after, the live scan neither locks, re-arms nor counts
  absence. Quizzed objects are found again by label afterwards, so a J1 sweep no longer repeats
  a quiz.
- Fake MaixCAM2: HEARTBEAT, a simulated 1 s watchdog log, and `arm_moving`; scenarios
  `two_same_class` and the owner's `all_classes`.
- T1b fake MaixCAM2:
  - `make_crops.py` writes tight per-class crops from the training set (9 × 20 with the default
    seed).
  - Cards show a crop, else a whole photo cut to 4:3, else a text-free placeholder; the aspect
    is never stretched, and `size_mm` is the longer side. The photo choice is seeded and logged.
  - Nearer cards hide farther ones: more than 60 % hidden means no box; partly hidden means a
    reduced box.
  - Loading a scenario warns about events before 25 s and same-spot swaps under 8 s.
  - Scenarios: the six timed ones were fixed; added `organic_items`, `organic_mango` and nine
    `one_<label>` (decision 0024).
- R1 orchestration (`lib/services/robot/`, decision 0023): a platform-independent state machine
  SEARCHING → … → RESUME with every timeout. Driving is locked in the app and by `LOCK_DRIVE`;
  pick done needs motion_done and the object off its floor spot; Human_Hand pauses the arm;
  locks are ignored while sorting and settling; every exit stops the arm if needed and unlocks
  driving. `RobotController`, `MaixCamRobot` (0023 messages), `SimulatedRobot`, `ArmFeedback`
  and `ObjectIdentity` are included. In the app, only behind `--dart-define=R1=true`: a link
  probe and "robot tidak terhubung" in the debug overlay. The student flow is not on screen
  yet (M4).
- The fake MaixCAM2's command hook speaks 0023 (`seq`); it answers STATUS, LOCK/UNLOCK_DRIVE,
  HOLD and STOP.

- T1 fake MaixCAM2 (`tools/fake_maixcam/`): a Python WebSocket server with `main.py`'s protocol,
  rendering frames through the owner's robotic_hand_sim (`--sim-path`, not copied), with
  ground-truth detections, optional noise and P1 fields (`--old-firmware` turns them off), 10
  YAML scenarios, a label check against `main.py` and the app (no mismatch), and an R1 command
  hook (HOLD, J1_SWEEP; the rest TODO). No app or firmware change (decision 0024).
- P1 detection protocol: optional per-detection `track_id`, `dist_cm`, `lateral_cm` and
  per-frame `arm_tags` are parsed as nullable (`Detection`, `ArmTag`,
  `WebSocketService.armTags`). Missing or malformed values are null; old firmware is unchanged.
  `track_id` fills the stabilizer's `trackId` slot, but the live scan keeps box overlap for
  identity (`matchTrackIds: false`). Nothing uses the fields yet. Firmware distance/tag spec and
  robot topology in decision 0022; decision 0021 amended (`PICK_BAND_CM` 20-28, pick-done rule,
  J1 camera rule, topology, plan 2.6 superseded).
- M2d lock diagnostics (debug only): one rolling JSONL per app run with cooldown, re-arm,
  blocked-reason, candidate, too-large-box, below-min-score and busy events (rate-limited,
  `appCommit` on every line); the overlay shows why nothing locks and has a "Scan lagi" button
  (disabled while a quiz is open) (decision 0020).
- Debug-only question-source switch ("Bank soal" / "Gemma") under the LIVE_SCAN
  debug overlay, saved in app preferences; applies from the next scan. Release
  builds always use the bank; `GEMMA_QUESTIONS` now only sets the initial value.
  Gemma mode falls back to the fixed questions, never to the bank. The header
  reads "SOAL GEMMA" for Gemma questions, and every question logs one
  `question_source` line (source, item, object, pool, ms from scan, fallback)
  (decision 0018).
- M3.5 object bank `assets/quiz/object_bank_draft.json`: 13 objects (ponsel,
  laptop, perangkat elektronik, baterai, lampu TL/CFL, botol plastik, gelas
  plastik, toples kaca, kaleng aluminium, kardus, kertas, kulit pisang, kotak
  susu) with synonyms, 3-4 MC and 1 essay each, every item quoting the module.
  Owner review sheet `docs/quiz-review/object_bank_review.md` (decision 0017).
- Module tables 1.6, 2.6, 2.7, 2.9 and 4.7 are also extracted as one sentence
  per row (`rows`), checked against the PDF.
- M3.3 draft question bank `assets/quiz/question_bank_draft.json`: 56 items
  (7 pools x 6 multiple choice + 2 essays), each with a verbatim module quote,
  chunk id and PDF page; `scripts/validate_bank.py` checks them. Owner review
  sheet in `docs/quiz-review/question_bank_review.md`. Not bundled, not used by
  the quiz (decision 0015).
- M3.2 course module chunks: `scripts/extract_module.py` (pypdf, no network)
  turns the module PDF into 66 traceable chunks in
  `assets/module/module_chunks.json` (sub-chapters, summaries, Q&A, glossary,
  sources; PDF page, printed page, verbatim text). `assets/module/label_to_chunks.json`
  maps the 9 detector classes to bin, chunks, coverage and evidence. Bundled,
  not yet used by the quiz (decision 0014).
- M3.1 real-model quiz temperature test
  (`integration_test/quiz_temperature_test.dart`): 5 fixed prompts at 0.9 /
  0.4 / 0.3, logs valid JSON, option count, one correct key, duplicates, empty
  fields and duration per attempt. Results in `docs/test-results/m3-quiz-parse.md`.
- M2c detector-vs-Gemma category gate: when the detector class's bin differs
  from Gemma's raw category (residu counts as anorganik), no quiz runs until the
  user picks "Pakai detektor", "Pakai Gemma" or "Scan ulang". Hazard
  confirmation still wins. Each mismatch is logged as a hard example
  (`category_mismatch`, then `mismatch_choice`) with appCommit, frame, detector
  class/score, raw Gemma item/category, bins and the identify JPEG name.

### Changed
- U1: the Control screen follows Figma 43:30 (decision 0026 amendment): Exit, Debug Scan (debug
  builds) and History (placeholder trophy count) on top; arm height, D-pad, camera with PICK UP /
  RELEASE, the vertical speed slider with STOP under it, arm reach. Under 1100 px the camera
  (4:3) sits left of the controls and takes the space they leave; at 770x553 everything fits on
  one screen. Phones and windows that must scroll pin STOP bottom right. The quiz header has its own STOP. The
  ELIO leaf reopens a minimised quiz (was "Kuis AI"). The debug panel moved to the Debug Scan
  side sheet; "Scan lagi" is now "Reset scan (debug)".
- The control screen's D-pad, sliders and gripper buttons no longer send directly; the
  `RobotControlNotifier` setters only keep slider state (decision 0026).
- The question-source switch is no longer saved: every launch starts on the bank (0018
  amendment; the 24 Oct "Gemma" start came from a value saved in an earlier debug session).
- After a link drop and reconnect, the live scan forgets the quizzed objects of closed quizzes
  and resets the stabilizer, so a new object at the old spot can lock (0020, "Link drop").
- Live-scan re-arm (decision 0020): after the 15 s cooldown an object with a different label may
  lock while other objects stay in view; the same label waits until the quizzed object has been
  absent 2 s, and the quizzed object held in view is never asked again. Replaces the 2 s
  empty-scene rule and the 30 s same-label wait.
- Gemma question mode asks about one physics angle per question (density,
  heat, recycling energy, decomposition, electricity, UV, physical sorting,
  handling safety), chosen in code, fitting the object's bin and never repeated
  in a session. The level texts lost their "life-cycle assessment" example;
  replies mentioning LCA, siklus hidup or ekonomi sirkular are rejected and
  retried with another angle, then fall back to the fixed questions. The
  angle is logged per question (decision 0019).
- Quiz questions now come from the pre-written bank: the object's own, then
  its label pool, then fixed fallbacks. No question request goes to Gemma by
  default; Gemma only identifies the object (and grades essays when on).
  `--dart-define=GEMMA_QUESTIONS=true` restores generated questions, and
  `--dart-define=ESSAY_QUESTIONS=true` restores essays (both off). A session
  never repeats a question and ends early when none is left. The quiz header
  names the bank instead of Gemma. `scripts/validate_bank.py` also rejects
  source wording ("kutipan") and mixed units, and warns on true-looking wrong
  options (decision 0017).
- Multiple-choice questions now ask Gemma for `{"correct": "...", "wrong": [3 distractors]}`
  instead of 4 `options` plus `correctIndex` (decision 0013). The answer key is
  the `correct` field, so a 4th distractor is dropped safely; a distractor equal
  to the answer, an empty or non-string `correct`, or fewer than 3 distinct
  distractors is still rejected. Production temperature unchanged (0.9).
- Docs: HANDOFF records the 16 Oct real-model `gemma_cancel_test` run (4/4 passed) and two open findings (5-option quiz parse failures, 7-9 s image first token).
- M2c merged into feature/live-scan by PR #17 (4de8947) after the owner's manual retest on 16 Oct; open hardware gaps are listed in docs/HANDOFF.md.
- Firmware: `firmware/maixcam2/app.yaml` (MaixVision manifest) is tracked; the
  packaged zip in `firmware/maixcam2/dist/` is ignored as a build output.
- Docs: decision 0012 states the canonical three-bin policy and the mismatch
  gate; the module-grounded quiz plan requires page/section citations (planned).

### Fixed
- E1b (decision 0026):
  - STOP no longer covers the quiz's close/minimise buttons. STOP, the D-pad and the debug
    panel live in their own rail (right in landscape, bottom in portrait), and the STOPPED banner
    is a full-width strip on top. Tested at 800x632, 390x844 and 1024x768.
  - The "STOP" label no longer wraps.
  - While STOPPED the live scan no longer locks, identifies or opens a quiz (a reconnect
    re-quizzed the same bottle); an open quiz stays usable. `scan_paused` / `scan_resumed` are
    logged.
  - The fake MaixCAM2 logs every command, including STOP (with seq) and a rate-limited heartbeat
    line.
- The lamp bank object (`lampu_tl_cfl`) has `"label": "E_Waste"` again, so it is served on
  E_Waste boxes (decision 0025's side effect).
- Bank questions in a live scan follow the detector class, not Gemma's words. A Plastic box that
  Gemma called "Label" (kertas) got a paper question on 24 Oct; it now gets the plastic pool.
  `ScannedWaste.detectorLabel` carries the class. A bank object is used only if its `label` is
  that class. A same-bin class disagreement is logged as `class_mismatch` (no card). The Gemma
  question prompt names the detector class next to its category hint. The debug overlay shows
  Gemma's item and the detector class (decision 0025).
- The quiz type chip no longer says "Essay" on multiple-choice questions when
  essays are off.
- M2c cancel (16 Oct retest, scan 0): a close while the model is still loading
  no longer submits the photo (`submit_skipped` is logged instead). A call
  already running has its result discarded and keeps the Gemma slot busy until
  it really ends (capped at 8 s), so the next request never overlaps it.
- A user close is logged as `failure: cancelled` (not "AI belum siap…") and the
  live-scan overlay no longer shows ASK FAILED for it. Real failures unchanged.

### Added
- M2c traceability: every m2c-diagnostics JSONL record carries `appCommit`
  (`--dart-define=APP_COMMIT=$(git rev-parse --short HEAD)`; `unknown` if unset).
- M2c debug diagnostics: locally saved exact vision input and correlated JSONL
  traces for frame/box/crop geometry, identification JSON, resolved hazard,
  crop/identify/question timings and lock-to-question latency. Artifacts stay
  in app support and are gitignored; release builds do not write them.
- M2c: live robot locks send their same-frame bounding-box crop to Gemma
  identification before generating a quiz. The popup shows “Looking…” while
  identifying; hazardous items require “Lanjut kuis” or “Scan ulang”. A B3
  classification from either detector or Gemma is preserved. All ten
  MaixCAM2 classes have explicit Indonesian names and categories (the hand
  stays ignored). Invalid crops/unrecognized images stop without a
  detector-label quiz; dismissed results cannot reopen a session. Live scan
  now preloads the image encoder. Decision 0012.

### Fixed
- Three-bin routing explicitly sends nonhazardous Gemma `residu` to inorganic,
  independent of item keywords. Raw model category is retained separately from
  the destination; detector/model/item hazard evidence still forces B3. Residu
  quiz context describes the compartment without claiming recyclability.
- M2c: Gemma crops paired clean camera pixels, never the annotated preview.
  Prepared MaixCAM2 firmware encodes originals before drawing, sends clean
  images only on nonempty fresh inference frames, and reports frame IDs/hash.
  Preview and controls remain compatible with old firmware; clean identification
  requires the update and otherwise shows a firmware notice. Not yet deployed
  or hardware-validated. See decision 0012 and firmware/maixcam2/README.md.
- M2b part 3 (PR #16 robot-test follow-up): tapping "Soal berikutnya" or
  skip no longer lets a still-playing voice (an answer verdict, essay
  grading, or chat reply) keep talking over the next question — both now
  stop TTS first, the same way closing the quiz already did. Found by
  analysing the PR #16 robot recording. Decision 0010 updated.
- M2b part 2 (PR #15 review): `GemmaQuizService.cancel()` and the
  "user request cancels an active scan" path now release the cancelled
  caller *before* awaiting the native stop, not after — a cancel during
  prefill can otherwise take up to 6 s to land (decision 0003), holding the
  caller up by that much. `_stopGeneration()` is now capped at 2 s so a
  hung native stop can't hang this either; a new `_stopInFlight` keeps the
  slot from starting a new generation until the old stop settles or times
  out, without holding up the cancelled caller itself. Decision 0003
  updated.

### Added
- M2b part 3: questions 2-N of a quiz session are now prefetched in the
  background, one at a time through the single Gemma slot, as soon as
  question 1 shows — "Soal berikutnya" takes the next one instantly instead
  of generating on tap. A user chat message or essay grading still takes
  priority (decision 0003): it pauses the prefetch, which resumes after and
  retries indefinitely rather than ever falling back — closing a bug where
  chatting during a quiz could turn questions 2-4 into "SOAL CADANGAN (AI
  ON-DEVICE BELUM SIAP)" even though the model was fully loaded and simply
  busy with the chat. A near-duplicate of an earlier question in the same
  session is rejected and retried; an unparseable background reply is
  retried too (both bounded, same 2-attempt budget `generateQuestion`
  always had). Closing the quiz cancels any in-flight prefetch and clears
  the buffer. Debug builds log the wait per "Soal berikutnya" tap (0 when
  served from the buffer); the overlay adds `next N ms`. Decision 0011.
- M2b part 2: the quiz now speaks the same auto-reply at most once per
  object (two chat messages sent before answering, for example, used to
  both trigger the identical reply and speak it twice); the manual
  "Listen" button is unaffected. The debug overlay adds `tts N`
  (utterances started), so a silent recording still shows TTS activity.
  The overlay's `first token`/`question` times no longer show the
  *previous* quiz's numbers while a new one is asking, or after a fallback
  question / failed generation that never streamed a token — both reset to
  "-" the instant a new ask starts. `GemmaQuizService.cancel()` now awaits
  `stopGeneration()` and logs (not throws) on failure, instead of firing it
  without awaiting. The stabilizer, state machine and controller default to
  a monotonic clock instead of wall-clock `DateTime.now`, closing a gap
  where only the production wiring (not the defaults themselves) was
  protected from a system clock change. Debug builds log one line per
  question load (label, index/total, type, load time, first token,
  fallback) so a slow question like the 11.3 s one in an earlier robot
  recording shows up without needing the overlay on screen. Decision 0010;
  decision 0003 updated for the `cancel()` change.
- M2b part 1: the MaixCAM2 video stream no longer stops when a quiz opens
  (it used to send `stop_stream`/`start_stream` around every quiz, which
  showed as the camera badge dropping to 0.2-0.4 fps for about 3 s after
  each close while it reconnected). The live-scan state machine already
  refuses to lock or ask during ASKING/QUIZ, so nothing new can be asked;
  only presence tracking and the preview keep running. Gemma now preloads
  when the live-scan control screen opens (`GemmaQuizService.warmUp()`), so
  the first quiz usually skips the "Memuat model Gemma ke memori..." wait;
  a failed preload falls back to loading on the first quiz, as before. The
  debug overlay adds the ASKING-to-question time next to first token.
  Decision 0009.
- M2a: live scan for the robot path, behind `--dart-define=LIVE_SCAN=true`
  (off by default; without it nothing changes). The detection stabilizer
  and a state machine (SEARCHING, LOCKING, ASKING, QUIZ, COOLDOWN) start
  one quiz per object. Locks during ASKING and QUIZ are dropped. A failed,
  busy or cancelled ask goes back to searching without a retry loop. It
  keeps the 0.55 score filter, ignores `Human_Hand`, and uses a monotonic
  clock. Debug overlay with state, fps, identify calls and first-token
  time. Decision 0008. Robot frames still don't reach Gemma's identify
  (planned for M2c).
- M1: detection stabilizer (`lib/services/detection_stabilizer.dart`, decision
  0007). It gives one lock per object: the same object held for 1.0 s (track id,
  or same label with box overlap of at least 0.65). Absences up to 600 ms keep
  the timer (one missed frame at 2 fps). A locked object re-arms after 1.5 s
  missing; a new label must hold 1.0 s before it replaces the lock, so a
  one-frame label flicker doesn't lock twice. A frame gap over 1.5 s drops an
  unlocked candidate but keeps a lock. It takes configurable ignored labels.
  Pure logic with 36 unit tests. Not wired into the app yet (M2); the
  parameters are provisional until tuned on a device.
- M0: stage 2 proven on the real model (macOS, Debug build), on
  `feature/live-scan` through PR #2. Includes a real timing table.
  `stopGeneration` stops decoding 2–38 ms after a cancel over 72 trials;
  a cancel during prefill takes effect only when prefill ends (known
  limit); an earlier 15-minute stall was the Mac sleeping (test
  environment). See decision 0003. The BUSY and user-request slot rules
  hold. Full `flutter test` passes except the 2 known stale widget tests.
  The stage 2 commit is documented, not split (0004); M0 findings are in
  0005.
- Stage 2: single Gemma slot, streaming and cancellation (`5289c8b`).
  Tested with a mock only at the time. Real proof is milestone M0 (above).
- Stage 1: `FrameSource` interface with `PhoneFrameSource` and
  `MaixCamSource` (`46eb5cc`). Analyze is clean and the macOS build works.
  Not run on a phone or a real robot yet.
- Stage 0: snapshot baseline before the live-scan work (`9fc7239`). Removes
  old planning docs, the UDP discovery and Wi-Fi provisioning providers and
  the hotspot wrapper (confirmed intended).
- Repo setup (M7): `.gitignore` for keys, signing files and the model;
  Firebase config templates; README; this changelog; pull request template;
  pipeline map; decision records; secret check with a pre-push hook.

### Changed
- `GemmaQuizService` exposes a read-only `lastFirstTokenMs` (for the M2a debug
  overlay); no behaviour change.
- `android/app/google-services.json` is no longer tracked. Use the template
  and the README "Firebase setup" section.

### Removed
- Temporary debug double-decoding block in `websocket_service` (`eb08ab3`).

### Fixed
- Live scan's "don't re-ask the same object" wait could be lost mid-quiz:
  the debug overlay reading the wait on every rebuild silently expired it
  once a quiz ran longer than 30 s (the camera pauses during a quiz, so the
  label's last-seen time never refreshed). Reading the wait is now a pure
  read; a wait only ever expires between quizzes, never while one is open,
  however long it runs.
- Live scan no longer re-asks the same object: a label that had a quiz waits
  until it has been out of the scene for 30 s (was 30 s from the quiz
  close). Any box of 0.50 or more (not a hand, not over 0.6 of the frame)
  now counts as "something in the scene", so a held item whose score dips
  under 0.70 no longer looks like an empty scene. A label that reached 0.70
  keeps its lock going down to 0.55, so items hovering at 0.55-0.69 lock in
  about a second. The debug overlay shows the waiting labels ("wait Plastic
  12s"). Decision 0008.
- Live scan no longer opens quiz after quiz: after a quiz closes, nothing is
  asked for 15 s and until the scene has had no lockable detection for 2 s,
  and the same label isn't asked again within 30 s. Any open quiz (also a
  minimized one, or one the live scan didn't start) shows QUIZ and blocks
  asks. Asks need a score of at least 0.70 (was 0.55), and boxes covering
  more than 0.6 of the frame are ignored. The debug overlay shows busy asks
  separately from identify calls. Decision 0008.
fix/detection-overlay
- Robot camera boxes: the app's detection overlay read the MaixCAM2 box
  centre as its top-left corner, so its box sat half a box down and right
  of the object. It now reads the centre. The MaixCAM2 already draws its
  box, mask and label into the video, so the app's overlay is no longer
  drawn over robot frames by default; it shows only in debug builds with
  `--dart-define=LIVE_SCAN=true`, next to the live-scan debug overlay.
- macOS builds with Xcode 27: the deployment target is 12.0 (was 10.15) for
  Runner, Flutter Assemble and every pod (Podfile `post_install`). Xcode 27
  rejects targets below 12.0.
- The robot connection uses the MaixCAM2 port 8765 by default (was 8080,
  where nothing listens). Saved settings with the old 8080 move to 8765; any
  other saved port is kept.
feature/live-scan
- A quiz left open on the robot screen no longer blocks detections the next
  time: `ControlScreen` dispose now dismisses the quiz popup (`008efae`).
- The macOS camera view swaps to a black box again when the quiz pauses it
  (`83c3bb8`).
- The 3D robot viewer loads in macOS release builds: `Release.entitlements`
  now has `com.apple.security.network.server`, needed for the viewer's local
  server on 127.0.0.1 (`d48d9ab`, decision 0006).
