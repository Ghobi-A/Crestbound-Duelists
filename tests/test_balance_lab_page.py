"""The browser build of the Balance Lab has to work from its own zip, with nothing else around."""

import json
import re
import subprocess
import sys
import zipfile

import pytest

from balance_lab import build as lab

pytest.importorskip("streamlit")

# Runs the app with Streamlit's own test client and reports what a visitor would see.
RUN_APP = """
import json, sys
from streamlit.testing.v1 import AppTest
app = AppTest.from_file(sys.argv[1], default_timeout=60).run()
app.button[0].click().run()
print(json.dumps({
    "errors": [e.value for e in app.exception],
    "warnings": [w.value for w in app.warning],
    "tabs": [t.label for t in app.tabs],
    "metrics": {m.label: m.value for m in app.metric},
}))
"""


@pytest.fixture(scope="module")
def page(tmp_path_factory):
    out = tmp_path_factory.mktemp("page")
    lab.build(out)
    return out


def run_app(folder):
    result = subprocess.run(
        [sys.executable, "-c", RUN_APP, str(folder / lab.ENTRYPOINT)],
        cwd=folder, capture_output=True, text=True, timeout=180,
    )
    assert result.returncode == 0, result.stderr[-2000:]
    return json.loads(result.stdout.strip().splitlines()[-1])


def test_the_zip_alone_runs_the_app(page, tmp_path):
    with zipfile.ZipFile(page / "app.zip") as archive:
        archive.extractall(tmp_path)

    seen = run_app(tmp_path)

    assert seen["errors"] == [] and seen["warnings"] == []
    assert len(seen["tabs"]) == 5
    # Missing data would not raise: the app falls back to a dash or a zero.
    assert seen["metrics"]["Simulations per matchup"] != "—"
    assert int(seen["metrics"]["Regression test functions"]) > 0
    assert any("win rate" in label for label in seen["metrics"]), "the live duel did not run"


def test_page_options_follow_the_app(page):
    html = (page / "index.html").read_text(encoding="utf-8")
    assert "STLITE_" not in html
    assert html.count(f"@stlite/browser@{lab.STLITE_VERSION}/") == 2

    options = json.loads(re.search(r"mount\((\{.*\}), root\)", html).group(1))
    assert options["entrypoint"] == "streamlit_app.py"
    assert options["streamlitConfig"]["theme.primaryColor"] == "#2a78d6"


def test_browser_packages_cover_the_app_requirements():
    names = lambda lines: {re.split(r"[=<>~!]", line)[0].strip().lower() for line in lines}
    lines = (lab.REPO_ROOT / "requirements.txt").read_text(encoding="utf-8").splitlines()
    required = names(line for line in lines if line.strip() and not line.startswith("#"))
    assert required - {"streamlit"} == names(lab.PACKAGES)
