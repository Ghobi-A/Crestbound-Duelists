# Performance report

Windows 11, RTX 2070, Godot 4.7 (GL Compatibility), 1280x720, frame cap off,
150 frames per scene. Measured on `0f1b4b7` plus the leak fix, before the
painted conversations were added; those add one small texture per speaker and
were not profiled separately.

| Measure | Baseline | After | Budget at 60 fps |
| --- | --- | --- | --- |
| Median frame | 0.86 to 2.94 ms | 0.60 to 2.04 ms | 16.7 ms |
| 99th percentile frame | up to 7.7 ms (Greymere), 3.8 ms elsewhere | up to 3.26 ms | 16.7 ms |
| GPU time | up to 1.5 ms | up to 1.37 ms | 16.7 ms |
| Draw calls | 15 to 173 | 15 to 194 | |
| Memory | not compared | 47 to 57 MB | |
| Textures | not compared | 37 to 127 MB | |
| First load of Greymere | 1384 ms | 1492 ms | |
| First battle | 853 ms | 819 ms | |
| Other loads | | 91 to 259 ms | |

**Reading it.** There is a large margin on this machine. The two first-load
pauses are the only waits a player will notice; the 0.1 s difference on
Greymere is within run-to-run noise. The Choir is the heaviest battle.

**Leak.** Each visit to a dry Court room left one node behind. After the fix,
eight laps of the world left none, and memory stayed at 104.4 to 104.5 MB. The
new check in `world_smoke.gd` fails on the old code (2 rooms) and passes now.

**Exit warnings.** Test runs report 8 to 14 resources still in use when the
program closes. This happens at exit only and does not grow during play.

**Not measured.** The web build, integrated graphics, and long sessions with a
person playing. Test the web build first: it is the only export configured.
