# Crestbound Duelists

**A tested Monte Carlo balance laboratory powering an original Godot
tactical RPG.**

### ▶ [Launch the interactive Balance Lab](https://ghobi-a.github.io/Crestbound-Duelists/balance-lab/)
### ▶ [Play the browser build](https://ghobi-a.github.io/Crestbound-Duelists/) — Chapter One, or Quick Battle in one click, no install

[Read the technical case study](docs/ARCHITECTURE.md)
· [Browse the source](https://github.com/Ghobi-A/Crestbound-Duelists)

**Technical highlights:** 500+ regression tests · YAML-driven game data ·
Monte Carlo simulation (100,000 battles per matchup) · three AI decision
policies · stateful Nash/maximin analysis · a Python party-battle engine
that the Godot runtime replays event for event · a playable Godot 4
opening chapter

---

Human Duelists bind themselves to **Crests** (fragments of a dead god)
and **Bonded Entities**, creating distinct class builds, abilities,
awakenings, and team compositions. Battles are variable-size Duelist
encounters (1v1 duels, 2v2 partnerships, 3v3 party fights, asymmetric
ambushes) decided by initiative, cooldowns, Brace, Hex, pre-battle
positioning, Resonance, and Crest awakening — not by moving on a grid.

---

## What this repository is

| Layer | Status | What it does |
|-------|--------|--------------|
| **Balance Lab** (Python) | Stable, tested | Combat engine, Monte Carlo simulation, AI policies, stateful Nash/maximin analysis, YAML-driven game data, JSON export |
| **Game Client** (Godot 4) | Vertical slice v0.1 | Chapter One, about 50 minutes: Greymere, Route 01 and its optional boss, the Hollow Court dungeon, Civara and the class choice, with story scenes, a field menu, saves and Quick Battle (`docs/VERTICAL_SLICE_SPEC.md`) |

**What it was:** a stochastic combat simulation and decision-system
case study (that work is preserved and corrected — see
[Simulation findings](#simulation-findings) below).

**What it is becoming:** an original tactical RPG (design:
`docs/GAME_DESIGN_FOUNDATION.md`, world: `docs/LORE_BIBLE.md`,
story: `docs/STORY_OUTLINE.md`).

---

## Architecture

```text
data/*.yaml  ──▶  loaders.py (validate)  ──▶  combat engine + simulations
     │                                              │
     │                                              ▼
     │                                    tests / balance reports
     ▼
export_game_data.py  ──▶  exports/*.json + game/data/*.json  ──▶  Godot client
```

One source of truth: the YAML in `data/`. The Godot client hardcodes
no balance values. Details: `docs/ARCHITECTURE.md` and
`docs/DATA_PIPELINE.md`.

## Running the Python side

```bash
pip install -r requirements-dev.txt   # app + tests + notebook/Nash toolchain

python -m pytest              # regression suite
python balance_report.py      # quick balance target diagnostics
python main.py --quick        # reduced simulation suite (~10s)
python main.py                # full suite, 10k sims per matchup (about ±1 point)
python nash.py                # stateful game-theoretic analysis
python export_game_data.py    # export JSON for the game client
```

## Running the Balance Lab web app

```bash
pip install -r requirements.txt   # lean runtime deps only
streamlit run streamlit_app.py
```

`streamlit_app.py` has five tabs: a **Live Duel** simulator that runs the
real engine on request (100–5,000 battles, cached), the **Balance
Matrix** heatmap and ranked class win rates, an **AI Policy Comparison**
with the Nash agreement check, a **Chapter One** encounter overview, and
the **Engineering Architecture** walkthrough.

The published copy runs that same file in the visitor's browser with
[stlite](https://github.com/whitphx/stlite), so there is no server to
keep awake. `balance_lab/build.py` packs it with the engine and data, and
the Godot web workflow publishes it next to the game.

The expensive figures come from a committed snapshot rather than being
computed per page load:

```bash
python tools/generate_snapshot.py              # 100k sims per matchup
python tools/generate_snapshot.py --sims 5000  # quick local refresh
```

Matchups run in parallel across every CPU. Each one draws its own random
stream from the seed (default `--seed 42`) and its own name, so the result
is the same on any number of `--workers`. The
stateful Nash rollout receives the same explicit seed and restores the
caller's random state after analysis, so the committed analytical payload
is reproducible rather than merely statistically similar.

`.github/workflows/balance-snapshot.yml` validates combat changes on pull
requests. On `main` it reruns the full suite, regenerates YAML-derived
exports for the Godot client, validates the Godot project, prints the fast
balance diagnostics, regenerates the production balance snapshot, and
commits changed generated outputs.

## Running the game

**In the browser:** [ghobi-a.github.io/Crestbound-Duelists](https://ghobi-a.github.io/Crestbound-Duelists/)
— no install. From the title screen:

- **New Game** — Chapter One, *The Crest at Greymere*: the opening movie,
  a morning in Greymere, Route 01 (three duels, an ambush, and Old
  Greymaw's den if you can find it), the inspection and the collapse, the
  Hollow Court, the custody choice, and Civara, where you choose the class
  Kai stabilises. About 50 minutes; credits and an end-of-demo screen
  follow.
- **Continue** — appears once a compatible save exists.
- **Quick Battle** — pick any class, a Bonded Entity and a challenge (a
  same-class duel, Old Greymaw, the Sealed Choir, a 3v3 skirmish). It
  never touches the story save.
- **Settings** — volume per channel, the graphics preset, and World view:
  HD-2D (the default) or the painted 2D map.
- **Credits**, **Watch Opening** and **Controls**.

In the field, **X/Esc** opens the menu: party, status, loadouts, Crests,
Bonded Entities, the bag, the journal of main and side quests, settings
and saving.

Controls: WASD/arrows to move, **Z/Enter/Space** to interact/confirm,
**X/Esc** to cancel. Party setup: Up/Down select, Left/Right toggle
front/back row, Z swap/confirm. A dismissible onboarding panel explains
controls and the objective the first time you enter Greymere, and
battle basics the first time you enter a battle. Battle rules:
`docs/BATTLE_SYSTEM.md`; setup details: `docs/GODOT_SETUP.md`.

**Chapter One** is data: conversations with choices and story effects
(`game/data/dialogue/chapter_one.json`), stage-gated maps built by
`tools/build_greymere_world.py` and its modules (`greymere_story_world.py`,
`route_01_world.py`, `hollow_court_world.py`, `civara_world.py`), and
encounters in `data/encounters.yaml`. The design, encounter roster and
balance results are in `docs/VERTICAL_SLICE_SPEC.md`; new story material is
recorded as provisional canon in `docs/rework/CHAPTER_ONE_PROVISIONAL_CANON.md`;
music cues and the prompts for missing tracks are in `docs/MUSIC_MANIFEST.md`.

**Locally (Godot editor):**

Run `python tools/materialize_overworld_v2.py` before opening Godot. This also
applies the reviewed PixelLab side-walk source strips to the runtime atlases;
CI and Web export run the same deterministic asset step.

1. Install **Godot 4.7-stable** (https://godotengine.org/download).
2. Open `game/project.godot` in the editor and press **F5**.

**Web export:** `game/export_presets.cfg` defines a single "Web" export
preset — single-threaded (`variant/thread_support=false`, no
Cross-Origin-Opener/Embedder-Policy headers required), the project's
Compatibility (`gl_compatibility`) renderer, a fixed 1280×720 (16:9)
canvas, and a custom loading shell (`game/web/shell.html`).
`.github/workflows/godot-web-deploy.yml` builds and publishes it to
GitHub Pages on pushes to `main` that touch the game or deploy workflow.
The build output (`build/web/`) is generated, not committed.

## Data workflow

```text
Edit YAML → run tests → run simulations → export JSON → launch Godot
```

Every combat number the game uses (class stats, move powers, accuracy,
Brace multiplier, damage variance, Crest passives and awakenings)
lives in `data/*.yaml`, is validated by `loaders.py`, is testable by
simulation, and reaches the game only through `export_game_data.py`.

---

## The combat system

Six asymmetric classes — Warrior, Mage, Assassin, Guardian, Neutral,
Sorcerer — each with exactly three moves:

| Slot | Identity |
|------|----------|
| **Basic** | Reliable, repeatable (100% accuracy, no cooldown) |
| **Signature** | Class-defining tactical action (debuffs, buffs, Hex) |
| **Gambit** | High-impact, higher-risk (more power, less accuracy) |

| Mechanic | v2.3 implementation |
|----------|---------------------|
| Damage | `power × 2·ATK/(ATK+DEF) × U(0.85, 1.0)`, minimum 1 |
| Speed | `SPD + U(0,20)` initiative; gaps ≥20 are deterministic |
| Brace | `1.15×` relevant DEF/RES; defence-break Signatures punch through it |
| Hex | Blocks dedicated buff moves, strips active positive stat mods, suppresses new positive stat changes |
| Cooldowns | Signature/Gambit cooldown 1 means unavailable for the next decision round |
| Stat decay | Temporary modifiers expire after 3 turns |

v2.2 fixed the structural mechanics; v2.3 rebalances the **naked class
chassis** around a longer tactical horizon. Every class now has exactly
**260 non-HP stat points**, while HP is tuned separately by archetype. Basic
power is 15–16, Signature power is 11–13 plus a stronger rider, and Gambits
sit at 22–25 with 70–80% accuracy. Every Gambit still has higher raw
`power × accuracy` EV than its class Basic; cooldown, miss variance and
secondary costs create the trade-off.

| Class | HP | ATK | DEF | MAG | RES | SPD | Non-HP | Role |
|-------|---:|----:|----:|----:|----:|----:|-------:|------|
| Warrior | 96 | 70 | 68 | 34 | 40 | 48 | 260 | Physical bruiser |
| Mage | 96 | 30 | 38 | 78 | 66 | 48 | 260 | Magical artillery |
| Assassin | 94 | 70 | 46 | 28 | 48 | 68 | 260 | Fast striker / initiative control |
| Guardian | 104 | 44 | 70 | 44 | 66 | 36 | 260 | Defensive anchor |
| Neutral | 100 | 56 | 46 | 56 | 50 | 52 | 260 | Adaptive generalist |
| Sorcerer | 94 | 32 | 44 | 76 | 48 | 60 | 260 | Fast disruptive caster |

### v2.3 balance targets

The fast report treats these as diagnostic targets before Crests or Bonded
Entities are allowed to perturb the baseline:

- average normal 1v1: **6–8 rounds**
- average class win rate: **47–53%**
- ordinary matchup: preferably inside **40/60**
- intentional hard counter: allowed toward roughly **30/70**
- no accidental matchup beyond **75/25**
- global Basic usage: roughly **35–50%**
- Signature usage: roughly **25–35%**
- Gambit usage: roughly **15–30%**
- no individual move above **55–60%** under a competent policy
- most close/mid speed matchups remain probabilistic; only large archetypal
  gaps become deterministic

Crests and Bonded Entities are deliberately **not** used to compensate for
class imbalance at this stage. They should become controlled perturbations
around a known baseline once the six-class chassis is stable.

On top of this, the RPG layer adds **Crests** (behaviour-altering
passives, per-crest **Resonance** gains, and earned awakenings) and
**Bonded Entities** — same class, different Crest/Entity,
meaningfully different unit. Encounters are data-defined
(`data/encounters.yaml`) and may be 1v1, 2v2, 3v3, or asymmetric;
the battle engine, UI, and AI scale to whatever the data declares.

## Simulation findings

The original research question was: *when does stochastic execution force
optimal strategies to become mixed?*

The v2.1 implementation answered that question with the single-turn matrix

```text
A[i,j] = E[damage_A(move_i)] - E[damage_B(move_j)]
```

but that matrix is separable: `A[i,j] = f(i) - g(j)`. Each player's action
therefore does not change the value of the opponent's action. The old result
that all 15 matchups produced pure equilibria was consequently **not evidence
that execution stochasticity rules out mixed play**; the payoff definition
itself largely guaranteed independent pure best responses except at ties.

That earlier result is still useful in a narrower form:

> Execution stochasticity alone does not create mixed strategies when the
> analysed payoff is immediate, expected-damage-only and action-separable.

v2.2 fixes the research model. `nash.py` now estimates a seeded three-round
state-action game by forcing each joint opening action pair and rolling the
real transition system forward:

```text
s_t = (HP, cooldowns, buffs, debuffs, Hex, initiative, Brace, ...)
Q(s_t, a_i, a_j) ≈ seeded finite-horizon rollout utility
```

That makes the 3×3 payoff matrix genuinely interaction-dependent: Armor
Break changes the value of Brace and later physical actions; Cripple changes
initiative; Fortify changes future mitigation; Hex removes/suppresses buffs;
and cooldown use changes the future action set. `nash.py` reports a
**separability residual** alongside maximin strategy entropy so mixed policies,
when found, are empirical rather than structurally impossible.

The committed `results/recruiter_snapshot.json` is regenerated from the new
model after balance changes land on `main`; use that snapshot rather than an
old v2.1 headline for current matchup conclusions.

## Repository structure

```text
Crestbound-Duelists/
├── data/                  # YAML source of truth (classes, moves, config,
│                          #   crests, entities, encounters, terrain,
│                          #   objectives, narrative)
├── models.py combat.py ai.py simulation.py nash.py main.py
├── loaders.py rpg_models.py export_game_data.py balance_report.py
├── streamlit_app.py       # Balance Lab web app (Streamlit entrypoint)
├── balance_lab/           # packs that app to run in the browser
├── .streamlit/config.toml # app theme
├── requirements.txt       # lean runtime deps for the Balance Lab
├── requirements-dev.txt   # + pytest, scipy, notebook toolchain
├── results/               # committed recruiter_snapshot.json (precomputed)
├── tests/                 # pytest regression suite
├── exports/               # generated JSON (build artifact, committed)
├── game/                  # Godot 4 client (scenes, scripts, exported data,
│                          #   original pixel art and presentation layer)
├── tools/                 # Godot validation, art generation, analytics
├── docs/                  # architecture, design, battle, lore and story docs
└── analysis.ipynb         # original data-science notebook
```

## License

MIT — see `LICENSE`.

### Compare balance runs in a notebook

Run `python balance_report.py --sims 500 --policy greedy --seed 42 --csv matchups.csv`
with a new output filename. Each row records one class pair, the policy, seed,
simulation count and raw wins for class A. Divide `wins_a` by `simulations` to
get its win fraction. Record the Git revision with your CSV to reproduce the
same engine and YAML configuration. The console report uses the same battles.
