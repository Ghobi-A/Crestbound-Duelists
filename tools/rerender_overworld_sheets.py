"""Compose overworld sheets for characters re-rendered on Kai's proportions.

Sources (tools/overworld_sources/<name>/) are reviewed PixelLab outputs: a
standing rotation per facing (rot_<facing>.png) and four-frame side walks
(walk_<east|west>_<n>.png). Deterministic; never edits art pixels beyond
alignment and keying.

* Authored NPCs -> game/assets/overworld/<name>.png, the 4x4 magenta-keyed
  layout build_overworld_metadata.py reads: rows down, up, east, west;
  columns idle, left contact, idle, right contact (front and back rows
  repeat the idle pose: NPCs only ever stand). A character without side
  walks stands in every column.
* People who walk beside the player (Kai, Almyra, Hale, Liora) instead bring
  full rows: row_<down|up|east|west>_<n>.png, four frames each, used as they
  are.
* Route trainers -> game/assets/route01/<name>_overworld.png, a 1x4 alpha
  strip (down, up, east, west), with characters.json frame size and foot
  anchor updated to match.
* Civara's townspeople and festival visitors (DRESSED) -> the same 4x4 sheets,
  each one of the figures above in other hair and clothes, so a crowd is not
  made of Greymere's own.

Then run build_overworld_metadata.py and audit_character_scale.py --write.

    python tools/rerender_overworld_sheets.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

from figure_details import embroidered_hood, knights_helm
from recolour import dress

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "tools/overworld_sources"
AUTHORED = ROOT / "game/assets/overworld"
CHARACTERS = ROOT / "game/assets/rework/characters.json"
TRAINERS = {"rowan": "route01_rowan", "squire": "route01_squire", "challenger": "route01_challenger"}
FOOT_MARGIN = 12
MAGENTA = (255, 0, 255)
FACINGS = ("down", "up", "east", "west")


def _dye(rows: tuple, hues: tuple, sats: tuple, values: tuple, hue: float, sat: float, value: float) -> dict:
    """One colour of a figure's hair or clothes, and what it becomes."""
    return dict(rows=rows, hues=hues, sats=sats, values=values, new_hue=hue, sat=sat, value=value)


def _hair(rows: tuple, hue: float, sat: float, value: float) -> dict:
    """Brown and red hair, which skin of the same hue is paler than."""
    return _dye(rows, (2, 29), (0.62, 1.0), (0.05, 0.78), hue, sat, value)


def _cloth(hues: tuple, hue: float, sat: float, value: float, rows: tuple = (0.0, 1.0), sats: tuple = (0.28, 1.0)) -> dict:
    return _dye(rows, hues, sats, (0.06, 1.0), hue, sat, value)


# Name -> (the figure it is drawn from, what is recoloured).
DRESSED = {
    "visitor_lady": ("tamsin", [_hair((0.0, 0.62), 26, 0.42, 0.52), _cloth((95, 150), 288, 0.95, 1.12),
                                _cloth((345, 8), 214, 0.85, 1.15, (0.36, 0.70), (0.55, 1.0))]),
    "visitor_lad": ("gell", [_hair((0.08, 0.36), 38, 0.80, 1.62), _cloth((84, 130), 22, 1.10, 0.92, (0.0, 0.17)),
                             _cloth((44, 66), 350, 1.05, 0.88, (0.34, 0.66), (0.42, 1.0)),
                             _cloth((84, 160), 216, 0.62, 1.05, (0.58, 0.92), (0.15, 1.0)),
                             _cloth((44, 130), 350, 1.05, 0.88, (0.30, 0.42), (0.30, 1.0))]),
    "visitor_lass": ("lena", [_hair((0.0, 0.44), 41, 0.78, 1.52), _cloth((84, 155), 206, 1.15, 1.12)]),
    "hobb": ("rowan", [_hair((0.0, 0.38), 24, 0.34, 0.50), _cloth((178, 222), 350, 1.0, 1.35, sats=(0.35, 1.0))]),
    "visitor_trader": ("merchant", [_cloth((170, 222), 342, 0.95, 1.18, sats=(0.40, 1.0)),
                                    _cloth((12, 48), 40, 0.24, 1.16, (0.0, 0.17), (0.50, 1.0)),
                                    _cloth((29, 48), 40, 0.24, 1.16, (0.17, 0.31), (0.55, 1.0))]),
    "courier": ("gell", [_hair((0.08, 0.36), 20, 0.55, 0.42), _cloth((84, 130), 222, 0.95, 0.78, (0.0, 0.17)),
                         _cloth((44, 130), 222, 0.80, 0.80, (0.34, 0.66), (0.30, 1.0)), _cloth((84, 160), 30, 0.55, 0.80, (0.58, 0.92), (0.15, 1.0))]),
    "farm_hand": ("joey", [_dye((0.0, 0.27), (31, 56), (0.14, 0.75), (0.24, 1.0), 16, 1.30, 0.62),
                           _dye((0.32, 0.70), (18, 28), (0.50, 1.0), (0.05, 0.60), 92, 0.75, 1.05)]),
    "porter": ("garrick", [_dye((0.0, 0.34), (0, 360), (0.0, 0.22), (0.20, 0.95), 22, 3.2, 0.42),
                           _dye((0.24, 0.90), (20, 62), (0.20, 1.0), (0.05, 0.62), 208, 0.85, 1.15)]),
    "autograph_hunter": ("clerk", [_hair((0.0, 0.50), 40, 0.85, 1.75), _dye((0.34, 0.86), (335, 20), (0.25, 1.0), (0.05, 0.55), 188, 0.95, 1.35)]),
    "festival_goer": ("registrar", [_dye((0.28, 0.95), (205, 262), (0.18, 1.0), (0.05, 0.80), 12, 1.25, 1.85)]),
    "lock_keeper": ("provisioner", [_dye((0.0, 0.34), (2, 29), (0.62, 1.0), (0.05, 1.0), 34, 0.16, 1.25), _cloth((84, 165), 26, 0.90, 0.85, (0.30, 0.92)),
                                    _dye((0.34, 0.64), (28, 66), (0.04, 0.40), (0.35, 1.0), 212, 1.30, 0.84)]),
    "kitchen_boy": ("joey", [_dye((0.0, 0.27), (31, 56), (0.14, 0.75), (0.24, 1.0), 24, 0.80, 0.36),
                             _dye((0.32, 0.70), (18, 28), (0.50, 1.0), (0.05, 0.60), 206, 0.35, 1.45)]),
    "small_boy": ("gell", [_hair((0.08, 0.36), 36, 0.75, 1.45), _cloth((84, 130), 50, 0.95, 1.20, (0.0, 0.17)),
                           _cloth((44, 130), 188, 0.85, 1.0, (0.34, 0.66), (0.30, 1.0))]),
    "visiting_duelist": ("squire", [_cloth((30, 56), 164, 0.85, 0.80, (0.28, 0.90), (0.45, 1.0)),
                                    _dye((0.0, 1.0), (0, 360), (0.0, 0.30), (0.20, 1.0), 28, 4.2, 0.74)]),
    "off_duty_duelist": ("challenger", [_cloth((48, 95), 216, 1.0, 1.05, (0.18, 0.96), (0.15, 1.0)), _cloth((4, 24), 46, 0.90, 1.15, (0.34, 0.80), (0.60, 1.0))]),
    "belgrave_officer": ("danfor", [_cloth((195, 240), 354, 0.95, 0.90, (0.20, 1.0), (0.30, 1.0)),
                                    _dye((0.0, 0.22), (0, 360), (0.0, 0.26), (0.10, 1.0), 32, 2.0, 0.62)]),
    "hall_attendant": ("city_guard", [_cloth((195, 240), 334, 0.75, 0.78, (0.20, 0.95), (0.25, 1.0)), _dye((0.24, 0.92), (36, 58), (0.35, 1.0), (0.20, 1.0), 40, 0.22, 1.10),
                                      _dye((0.0, 0.24), (0, 360), (0.0, 0.26), (0.12, 1.0), 42, 3.4, 0.92)]),
    "yard_steward": ("orrin", [_cloth((195, 240), 142, 0.75, 0.72, (0.20, 1.0), (0.30, 1.0)),
                               _dye((0.0, 0.62), (0, 360), (0.0, 0.26), (0.16, 1.0), 30, 1.8, 0.66)]),
    "card_child": ("child", [_cloth((340, 18), 206, 0.80, 1.10, (0.0, 0.17), (0.50, 1.0)),
                             _cloth((340, 18), 206, 0.80, 1.10, (0.39, 0.70), (0.55, 1.0)),
                             _dye((0.05, 0.42), (8, 40), (0.30, 0.90), (0.04, 0.42), 30, 1.15, 2.4)]),
    "laundress": ("senna", [_dye((0.0, 0.36), (36, 66), (0.12, 0.60), (0.15, 1.0), 16, 1.35, 0.56),
                            _dye((0.30, 0.54), (0, 45), (0.40, 1.0), (0.04, 0.46), 205, 0.95, 1.55),
                            _dye((0.54, 0.93), (8, 40), (0.30, 1.0), (0.06, 0.62), 352, 0.62, 1.10)]),
    "lodge_keeper": ("silas", [_dye((0.0, 0.60), (0, 360), (0.0, 0.17), (0.30, 1.0), 28, 1.6, 0.66),
                               _dye((0.24, 0.93), (8, 42), (0.30, 1.0), (0.05, 0.60), 96, 0.66, 1.06)]),
    # Ferris's torch, lit with Crest-fire.
    "lamplighter": ("ferris", [_dye((0.0, 1.0), (14, 46), (0.20, 0.80), (0.05, 0.66), 218, 1.05, 1.08),
                               _dye((0.0, 0.52), (0, 70), (0.30, 1.0), (0.66, 1.0), 202, 0.80, 1.05)]),
    "orsolo_agent": ("hale", [_dye((0.18, 0.88), (200, 262), (0.12, 1.0), (0.05, 0.80), 342, 1.15, 1.45)]),
    "traveller": ("seller", [_dye((0.0, 0.18), (25, 55), (0.18, 1.0), (0.10, 1.0), 96, 0.75, 0.52),
                             _dye((0.20, 0.62), (195, 240), (0.18, 1.0), (0.08, 1.0), 24, 0.95, 0.80),
                             _dye((0.60, 0.86), (8, 45), (0.25, 0.645), (0.05, 0.50), 212, 0.42, 1.25)]),
    # The two who came for the ridge, as their portraits and battle sprites
    # have them: a hooded cutter in violet and gold, a knight in dark steel.
    "ridge_cutter": ("stranger", [_dye((0.0, 1.0), (15, 75), (0.08, 0.80), (0.05, 0.50), 276, 1.05, 1.30)]),
    "hired_sword": ("squire", [_dye((0.0, 1.0), (0, 360), (0.0, 0.26), (0.10, 1.0), 345, 0.45, 0.72),
                               _dye((0.28, 1.0), (30, 52), (0.55, 1.0), (0.30, 1.0), 300, 0.12, 0.30),
                               _dye((0.28, 1.0), (4, 32), (0.35, 1.0), (0.05, 1.0), 24, 0.62, 0.58)]),
}
# Painted on after the colours: trim, faces and helmets (figure_details.py).
DETAILS = {"ridge_cutter": embroidered_hood, "hired_sword": knights_helm}


def _load(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGBA"))


def _anchor(rgba: np.ndarray) -> tuple[float, int]:
    """Torso centre x (head and body, ignoring striding legs) and foot y."""
    ys, xs = np.nonzero(rgba[:, :, 3] >= 128)
    top, bottom = ys.min(), ys.max()
    upper = ys < top + (bottom - top) * 0.6
    return float(xs[upper].mean()), int(bottom)


def _place(cell: int, rgba: np.ndarray) -> np.ndarray:
    out = np.zeros((cell, cell, 4), np.uint8)
    cx, foot = _anchor(rgba)
    dx, dy = round(cell / 2 - cx), cell - FOOT_MARGIN - foot
    h, w = rgba.shape[:2]
    ys, xs = np.mgrid[0:h, 0:w]
    tx, ty = xs + dx, ys + dy
    ok = (tx >= 0) & (tx < cell) & (ty >= 0) & (ty < cell) & (rgba[:, :, 3] > 0)
    out[ty[ok], tx[ok]] = rgba[ok]
    return out


def body_extent(rgba: np.ndarray) -> int:
    """Head-to-foot height of the body, ignoring thin shafts (a raised spear,
    a torch handle, sparks): the top is the first row at least ~4% of the
    image wide."""
    opaque = rgba[:, :, 3] >= 128
    counts = opaque.sum(axis=1)
    body_rows = np.flatnonzero(counts >= max(6, rgba.shape[1] * 0.04))
    return int(np.flatnonzero(counts)[-1] - body_rows[0] + 1)


def _rescale(rgba: np.ndarray, factor: float) -> np.ndarray:
    if abs(factor - 1.0) < 0.01:
        return rgba
    h, w = rgba.shape[:2]
    size = (max(1, round(w * factor)), max(1, round(h * factor)))
    return np.asarray(Image.fromarray(rgba, "RGBA").resize(size, Image.LANCZOS))


def match_facings(rot: dict, walks: dict | None = None) -> tuple[dict, dict]:
    """PixelLab's rotations come back at slightly different scales per facing,
    so a character grew up to ~2 display px when turning. Scale every facing
    (with its walk frames) uniformly to the front view's body height."""
    target = body_extent(rot["south"])
    rot = dict(rot)
    walks = {side: list(frames) for side, frames in (walks or {}).items()}
    for facing in ("north", "east", "west"):
        factor = target / body_extent(rot[facing])
        rot[facing] = _rescale(rot[facing], factor)
        if facing in walks:
            walks[facing] = [_rescale(frame, factor) for frame in walks[facing]]
    return rot, walks


def _rows(folder: Path) -> dict:
    """Four walking frames per facing. Each row is scaled as one to the
    front view's standing height, so the stride keeps its own rise and fall."""
    rows = {facing: [_load(folder / f"row_{facing}_{i}.png") for i in range(4)] for facing in FACINGS}
    target = body_extent(rows["down"][0])
    return {facing: [_rescale(frame, target / body_extent(frames[0])) for frame in frames]
            for facing, frames in rows.items()}


def _frames(name: str) -> dict:
    if name in DRESSED:
        base, steps = DRESSED[name]
        detail = DETAILS.get(name, lambda frame, _facing: frame)
        return {row: [detail(np.asarray(dress(Image.fromarray(frame, "RGBA"), steps)), row) for frame in frames]
                for row, frames in _frames(base).items()}
    folder = SOURCES / name
    if (folder / "row_down_0.png").exists():
        return _rows(folder)
    rot = {facing: _load(folder / f"rot_{facing}.png") for facing in ("south", "north", "east", "west")}
    if not (folder / "walk_east_0.png").exists():
        rot, _ = match_facings(rot)
        return {row: [rot[facing]] * 4 for row, facing in zip(FACINGS, ("south", "north", "east", "west"))}
    walks = {side: [_load(folder / f"walk_{side}_{i}.png") for i in range(4)] for side in ("east", "west")}
    rot, walks = match_facings(rot, walks)
    picked = {side: _contacts(rot[side], walks[side]) for side in ("east", "west")}
    return {"down": [rot["south"]] * 4, "up": [rot["north"]] * 4,
            "east": [rot["east"], picked["east"][0], rot["east"], picked["east"][1]],
            "west": [rot["west"], picked["west"][0], rot["west"], picked["west"][1]]}


def _small(rgba: np.ndarray, size: int = 24) -> np.ndarray:
    # The walk audit compares frames at display size; so does this choice.
    placed = _place(max(rgba.shape[:2]), rgba).astype(float)
    placed[placed[:, :, 3] < 128] = 0
    return np.asarray(Image.fromarray(placed[:, :, :3].astype(np.uint8)).resize((size, size), Image.BOX), float)


def _height(rgba: np.ndarray) -> int:
    ys = np.nonzero(rgba[:, :, 3] >= 128)[0]
    return int(ys.max() - ys.min() + 1)


def _contacts(idle: np.ndarray, frames: list) -> tuple:
    """The two walk frames whose legs differ most (left and right contact),
    among pairs that keep the idle pose's height within a display pixel."""
    limit = _height(idle) / 24.0 * 1.2
    best, best_score = (frames[0], frames[2]), -1.0
    for i in range(len(frames)):
        for j in range(i + 1, len(frames)):
            if max(abs(_height(f) - _height(idle)) for f in (frames[i], frames[j])) > limit:
                continue
            score = float((np.abs(_small(frames[i]) - _small(frames[j])).max(-1) > 40).mean())
            if score > best_score:
                best, best_score = (frames[i], frames[j]), score
    return best


def _cell(frames) -> int:
    extent = 0
    for image in frames:
        ys, xs = np.nonzero(image[:, :, 3] >= 128)
        extent = max(extent, xs.max() - xs.min() + 24, ys.max() - ys.min() + FOOT_MARGIN + 24)
    cell = int(np.ceil(extent / 8) * 8)
    # The first renders share one 256 px cell; figures drawn smaller get a cell
    # that fits, so every body fills its frame the way Kai's does.
    return 256 if 232 < cell < 256 else cell


def build_authored(name: str) -> None:
    frames = _frames(name)
    cell = _cell([f for row in frames.values() for f in row])
    sheet = np.zeros((cell * 4, cell * 4, 4), np.uint8)
    for row, facing in enumerate(FACINGS):
        for column, image in enumerate(frames[facing]):
            sheet[row * cell:(row + 1) * cell, column * cell:(column + 1) * cell] = _place(cell, image)
    # Hard alpha onto the magenta key the authored sheets and shader use.
    rgb = np.where(sheet[:, :, 3:4] >= 128, sheet[:, :, :3], np.array(MAGENTA, np.uint8))
    Image.fromarray(rgb.astype(np.uint8), "RGB").save(AUTHORED / f"{name}.png", optimize=True)


def build_trainer(name: str, record: dict) -> None:
    folder = SOURCES / name
    rot, _ = match_facings({facing: _load(folder / f"rot_{facing}.png") for facing in ("south", "north", "east", "west")})
    frames = [rot[facing] for facing in ("south", "north", "east", "west")]
    cell = _cell(frames)
    strip = np.concatenate([_place(cell, image) for image in frames], axis=1)
    Image.fromarray(strip, "RGBA").save(ROOT / "game" / record["atlas"].removeprefix("res://"), optimize=True)
    record["frame_size"] = [cell, cell]
    record["foot_anchor"] = [cell // 2, cell - FOOT_MARGIN]


def main() -> None:
    characters = json.loads(CHARACTERS.read_text())
    for folder in sorted(p for p in SOURCES.iterdir() if p.is_dir()):
        if folder.name in TRAINERS:
            build_trainer(folder.name, characters["characters"][TRAINERS[folder.name]]["overworld"])
        else:
            build_authored(folder.name)
    for name in DRESSED:
        build_authored(name)
    CHARACTERS.write_text(json.dumps(characters, indent=2) + "\n")


if __name__ == "__main__":
    main()
