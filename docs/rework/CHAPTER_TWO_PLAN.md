> **Superseded on 22 December 2026** by [`docs/CHAPTER_02_STORY.md`](../CHAPTER_02_STORY.md). Kept for reference.

# Chapter Two plan (provisional)

> Status: **provisional design only.** Nothing here is canon, code or data yet. This is
> built from the threads `docs/STORY_OUTLINE.md` holds for after Chapter One, and it
> does not change the protected documents (`docs/LORE_BIBLE.md`,
> `docs/STORY_OUTLINE.md`, `docs/GAME_DESIGN_FOUNDATION.md`). Where this page and
> those documents disagree, they win.

## Where Chapter One leaves Kai

- **Status:** Kai is bonded, and the Civara assessment has classified him. He holds a Crest
  he can barely steer, two Arts' worth of Resonance habits, and one Awakening that comes
  when it chooses.
- **Relationships:** Almyra and Hale have fought beside him. Silas has not yet asked about
  dreams.
- **Optional:** if the player found The Rejected, Kai also carries Defy Rejection and a
  question nobody answered.

## Chapter Two in one line

Kai goes to the **Duelist Trial**. He expects a tournament and finds a licensing machine.
He meets **Rin**, loses to Rin cleanly, and learns the fundamentals he skipped. In a Riven
exercise that goes wrong, he hears **"Still?"**. Afterwards he talks with a polite
stranger who turns out to be **Cassian Clave**.

## Beats

| # | Beat | Playable content | Outline source |
|---|---|---|---|
| 1 | **Leaving Greymere.** Silas, Gell and Joey see Kai off. Lena gives him a practical gift. | Short town epilogue and a road scene | Kai's relationships |
| 2 | **Arrival and registration.** Officials and candidates; the Accord explained as paperwork rather than as a speech. | A hub district (see Areas) | Trial: licensing |
| 3 | **Phase I, Qualification.** Separate tests: fundamentals, Crest control, Entity compatibility, a Riven-response drill. Kai is weak at drill answers and strong when the drill breaks. | Four solo trial encounters with stated rules (see Encounters) | Phase I |
| 4 | **Rin.** Rin meets Kai at his first formal assessment and is right about him. Their first real duel is a **clean Rin win**: Kai forces one adjustment and still loses. | A scripted loss that tracks one clever play | Rin |
| 5 | **Training.** Kai accepts the criticism. | The tutorial for the second Art (see Mechanics) | Rin: "he trains" |
| 6 | **Phase II, Cohort.** Assigned teams; class mix matters. | 2v2 and 3v3 cohort fights, plus pre-battle positioning drills | Phase II |
| 7 | **Crest memories.** A fragment between fights, framed through Kai's class lens. | One short vignette, written six ways | Crest memories |
| 8 | **The uncontrolled incident.** A controlled Riven exercise escalates; the Entity looks at Kai and says **"Still?"**. Kai, Rin and the cohort fight for real, and Rin protects the others first. | A set-piece boss with a protect objective for the other candidates | First uncontrolled incident |
| 9 | **Cassian.** Away from the investigators, a composed stranger gives Kai useful advice and an argument he can follow. No reveal. | A dialogue scene with no fight | Cassian: first contact |
| 10 | **Phase III opens.** Cumulative scoring is introduced. The chapter ends on Almyra's reaction when Kai mentions the stranger. | A cliffhanger scene | Cassian: Almyra |

Silas's question about dreams can land in beat 1 or beat 10. Either way, Kai withholds the answer at first.

## Areas

- **Trial grounds (hub):** registration hall, candidate quarters, training yard, notice
  board for the cumulative standings. Same overworld rules as Greymere: walkable, with NPCs
  and `show_if` states that change as the phases advance.
- **Qualification halls:** four small rooms, one per Phase I test, reused for Phase II drills.
- **Containment field:** the Riven exercise arena, staged twice: controlled, then broken.
- **The road out of Greymere:** a short Route 01 continuation. The grave stays where it is.

Location names wait on `LOCATION_BIBLE.md` (Belgrave, Veritas and Solharbor belong to
Act II, so the Trial venue needs its own approved name).

## Encounters (first pass)

| Encounter | Shape | Objective | Teaches |
|---|---|---|---|
| Fundamentals test | 1v1 | `defeat_all` in a move-count limit | Brace and Riposte timing |
| Crest-control test | 1v1 | Hold Resonance in a band for N rounds | Spending Arts instead of hoarding |
| Entity compatibility | 1v1 with a trial Entity | `defeat_all` | Bonded Entity basics |
| Riven-response drill | 1v2 | `defeat_target` | Telegraphs and target priority |
| Rin, first duel | 1v1 | Scripted loss; the result screen records the adjustment | Losing without failing the chapter |
| Cohort rounds (×3) | 2v2, 3v3, 2v3 | Mixed | Class mix and positioning |
| The "Still?" Entity | 3v1 with protected candidates | `survive_assault`, then `defeat_all` | Everything; uses a boss gauge Art (see below) |

Every shape is already supported by the variable-size engine. None needs a fixed party
size.

## Mechanics that build on Arts and Awaken

1. **Second Art.**
   - Each class unlocks a second `slot: art` move in training (beat 5), so a Kai can carry two Arts.
   - Same data shape as today: `resonance_cost`, `awakened` override.
   - Pairing a cheap Art with an expensive one makes gauge management a real choice.
2. **Entity Arts.**
   - A bonded Entity contributes one Art that spends the Kai's gauge.
   - Data: `granted_art` on the entity, appended by `create_unit` the way `art_move` is today.
3. **Boss gauges as a language.**
   - The Crestless `resonance_gain` gauge shipped with this pass (Old Blood, Final Verse, Unmaking).
   - It becomes the standard tell for big Chapter Two enemies.
   - The "Still?" Entity's Art could answer Kai's Awakening directly.
4. **Trial scoring.**
   - The cumulative standings read existing battle results: rounds, HP left, Riposte count and Arts used.
   - It needs no new combat rules; it is a results-screen and save-data feature.

Each needs Python/Godot parity, tests and seeded sims, the same as the Arts did.

## Assets (first pass)

- **Characters:** Rin overworld and battle sheets (one class), plus 3–4 cohort candidates, an official, and Cassian (overworld only).
- **The "Still?" Entity:** a large battle sheet with idle, attack, hit, the recognition beat and dissolve.
- **Tiles and backgrounds:** trial grounds tileset, registration hall interior, training yard, qualification hall, and the containment arena in two states.
- **Music:** a trial hub theme, a cohort battle theme, and the incident theme. Rin gets a short motif.
- **SFX:** ElevenLabs cues for the second Arts and the Entity, through the existing cue list.

## Open questions for you

1. **Rin's class**, and whether Rin later joins the party for real or only as a guest.
2. **The Trial venue's name and nation.**
3. **Second Arts:** one fixed second Art per class, or a choice of two?
4. **Mara Vale:** `docs/LORE_BIBLE.md` lists her as the protagonist's parent who worked with
   Cassian. The current outline names Kai rather than Aren and never mentions her. Should
   that thread stay, and if so, does Chapter Two hint at it?
