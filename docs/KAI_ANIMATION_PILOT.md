# Kai Warrior attack pilot

The pilot branches from HD-2D commit `0c6d289`. It uses Kai Warrior's original
sheet and sidecar for the default presentation. To compare the recovered attack,
launch Godot 4.7.2 from the repository root with the recorder:

```text
Godot --path game --fixed-fps 60 res://scenes/tools/battle_recorder.tscn -- --kai-attack-pilot --quick --class=warrior --encounter=civara_assessment_warrior --script=power --every=1 --max-frames=170 --out=<absolute-directory> --preset=medium
```

Remove `--kai-attack-pilot` for the baseline. The pilot intercepts Kai Warrior's
generic attack animation only. Kai's authored move-specific clips still take
precedence. The recorder drives the normal battle menus and uses unseeded combat
RNG, so compare captures by action cue and contact pose.

## Local art pipeline

Pixel Studio's repository importer reads matching PNG and JSON sidecars.
Its local Git source reflects committed content, while its local directory
source includes working-tree files. Its native-detail mode skips palette
quantisation and grid reduction. Revision comparison shows the reference,
raw and processed frames with pivot and ground overlays. Reprocessing and
restoring a revision use the saved provider image and require zero new
generations. The Godot exporter packages approved revisions and can emit
Crestbound drop-in PNG and JSON pairs for compatible clips. This pilot reads
the unapproved r2 strip directly from the local blob catalog to preserve its
review status.

Codex CLI reports a ChatGPT sign-in outside the sandbox. The session exposes
the built-in image tool, and OpenAI lists Images 2.6 for ChatGPT and Codex.
The tool exposes no per-call backend model identifier. This pilot used zero
new image generations and zero paid API calls.

## Animation audit

Across 28 cast sidecars, idle is 4–8 frames at 5 fps, attack is 1–8 at
14 fps, and 9 sheets supply awakening, with 6–7 frames at 12 fps. Some
attack and reaction states rely on presentation tweens around a single pose.
Kai's eight-frame idle chiefly moves the cloak. His original eight-frame
attack builds a clear overhead silhouette, but allocates its final frame to
contact, leaving the return to idle to the lunge tween. The original blade
reaches the edge of its contact cell. The two bespoke moves have more room
after contact. His six-frame awakening combines a small pose change with
baked red effects, in addition to the runtime aura and floor-light cue.

Pixel Studio revision `rev_bb6a7cc4c3a44196925777d6e026642d` is a candidate
with six 256×224 cells, 80 ms per source frame, pivot (124, 216), and no
authored events. The committed PNG is its exact processed strip. The runtime
retimes the poses against the original attack's contact index 7 at 14 fps,
using Kai's fractional (123.5, 216) anchor and existing body scale. It
shares the original sprite node, rim shader, stage lighting, camera and
hit-stop. The attack data and damage events come from the regular battle
runtime.

Live captures show a readable sword draw, forward reach, flame contact and
lowered-blade follow-through. The face, armour and cape read as Kai at battle
scale. The opaque silhouette stays within two source texels of the original
ground line. The boots shift laterally between authored poses, and the
existing lunge slides both fighters through screen space. The flame overlaps
the existing impact slash at contact, producing two competing arcs. Keep
this revision opt-in. A production take needs planted feet and a clean
blade layer so the flame can be timed and lit separately. Idle, Crest Art
and awakening artwork are outside this first pilot.

## Verification

Godot AI MCP connected to the editor and launched Quick Battle with a live
runtime helper. The frame-exact pilot review used the rendered recorder.
The clean project passed static validation, the presentation smoke and
combat parity (216 damage cases and 54 replays). The local uncommitted
add-ons trigger the static scanner's resource-string and delimiter checks.

The 600-frame recorder run on the RTX 2070 used Medium, no image writes and
disabled vsync. These are one-run wall-clock observations in milliseconds.

| Renderer | Baseline mean / p95 | Pilot mean / p95 |
| --- | --- | --- |
| OpenGL Compatibility | 1.94 / 3.82 | 1.93 / 3.72 |
| ANGLE / D3D11 | 2.23 / 4.39 | 2.13 / 3.80 |

Peak reported texture memory increased from 84.15 to 85.90 MB. ANGLE is a
local compatibility check. Web export templates were unavailable.
