# Combat design audit — part 2
Companion to COMBAT_DESIGN_AUDIT_DEC_2026.md. Design only, no runtime changes. Numerical values and unapproved suggestions are provisional.

## Resonance
User favours FFVII ATB-inspired spendable 0–100 gauge, earned through actions and Crest behaviour. Multiple learnable Arts at different costs; saving should have situational value. Explore 25/40/60/80/100 costs, two equipped Arts alongside four ordinary moves. Existing full-gauge +10% damage retained as candidate. Awakening versus Arts opportunity cost unresolved; explore 100 RS activation, Crest-specific transformation, whether Arts remain free/enhanced. Preserve Assassin Siphon Edge healing and Neutral Wayfarer's Bow evasion; reassign if justified. Reduce redundant lifesteal.
Candidate Art pools:
- Warrior: War Cry, Undercut Sweep, Blade Tempest, Reckoning, Heaven Splitter.
- Assassin: Phantom Step, Siphon Edge, Thousand Cuts, Death's Mark, Final Silence.
- Mage: Mana Ward, Fireball, Frost Prison, Arcane Sanctuary, Meteorfall.
- Sorcerer: Soul Drain, Black Lightning, Petrification, Abyssal Curse, Cataclysm.
- Guardian: Bastion, Aegis Rebuke, Retribution, Unbreakable, Last Fortress.
- Neutral: Equilibrium, Wayfarer's Bow, Resonant Shift, Mirror Break, Convergence.
Crest modifiers should use shared effects rather than hand-authoring every combination.

## Status effects
User likes flat damage Burn/Bleed (physical access including Warrior), probabilistic Pokémon-paralysis-like Petrification for about two turns with reduced incoming damage (Mage/Sorcerer), escalating Poison, Frostbound reducing evasion and speed.
Provisional: Bleed 4 HP/round for 3; Burn 5 HP/round and -15% ATK for 2; Poison 2/4/6/8% max HP escalating linearly (consider cap/boss scaling; exponential alternative not preferred); Petrified 35% action failure, 50% incoming damage reduction, 2 rounds; Frostbound -15% SPD and half evasion effectiveness, 3 rounds. Hex strips/prevents buffs; Wounded reduces healing; Exposed vulnerability; Severed blocks RS generation; Rejected blocks Awakening. Beneficial Evasive, Deflecting, Barrier, Regenerating, Unyielding, Riposte, Braced, Resonant, Awakened. Silence/Marked backlog. Same status refresh rather than stack; poison escalation persists on refresh; temporary petrification reapplication resistance; individual boss resistance; end-round DOT; cleansing. Explore percentage stat stages +/-15% per stage, cap +/-3, separate SPD tuning. All exact values provisional.

## Damage and elements
User supports physical vs special/arcane split, hybrid attacks for Guardian/Neutral/Unsettled, modest elemental weaknesses, weapon boons and innate elemental weapons/resistance.
Physical ATK vs DEF; Arcane MAG vs RES; Hybrid candidate 0.7*max(Dphys,Darc)+0.3*min(Dphys,Darc), where each uses existing compressed formula with equal power. Test specialist advantage and hybrid versatility. Guardian DEF/RES scaling attacks candidate.
Separate category, weapon property (Edge/Impact/Pierce candidate), and element (Fire/Ice/Thunder/Water/Earth/Wind/Light/Dark). Steel as material candidate. Typical weakness 1.2, resist .85, exceptional 1.3/.75; avoid multiplicative hard counters. Automata weak Thunder, humans potentially Fire, armour Impact/Thunder, stone Impact/Water, undead Light/Fire, flame enemies Water/Ice, spectral Light. Author per enemy; poison resistance is status resistance not elemental damage.
Boons temporarily add elemental weapon damage (candidate 10% additional component, 3 rounds; elemental portion benefits from affinity). One active infusion, temporary override innate element candidate. Elemental resistance via equipment/wards. Example weapons Emberfang Fire Edge, Winter's Fang Ice Edge, Stormbreaker Thunder Impact, Dawnshard Light Hybrid. No assets created.
## Stagger
User agrees retain provisional buildup/payoff mechanic. Candidate gauge 0–100, normal attack +15, weakness +35, guard break +50; define overlap, decay, duration, payoff, boss/solo scaling, player applicability and interaction with existing immediate Stagger/telegraph delays. Aim Observe → Prepare → Break → Unleash. Test short duels and party encounters; no final numbers approved.
## Next
Brace, defensive actions, positioning, then equipment/progression, AI, boss design, pacing/presentation. Preserve simultaneous commitment, soft counters, solo viability and Chapter 1 spirit deferral. No simulations or implementation performed.
