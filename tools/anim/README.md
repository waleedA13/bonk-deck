# Player animation clips (#158)

Our 11 hand-keyed R15 clips for the slot table in issue #158: Fall, Land, FireBlaster, FireSniper,
ReloadBlaster, ReloadSniper, FlinchFront, FlinchBack, FlinchLeft, FlinchRight and CardPlay. Idle, Walk,
Run and Jump come from the LihFolk Asset Pack and are not built here (its files never go in this repo).
Dodge stays procedural (`DodgeLean`).

Nothing here is game code. Each clip is a JSON file in `clips/`; the tools turn it into a
`KeyframeSequence` file that Studio and Open Cloud accept.

## Build and check

```sh
python tools/anim/build_clips.py          # writes tools/anim/out/<Slot>.rbxmx (git-ignored)
python tools/anim/check_clips.py          # exit 1 if any clip breaks a rule
python -m unittest discover -s tools/anim -p "test_*.py"   # specs for the two tools
```

Python 3 standard library only. `check_clips.py` reads the built `.rbxmx` files back, so it checks what
would be uploaded. It fails if:

- priority, loop, length or the keyed joints differ from the slot table (`SLOT_TABLE` in the script);
- the last keyframe is not named `End`, or a looping clip does not end on its first pose;
- the Pose tree is not the R15 chain;
- any keyed joint turns more than 100 degrees from rest, or a hip more than 80 (Capy's belly tears past
  about 90);
- the Head part centre moves more than 0.2 studs from rest on any keyframe or in-between (server head zone,
  `src/server/Combat/CombatConfig.luau`). Joint pivots come from the default R15 block rig, listed in
  `rig.py` with where they were measured;
- on a grounded clip that keys the legs (Land), a foot centre rises more than 0.06 studs above rest on any
  keyframe or in-between, or slides more than 0.02 studs sideways. The hips stay at HipHeight while a clip
  plays, so a deep knee bend lifts the feet and the character hovers, and a planted foot that moves sideways
  skates. Upper-body clips skip this, and so does Fall (it plays in the air).

## Clip format

```json
{
	"name": "FlinchFront", "length": 0.28, "loop": false, "priority": "Action4",
	"joints": ["UpperTorso", "Head"],
	"keyframes": [
		{ "time": 0, "ease": "linear", "poses": {} },
		{ "time": 0.033, "name": "Snap", "ease": "linear", "poses": { "UpperTorso": { "rot": [8, 0, 0] } } },
		{ "time": 0.28, "poses": {} }
	]
}
```

- `joints` are R15 part names (the Pose names). Only these are keyed; their parents are written as
  Weight 0 placeholders, so lower-priority tracks (walk and run legs under a reload) still show.
- `rot` is degrees `[x, y, z]` in `CFrame.Angles` order, in the parent part's axes. `pos` (studs) is
  optional. A keyed joint left out of a keyframe is at rest there.
- `ease` is how joints move from this key to the next: `linear`, `hold`, `in`, `out` or `inout`
  (CubicV2). Elastic and Bounce are refused because they overshoot past the checked poses.
- Signs on the R15 rig (character faces -Z): shoulder +X raises the arm forward, right shoulder +Z and
  left shoulder -Z swing the arm out, elbow +X bends it. Waist and neck +X lean back, +Z lean left, +Y turn
  the right shoulder forward. Hip +X lifts the thigh, knee -X bends it, ankle +X lifts the toes.
- Waist pitch or roll moves the head about 0.04 studs per degree, so bigger torso moves need the neck to
  counter them. Waist twist (+Y) does not move the head centre.

FadeIn, FadeOut and the reload playback speed (`Length / remaining`) are set by the code that plays
the tracks, not stored in these files.

## Preview in Studio

1. In Studio, right-click `ServerStorage`, choose **Insert from File...** and pick
   `tools/anim/out/<Slot>.rbxmx`. Add an R15 dummy with **Avatar > Rig Builder > Block (R15)**.
2. Start a playtest (**Run** is enough) and paste this in the command bar:

```lua
local seq = game.ServerStorage.FireBlaster
local anim = Instance.new("Animation")
anim.AnimationId = game:GetService("KeyframeSequenceProvider"):RegisterKeyframeSequence(seq)
local track = workspace.Rig.Humanoid.Animator:LoadAnimation(anim)
track:Play()
```

The registered id only works in that session. On the first preview, also confirm two things the docs do not
state: that a key's easing shapes the motion to the next key, and that Weight 0 parent Poses leave the
lower-priority tracks alone.

## Upload

Only after the person's OK, and only to the Risotto Games group (237084865), never a personal account:
Open Cloud Assets API, `assetType` Animation, the `.rbxmx` as `model/x-rbxm`,
`creationContext.creator.groupId` 237084865. If Open Cloud refuses a file made outside Studio, insert it in
Studio and use **Save to Roblox...** with the group as creator. Put each id in
`src/shared/Animation/AnimationIds.luau` with its `source` line.

## Known limits

- Land keys only hips and legs (no Root), so the head never moves and the pelvis stays at HipHeight. The
  squash is therefore small: the knees pop about 0.15 studs forward and 0.09 out and the toes turn out
  15 degrees, with the feet planted (foot centres at most 0.03 studs up and 0.012 sideways; `check_clips.py` fails a grounded clip past 0.06 up or 0.02 sideways). It plays only for a landing at 4 studs/s or slower along the ground (`AnimationRules.LandMaxGroundSpeed`): on a running landing the run's legs carry it, since Land keys the legs at Action and would freeze them mid-stride.
  Check it still reads as a squash in Studio; a bigger one needs a LowerTorso dip, which changes the
  "legs" layer.
- Block forearms are 1 stud deep, so where the reload hands meet in front of the belly the forearms
  touch the torso by up to about 0.1 studs (no overlap check yet).
