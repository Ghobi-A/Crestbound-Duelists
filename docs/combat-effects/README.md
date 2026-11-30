# Crestbound combat effects

Start with one hero move per class: Armor Break, Shield Bash, Lethal Edge, Arcane Bolt, Voidfire and Wild Card. Review those six in Godot before making the other twelve.

- [Triangle Strategy](https://www.nintendo.com/au/news-and-articles/ten-tactical-tips-for-triangle-strategy-tm/) uses positioning and follow-up attacks to make the geometry of an exchange matter. Keep the attacker, target and direction of contact readable in Crestbound's wide shot.
- [Octopath Traveler II](https://www.square-enix-games.com/en_US/news/octopath-traveler-ii) distinguishes routine actions from Boost and Latent Power. Give basics compact cues and reserve camera emphasis and larger effects for gambits and awakenings.
- [Final Fantasy Brave Exvius](https://press.na.square-enix.com/NEW-VERSIONS-OF-FINAL-FANTASY-VII-REMAKE-UNITS-JOIN-FINAL-FANTASY-BRAV) uses character-specific CG Limit Bursts. Take the idea of a distinctive wind-up and payoff and express it with Crestbound's own poses, palette and camera.
- [Resonance of Fate](https://store.steampowered.com/app/645730/RESONANCE_OF_FATEEND_OF_ETERNITY_4KHD_EDITION/) is a reference for directional movement across the arena, especially for Assassin and Neutral.

Use the existing idle sprite as the identity reference. Preserve the silhouette, weapon hand, costume, facing and feet anchor. Start with four poses at source fidelity where the chosen PixelLab mode supports the reference size, then refine anticipation and recovery around the keyed contact. The class source art is 256 × 224. PixelLab's [Pro workflow](https://www.pixellab.ai/docs/tools/animate-with-text-pro) supports references up to 256 × 256, while the [documented v1 text-animation endpoint](https://api.pixellab.ai/v1/docs) uses 64 × 64. Use the original-resolution workflow for production poses.

Keep sprite motion, VFX and audio on separate tracks. Godot owns travel and target reactions. Anchor screen-space effects to the weapon or target and trigger the hit transient on the contact event, including for ranged attacks. Use one sound transient for one resolved hit. Preview against the Choir theme, at 1× speed and at the game's native render size.

The prompts use [ElevenLabs Sound Effects v3](https://elevenlabs.io/docs/api-reference/text-to-sound-effects/convert), one-shot mode, with a starting prompt influence of 0.45. Durations are generation lengths, not animation delays. Trim leading silence and audition each clip before export. If a clip combines a wind-up and a hit, split them when needed so Godot can align the hit exactly. Use separate pre-contact or contact samples for misses, blocks and on-hit playback where appropriate.

- [Warrior](warrior.md)
- [Guardian](guardian.md)
- [Assassin](assassin.md)
- [Mage](mage.md)
- [Sorcerer](sorcerer.md)
- [Neutral](neutral.md)
