"""Package the Balance Lab to run in the visitor's browser, without a Streamlit server.

Writes a folder containing one page and one zip. The page starts stlite (Streamlit on
WebAssembly), unpacks the zip and runs the unmodified ``streamlit_app.py`` from it. The Godot web
workflow publishes that folder next to the game.

    python balance_lab/build.py build/web/balance-lab
    python -m http.server --directory build/web/balance-lab    # then open http://localhost:8000
"""

from __future__ import annotations

import ast
import json
import sys
import tomllib
import zipfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
ENTRYPOINT = "streamlit_app.py"
# What the app reads at runtime. The tests are only counted, for the headline figure.
DATA_PATTERNS = ("data/**/*.yaml", "results/recruiter_snapshot.json", "tests/test_*.py")

# Pinned so an upstream release cannot change the published page. This stlite bundles Streamlit
# 1.69.0 and supplies NumPy, pandas and PyYAML itself; Plotly is fetched from PyPI.
STLITE_VERSION = "1.16.0"
PACKAGES = ("numpy", "pandas", "pyyaml", "plotly==7.3.0")


def app_modules() -> list[str]:
    """The entrypoint and every repo-root module it imports, directly or through another."""
    found: set[str] = set()
    queue = [ENTRYPOINT]
    while queue:
        name = queue.pop()
        if name in found:
            continue
        found.add(name)
        for node in ast.walk(ast.parse((REPO_ROOT / name).read_text(encoding="utf-8"))):
            if isinstance(node, ast.Import):
                imported = [alias.name for alias in node.names]
            elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
                imported = [node.module]
            else:
                continue
            candidates = (f"{module.split('.')[0]}.py" for module in imported)
            queue += [candidate for candidate in candidates if (REPO_ROOT / candidate).is_file()]
    return sorted(found)


def bundle_files() -> list[str]:
    """Every file the zip carries, as paths relative to the repository root."""
    data = {path for pattern in DATA_PATTERNS for path in REPO_ROOT.glob(pattern)}
    return app_modules() + sorted(path.relative_to(REPO_ROOT).as_posix() for path in data)


def page_html() -> str:
    config = tomllib.loads((REPO_ROOT / ".streamlit" / "config.toml").read_text(encoding="utf-8"))
    options = {
        "entrypoint": ENTRYPOINT,
        "requirements": list(PACKAGES),
        "archives": [{"url": "./app.zip", "format": "zip", "options": {}}],
        "streamlitConfig": {
            **{f"theme.{key}": value for key, value in config["theme"].items()},
            "client.toolbarMode": "viewer",  # hides Streamlit's own Deploy button
        },
        "disableProgressToasts": True,  # the page shows a single message instead
    }
    template = (Path(__file__).parent / "page.html").read_text(encoding="utf-8")
    return template.replace("STLITE_VERSION", STLITE_VERSION).replace(
        "STLITE_OPTIONS", json.dumps(options)
    )


def build(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out / "app.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        for name in bundle_files():
            archive.write(REPO_ROOT / name, name)
    (out / "index.html").write_text(page_html(), encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: python balance_lab/build.py OUTPUT_FOLDER")
    build(Path(sys.argv[1]))
    print(f"Balance Lab page written to {sys.argv[1]} ({len(bundle_files())} files packed)")
