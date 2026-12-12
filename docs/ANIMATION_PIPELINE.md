# Animation pipeline

The [awakened animation audit](AWAKENED_ANIMATION_AUDIT.md) records the roster, current clips, and generation queue. The [authored art reference](AUTHORED_ART_PIPELINE.md) explains base sheets and their sidecar geometry.

## Generate and review

1. In Pixel Studio MCP, find the project, the character, and its approved directional base. Inspect the reference image and confirm its silhouette, equipment, stance, camera, and canvas against the game.
2. Preview the plan against the live catalog and worker. Use the configured ChatGPT subscription profile, Preserve Native Detail, and the approved source view. Check the compiled prompt in full and verify the destination, digest, frame grid and cost. The first Kai sheets use a 4×3 grid of 256×224 cells. A character may rotate through the pose while the camera and intended attack direction stay fixed.
3. Submit the exact preview digest and retain the job ID. Check the terminal state and provider accounting before considering another attempt. Each clip has at most two submissions. Save raw sheets and keep revisions non-destructive.
4. Inspect the candidate at native size and battle scale. Check anatomy, equipment continuity, pose ordering, transparency, full silhouettes, pivots and contact, including rows where the sheet slicer could pick the wrong cell. Use native-detail reprocessing, ground alignment, frame edits and retiming locally. Choose contact and recovery by reviewing the motion. Use interpolation only when it improves the silhouette.
5. Import the selected candidate with its source revision, native cell geometry, grid width, pivot or verified alignment, frame durations, and zero-based release pose. Keep damage and reaction cues on the existing contact timeline. Keep baked energy to a minimum so the stage can place trails, pulses and lighting at the resolved hit location.

## Battle validation

Test normal and awakened basics and Arts, transformation, and idle through the existing command and presentation paths. Use Awaken plus the Art in the same command to exercise the awakened Art override. Capture both modes and repeat a basic across two turns, then verify expiry returns to the normal presentation. Test small and large enemies, front and rear positions, more than one party size, and contrasting lighting. Check Compatibility and ANGLE where available and use the same setup for frame-time, GPU and texture measurements. Keep captures and profiler output under the ignored build directory.

Run the presentation smoke, combat parity smoke and static project validator. Use a clean project copy when local Godot AI or recorder add-ons trigger validation warnings. Keep the original game-action definitions, state, save data and combat tests as the authority for mechanics.
