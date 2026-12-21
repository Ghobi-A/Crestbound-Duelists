from tools import slice_balance as sb


def test_slice_includes_grave_and_uses_cast_formations():
    assert sb.slice_encounters().count("the_rejected") == 1
    for eid in ("court_sealed_choir", "the_rejected"):
        builds = sb.kai_builds(eid)
        assert {k for k in sb.CLASSES if builds[k]["position"] == "back"} == {"mage", "sorcerer"}
    assert builds["unsettled"]["crest_id"] != builds["neutral"]["crest_id"]


def test_zero_and_perfect_samples_still_have_uncertainty():
    assert sb.wilson_interval(0, 20) == [0, 0.1611]
    assert sb.wilson_interval(20, 20) == [0.8389, 1]
