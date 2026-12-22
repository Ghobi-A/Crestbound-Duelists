# Chapter Two readiness

**Recommendation: not yet. Start after five things, most of them small.** No
Chapter Two work has begun.

| # | Before starting | Why it cannot wait | Who |
| --- | --- | --- | --- |
| 1 | Decide the Protect Joey fix (backlog 1) | It sets how much a player may be worn down between rests, which every later chapter inherits | You decide, then hours |
| 2 | Decide how early fights teach choice (backlog 3) | Same rule for every new enemy | You decide, then a day |
| 3 | Defeat clips for bosses (backlog 2) | New bosses will be made with the same method, so settle it once | PixelLab candidates, you choose |
| 4 | Decide how grand Civara looks (backlog 4) | Chapter Two starts there | You decide |
| 5 | Five first-time players, with sound (backlog 6) | No one new has played it | You arrange |

## Ready to build on

- Story, quests, flags, saves and scene changes: 7 of 8 final-build runs finished and the eighth was stopped by the difficulty trap; none hit a crash or a lost objective, and 146 quit-and-continue cycles lost nothing.
- Interface system and guide (`docs/UI_STYLE_GUIDE.md`): new screens need no new styling.
- Conversations: a new speaker needs one picture and no code.
- Tests: 642 automated tests, 9 in-game checks, a whole-chapter driver and a performance probe.

## Will not scale as it is

- Interiors come from one kit, so another town would look like Greymere.
- Riven encounters share one entrance line and one arrival.
- Levels exist but the design document says they do not. Settle the intended level range before tuning Chapter Two enemies.
- Four pull requests are open (bloom and corners, audio cues, soundtrack, Civara registry). Merge or close them first, or Chapter Two starts on a line that conflicts with them.
