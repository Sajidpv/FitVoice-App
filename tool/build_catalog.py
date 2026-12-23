#!/usr/bin/env python3
"""Builds the bundled catalog from the tables below.

Writes assets/seed/catalog_seed.json and lib/core/catalog/exercise_traits.dart
together, so an exercise can never ship without its safety traits.
Raise VERSION whenever the content changes. Run from the project root."""
import json
import pathlib

VERSION = 5
DATE = "2026-12-23T00:00:00Z"

# Traits: J jumping or hard landing, L hard on the heart, H long still hold,
# K deep or loaded knee bend, B bent-over or loaded spine, F on the floor.
# id, name, kind, traits, level, equipment, muscles, instructions
EXERCISES = [
    ("ex-pushup-0001", "Push-up", "push", "F", 2, "bodyweight", "chest triceps core", "Hands under shoulders, body in a straight line. Lower until your chest nearly touches the floor, then press back up."),
    ("ex-squat-0001", "Bodyweight Squat", "legs", "K", 1, "bodyweight", "quads glutes", "Feet shoulder-width apart. Sit back and down until thighs are parallel to the floor, chest up, then drive through your heels."),
    ("ex-plank-0001", None, "core", "HF", 1, None, None, None),
    ("ex-row-0001", None, "pull", "B", 2, None, None, None),
    ("ex-press-0001", None, "push", "", 2, None, None, None),
    ("ex-goblet-0001", None, "legs", "K", 2, None, None, None),
    ("ex-rdl-0001", None, "hinge", "B", 2, None, None, None),
    ("ex-lunge-0001", None, "legs", "K", 2, None, None, None),
    ("ex-climber-0001", None, "cardio", "JLF", 2, None, None, None),
    ("ex-jacks-0001", None, "cardio", "JL", 2, None, None, None),
    # Easy on the joints, heart rate up
    ("ex-march-0001", "March in Place", "cardio", "", 1, "bodyweight", "legs core", "Stand tall and march, lifting each knee to a comfortable height. Swing your arms. Go faster to work harder."),
    ("ex-steptouch-0001", "Step Touch", "cardio", "", 1, "bodyweight", "legs", "Step to the right, bring your left foot in to touch, then step left. Keep it smooth and add your arms when you are ready."),
    ("ex-stepjack-0001", "Step Jack", "cardio", "", 1, "bodyweight", "legs shoulders", "A jumping jack without the jump. Step one foot out as both arms rise, step back in, then change sides."),
    ("ex-boxing-0001", "Shadow Boxing", "cardio", "", 1, "bodyweight", "shoulders core", "Stand with one foot forward, fists by your chin. Punch straight ahead with alternate hands, turning your hips a little each time."),
    ("ex-kneedrive-0001", "Standing Knee Drive", "cardio", "", 1, "bodyweight", "core legs", "Reach both arms overhead, then pull them down as you lift one knee to meet them. Change legs each time."),
    ("ex-sideskater-0001", "Low Side Skater", "cardio", "", 2, "bodyweight", "glutes legs", "Take a wide step to the side and sweep the other foot behind you, keeping it light on the floor. Step back the other way."),
    ("ex-highknees-0001", "High Knees", "cardio", "JL", 2, "bodyweight", "legs core", "Run on the spot, bringing your knees up towards hip height. Land softly on the balls of your feet."),
    ("ex-squatjump-0001", "Squat Jump", "cardio", "JLK", 3, "bodyweight", "quads glutes", "Squat down, then jump straight up. Land softly with bent knees and go again."),
    ("ex-burpee-0001", "Burpee", "cardio", "JLF", 3, "bodyweight", "legs chest core", "Squat, put your hands down, step or jump back to a plank, come back in and jump up."),
    ("ex-buttkicks-0001", "Butt Kicks", "cardio", "JL", 2, "bodyweight", "hamstrings legs", "Jog on the spot and bring each heel towards your bottom. Keep your knees pointing down and land softly."),
    ("ex-seatedmarch-0001", "Seated March", "cardio", "", 1, "bodyweight", "legs core", "Sit tall at the front of a firm chair. Lift one knee, lower it, then the other. Swing your arms. Go faster to work harder."),
    # Legs
    ("ex-sitstand-0001", "Sit to Stand", "legs", "", 1, "bodyweight", "quads glutes", "Sit at the front of a firm chair, feet under your knees. Stand up without using your hands if you can, then sit down slowly."),
    # Order matters: personal plans take the first suitable exercise.
    ("ex-sumosquat-0001", "Wide Squat", "legs", "K", 1, "bodyweight", "glutes quads", "Feet wide and turned out. Lower straight down with your knees over your toes, then squeeze your glutes to stand."),
    ("ex-calfraise-0001", "Calf Raise", "legs", "", 1, "bodyweight", "calves", "Hold a wall or chair. Rise onto your toes, pause, and lower slowly."),
    ("ex-legraise-0001", "Straight Leg Raise", "legs", "F", 1, "bodyweight", "quads", "Lie on your back with one knee bent. Tighten the thigh of the straight leg, lift it to the height of the other knee, and lower slowly. Change legs halfway."),
    ("ex-sidelunge-0001", "Side Lunge", "legs", "K", 2, "bodyweight", "quads glutes", "Step wide to one side, bend that knee and keep the other leg straight. Push back to the middle and change sides."),
    ("ex-wallsit-0001", "Wall Sit", "legs", "HK", 2, "bodyweight", "quads", "Slide your back down a wall until your knees are bent, and stay there. Keep breathing."),
    ("ex-dbsumo-0001", "Dumbbell Wide Squat", "legs", "K", 2, "dumbbell", "glutes quads", "Hold one dumbbell with both hands between your legs. Feet wide, lower straight down, then stand tall."),
    ("ex-splitsquat-0001", "Split Squat", "legs", "K", 2, "bodyweight", "quads glutes", "Take a long step and stay there. Lower your back knee towards the floor, then push through your front heel to rise. Change legs halfway."),
    # Hips and glutes
    ("ex-bridge-0001", "Glute Bridge", "hinge", "F", 1, "bodyweight", "glutes hamstrings", "Lie on your back, knees bent, feet flat. Push through your heels to lift your hips, squeeze, and lower. Breathe out as you lift."),
    ("ex-onelegbridge-0001", "Single-Leg Bridge", "hinge", "F", 2, "bodyweight", "glutes hamstrings", "Set up for a glute bridge and straighten one leg. Lift your hips with the other. Change legs halfway."),
    ("ex-sideleg-0001", "Side Leg Lift", "hinge", "F", 1, "bodyweight", "glutes", "Lie on your side with legs straight. Lift the top leg a little way, pause, and lower slowly. Change sides halfway."),
    ("ex-clam-0001", "Clamshell", "hinge", "F", 1, "bodyweight", "glutes", "Lie on your side with knees bent and feet together. Open the top knee without rolling your hips back. Change sides halfway."),
    ("ex-kickback-0001", "Standing Kickback", "hinge", "", 1, "bodyweight", "glutes hamstrings", "Hold a wall or chair. Keep your body still and press one straight leg behind you. Change legs halfway."),
    ("ex-dbbridge-0001", "Dumbbell Glute Bridge", "hinge", "F", 2, "dumbbell", "glutes hamstrings", "Do a glute bridge with a dumbbell resting on your hips. Hold it in place with both hands."),
    ("ex-donkeykick-0001", "Donkey Kick", "hinge", "F", 1, "bodyweight", "glutes", "On hands and knees, keep one knee bent and press that foot towards the ceiling. Lower without touching down. Change legs halfway."),
    # Push
    ("ex-wallpush-0001", "Wall Push-up", "push", "", 1, "bodyweight", "chest triceps", "Stand at arm's length from a wall with your hands on it. Bend your elbows to bring your chest in, then push away."),
    ("ex-inclinepush-0001", "Raised Push-up", "push", "", 1, "bodyweight", "chest triceps core", "Hands on a sturdy table or worktop, body straight. Lower your chest to the edge and press back."),
    ("ex-kneepush-0001", "Knee Push-up", "push", "F", 1, "bodyweight", "chest triceps", "A push-up with your knees down. Keep a straight line from knees to shoulders. Put a towel under your knees."),
    ("ex-dip-0001", "Chair Dip", "push", "", 2, "bodyweight", "triceps shoulders", "Hands on the front edge of a chair that cannot slide. Bend your elbows to lower a little way, then press up."),
    ("ex-floorpress-0001", "Dumbbell Floor Press", "push", "F", 1, "dumbbell", "chest triceps", "Lie on your back with a dumbbell in each hand. Press them up over your chest, then lower until your elbows touch the floor."),
    ("ex-lateral-0001", "Dumbbell Side Raise", "push", "", 2, "dumbbell", "shoulders", "Use light dumbbells. Lift your arms out to shoulder height with soft elbows, and lower slowly."),
    ("ex-pikepush-0001", "Pike Push-up", "push", "F", 3, "bodyweight", "shoulders triceps", "Start in a push-up position and walk your feet in until your hips are high. Bend your elbows to bring your head towards the floor, then press up."),
    ("ex-tricepsext-0001", "Overhead Triceps Extension", "push", "", 2, "dumbbell", "triceps", "Hold one dumbbell overhead with both hands. Bend your elbows to lower it behind your head, then straighten your arms."),
    # Pull
    ("ex-squeeze-0001", "Shoulder Blade Squeeze", "pull", "", 1, "bodyweight", "back shoulders", "Stand tall with elbows bent by your sides. Pull your elbows back and squeeze your shoulder blades together, then release."),
    ("ex-wallangel-0001", "Wall Angel", "pull", "", 1, "bodyweight", "back shoulders", "Stand with your back against a wall, arms bent like a goalpost. Slide your arms up and down, staying close to the wall."),
    ("ex-snowangel-0001", "Reverse Snow Angel", "pull", "FB", 2, "bodyweight", "back shoulders", "Lie face down. Lift your arms just off the floor and sweep them from your sides to overhead and back."),
    ("ex-supportedrow-0001", "Supported Dumbbell Row", "pull", "", 1, "dumbbell", "back biceps", "Put one hand on a chair to support your back. Pull the dumbbell to your hip and lower slowly. Change sides halfway."),
    ("ex-curl-0001", "Dumbbell Curl", "pull", "", 1, "dumbbell", "biceps", "Stand tall with elbows by your sides. Curl the dumbbells up and lower them slowly."),
    ("ex-superman-0001", "Superman", "pull", "FB", 2, "bodyweight", "back glutes", "Lie face down with your arms forward. Lift your arms, chest and legs a little way off the floor, pause, and lower."),
    # Core
    ("ex-birddog-0001", "Bird Dog", "core", "F", 1, "bodyweight", "core back", "On hands and knees, reach one arm forward and the opposite leg back. Keep your hips level. Change sides each time."),
    ("ex-deadbug-0001", "Dead Bug", "core", "F", 1, "bodyweight", "core", "Lie on your back, arms up, knees over hips. Lower one arm and the opposite leg while your lower back stays down. Change sides."),
    ("ex-sidecrunch-0001", "Standing Side Crunch", "core", "", 1, "bodyweight", "core", "Hands by your head. Lift one knee out to the side and bring your elbow down to meet it. Change sides each time."),
    ("ex-sideplank-0001", "Side Plank", "core", "HF", 2, "bodyweight", "core", "Rest on one forearm with your body in a straight line. Lift your hips and keep breathing. Change sides halfway."),
    ("ex-bicycle-0001", "Bicycle Crunch", "core", "FB", 2, "bodyweight", "core", "Lie on your back, hands by your head. Bring one elbow towards the opposite knee as the other leg straightens. Go slowly."),
    ("ex-crunch-0001", "Crunch", "core", "FB", 1, "bodyweight", "core", "Lie on your back with your knees bent, hands by your head. Curl your shoulders off the floor, pause, and lower slowly."),
    ("ex-shouldertap-0001", "Plank Shoulder Tap", "core", "F", 2, "bodyweight", "core shoulders", "Hold the top of a push-up. Lift one hand to tap the opposite shoulder, put it back, then change hands. Keep your hips still."),
    ("ex-hollowhold-0001", "Hollow Hold", "core", "HFB", 3, "bodyweight", "core", "Lie on your back and press your lower back down. Lift your shoulders and straight legs a little, arms by your ears. Hold and keep breathing."),
    ("ex-kneeplank-0001", "Knee Plank", "core", "HF", 1, "bodyweight", "core", "Rest on your forearms and knees with a straight line from your head to your knees. Hold and keep breathing."),
    ("ex-toetap-0001", "Toe Taps", "core", "F", 1, "bodyweight", "core", "Lie on your back with your knees over your hips. Lower one foot to tap the floor, bring it back, then the other. Keep your lower back down."),
    # Pelvic floor. Never put into a plan unless asked for.
    ("ex-kegelhold-0001", "Kegel Hold", "pelvic", "F", 1, "bodyweight", "pelvic_floor", "Empty your bladder first, then lie on your back with your knees bent. Squeeze the muscles you would use to stop passing gas, and lift them inwards. Hold for 3 seconds while you breathe. Let go completely for 3 seconds, and repeat."),
    ("ex-kegelquick-0001", "Quick Kegels", "pelvic", "", 1, "bodyweight", "pelvic_floor", "Sit tall on a firm chair. Squeeze and lift your pelvic floor for one second, then let go completely for one second. Keep breathing and keep your stomach, thighs and bottom loose."),
    ("ex-pelvictilt-0001", "Pelvic Tilt", "pelvic", "F", 1, "bodyweight", "core pelvic_floor", "Lie on your back with your knees bent. Breathe out and gently press your lower back into the floor. Breathe in and let go."),
    ("ex-bellybreath-0001", "Belly Breathing", "pelvic", "F", 1, "bodyweight", "core pelvic_floor", "Lie on your back with your hands on your belly. Breathe in through your nose and let your belly rise and your pelvic floor loosen. Breathe out slowly through your mouth."),
    ("ex-heelslide-0001", "Heel Slides", "pelvic", "F", 1, "bodyweight", "core pelvic_floor", "Lie on your back with your knees bent. Breathe out, gently draw your lower belly in, and slide one heel away until the leg is straight. Breathe in as you slide it back. Change legs."),
    # Balance
    ("ex-oneleg-0001", "One-Leg Balance", "balance", "", 1, "bodyweight", "legs core", "Stand beside a wall or chair you can hold. Lift one foot and stay steady. Change legs halfway."),
    ("ex-heeltoe-0001", "Heel-to-Toe Walk", "balance", "", 1, "bodyweight", "legs core", "Walk slowly in a line beside a wall, placing your heel just in front of your toes each step."),
    # Warm-up and cool-down
    ("ex-armcircle-0001", "Arm Circles", "warmUp", "", 1, "bodyweight", "shoulders", "Stand tall and make slow circles with straight arms. Change direction halfway."),
    ("ex-hipcircle-0001", "Hip Circles", "warmUp", "", 1, "bodyweight", "hips", "Hands on hips, feet apart. Make slow circles with your hips. Change direction halfway."),
    ("ex-easymarch-0001", "Easy March", "warmUp", "", 1, "bodyweight", "legs", "March slowly on the spot, just enough to feel warmer. Breathe normally."),
    ("ex-sidebend-0001", "Side Stretch", "coolDown", "", 1, "bodyweight", "core back", "Reach one arm overhead and lean gently to the other side. Breathe, then change."),
    ("ex-calfstretch-0001", "Calf Stretch", "coolDown", "", 1, "bodyweight", "calves", "Hands on a wall, one foot back with the heel down. Lean in until you feel the calf. Change legs halfway."),
    ("ex-chestopen-0001", "Chest Opener", "coolDown", "", 1, "bodyweight", "chest", "Clasp your hands behind you, or hold a doorway, and gently open your chest. Breathe slowly."),
    ("ex-slowbreath-0001", "Slow March and Breathe", "coolDown", "", 1, "bodyweight", "legs", "March gently and let your breathing settle. In through your nose, out slowly through your mouth."),
    ("ex-hamstretch-0001", "Hamstring Stretch", "coolDown", "", 1, "bodyweight", "hamstrings", "Put one heel in front of you with that leg straight. Push your hips back and lean forward with a long back until you feel the back of your thigh. Change legs halfway."),
    ("ex-quadstretch-0001", "Standing Thigh Stretch", "coolDown", "", 1, "bodyweight", "quads", "Hold a wall. Bend one knee, take hold of that ankle and bring it towards your bottom, knees close together. Change legs halfway."),
    ("ex-hipflexor-0001", "Hip Flexor Stretch", "coolDown", "F", 1, "bodyweight", "hips quads", "Kneel on one knee with the other foot in front. Tuck your hips under and move gently forward until you feel the front of your hip. Change sides halfway."),
    ("ex-kneechest-0001", "Knee to Chest", "coolDown", "F", 1, "bodyweight", "back hips", "Lie on your back with your legs long. Bring one knee towards your chest with your hands and breathe. Change legs halfway."),
    ("ex-childpose-0001", "Child's Pose", "coolDown", "F", 1, "bodyweight", "back hips", "Kneel, sit back towards your heels and reach your arms forward along the floor. Rest your forehead down and breathe slowly."),
    ("ex-necktilt-0001", "Neck Stretch", "coolDown", "", 1, "bodyweight", "neck shoulders", "Stand or sit tall. Let one ear sink towards that shoulder until you feel the other side of your neck. Keep both shoulders down, breathe, then change."),
    ("ex-legswall-0001", "Legs Up the Wall", "coolDown", "F", 1, "bodyweight", "hamstrings back", "Lie on your back close to a wall and rest your straight legs up against it. Let your arms lie loose and breathe slowly."),
    ("ex-catcow-0001", "Cat-Cow", "coolDown", "F", 1, "bodyweight", "back core", "On hands and knees, breathe out and round your back up. Breathe in, let your belly drop and look forward. Move slowly between the two."),
    ("ex-cobra-0001", "Cobra Stretch", "coolDown", "FB", 1, "bodyweight", "core back", "Lie face down with your hands under your shoulders. Press up gently to lift your chest, hips staying on the floor. Breathe, then lower."),
    # With equipment
    ("ex-dblunge-0001", "Dumbbell Lunge", "legs", "K", 2, "dumbbell", "quads glutes", "Hold a dumbbell in each hand by your sides. Step forward, lower your back knee towards the floor, and push back. Change legs each time."),
    ("ex-barbellsquat-0001", "Barbell Squat", "legs", "KB", 2, "barbell", "quads glutes core", "Set the safety bars just below your lowest point. Rest the bar on your upper back, not your neck. Sit back and down with your chest up, then drive through your whole foot to stand."),
    ("ex-deadlift-0001", "Barbell Deadlift", "hinge", "B", 2, "barbell", "hamstrings glutes back", "Stand with the bar over the middle of your feet. Push your hips back, grip the bar and make your back flat. Push the floor away and stand tall, keeping the bar close to your legs. Lower it the same way."),
    ("ex-benchpress-0001", "Barbell Bench Press", "push", "", 2, "barbell", "chest triceps shoulders", "Lie on the bench with your eyes under the bar and your feet flat. Lower the bar to the middle of your chest, then press it up over your shoulders. Use safety bars or ask somebody to stand by."),
    ("ex-barbellrow-0001", "Barbell Row", "pull", "B", 2, "barbell", "back biceps", "Push your hips back and lean forward with a flat back. Pull the bar to your belly button, squeeze your shoulder blades, and lower slowly."),
    ("ex-barbellpress-0001", "Barbell Overhead Press", "push", "", 2, "barbell", "shoulders triceps", "Hold the bar at your shoulders with your elbows under it. Tighten your stomach and press the bar overhead, moving your head out of the way. Lower with control."),
    ("ex-kbgoblet-0001", "Kettlebell Goblet Squat", "legs", "K", 2, "kettlebell", "quads glutes core", "Hold the kettlebell by its handle at your chest. Sit down between your knees with your chest up, then stand."),
    ("ex-kbdeadlift-0001", "Kettlebell Deadlift", "hinge", "B", 2, "kettlebell", "hamstrings glutes back", "Stand over the kettlebell. Push your hips back with a flat back, take the handle with both hands, and stand tall. Put it down the same way."),
    ("ex-kbswing-0001", "Kettlebell Swing", "hinge", "BL", 3, "kettlebell", "glutes hamstrings core", "Swing the kettlebell back between your legs with a flat back, then snap your hips forward so that it floats to chest height. Your arms only guide it."),
    ("ex-bandrow-0001", "Band Row", "pull", "", 1, "band", "back biceps", "Fix the band at chest height, for example in a closed door with a door anchor. Step back until it is tight. Pull your elbows back past your ribs, then let go slowly."),
    ("ex-bandpress-0001", "Band Chest Press", "push", "", 1, "band", "chest triceps", "Put the band around your back and hold an end in each hand, or fix it behind you. Press both hands forward, then let them come back slowly."),
    ("ex-bandapart-0001", "Band Pull-Apart", "pull", "", 1, "band", "shoulders back", "Hold the band in front of you at shoulder height. Pull your hands apart until the band touches your chest, and come back slowly."),
    ("ex-bandwalk-0001", "Band Side Walk", "hinge", "", 1, "band", "glutes hips", "Put a loop band above your knees. Bend your knees a little and take small steps to one side, keeping the band tight. Go back the other way."),
    ("ex-pullup-0001", "Pull-up", "pull", "", 3, "pullup_bar", "back biceps", "Hang from the bar with your hands a little wider than your shoulders. Pull your chest towards the bar without swinging, then lower all the way."),
    ("ex-hangknee-0001", "Hanging Knee Raise", "core", "", 2, "pullup_bar", "core hips", "Hang from the bar. Lift your knees towards your chest without swinging, and lower them slowly."),
    ("ex-latpulldown-0001", "Lat Pulldown", "pull", "", 1, "cable", "back biceps", "Sit with your thighs under the pads and hold the bar a little wider than your shoulders. Pull it to the top of your chest, then let it rise slowly."),
    ("ex-cablerow-0001", "Seated Cable Row", "pull", "", 1, "cable", "back biceps", "Sit tall with your knees a little bent. Pull the handle to your belly button and squeeze your shoulder blades. Let it go forward slowly without rounding your back."),
    ("ex-facepull-0001", "Cable Face Pull", "pull", "", 2, "cable", "shoulders back", "Set the cable at face height with a rope. Pull the rope towards your forehead with your elbows high and wide, then let it go back slowly."),
    ("ex-pushdown-0001", "Cable Triceps Pushdown", "push", "", 1, "cable", "triceps", "Set the cable high. Keep your elbows by your ribs and push the bar down until your arms are straight. Let it rise slowly."),
    ("ex-chestpress-0001", "Machine Chest Press", "push", "", 1, "press_machine", "chest triceps", "Set the seat so that the handles are at the middle of your chest. Press until your arms are almost straight, then come back slowly."),
    ("ex-shoulderpress-0001", "Machine Shoulder Press", "push", "", 1, "press_machine", "shoulders triceps", "Set the seat so that the handles are at your shoulders. Press up without lifting your back off the pad, then lower slowly."),
    ("ex-legpress-0001", "Leg Press", "legs", "K", 1, "leg_machine", "quads glutes", "Put your feet in the middle of the plate, as wide as your hips. Bend your knees as far as your lower back stays on the pad, then press without locking your knees."),
    ("ex-legext-0001", "Leg Extension", "legs", "K", 1, "leg_machine", "quads", "Line your knees up with the turning point of the machine. Straighten your legs, pause, and lower slowly."),
    ("ex-legcurl-0001", "Seated Leg Curl", "hinge", "", 1, "leg_machine", "hamstrings", "Line your knees up with the turning point of the machine. Pull your heels down and back, pause, and let them rise slowly."),
    ("ex-treadmill-0001", "Treadmill Walk", "cardio", "", 1, "treadmill", "legs", "Clip on the safety key. Walk at a pace where you can still talk. Raise the slope before you raise the speed, and do not hold on to the rail."),
    ("ex-bike-0001", "Exercise Bike", "cardio", "", 1, "bike", "legs", "Set the seat so that your knee is only a little bent at the lowest point. Pedal at a pace where you can still talk."),
    ("ex-rower-0001", "Rowing Machine", "cardio", "", 2, "rower", "back legs", "Push with your legs first, then lean back a little, then pull the handle to your ribs. Go back in the opposite order: arms, body, legs."),
]

WARM = ["easymarch", "armcircle", "hipcircle"]
COOL = ["slowbreath", "calfstretch", "sidebend"]


def timed(work, rest, sets):
    return lambda name: (name, "time", sets, None, work, rest)


def reps(count, rest, sets):
    return lambda name: (name, "reps", sets, count, None, rest)


T1, T2 = timed(30, 30, 2), timed(40, 20, 3)
HOLD = timed(30, 30, 3)
R1, R2 = reps(10, 60, 2), reps(12, 60, 3)
S2 = reps(8, 90, 3)
M1 = reps(12, 60, 2)
# Five minutes to get warm on a machine.
WALK = timed(300, 30, 1)("treadmill")
RIDE = timed(300, 30, 1)("bike")
ROW = timed(300, 30, 1)("rower")


def day(style, *names):
    return [style(n) if isinstance(n, str) else n for n in names]


# id, name, goal, level, days a week, description, workout days
PLANS = [
    ("liver", "Fatty Liver: Gentle Start", "fatty_liver", "beginner", 5,
     "Short, steady workouts that keep you moving without jumping. European liver guidelines (2024) advise more than 150 minutes of moderate activity a week, so add walks on the days in between.",
     [day(T1, "march", "sitstand", "wallpush", "stepjack", "bridge", "squeeze", "boxing"),
      day(T1, "steptouch", "kickback", "inclinepush", "kneedrive", "calfraise", "wallangel", "march")]),
    ("liver-next", "Fatty Liver: Next Step", "fatty_liver", "intermediate", 5,
     "For when the gentle start feels easy. More time moving and a little more strength, still without jumping.",
     [day(T2, "stepjack", "squat", "inclinepush", "sideskater", "bridge", "deadbug"),
      day(T2, "boxing", "sumosquat", "kneepush", "kneedrive", "onelegbridge", "birddog")]),
    ("diabetes", "Type 2 Diabetes: Move and Strengthen", "diabetes", "beginner", 5,
     "Mixes steady movement with strength for every major muscle group. Doing both lowers blood sugar more than either alone.",
     [day(T1, "march", "sitstand", "wallpush", "steptouch", "kickback", "squeeze", "boxing"),
      day(T1, "stepjack", "calfraise", "inclinepush", "kneedrive", "bridge", "wallangel", "march")]),
    ("bp", "High Blood Pressure: Steady", "blood_pressure", "beginner", 5,
     "Moderate, rhythmic movement and light strength. No long holds, no sprints, no jumping. Breathe out on the effort and never hold your breath.",
     [day(T1, "march", "sitstand", "wallpush", "steptouch", "kickback", "squeeze", "boxing"),
      day(T1, "steptouch", "calfraise", "inclinepush", "march", "bridge", "wallangel", "stepjack")]),
    ("cholesterol", "High Cholesterol: Heart Health", "cholesterol", "beginner", 5,
     "Longer stretches of steady movement with some strength work, to help you reach 150 active minutes a week.",
     [day(T2, "march", "sitstand", "stepjack", "wallpush", "boxing"),
      day(T2, "steptouch", "bridge", "kneedrive", "squeeze", "march")]),
    ("pcos", "PCOS: Strong and Steady", "pcos", "beginner", 4,
     "Alternates strength and steady movement. Regular activity helps with PCOS whether or not your weight changes, so pick a pace you can keep.",
     [day(T2, "stepjack", "sumosquat", "inclinepush", "bridge", "birddog"),
      day(T2, "boxing", "squat", "kneepush", "sideleg", "kneedrive")]),
    ("knee", "Knee-Friendly Strength", "knee", "beginner", 3,
     "Builds the muscles that support your knees without deep bends or jumping. Mild discomfort that settles is normal; stop if pain is sharp or keeps getting worse.",
     [day(R1, "legraise", "bridge", "sitstand", "clam", "calfraise"),
      day(R1, "sideleg", "legraise", "kickback", "calfraise", "wallpush")]),
    ("back", "Back-Friendly Core", "back", "beginner", 3,
     "Gentle core and hip work that keeps your spine supported. No sit-ups, bending with weight, or jumping.",
     [day(T1, "birddog", "bridge", "deadbug", "march", "sideleg"),
      day(T1, "deadbug", "clam", "birddog", "wallpush", "steptouch")]),
    ("seniors", "Steady After 60", "seniors", "beginner", 3,
     "Leg strength and balance, always beside something you can hold.",
     [day(T1, "sitstand", "oneleg", "wallpush", "march", "calfraise"),
      day(T1, "kickback", "heeltoe", "squeeze", "steptouch", "sitstand")]),
    ("fatloss-easy", "Weight Loss: No Jumping", "weight_loss", "beginner", 4,
     "Keeps you moving with moves that are kind to your knees and quiet for the neighbours.",
     [day(T1, "stepjack", "sitstand", "boxing", "wallpush", "kneedrive", "bridge", "march"),
      day(T1, "steptouch", "kickback", "stepjack", "inclinepush", "boxing", "calfraise", "sidecrunch")]),
    ("fatloss-hard", "Weight Loss: Turn It Up", "weight_loss", "intermediate", 4,
     "Faster intervals with squats, push-ups and jumps.",
     [day(T2, "jacks", "squat", "pushup", "highknees", "onelegbridge", "climber"),
      day(T2, "highknees", "lunge", "sideskater", "kneepush", "jacks", "plank")]),
    ("women-start", "Women: Strong Start", "women", "beginner", 3,
     "Glutes, legs, back and core, with no equipment. A good first strength plan.",
     [day(R1, "sumosquat", "bridge", "kneepush", "sideleg", "deadbug"),
      day(R1, "sitstand", "clam", "inclinepush", "kickback", "birddog")]),
    ("women-build", "Women: Lower Body and Back", "women", "intermediate", 3,
     "Dumbbells for legs, glutes and back. Choose a weight that makes the last two reps hard.",
     [day(R2, "dbsumo", "dbbridge", "supportedrow", "onelegbridge"),
      day(R2, "goblet", "rdl", "floorpress", "sideleg")]),
    ("men-start", "Men: Strong Start", "men", "beginner", 3,
     "Chest, back, legs and core, with no equipment. A good first strength plan.",
     [day(R1, "inclinepush", "squat", "wallangel", "bridge", "deadbug"),
      day(R1, "kneepush", "sitstand", "squeeze", "calfraise", "birddog")]),
    ("men-build", "Men: Chest, Back and Arms", "men", "intermediate", 3,
     "Dumbbells for the upper body, with leg work so nothing is left behind.",
     [day(R2, "floorpress", "row", "press", "curl"),
      day(R2, "pushup", "goblet", "supportedrow", "lateral")]),
    ("pelvic", "Pelvic Floor: Basics", "pelvic_floor", "beginner", 7,
     "Kegels done properly: squeeze, lift, and let go just as fully. For men and women.",
     [[timed(60, 20, 1)("bellybreath"), timed(60, 30, 2)("kegelhold"), timed(20, 30, 2)("kegelquick"), timed(40, 20, 1)("pelvictilt"), timed(60, 0, 1)("bellybreath")]]),
    ("stretch", "Full Body Stretch", "flexibility", "beginner", 5,
     "Ten quiet minutes for hips, back, legs and chest. Good in the morning or after sitting all day.",
     [[timed(40, 5, 1)(n) for n in ("catcow", "childpose", "cobra", "hipflexor", "hamstretch", "quadstretch", "calfstretch", "chestopen", "kneechest", "sidebend")]]),
    ("posture", "Desk and Posture", "posture", "beginner", 5,
     "Wakes up the back and hips after long hours of sitting. Short enough for a break.",
     [[timed(40, 10, 1)(n) for n in ("catcow", "squeeze", "wallangel", "hipflexor", "chestopen", "birddog", "bridge", "hamstretch")]]),
    ("postnatal", "After Birth: First Weeks", "postnatal", "beginner", 7,
     "Ten gentle minutes: breathing, pelvic floor and easy movement. No sit-ups, planks or jumping.",
     [[timed(60, 10, 1)("bellybreath"), timed(60, 30, 2)("kegelhold"), timed(20, 20, 1)("kegelquick"), timed(40, 20, 2)("pelvictilt"), timed(40, 10, 1)("necktilt"), timed(40, 10, 1)("chestopen"), timed(60, 10, 1)("seatedmarch"), timed(60, 0, 1)("bellybreath")]]),
    ("mompouch", "Mom Pouch: Core Rebuild", "postnatal", "beginner", 5,
     "For after your 6 to 8 week check. Rebuilds the deep stomach muscles that pregnancy stretches, step by step.",
     [[timed(60, 10, 1)("bellybreath"), timed(40, 20, 2)("heelslide"), timed(40, 20, 2)("pelvictilt"), timed(40, 20, 2)("bridge"), timed(40, 20, 2)("clam"), timed(60, 20, 1)("kegelhold"), timed(40, 0, 1)("childpose")],
      [timed(60, 10, 1)("bellybreath"), timed(40, 20, 2)("heelslide"), timed(30, 30, 2)("toetap"), timed(40, 20, 2)("birddog"), timed(40, 20, 2)("sideleg"), timed(40, 20, 2)("wallpush"), timed(40, 0, 1)("catcow")]]),
    ("period", "Period Comfort", "women", "beginner", 5,
     "Slow, warm movement for days with cramps.",
     [[timed(60, 5, 1)("easymarch"), timed(40, 5, 2)("hipcircle"), timed(60, 5, 1)("catcow"), timed(60, 5, 1)("childpose"), timed(60, 5, 1)("kneechest"), timed(60, 5, 1)("pelvictilt"), timed(60, 5, 1)("hipflexor"), timed(60, 0, 1)("bellybreath")]]),
    ("menopause", "Strong Through Menopause", "women", "beginner", 3,
     "Strength, balance and brisk steps for muscles and bones, which both need more attention now.",
     [day(R2, "sitstand", "supportedrow", "bridge", "inclinepush") + [timed(40, 20, 2)("march"), timed(30, 15, 2)("oneleg")],
      day(R2, "goblet", "floorpress", "kickback", "squeeze") + [timed(40, 20, 2)("stepjack"), timed(30, 15, 2)("heeltoe")]]),
    ("hormone", "Men: Heavy Basics", "men", "intermediate", 3,
     "Squats, hinges, presses and rows with long rests: the training people mean by a testosterone workout. Read the details for what it can and cannot do.",
     [day(S2, "goblet", "floorpress", "rdl", "row"),
      day(S2, "lunge", "press", "dbbridge", "row")]),
    ("neck", "Neck and Shoulders", "posture", "beginner", 5,
     "Seven minutes for a neck that is tired of phones and screens.",
     [[timed(60, 5, 1)("necktilt"), timed(40, 10, 1)("armcircle"), timed(40, 15, 2)("squeeze"), timed(40, 15, 2)("wallangel"), timed(40, 5, 1)("chestopen"), timed(40, 0, 1)("sidebend")]]),
    ("sleep", "Wind Down for Sleep", "flexibility", "beginner", 7,
     "Slow stretches and long breaths for the last half hour of the day.",
     [[timed(60, 5, 1)("necktilt"), timed(60, 5, 1)("catcow"), timed(60, 5, 1)("childpose"), timed(80, 5, 1)("kneechest"), timed(120, 5, 1)("legswall"), timed(120, 0, 1)("bellybreath")]]),
    ("core", "Core Builder", "strength", "intermediate", 3,
     "Stronger stomach, sides and lower back, with no equipment.",
     [day(T2, "plank", "deadbug", "shouldertap", "sideplank", "bicycle"),
      day(T2, "crunch", "birddog", "sideplank", "superman", "plank")]),
    # Gym and other equipment
    ("gym-start", "Gym: First Weeks", "gym", "beginner", 3,
     "The whole body on machines, which guide the movement while you learn. Start light and note your weights.",
     [day(M1, WALK, "legpress", "chestpress", "latpulldown", "legcurl", "shoulderpress", timed(30, 30, 2)("plank")),
      day(M1, RIDE, "legext", "cablerow", "chestpress", "legcurl", "pushdown", timed(30, 30, 2)("deadbug"))]),
    ("gym-ppl", "Gym: Push, Pull, Legs", "gym", "intermediate", 3,
     "One day for pushing, one for pulling, one for legs. The classic way to train with a barbell and cables.",
     [day(S2, WALK, "benchpress", "barbellpress", R2("chestpress"), R2("lateral"), R2("pushdown")),
      day(S2, ROW, "barbellrow", R2("latpulldown"), R2("cablerow"), R2("facepull"), R2("curl")),
      day(S2, RIDE, "barbellsquat", "deadlift", R2("legpress"), R2("legcurl"), R2("calfraise"))]),
    ("gym-upper-lower", "Gym: Upper and Lower Body", "gym", "intermediate", 4,
     "Every muscle twice a week, four days, with time to rest in between.",
     [day(R2, WALK, "benchpress", "cablerow", "shoulderpress", "latpulldown", "curl", "pushdown"),
      day(R2, RIDE, "barbellsquat", "legcurl", "legpress", "calfraise", timed(40, 20, 3)("plank")),
      day(R2, ROW, "barbellpress", "latpulldown", "chestpress", "barbellrow", "facepull"),
      day(R2, WALK, "deadlift", "legext", "splitsquat", "legcurl", "calfraise")]),
    ("bands", "Resistance Bands: Whole Body", "equipment", "beginner", 3,
     "A light, cheap gym for home or travel. Slow on the way back, because that half counts too.",
     [day(T2, "bandrow", "squat", "bandpress", "bandwalk", "bandapart", "bridge", "deadbug")]),
    ("kettlebell", "One Kettlebell", "equipment", "intermediate", 3,
     "Strength and a high heart rate with a single weight.",
     [day(R2, "kbdeadlift", "kbgoblet", "pushup", "kbswing", "birddog"),
      day(R2, "kbgoblet", "kbswing", "kneepush", "kbdeadlift", "deadbug")]),
    # By the kind of day somebody has
    ("desk", "Desk Job: Strong Back and Hips", "desk", "beginner", 3,
     "For office and IT work. Trains what a chair switches off: back, glutes and core, with the heart working too.",
     [day(T1, "march", "squeeze", "squat", "birddog", "kneepush", "bridge", "chestopen", "hipflexor"),
      day(T1, "stepjack", "wallangel", "kickback", "deadbug", "inclinepush", "sideleg", "chestopen", "hipflexor")]),
    ("deskbreak", "Desk Break: Five Minutes", "desk_break", "beginner", 5,
     "Beside your desk, in work clothes, without getting on the floor. Twice a day is better than once.",
     [[timed(30, 5, 1)(n) for n in ("necktilt", "squeeze", "sitstand", "chestopen", "kickback", "calfraise", "sidebend", "hamstretch")]]),
    ("driver", "Drivers: Back and Hips", "driver", "beginner", 4,
     "Loosens hips and back after hours at the wheel, then makes them stronger.",
     [day(T1, "march", "hipflexor", "bridge", "squeeze", "birddog", "sitstand", "hamstretch", "catcow")]),
    ("standing", "On Your Feet All Day", "standing", "beginner", 4,
     "For shops, schools, kitchens and hospitals. Rests heavy legs and strengthens the calves, hips and core that hold you up.",
     [[*[timed(40, 10, 1)(n) for n in ("easymarch", "calfraise", "calfstretch", "bridge", "clam", "deadbug", "hamstretch", "quadstretch", "childpose")], timed(180, 0, 1)("legswall")]]),
    ("labour", "Heavy Work: Protect Your Back", "labour", "beginner", 3,
     "For building, farming, lifting and carrying. Short, because your work is training already: core and hips first, then stretches.",
     [day(T1, "easymarch", "birddog", "deadbug", "bridge", "kneeplank", "hipflexor", "hamstretch", "catcow", "childpose")]),
]

# Plans that are only what is written, without the usual warm-up and cool-down.
BARE = {"deskbreak", "standing", "pelvic", "stretch", "posture", "postnatal", "mompouch", "period", "neck", "sleep"}

# How to read these: why it is worth doing | mistakes to avoid | an easier way
# | a harder way | who should be careful (added to what the traits say).
INFO = {
    "pushup": ("Builds the chest, arms and core together.", "Hips sagging or sticking up; elbows straight out to the sides", "Knee Push-up", "Slow down to three seconds on the way down", "sore wrists"),
    "squat": ("Trains the biggest muscles you have, and makes stairs and chairs easier.", "Heels lifting; knees falling inwards", "Sit to Stand", "Pause for two seconds at the bottom", ""),
    "plank": ("Teaches your core to hold your spine steady.", "Holding your breath; lower back sagging", "Do it with your knees down", "Lift one foot at a time", ""),
    "row": ("Strengthens the back and balances out all the pushing and sitting.", "Rounding your back; jerking the weight up", "Supported Dumbbell Row", "Pause for one second at the top", ""),
    "press": ("Strong shoulders for lifting things overhead.", "Leaning back; locking your knees", "Use lighter dumbbells or one arm at a time", "Lower for a count of three", "shoulder pain when your arms are overhead"),
    "goblet": ("A squat with weight that also trains your grip and core.", "Leaning forward; letting the weight drift away from you", "Bodyweight Squat", "Use a heavier dumbbell", ""),
    "rdl": ("Trains the back of your legs and hips, which sitting makes weak.", "Bending your back instead of your hips; weights far from your legs", "Glute Bridge", "Use heavier dumbbells", ""),
    "lunge": ("Builds each leg on its own, so both sides become equally strong.", "Front knee falling inwards; too short a step", "Hold a wall, or go only half way down", "Hold dumbbells", ""),
    "climber": ("Raises your heart rate and works the core at once.", "Bouncing hips; hands too far forward", "Step your feet in slowly", "Go faster while keeping your hips low", "sore wrists"),
    "jacks": ("A quick way to get warm and raise your heart rate.", "Landing on flat, stiff legs", "Step Jack", "Go faster", "leaks when you jump: do the pelvic floor plan first"),
    "march": ("Steady movement that almost everybody can do.", "Leaning back; stamping", "Seated March", "Lift your knees higher, or go faster", ""),
    "steptouch": ("Easy cardio with no impact.", "Looking down; steps too small to feel anything", "Leave out the arms", "Take wider steps and bend your knees", ""),
    "stepjack": ("The good of a jumping jack without the landing.", "Shrugging your shoulders", "Keep your arms at shoulder height", "Jumping Jack", ""),
    "boxing": ("Cardio for people whose knees need a rest, and good for letting off steam.", "Locking the elbow at the end of a punch; dropping the other hand", "Do it sitting down", "Punch faster, or add a small squat", "shoulder pain"),
    "kneedrive": ("Works the core and heart while standing.", "Rounding forward to meet the knee", "March in Place", "Speed up", ""),
    "sideskater": ("Trains the side of the hips, which walking misses.", "Letting the front knee fall inwards", "Step Touch", "Go lower and wider", ""),
    "highknees": ("Hard cardio in a small space.", "Leaning back; landing on your heels", "March in Place", "Pump your arms and speed up", "leaks when you jump: do the pelvic floor plan first"),
    "squatjump": ("Builds power in the legs.", "Landing with straight or inward knees", "Bodyweight Squat", "Jump higher, never sloppier", "leaks when you jump: do the pelvic floor plan first"),
    "burpee": ("The whole body in one move.", "Letting the lower back sag in the plank", "Step back and in, and leave out the jump", "Add a push-up", "sore wrists"),
    "buttkicks": ("Warms up the back of the thighs and raises your heart rate.", "Knees swinging forward; leaning over", "March in Place", "Go faster", "leaks when you jump: do the pelvic floor plan first"),
    "seatedmarch": ("Gets the heart going without standing.", "Slumping against the back of the chair", "Lift only your heels", "March in Place", ""),
    "sitstand": ("Keeps you able to get up by yourself. It is also a simple test of leg strength.", "Dropping into the chair; knees falling inwards", "Use a higher seat or your hands", "Bodyweight Squat", ""),
    "sumosquat": ("Works the inner thighs and glutes more than a normal squat.", "Knees falling inside your toes", "Go only half way down", "Dumbbell Wide Squat", ""),
    "calfraise": ("Stronger calves and ankles for walking and balance.", "Rushing; rolling onto the outside of your feet", "Hold on with both hands", "Stand on one leg", ""),
    "legraise": ("Strengthens the thigh without bending the knee.", "Lifting too high; arching your back", "Lift only a little way", "Pause for three seconds at the top", ""),
    "sidelunge": ("Side to side strength for hips and thighs.", "Letting the heel lift; leaning far forward", "Take a smaller step", "Hold a dumbbell at your chest", "groin pain"),
    "wallsit": ("Builds staying power in the thighs.", "Holding your breath; hands pushing on your legs", "Slide down less far", "Hold for longer", ""),
    "dbsumo": ("A heavier way to train glutes and inner thighs.", "Rounding your back to reach lower", "Wide Squat", "Use a heavier dumbbell", ""),
    "splitsquat": ("One leg at a time, without the balance problem of a moving lunge.", "Front heel lifting; leaning forward", "Hold a wall and go half way down", "Hold dumbbells", ""),
    "bridge": ("Wakes up the glutes and supports your lower back.", "Pushing up with your back instead of your hips", "Lift only half way", "Single-Leg Bridge", ""),
    "onelegbridge": ("Twice the work for each side.", "One hip dropping", "Glute Bridge", "Pause for two seconds at the top", ""),
    "sideleg": ("Trains the side of the hip, which keeps you steady on one leg.", "Rolling backwards; lifting too high", "Clamshell", "Pause at the top", ""),
    "clam": ("Gentle strength for the hips, and kind to the knees.", "Rolling your hips back to open wider", "Open only a little", "Pause for two seconds when open", ""),
    "kickback": ("Works the glutes while standing.", "Arching your lower back to lift higher", "Smaller movement", "Donkey Kick", ""),
    "dbbridge": ("A glute bridge with weight.", "Weight resting on your belly instead of your hips", "Glute Bridge", "Use a heavier dumbbell", ""),
    "donkeykick": ("Aims straight at the glutes.", "Sinking in the lower back; twisting your hips open", "Standing Kickback", "Pause for two seconds at the top", "sore wrists or knees: fold a towel under them"),
    "wallpush": ("A first push-up for anybody.", "Hips left behind; shoulders up by your ears", "Stand closer to the wall", "Raised Push-up", ""),
    "inclinepush": ("The step between the wall and the floor.", "Hips sagging; a table that can slide", "Wall Push-up", "Knee Push-up", ""),
    "kneepush": ("Builds the strength for a full push-up.", "Bending at the hips", "Raised Push-up", "Push-up", "sore wrists or knees"),
    "dip": ("Works the back of the arms.", "Shoulders creeping up; going too deep", "Keep your feet closer", "Straighten your legs", "shoulder pain"),
    "floorpress": ("Chest strength, with the floor protecting your shoulders.", "Bouncing your elbows on the floor", "Use lighter dumbbells", "Pause just above the floor", ""),
    "lateral": ("Shapes the side of the shoulders.", "Swinging; lifting above shoulder height", "Bend your elbows more", "Lower for a count of three", "shoulder pain"),
    "pikepush": ("Shoulder strength without weights.", "Dropping your head fast; elbows wide", "Put your knees down, or use dumbbells instead", "Put your feet on a low step", "high blood pressure, eye pressure or dizziness: your head is low"),
    "tricepsext": ("Works the whole back of the upper arm.", "Elbows spreading; arching your back", "Use a lighter dumbbell, or sit down", "Lower for a count of three", "shoulder or elbow pain"),
    "squeeze": ("Undoes some of the hunching from phones and desks.", "Shrugging; pushing your head forward", "Do it sitting down", "Hold each squeeze for five seconds", ""),
    "wallangel": ("Opens the chest and helps your shoulders move well.", "Lower back coming off the wall", "Slide only as far as is comfortable", "Go slower and press your arms back", ""),
    "snowangel": ("Trains the upper back and the back of the shoulders.", "Lifting your head to look up", "Shoulder Blade Squeeze", "Never let your hands touch down", ""),
    "supportedrow": ("Back strength with your lower back protected.", "Twisting your body to lift", "Use a lighter dumbbell", "Dumbbell Row", ""),
    "curl": ("Arm strength for carrying and lifting.", "Swinging your body; elbows moving forward", "One arm at a time", "Lower for a count of three", ""),
    "superman": ("Strengthens all along the back of the body.", "Throwing yourself up; looking up", "Lift only one arm and the opposite leg", "Hold the top for three seconds", "being pregnant"),
    "birddog": ("Steadies the lower back. A favourite of physiotherapists.", "Lifting the leg so high that your back arches", "Move only an arm, or only a leg", "Hold each reach for five seconds", ""),
    "deadbug": ("Trains the core with your back fully supported.", "Lower back lifting off the floor", "Move only your legs", "Straighten your legs further", ""),
    "sidecrunch": ("Works your sides while standing.", "Pulling on your neck", "Do it slowly beside a wall", "Speed up", ""),
    "sideplank": ("Strong sides that protect your back.", "Hips dropping; shoulder in front of the elbow", "Bend your knees and rest on them", "Lift the top leg", "shoulder pain"),
    "bicycle": ("Works the front and sides of the stomach together.", "Pulling on your neck; rushing", "Keep your feet on the floor", "Slow down", "neck pain"),
    "crunch": ("A simple start for the stomach muscles.", "Pulling on your neck; sitting all the way up", "Dead Bug", "Bicycle Crunch", "a gap in the stomach muscles after having a baby"),
    "shouldertap": ("Teaches your body not to twist.", "Rocking from side to side", "Put your knees down", "Bring your feet closer together", "sore wrists"),
    "hollowhold": ("The hardest core hold here.", "Lower back arching off the floor", "Bend your knees", "Hold for longer", "a gap in the stomach muscles after having a baby"),
    "kegelhold": ("A stronger pelvic floor helps control the bladder and bowel. Expect 3 to 6 weeks before you notice a difference.", "Holding your breath; tightening your stomach, thighs or bottom; not letting go fully; practising while you pass urine, which can lead to infections", "Hold for only 1 or 2 seconds", "Build up over weeks to 10 seconds of squeezing and 10 of rest", "PELVIC"),
    "kegelquick": ("Trains the fast reaction you need when you cough, sneeze or laugh.", "Bouncing in the chair; not letting go between squeezes", "Do them lying down", "Do them standing", "PELVIC"),
    "pelvictilt": ("Gentle movement for a stiff lower back, and a feel for where your pelvis is.", "Pushing with your legs; lifting your hips", "Make the movement smaller", "Glute Bridge", ""),
    "bellybreath": ("Relaxes the pelvic floor and calms you down. Letting go matters as much as squeezing.", "Lifting your chest and shoulders", "Put a pillow under your knees", "Make each breath out longer", ""),
    "heelslide": ("Teaches the deepest stomach muscle to work again, which pregnancy stretches most.", "Lower back lifting off the floor; belly pushing up into a ridge; holding your breath", "Slide only half way", "Toe Taps", "a belly that bulges in the middle when you do it: make it smaller or stop"),
    "toetap": ("The step between Heel Slides and Dead Bug.", "Lower back lifting; dropping the foot", "Heel Slides", "Dead Bug", "a belly that bulges in the middle when you do it: go back to Heel Slides"),
    "kneeplank": ("A plank with less load.", "Hips sagging or sticking up; holding your breath", "Lean on a wall instead", "Plank", "the first months after having a baby"),
    "necktilt": ("Loosens a neck tired from screens.", "Pulling with your hand; lifting the shoulder", "Make the movement smaller", "Let the opposite hand reach towards the floor", "dizziness, or pain or tingling down an arm"),
    "legswall": ("Rests heavy legs and slows your breathing.", "Forcing your knees straight", "Move further from the wall and bend your knees", "Stay for five minutes", "glaucoma or heart failure"),
    "oneleg": ("Balance practice helps prevent falls.", "Locking the knee you stand on", "Keep one finger on the wall", "Close your eyes, with the wall in reach", ""),
    "heeltoe": ("Trains the balance you need for walking.", "Looking at your feet", "Leave a small gap between your feet", "Walk backwards, beside the wall", ""),
    "armcircle": ("Gets the shoulders ready to work.", "Shrugging", "Make smaller circles", "Make bigger, slower circles", ""),
    "hipcircle": ("Loosens the hips and lower back.", "Moving your shoulders instead", "Make smaller circles", "Make bigger circles", ""),
    "easymarch": ("Warms your muscles up before they have to work.", "Starting too fast", "Seated March", "March in Place", ""),
    "sidebend": ("Stretches the side of the body, which hardly ever gets it.", "Leaning forward or back", "Keep your hand on your hip", "Hold a little longer", ""),
    "calfstretch": ("Helps with tight calves and stiff ankles.", "Back heel lifting; bouncing", "Stand closer to the wall", "Move your back foot further away", ""),
    "chestopen": ("Opens a chest that sitting closes.", "Pushing your ribs forward", "Hold a towel between your hands", "Lift your hands a little", "a shoulder that has slipped out before"),
    "slowbreath": ("Brings your heart rate down gently, so you do not feel dizzy.", "Stopping suddenly", "Do it sitting down", "Make each breath out longer", ""),
    "hamstretch": ("Looser backs of the legs make bending easier.", "Rounding your back to reach further; bouncing", "Bend the front knee a little", "Hold a little longer", "sharp pain running down the leg"),
    "quadstretch": ("Eases the front of the thighs after squats and stairs.", "Knee drifting out to the side; arching your back", "Hold your trouser leg instead of your ankle", "Tuck your hips under", "knee pain when it is fully bent"),
    "hipflexor": ("The best stretch for people who sit all day.", "Arching your lower back", "Put a towel under your knee", "Raise the arm on the side you kneel on", "sore knees"),
    "kneechest": ("Eases a tired lower back.", "Pulling hard; lifting your head", "Hold behind your thigh", "Bring both knees in", ""),
    "childpose": ("Rests the back and lets you breathe deeply.", "Forcing your hips down", "Put a pillow under your hips or chest", "Walk your hands to one side, then the other", "knee pain when they are fully bent"),
    "catcow": ("Moves every part of the spine gently.", "Rushing; bending your elbows", "Do it sitting on a chair", "Take a whole breath for each half", "sore wrists"),
    "cobra": ("Stretches the front of the body after sitting.", "Pushing up so far that your back pinches", "Rest on your forearms", "Hold for a few more breaths", "being pregnant"),
    "dblunge": ("A lunge with weight, for stronger legs and grip.", "Leaning forward; too short a step", "Lunge without weights", "Use heavier dumbbells", ""),
    "barbellsquat": ("The heaviest way to train your legs, and it can keep growing with you for years.", "Heels lifting; knees falling inwards; no safety bars", "Leg Press or a goblet squat", "Add the smallest plates", "back pain, or if nobody has shown you how"),
    "deadlift": ("Teaches you to lift heavy things safely, with your whole back side.", "Rounding your back; the bar drifting away from your legs", "Kettlebell Deadlift", "Add the smallest plates", "back pain, or if nobody has shown you how"),
    "benchpress": ("The classic for chest and arms, easy to make heavier in small steps.", "Lifting alone without safety bars; bouncing the bar off your chest", "Machine Chest Press", "Add the smallest plates", "shoulder pain"),
    "barbellrow": ("Builds a thick, strong back to match your chest.", "Jerking the bar up; standing too upright", "Seated Cable Row", "Pause for one second at the top", ""),
    "barbellpress": ("Strong shoulders and a steady trunk in one move.", "Leaning back; pressing the bar forward instead of up", "Machine Shoulder Press", "Add the smallest plates", "shoulder pain when your arms are overhead"),
    "kbgoblet": ("The weight in front keeps you upright, so it is a good first loaded squat.", "Letting the weight pull you forward; heels lifting", "Bodyweight Squat", "Pause for two seconds at the bottom", ""),
    "kbdeadlift": ("The simplest way to learn to lift from the hips.", "Squatting instead of pushing your hips back; rounding your back", "Glute Bridge", "Use a heavier kettlebell", ""),
    "kbswing": ("Power for the hips, and your heart works too.", "Lifting with your arms; squatting; rounding your back", "Kettlebell Deadlift", "Use a heavier kettlebell, not a higher swing", "back pain, or before you can do the deadlift well"),
    "bandrow": ("Trains the back anywhere, with nothing heavy.", "Shrugging; letting the band snap back", "Stand closer to the anchor", "Step further back, or use a stronger band", ""),
    "bandpress": ("Works the chest without getting on the floor.", "Shoulders creeping up; letting the band pull you back", "Use a lighter band", "Use a stronger band, or press one arm at a time", ""),
    "bandapart": ("Wakes up the back of your shoulders, which screens put to sleep.", "Bending your elbows; leaning back", "Hold the band wider", "Hold it closer, or pause at the end", ""),
    "bandwalk": ("Strengthens the side of your hips, which keeps your knees in line.", "Feet coming together; knees falling inwards", "Use a lighter band", "Put the band around your ankles", ""),
    "pullup": ("One of the best tests of strength for your weight.", "Swinging; half movements", "Lat Pulldown, or stand on a chair and only lower yourself", "Lower for a count of four", "shoulder pain, or a bar that is not firmly fixed"),
    "hangknee": ("Trains the core while your spine hangs long.", "Swinging; dropping your legs", "Toe Taps on the floor", "Lift your legs straighter", "shoulder pain, or a bar that is not firmly fixed"),
    "latpulldown": ("The movement of a pull-up, with a weight you can choose.", "Leaning far back; pulling behind your neck", "Take off weight", "Pause for one second at your chest", ""),
    "cablerow": ("A strong back without having to hold yourself bent over.", "Rocking back and forth; shrugging", "Take off weight", "Pause for one second at your belly", ""),
    "facepull": ("Good for shoulders that have pressed a lot or sat a lot.", "Too much weight; elbows dropping", "Band Pull-Apart", "Hold the end for two seconds", ""),
    "pushdown": ("Works the back of the upper arm with little strain on the elbow.", "Elbows moving forward; leaning on the bar", "Take off weight", "Lower for a count of three", ""),
    "chestpress": ("Chest strength without having to balance a bar.", "Seat too low; elbows locked hard", "Take off weight", "Come back for a count of three", "shoulder pain"),
    "shoulderpress": ("Shoulder strength with your back supported.", "Arching off the pad", "Take off weight", "Lower for a count of three", "shoulder pain when your arms are overhead"),
    "legpress": ("Heavy leg work with your back supported.", "Lower back rolling off the pad; locking your knees", "Take off weight, or bend less deep", "Add weight a little at a time", ""),
    "legext": ("Works the front of the thigh alone.", "Swinging the weight up", "Take off weight", "Pause for two seconds at the top", "a recent knee operation"),
    "legcurl": ("Works the back of the thigh alone, which squats hardly reach.", "Letting the weight drop back", "Take off weight", "Let go for a count of three", ""),
    "treadmill": ("Steady cardio in any weather, at exactly the pace you choose.", "Holding the rail; looking down at your feet", "Slow down", "Raise the slope", ""),
    "bike": ("Cardio that spares your knees, hips and back.", "Seat too low; rocking your hips", "Less resistance", "More resistance at the same rhythm", ""),
    "rower": ("Cardio that uses legs, back and arms together.", "Pulling with your arms first; rounding your back", "Fewer strokes a minute", "Push harder with your legs, not faster", "back pain"),
}

PELVIC = ("Ask a doctor or a pelvic health physiotherapist first if you have pelvic pain, pain during sex, trouble starting to pass urine, "
          "a urinary catheter, or a recent operation or birth. Tight, painful pelvic floors often get worse with Kegels. Stop if it hurts.")

# who it is for | what a week looks like | when to move on | when to stop or ask
PLAN_INFO = {
    "fullbody": ("Anybody starting out, or starting again.", "Three days with a rest day between them. Walk on the others if you like.", "When every set feels easy for a week, add a set or try Core Builder or Dumbbell Strength.", ""),
    "strength": ("People who can already squat and push without pain and have dumbbells.", "Three days, never two in a row. Muscles grow on the rest days.", "When you can do every rep with two to spare, use a heavier dumbbell.", ""),
    "muscle": ("People with a few months of training who want more muscle.", "Four days. Sleep and enough protein matter as much as the sets.", "Add a rep each week; at 12 reps, use a heavier dumbbell.", ""),
    "endurance": ("People who get out of breath sooner than they would like.", "Three days. You should be able to say a few words, but not sing.", "Shorten the rests in Settings, or add a walk or run.", ""),
    "liver": ("Adults with fatty liver who are new to exercise or carry extra weight.", "Five short days. Add brisk walks to reach 150 minutes a week.", "After three to four easy weeks, go to Fatty Liver: Next Step.", "Ask your doctor first if you have cirrhosis."),
    "liver-next": ("People who finish the gentle start without getting very tired.", "Five days. Keep the walks.", "Add five minutes of walking each week.", "Ask your doctor first if you have cirrhosis."),
    "diabetes": ("Adults with type 2 diabetes.", "Five days, with no more than two days off in a row, because the effect on blood sugar fades.", "Add time before you add speed.", "With insulin or tablets that can cause lows, check your sugar before and after and keep something sweet close. Look at your feet afterwards. Ask first if you have eye or nerve damage."),
    "bp": ("Adults whose blood pressure is treated or only a little high.", "Five days at a pace where you can talk.", "Add minutes, not effort.", "Do not start above 180/110: see a doctor. Stop for chest pain, a bad headache or blurred sight."),
    "cholesterol": ("Adults with high cholesterol who want to help their medicine or diet along.", "Five days, with longer steady parts.", "Aim for 150 minutes a week, then 300.", "Tell your doctor about new muscle pain if you take a statin."),
    "pcos": ("Women with PCOS.", "Four days that mix strength and steady movement.", "Move to Women: Lower Body and Back when it feels easy.", ""),
    "knee": ("People with sore or arthritic knees.", "Three days with a rest day between them.", "Add reps first, then try Sit to Stand from a lower chair.", "Pain up to about 3 out of 10 that settles by the next day is all right. See somebody if the knee swells, locks or gives way."),
    "back": ("People with an ordinary stiff or sore lower back.", "Three days. Short walks on the others help too.", "Try Desk and Posture as well, then Full Body Starter.", "Get help at once for numbness between the legs, weakness in a leg, or new trouble with your bladder or bowel."),
    "seniors": ("People over 60 who want strong legs and good balance.", "Three days, always beside a wall or a heavy chair.", "Use one finger for support instead of a hand.", "Ask your doctor first if you have fallen in the last year or feel dizzy when you stand."),
    "fatloss-easy": ("People who want to lose weight and spare their knees and neighbours.", "Four days. What you eat decides most of the weight; this keeps your muscle.", "When it feels easy, go to Weight Loss: Turn It Up.", ""),
    "fatloss-hard": ("People who already exercise and can jump without pain.", "Four days with at least one rest day between hard ones.", "Set rests to Half in Settings.", "Not for you with heart trouble, or knee or back pain."),
    "women-start": ("Women who are new to strength training.", "Three days with a rest day between them.", "After six to eight weeks, go to Women: Lower Body and Back.", "If you have had a baby in the last months, start with Pelvic Floor: Basics and ask first."),
    "women-build": ("Women with some training and a pair of dumbbells.", "Three days, never two in a row.", "When the last two reps are no longer hard, go heavier.", ""),
    "men-start": ("Men who are new to strength training.", "Three days with a rest day between them.", "After six to eight weeks, go to Men: Chest, Back and Arms.", ""),
    "men-build": ("Men with some training and a pair of dumbbells.", "Three days, never two in a row.", "When the last two reps are no longer hard, go heavier.", ""),
    "pelvic": ("Men and women who leak a little, are getting ready for or recovering from a birth or prostate treatment with their doctor's agreement, or simply want control.", "Every day. Guidance is three short sets a day, so also do ten squeezes at two other times.", "Hold for a second longer each week, up to 10, then do them sitting and standing.", PELVIC),
    "stretch": ("Anybody who feels stiff.", "Any day, best when you are already a little warm.", "Stay longer in the ones that feel tight.", "Stretch until you feel it, never until it hurts."),
    "posture": ("People who sit for most of the day.", "Five short breaks a week.", "Add Core Builder or Back-Friendly Core.", ""),
    "postnatal": ("Mothers in the first weeks after a straightforward birth, as soon as they feel up to it.", "Any day, once or twice. Add short walks when you want to.", "After your 6 to 8 week check, go to Mom Pouch: Core Rebuild.", "After a caesarean or a difficult birth, ask your doctor or midwife before you start. Stop and ask for help with heavy or new bleeding, fever, a painful or red wound, chest pain, trouble breathing, or a painful swollen calf."),
    "mompouch": ("Mothers who have had their 6 to 8 week check and were told that they can exercise.", "Five days, taking turns between two short workouts.", "When your belly stays flat in every exercise for two weeks, go to Women: Strong Start.", "Part of a mom pouch is often a gap between the stomach muscles, which usually closes a good deal in the first 8 weeks. Exercise makes the muscles stronger, but studies are small and cannot promise that it closes the gap, and no exercise removes loose skin or fat from one place. Leave out sit-ups and planks while your belly bulges in the middle. See a doctor or physiotherapist if you can still feel a clear gap after 8 weeks, if you leak, or if something feels heavy or as if it is coming down."),
    "period": ("Women with ordinary period cramps.", "On the days you need it, and before them too.", "Regular exercise through the whole month helps more than exercise on bad days only.", "See a doctor for pain that stops you from living normally, gets worse from month to month, or comes with very heavy bleeding."),
    "menopause": ("Women around or after menopause, with a pair of dumbbells.", "Three days, never two in a row. Walk briskly on the others.", "When the last two reps are no longer hard, go heavier. Bones answer to load.", "With osteoporosis or a broken bone from a small fall, ask first, and avoid bending your back forward under load."),
    "hormone": ("Men with some training and dumbbells heavy enough for 8 hard reps.", "Three days, never two in a row. Sleep 7 to 9 hours: that is part of the plan.", "When you can do 10 reps, go heavier.", "Be honest with yourself about testosterone: a review of 11 trials found that training does not change the resting level in healthy men. It builds muscle and strength anyway. What does raise a low level is losing extra weight, and poor sleep lowers it. For low sex drive, erection trouble or constant tiredness, ask a doctor for a morning blood test, and stay away from boosters sold online."),
    "neck": ("People who look at screens all day.", "Once or twice a day.", "Add Desk and Posture.", "See a doctor for pain, numbness or weakness going down an arm, or after a fall or accident."),
    "sleep": ("Anybody who lies awake with a busy head.", "Every evening, in dim light.", "Keep the same bedtime for two weeks before you judge it.", ""),
    "core": ("People who can hold a plank for 20 seconds.", "Three days, alone or after another workout.", "Hold for longer, then try the Hollow Hold.", "Leave out the crunches if you have a gap in the stomach muscles after having a baby."),
    "gym-start": ("People who are new to a gym or to its machines.", "Three days with a rest day between them, taking turns between two workouts.", "When you can do 12 reps with two to spare, add the smallest weight. After two or three months, go to Gym: Upper and Lower Body.", "Ask the staff to set each machine up with you the first time."),
    "gym-ppl": ("People who know the barbell lifts and train three times a week.", "Three days, never two in a row at first. Twice through a week makes six, for later.", "When all three sets reach 8 reps, add the smallest plates.", "Set the safety bars, and learn squat, deadlift and bench from somebody in person."),
    "gym-upper-lower": ("People with a few months of training who can come four times a week.", "Two days on, one off, two on, two off.", "When all three sets reach 12 reps, add the smallest weight.", "Set the safety bars, and learn squat, deadlift and bench from somebody in person."),
    "bands": ("Anybody with a set of bands and a door anchor.", "Three days with a rest day between them.", "When 40 seconds feel easy, take a stronger band.", "Look for small tears before each workout: a band that snaps can hurt your eyes."),
    "kettlebell": ("People who can already hinge at the hips with a flat back.", "Three days, never two in a row.", "Add a set before you buy a heavier one.", "Leave out the swing with back pain, high blood pressure or pelvic floor trouble."),
    "desk": ("People who sit for most of their work, such as office and IT jobs.", "Three days, with a walk on the others. Add Desk Break on work days.", "When it feels easy, go to Core Builder or Dumbbell Strength.", "See a doctor for pain, numbness or weakness running down an arm or leg."),
    "deskbreak": ("Anybody at a desk who has five minutes.", "Every work day, once in the morning and once in the afternoon. Set both under My workout times in Settings.", "Stand up for a minute every half hour as well.", "See a doctor for pain, numbness or weakness running down an arm or leg."),
    "driver": ("People who drive for hours: taxi, bus, lorry, delivery.", "Four days, after the shift. On long drives, stop and walk for a few minutes every two hours.", "Add Back-Friendly Core.", "Sitting for many hours can cause a clot: get help at once for one swollen, painful calf or sudden shortness of breath."),
    "standing": ("People who stand or walk for most of their work.", "Four evenings. Take the legs up the wall whenever you like.", "Add Desk and Posture for your shoulders, or Full Body Starter.", "See a doctor for one swollen or painful leg, or heel pain that does not settle."),
    "labour": ("People who lift, carry, dig or build for a living.", "Three evenings, or days off. Skip it when you are worn out.", "Hold the knee plank longer, then do the full plank.", "See a doctor for back pain with numbness, weakness in a leg, or new trouble with your bladder or bowel."),
}


def main():
    seed_path = pathlib.Path("assets/seed/catalog_seed.json")
    seed = json.loads(seed_path.read_text())
    levels = {1: "beginner", 2: "intermediate", 3: "advanced"}
    old = {e["id"]: e for e in seed["exercises"]}
    ids = {}
    exercises = []
    for (id_, name, kind, traits, level, equipment, muscles, text) in EXERCISES:
        key = id_.split("-")[1]
        assert key not in ids, key
        ids[key] = id_
        row = dict(old.get(id_, {}))
        if name:
            row = {
                "id": id_, "name": name, "muscle_groups": muscles.split(),
                "equipment": equipment, "difficulty": levels[level],
                "instructions": text, "video_url": None, "thumb_url": None,
                "is_premium": False, "updated_at": DATE,
            }
        exercises.append(row)
    missing = set(old) - set(ids.values())
    assert not missing, f"traits missing for {missing}"
    plan_ids = {f"plan-{p[0]}-0001" for p in PLANS}
    plans = [p for p in seed["plans"] if p["id"] not in plan_ids]
    items = [i for i in seed["plan_items"] if i["plan_id"] not in plan_ids]
    for key, name, goal, level, days, text, workouts in PLANS:
        plan_id = f"plan-{key}-0001"
        plans.append({
            "id": plan_id, "name": name, "description": text, "level": level,
            "goal": goal, "days_per_week": days, "is_premium": False,
            "schedule_json": None, "updated_at": DATE,
        })
        for d, main_set in enumerate(workouts):
            easy = timed(40, 0, 1)
            moves = main_set if key in BARE else (
                [easy(w) for w in WARM] + main_set + [easy(c) for c in COOL])
            for order, (ex, scheme, sets, count, work, rest) in enumerate(moves):
                items.append({
                    "id": f"{plan_id}-d{d}-{order}", "plan_id": plan_id,
                    "day_index": d, "order_index": order,
                    "exercise_id": ids[ex], "scheme_type": scheme,
                    "sets": sets, "reps": count, "work_seconds": work,
                    "rest_seconds": rest, "superset_group": None,
                    "notes": None, "updated_at": DATE,
                })
    seed_path.write_text(json.dumps(
        {"version": VERSION, "exercises": exercises, "plans": plans,
         "plan_items": items}, indent=2, ensure_ascii=False) + "\n")

    names = {"J": "impact", "L": "intense", "H": "hold", "K": "kneeLoad",
             "B": "backLoad", "F": "floor"}
    lines = [
        "// GENERATED by tool/build_catalog.py. Do not edit by hand.",
        "import 'exercise_trait.dart';", "",
        "const exerciseTraits = <String, ExerciseTraits>{",
    ]
    for (id_, _, kind, traits, level, *_rest) in EXERCISES:
        flags = ", ".join(f"ExerciseTrait.{names[t]}" for t in traits)
        lines += [f"  '{id_}': ExerciseTraits(", f"    MoveKind.{kind},",
                  f"    level: {level},"]
        if flags:
            lines.append(f"    traits: {{{flags}}},")
        mus = ", ".join(f"'{m}'" for m in next(e for e in exercises if e["id"] == id_)["muscle_groups"])
        lines += [f"    muscles: [{mus}],", "  ),"]
    lines += ["};", ""]
    out = pathlib.Path("lib/core/catalog/exercise_traits.dart")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines))
    def text(v):
        return "'" + v.replace("\\", "\\\\").replace("'", "\\'") + "'"

    assert set(INFO) == set(ids), set(INFO) ^ set(ids)
    wanted = {p["id"].split("plan-")[1].rsplit("-", 1)[0] for p in plans}
    assert set(PLAN_INFO) == wanted, set(PLAN_INFO) ^ wanted
    lines = [
        "// GENERATED by tool/build_catalog.py. Do not edit by hand.",
        "import 'catalog_info.dart';", "",
        "const exerciseInfo = <String, ExerciseInfo>{",
    ]
    for key, (why, mistakes, easier, harder, care) in INFO.items():
        care = PELVIC if care == "PELVIC" else care
        lines += [f"  '{ids[key]}': ExerciseInfo(", f"    why: {text(why)},",
                  "    mistakes: ["]
        lines += [f"      {text(m.strip()[0].upper() + m.strip()[1:])}," for m in mistakes.split(";")]
        lines += ["    ],", f"    easier: {text(easier)},", f"    harder: {text(harder)},"]
        if care:
            lines.append(f"    care: {text(care)},")
        lines.append("  ),")
    lines += ["};", "", "const planInfo = <String, PlanInfo>{"]
    for key, (who, week, onward, care) in PLAN_INFO.items():
        lines += [f"  'plan-{key}-0001': PlanInfo(", f"    who: {text(who)},",
                  f"    week: {text(week)},", f"    onward: {text(onward)},"]
        if care:
            lines.append(f"    care: {text(care)},")
        lines.append("  ),")
    lines += ["};", ""]
    pathlib.Path("lib/core/catalog/catalog_texts.dart").write_text("\n".join(lines))
    print(len(exercises), "exercises,", len(plans), "plans,", len(items), "items")


main()
