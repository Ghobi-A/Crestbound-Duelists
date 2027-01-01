"""Cut the painted battle plates into set pieces for the HD-2D view.

A battle in the HD-2D view is a stage: the plate's floor lies down and what
is painted on it (houses, trees, pillars, statues) stands at its own distance,
so the picture has real depth when the camera moves. From the resting camera
the pieces line up into exactly the plate that was painted.

SETS gives each piece a rough outline and where it stands, in the 320x180
picture. The real edge is found from the paint: a pixel near the outline
belongs to whichever side it looks like. What a piece covered is painted in
from its surroundings, because the camera can now see a little way behind it.

Writes game/assets/battle/backgrounds/sets/<plate>.png (all pieces, packed)
and game/assets/battle/backgrounds/sets/sets.json.

    python tools/build_battle_sets.py [plate ...] [--sheet out.png]
"""
from __future__ import annotations

import argparse
import json
import math
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[1]
PLATES = ROOT / "game/assets/battle/backgrounds"
OUT = PLATES / "sets"
CANVAS = (320, 180)
MARGIN = 9            # plate pixels painted in behind a nearer piece


def _box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def _pillar(x):
    return [(x - 13, 17), (x + 13, 17), (x + 10, 30), (x + 7, 42), (x + 7, 90), (x + 10, 94), (x + 10, 116), (x - 11, 116), (x - 9, 92), (x - 8, 42), (x - 10, 30)]


# stand: the line on the floor that is seen at the painting's own scale.
# floor: where the floor ends and the distance begins; far: tiles to the back.
# pieces, from the back: name, foot (the floor line it stands on) or depth
# (tiles from the lens), outline(s), and glass: windows to cut out of it.
# seal: the gold laid into the floor round this point glows, and flares when a
# foe enters a new phase (Hd2dArena.rouse).
SETS = {
    "greymere_square": {"file": "greymere_square.png", "stand": 121, "floor": 84, "far": 78, "pieces": [
        {"name": "far_trees", "depth": 54, "shape": [[(28, 0), (103, 0), (104, 14), (122, 14), (130, 28), (128, 40), (100, 41), (84, 38), (60, 24), (42, 20), (30, 10)]]},
        {"name": "house_b", "foot": 89, "shape": [[(80, 40), (90, 40), (90, 35), (95, 35), (96, 40), (113, 40), (123, 60), (119, 88), (84, 90), (86, 58)]]},
        {"name": "oak", "depth": 41, "shape": [[(200, 0), (240, 0), (256, 22), (256, 46), (245, 60), (236, 62), (238, 68), (250, 70), (250, 80), (232, 82), (200, 78), (205, 72), (222, 66), (224, 60), (205, 58), (194, 46), (200, 30)]]},
        {"name": "house_right", "foot": 86, "shape": [[(250, 55), (265, 24), (290, 24), (290, 20), (296, 20), (297, 25), (306, 26), (310, 60), (310, 78), (253, 80), (252, 58)]]},
        {"name": "tree_right", "foot": 91, "shape": [[(260, 0), (320, 0), (320, 78), (306, 78), (308, 50), (285, 50), (282, 40), (300, 34), (302, 24), (290, 16), (268, 12)]]},
        {"name": "house_left", "foot": 92, "shape": [[(10, 40), (22, 40), (30, 30), (45, 28), (49, 28), (49, 21), (57, 21), (58, 27), (74, 26), (90, 58), (85, 66), (85, 92), (50, 92), (28, 82), (8, 70), (4, 60)]]},
        {"name": "tree_left", "foot": 95, "shape": [[(0, 0), (48, 0), (46, 8), (30, 8), (22, 18), (40, 28), (46, 40), (34, 46), (16, 40), (8, 46), (4, 60), (0, 66)]]},
        {"name": "well", "foot": 97, "shape": [[(116, 68), (122, 60), (143, 60), (148, 70), (147, 82), (145, 84), (145, 96), (138, 98), (122, 97), (119, 94), (119, 84), (121, 72)]]},
        {"name": "wall_left", "foot": 99, "shape": [[(0, 81), (20, 81), (31, 88), (40, 83), (42, 92), (49, 97), (46, 99), (0, 100)]]},
        {"name": "wall_mid", "foot": 101, "shape": [[(160, 100), (170, 92), (182, 79), (194, 77), (206, 81), (216, 84), (227, 83), (228, 76), (231, 76), (232, 88), (242, 90), (249, 98), (248, 101), (170, 102)]]},
        {"name": "wall_right", "foot": 100, "shape": [[(262, 99), (272, 86), (283, 79), (320, 77), (320, 101), (264, 100)]]},
        {"name": "lamp", "foot": 99, "shape": [[(161, 56), (165, 52), (169, 56), (168, 66), (170, 67), (167, 70), (168, 98), (162, 98), (163, 70), (160, 67)]], "edge": 3},
    ], "lamps": [{"at": (165, 60), "foot": 98, "colour": "warm", "power": 1.0}, {"at": (68, 76), "foot": 95, "colour": "warm", "power": 0.7}, {"at": (38, 75), "foot": 95, "colour": "warm", "power": 0.7}]},
    "forest_road": {"file": "forest_road.png", "stand": 121, "floor": 96, "far": 82, "pieces": [
        {"name": "glade", "depth": 46, "shape": [[(0, 0), (178, 0), (176, 14), (164, 26), (170, 38), (180, 44), (180, 60), (165, 64), (0, 68)]]},
        {"name": "oak", "depth": 39, "shape": [[(176, 0), (260, 0), (258, 10), (240, 14), (243, 26), (236, 34), (246, 42), (246, 50), (255, 44), (264, 50), (270, 62), (264, 72), (175, 68), (172, 54), (186, 42), (200, 40), (206, 30), (196, 16), (180, 10)]]},
        {"name": "tree_right", "depth": 34, "shape": [[(280, 0), (320, 0), (320, 66), (298, 64), (300, 52), (296, 44), (308, 32), (302, 22), (308, 14), (300, 2), (290, 6)]]},
        {"name": "tree_left", "depth": 33, "shape": [[(0, 0), (18, 0), (14, 12), (10, 24), (8, 34), (20, 34), (34, 48), (30, 62), (0, 64)]]},
        {"name": "fence", "foot": 93, "shape": [[(50, 66), (62, 62), (72, 60), (84, 62), (84, 66), (98, 66), (104, 64), (104, 68), (122, 74), (124, 66), (128, 66), (128, 72), (140, 66), (140, 62), (144, 62), (145, 68), (158, 64), (158, 58), (162, 58), (162, 62), (168, 56), (172, 58), (170, 66), (145, 78), (145, 84), (128, 86), (104, 86), (98, 88), (84, 84), (74, 80), (62, 76), (52, 72)]], "edge": 3},
        {"name": "walls", "foot": 98, "shape": [[(0, 60), (20, 64), (34, 66), (40, 70), (60, 74), (72, 84), (82, 86), (96, 92), (92, 99), (0, 103)],
            [(118, 94), (140, 86), (148, 78), (165, 64), (180, 62), (192, 64), (200, 70), (214, 72), (230, 64), (245, 62), (262, 62), (274, 70), (290, 70), (300, 62), (320, 62), (320, 100), (285, 102), (160, 101), (110, 98)]]},
        {"name": "signpost", "foot": 100, "shape": [[(24, 34), (42, 28), (43, 20), (47, 20), (48, 28), (66, 26), (68, 30), (62, 34), (50, 36), (60, 42), (60, 48), (50, 46), (52, 88), (53, 96), (46, 96), (44, 50), (38, 44), (38, 38), (44, 38), (28, 38)]], "edge": 3},
    ], "beams": [{"from": (34, -8), "to": (92, 100), "wide": 26, "foot": 88, "colour": "sun", "strength": 0.16}, {"from": (74, -10), "to": (134, 96), "wide": 20, "foot": 90, "colour": "sun", "strength": 0.13}]},
    "wolf_ridge": {"file": "wolf_ridge.png", "stand": 121, "floor": 98, "far": 88, "pieces": [
        {"name": "ridge", "depth": 60, "shape": [[(140, 60), (165, 52), (180, 48), (200, 46), (212, 40), (222, 24), (226, 40), (232, 34), (242, 14), (246, 34), (256, 16), (262, 2), (268, 30), (276, 20), (284, 2), (290, 22), (292, 8), (300, 26), (303, 0), (310, 22), (320, 14), (320, 60), (290, 50), (262, 56), (240, 60), (220, 72), (200, 74), (170, 72), (150, 64)]]},
        {"name": "cave", "foot": 93, "shape": [[(0, 0), (92, 0), (128, 38), (122, 50), (138, 60), (144, 72), (158, 74), (162, 86), (158, 92), (130, 94), (108, 88), (98, 90), (60, 88), (50, 70), (36, 60), (0, 60)]]},
        {"name": "stump", "foot": 96, "shape": [[(112, 62), (122, 64), (122, 82), (130, 94), (110, 97), (96, 92), (108, 86)]], "edge": 3},
        {"name": "crates", "foot": 100, "shape": [[(202, 84), (210, 90), (222, 84), (222, 82), (232, 82), (233, 90), (240, 84), (250, 80), (248, 92), (246, 98), (236, 98), (232, 102), (216, 102), (208, 98), (196, 98), (204, 94)]], "edge": 3},
        {"name": "tent", "foot": 100, "shape": [[(250, 76), (262, 70), (273, 55), (285, 60), (305, 60), (311, 56), (320, 78), (320, 98), (290, 98), (280, 101), (250, 98), (258, 88), (252, 80)]]},
        {"name": "boulder", "foot": 106, "shape": [[(50, 98), (56, 93), (66, 93), (76, 106), (54, 107)]], "edge": 3},
        {"name": "tree_left", "foot": 111, "shape": [[(8, 0), (66, 8), (66, 12), (44, 18), (40, 22), (34, 44), (26, 70), (26, 92), (34, 100), (38, 92), (42, 80), (36, 46), (40, 46), (46, 66), (52, 82), (52, 92), (48, 98), (30, 108), (46, 116), (20, 118), (0, 114), (0, 92), (14, 76), (22, 46), (24, 34), (10, 6)]]},
        {"name": "chest", "foot": 113, "shape": [[(270, 102), (292, 102), (292, 94), (312, 94), (318, 98), (320, 118), (306, 118), (300, 112), (290, 114), (285, 116), (270, 112)]]},
    ], "mist": [{"foot": 92, "high": 34, "colour": (0.62, 0.74, 0.92), "strength": 0.34}, {"foot": 104, "high": 16, "colour": (0.55, 0.66, 0.84), "strength": 0.18}]},
    "unmarked_grave": {"file": "unmarked_grave.png", "stand": 121, "floor": 98, "far": 84, "pieces": [
        {"name": "far_trees", "depth": 50, "shape": [[(20, 14), (90, 10), (92, 40), (70, 56), (66, 76), (40, 78), (18, 60)], [(140, 24), (200, 26), (206, 50), (228, 40), (232, 60), (260, 60), (264, 82), (150, 82), (120, 76), (122, 66), (150, 60), (150, 40)], [(250, 16), (298, 14), (296, 74), (264, 76), (252, 50)]]},
        {"name": "crow_tree", "depth": 36, "shape": [[(196, 40), (206, 26), (214, 32), (228, 28), (236, 34), (238, 24), (228, 8), (240, 14), (246, 10), (250, 24), (244, 36), (244, 56), (250, 40), (262, 42), (256, 62), (264, 82), (240, 80), (230, 50), (216, 42)]]},
        {"name": "grave", "foot": 99, "shape": [[(92, 60), (98, 54), (106, 54), (110, 60), (116, 80), (140, 82), (164, 88), (176, 98), (150, 101), (90, 97), (80, 90), (96, 84)]]},
        {"name": "thorns", "foot": 106, "shape": [[(12, 56), (30, 56), (44, 70), (60, 80), (76, 90), (100, 102), (130, 110), (100, 112), (40, 110), (14, 90)], [(222, 90), (250, 80), (262, 84), (266, 72), (290, 60), (306, 58), (300, 84), (270, 104), (230, 112), (176, 110), (210, 104)]]},
        {"name": "tree_left", "foot": 114, "shape": [[(0, 0), (62, 0), (74, 10), (40, 14), (20, 28), (14, 38), (56, 26), (60, 30), (38, 38), (50, 42), (14, 42), (12, 56), (14, 86), (30, 102), (46, 112), (34, 118), (0, 118)]]},
        {"name": "tree_right", "foot": 115, "shape": [[(250, 14), (272, 12), (268, 0), (320, 0), (320, 118), (290, 120), (230, 116), (262, 108), (290, 92), (308, 70), (306, 50), (296, 32), (276, 30), (272, 18), (254, 22)]]},
    ], "mist": [{"foot": 90, "high": 40, "colour": (0.72, 0.75, 0.92), "strength": 0.34}, {"foot": 101, "high": 22, "colour": (0.66, 0.68, 0.88), "strength": 0.26}, {"foot": 140, "high": 9, "colour": (0.6, 0.6, 0.8), "strength": 0.16}]},
    "collapsed_stair": {"file": "collapsed_stair.png", "stand": 121, "floor": 96, "far": 46, "pieces": [
        {"name": "arches", "depth": 35, "shape": [[(150, 0), (200, 0), (200, 10), (180, 6), (174, 16), (172, 72), (163, 74), (163, 20)]]},
        {"name": "stair", "foot": 97, "shape": [[(56, 44), (70, 30), (76, 38), (100, 34), (116, 40), (134, 28), (145, 12), (146, 22), (130, 46), (122, 54), (152, 80), (158, 92), (112, 98), (106, 98), (62, 96), (60, 60)]]},
        {"name": "rubble", "foot": 98, "shape": [[(148, 68), (158, 62), (172, 76), (192, 70), (199, 78), (198, 96), (170, 98), (150, 92)]]},
        {"name": "column_a", "foot": 97, "shape": [[(196, 0), (210, 0), (208, 60), (210, 74), (216, 78), (218, 96), (200, 97), (201, 20), (194, 12)]]},
        {"name": "bowl", "foot": 99, "shape": [[(222, 80), (234, 78), (262, 78), (274, 60), (278, 64), (268, 84), (266, 92), (270, 100), (226, 98), (230, 90)]]},
        {"name": "column_b", "foot": 103, "shape": [[(274, 0), (292, 0), (288, 10), (286, 60), (288, 78), (292, 94), (286, 104), (276, 100), (280, 60), (276, 14)]]},
        {"name": "ruin_left", "foot": 103, "shape": [[(8, 0), (22, 0), (20, 44), (14, 84), (24, 92), (24, 68), (34, 66), (50, 98), (34, 104), (0, 104), (0, 84), (8, 40)]]},
        {"name": "ruin_right", "foot": 103, "shape": [[(288, 98), (300, 92), (320, 78), (320, 104), (290, 104)]]},
    ], "lamps": [{"at": (250, 76), "foot": 103, "colour": "warm", "power": 1.3, "fire": True}],
        "beams": [{"from": (92, -6), "to": (128, 104), "wide": 60, "foot": 95, "colour": "dusk", "strength": 0.22}]},
    "drowned_gallery": {"file": "drowned_gallery.png", "stand": 121, "floor": 104, "far": 62, "pieces": [
        {"name": "bridge", "depth": 38, "shape": [[(98, 70), (110, 60), (126, 58), (146, 60), (166, 58), (186, 76), (186, 84), (154, 90), (138, 86), (104, 84)]]},
        {"name": "statues", "depth": 32, "shape": [[(70, 14), (84, 0), (95, 6), (97, 22), (100, 36), (99, 52), (97, 104), (68, 104), (78, 60), (72, 46)], [(212, 30), (218, 14), (218, 4), (228, 0), (232, 12), (240, 18), (240, 44), (232, 58), (244, 90), (230, 104), (212, 104), (214, 60)]]},
        {"name": "columns", "foot": 103, "shape": [[(0, 0), (16, 0), (17, 12), (12, 20), (11, 70), (14, 78), (14, 96), (0, 96)], [(302, 0), (320, 0), (320, 96), (302, 96), (308, 70), (308, 20), (302, 12)]]},
        {"name": "braziers", "foot": 107, "shape": [[(0, 95), (30, 95), (32, 88), (38, 86), (32, 78), (38, 72), (42, 66), (46, 72), (50, 78), (46, 88), (52, 90), (54, 96), (64, 104), (52, 108), (0, 106)],
            [(252, 104), (260, 96), (266, 94), (268, 88), (274, 86), (267, 80), (274, 70), (278, 66), (282, 74), (286, 80), (282, 88), (288, 92), (290, 95), (320, 95), (320, 106), (290, 108), (268, 108)]]},
    ], "lamps": [{"at": (42, 76), "foot": 109, "colour": "crest", "power": 1.3, "fire": True}, {"at": (277, 76), "foot": 109, "colour": "crest", "power": 1.3, "fire": True}],
        "mist": [{"depth": 36, "high": 34, "colour": (0.55, 0.64, 0.84), "strength": 0.34, "foot": 100}, {"foot": 104.5, "high": 16, "colour": (0.45, 0.54, 0.76), "strength": 0.24}]},
    "civara_hall": {"file": "civara_hall.webp", "stand": 124, "floor": 112, "far": 74, "pieces": [
        {"name": "wall", "foot": 112, "shape": [_box(0, 0, 320, 113)], "glass": [_box(54, 25, 73, 88), _box(112, 31, 128, 88), _box(135, 3, 185, 88), _box(192, 31, 208, 88), _box(246, 25, 266, 88)]},
        {"name": "pillars", "foot": 116.5, "shape": [_pillar(18.5), _pillar(99.5), _pillar(220), _pillar(301)]},
    ], "lamps": [{"at": (8, 66), "foot": 116, "colour": "warm", "power": 1.1, "fire": True}, {"at": (311, 66), "foot": 116, "colour": "warm", "power": 1.1, "fire": True}],
        "beams": [{"from": (150, 6), "to": (118, 150), "wide": 34, "foot": 117, "colour": "sky", "strength": 0.10}, {"from": (176, 6), "to": (156, 152), "wide": 28, "foot": 117, "colour": "sky", "strength": 0.08}]},
    "radial_chamber": {"file": "radial_chamber.png", "stand": 125, "floor": 102, "far": 60, "pieces": [
        {"name": "sigil", "depth": 40, "edge": 3, "shape": [[(182, 4), (186, 4), (187, 14), (196, 16), (199, 25), (195, 40), (187, 43), (185, 52), (182, 52), (180, 43), (172, 40), (168, 25), (172, 16), (181, 15)]]},
        {"name": "arcades", "foot": 102.5, "shape": [[(100, 36), (113, 29), (118, 40), (130, 49), (139, 40), (141, 68), (144, 85), (143, 102), (96, 102), (96, 75)], [(229, 74), (234, 70), (240, 81), (250, 72), (262, 72), (268, 91), (262, 102), (229, 102)]]},
        {"name": "urns", "foot": 103, "shape": [[(144, 87), (155, 87), (158, 93), (173, 95), (174, 102), (144, 102)], [(198, 92), (208, 92), (211, 95), (231, 95), (231, 102), (198, 102)]]},
        {"name": "halls", "foot": 106, "shape": [[(0, 0), (106, 0), (102, 19), (104, 57), (101, 79), (100, 92), (110, 102), (92, 104), (30, 108), (0, 108)], [(258, 0), (320, 0), (320, 107), (296, 107), (286, 102), (249, 101), (262, 91), (264, 57), (262, 19)]]},
    ], "mist": [{"foot": 103, "high": 24, "colour": (0.55, 0.64, 0.92), "strength": 0.24}, {"foot": 112, "high": 13, "colour": (0.56, 0.52, 0.86), "strength": 0.16}],
        "lamps": [{"at": (31, 83), "foot": 108, "colour": "warm", "power": 0.9, "fire": True}, {"at": (77, 66), "foot": 106, "colour": "warm", "power": 0.6}, {"at": (293, 83), "foot": 107, "colour": "warm", "power": 0.8, "fire": True}],
        "beams": [{"from": (186, -10), "to": (184, 106), "wide": 46, "foot": 105, "colour": "moon", "strength": 0.16}],
        "seal": {"at": (184, 134), "reach": (190, 58), "colour": "violet", "strength": 1.3}},
}


def load(plate: str) -> np.ndarray:
    """The plate as the game shows it: 16:9, cropped at the sides."""
    image = Image.open(PLATES / SETS[plate]["file"]).convert("RGB")
    width = round(image.height * CANVAS[0] / CANVAS[1])
    left = (image.width - width) // 2
    return np.asarray(image.crop((left, 0, left + width, image.height)))


def outline(shapes, size, scale) -> np.ndarray:
    mask = Image.new("L", size, 0)
    for shape in shapes:
        ImageDraw.Draw(mask).polygon([(x * scale, y * scale) for x, y in shape], fill=255)
    return np.asarray(mask) > 0


def cut(paint: np.ndarray, rough: np.ndarray, open_: np.ndarray, edge: int) -> np.ndarray:
    """The rough outline, moved to where the paint changes."""
    grow = ndimage.generate_binary_structure(2, 1)
    border = np.zeros_like(rough)
    border[[0, -1], :] = border[:, [0, -1]] = True
    inside = ndimage.binary_erosion(rough, grow, iterations=edge, border_value=1) & open_
    wide = ndimage.binary_dilation(rough, grow, iterations=edge) & open_
    outside = ndimage.binary_dilation(rough, grow, iterations=edge * 4) & ~wide & open_
    band = wide & ~inside
    if not inside.any() or not outside.any():
        return rough & open_
    soft = ndimage.gaussian_filter(paint.astype(float), (0.7, 0.7, 0))
    ys, xs = np.mgrid[0:paint.shape[0], 0:paint.shape[1]]
    features = np.dstack([soft / 9.0, (xs / 7.0)[..., None], (ys / 7.0)[..., None]])
    near = cKDTree(features[inside]).query(features[band], k=7)[0].mean(axis=1)
    off = cKDTree(features[outside]).query(features[band], k=7)[0].mean(axis=1)
    mask = inside.copy()
    mask[band] = near <= off * 1.05
    mask = ndimage.median_filter(mask.astype(np.uint8), 3) > 0
    labels, _ = ndimage.label(mask, np.ones((3, 3)))
    keep = np.unique(labels[inside & mask])
    mask &= np.isin(labels, keep[keep > 0])
    return ndimage.binary_fill_holes(mask) & open_ if edge < 5 else mask & open_


def filled(paint: np.ndarray, own: np.ndarray) -> np.ndarray:
    """`paint` with everything that is not `own` painted in from what is."""
    source = ndimage.binary_erosion(own, border_value=1)      # not the mixed pixels of its edge
    source = source if source.any() else own
    colour = np.where(source[..., None], paint, 0).astype(float)
    weight = source.astype(float)
    result, total = colour.copy(), weight.copy()
    for sigma in (1.5, 3, 6, 12, 24, 60, 140):
        blur = np.dstack([ndimage.gaussian_filter(colour[..., c], sigma) for c in range(3)])
        mass = ndimage.gaussian_filter(weight, sigma)
        use = (total < 0.5) & (mass > 0.02)
        result[use] = (blur[use].T / mass[use]).T
        total[use] = 1.0
    grain = ndimage.gaussian_filter(np.random.RandomState(7).normal(0, 1, own.shape), 0.8)[..., None] * 7.0
    return np.where(own[..., None], paint, np.clip(result + grain, 0, 255)).astype(np.uint8)


def build(plate: str):
    layout = SETS[plate]
    paint = load(plate)
    size = (paint.shape[1], paint.shape[0])
    scale = paint.shape[0] / CANVAS[1]
    free = np.ones(paint.shape[:2], bool)
    masks = {}
    for piece in reversed(layout["pieces"]):          # nearest first: it owns its pixels
        rough = outline(piece["shape"], size, scale)
        if piece["name"] == "wall":
            glass = outline(piece["glass"], size, scale)
            r, g, b = (paint[..., c].astype(int) for c in range(3))
            sky = ndimage.binary_closing(glass & (b > 105) & (b - r > 38), iterations=1)
            mask = rough & ~sky & free
        else:
            mask = cut(paint, rough, free, round(piece.get("edge", 5) * scale / 2.13))
        masks[piece["name"]] = mask
        free &= ~mask
    # Specks of background caught between pieces go to the nearest one.
    labels, count = ndimage.label(free)
    sizes = ndimage.sum(free, labels, range(count + 1))
    specks = free & (sizes[labels] < 90)
    owner = np.zeros(free.shape, int)
    for index, piece in enumerate(layout["pieces"], 1):
        owner[masks[piece["name"]]] = index
    nearest = ndimage.distance_transform_edt(owner == 0, return_distances=False, return_indices=True)
    for index, piece in enumerate(layout["pieces"], 1):
        masks[piece["name"]] |= specks & (owner[tuple(nearest)] == index)
    free &= ~specks
    pieces = []
    nearer = np.zeros(paint.shape[:2], bool)
    sheets = {}
    for piece in reversed(layout["pieces"]):
        own = masks[piece["name"]]
        behind = ndimage.binary_dilation(own, iterations=MARGIN) & nearer
        alpha = own | behind
        ys, xs = np.nonzero(alpha)                     # only its own corner of the plate
        near = np.s_[max(0, ys.min() - 4):ys.max() + 5, max(0, xs.min() - 4):xs.max() + 5]
        colour = paint.copy()
        colour[near] = filled(paint[near], own[near])
        sheets[piece["name"]] = np.dstack([colour, alpha.astype(np.uint8) * 255])
        nearer |= own
    base = np.dstack([filled(paint, free), np.full(free.shape, 255, np.uint8)])
    # Pack: the base first, then each piece's box, on shelves.
    boxes = {}
    for name, sheet in sheets.items():
        ys, xs = np.nonzero(sheet[..., 3])
        boxes[name] = (max(0, xs.min() - 1), max(0, ys.min() - 1), min(size[0], xs.max() + 2), min(size[1], ys.max() + 2))
    x, y, shelf = 0, size[1] + 2, 0
    places = {}
    for name in sorted(boxes, key=lambda n: boxes[n][1] - boxes[n][3]):
        x0, y0, x1, y1 = boxes[name]
        if x + x1 - x0 > size[0]:
            x, y, shelf = 0, y + shelf + 2, 0
        places[name] = (x, y)
        x, shelf = x + x1 - x0 + 2, max(shelf, y1 - y0)
    atlas = np.zeros((y + shelf, size[0], 4), np.uint8)
    atlas[:size[1]] = base
    for piece in layout["pieces"]:
        name = piece["name"]
        x0, y0, x1, y1 = boxes[name]
        px, py = places[name]
        atlas[py:py + y1 - y0, px:px + x1 - x0] = sheets[name][y0:y1, x0:x1]
        record = {"name": name, "box": [round(v / scale, 3) for v in boxes[name]], "region": [int(px), int(py), int(x1 - x0), int(y1 - y0)]}
        record["foot" if "foot" in piece else "depth"] = piece.get("foot", piece.get("depth"))
        pieces.append(record)
    data = {"size": [int(atlas.shape[1]), int(atlas.shape[0])], "plate": [int(size[0]), int(size[1])], "stand": layout["stand"], "floor": layout["floor"], "far": layout["far"], "pieces": pieces}
    for key in ("lamps", "beams", "mist"):
        data[key] = layout.get(key, [])
    if "seal" in layout:
        data["seal"] = layout["seal"]
    return paint, masks, Image.fromarray(atlas, "RGBA"), data


def show(paint: np.ndarray, masks: dict, atlas: Image.Image) -> list[Image.Image]:
    """The pieces in false colour, and what is left behind them."""
    tinted = paint.astype(float) * 0.55
    for index, mask in enumerate(masks.values()):
        hue = np.array([math.cos(index * 2.4 + k * 2.09) * 0.5 + 0.5 for k in range(3)]) * 255
        tinted[mask] = tinted[mask] * 0.75 + hue * 0.45
    left = atlas.convert("RGB").crop((0, 0, paint.shape[1], paint.shape[0]))
    return [Image.fromarray(np.clip(tinted, 0, 255).astype(np.uint8)).resize((800, 450)), left.resize((800, 450))]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("plates", nargs="*")
    parser.add_argument("--sheet")
    args = parser.parse_args()
    OUT.mkdir(exist_ok=True)
    records = OUT / "sets.json"
    known = json.loads(records.read_text(encoding="utf-8")) if records.exists() else {}
    shown = []
    plates = args.plates or list(SETS)
    with ProcessPoolExecutor(max_workers=min(4, len(plates))) as pool:
        for plate, (paint, masks, atlas, data) in zip(plates, pool.map(build, plates)):
            atlas.save(OUT / f"{plate}.png", optimize=True)
            known[plate] = data
            print(f"{plate}: {len(masks)} pieces, atlas {atlas.size}")
            if args.sheet:
                shown += show(paint, masks, atlas)
    records.write_text(json.dumps({k: known[k] for k in SETS if k in known}, indent=1) + "\n", encoding="utf-8", newline="\n")
    if args.sheet:
        page = Image.new("RGB", (1600, 450 * (len(shown) // 2)))
        for index, image in enumerate(shown):
            page.paste(image, ((index % 2) * 800, (index // 2) * 450))
        page.save(args.sheet)


if __name__ == "__main__":
    main()
