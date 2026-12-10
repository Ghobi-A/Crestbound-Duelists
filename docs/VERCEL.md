# Import Crestbound Duelists into Vercel

Import the GitHub repository in Vercel and give the Vercel GitHub app access to it. Select the repository root. The committed `vercel.json` sets the framework to **Other**, runs `bash tools/build_mobile_preview.sh`, and publishes `build/web`. No environment variables or prebuilt export need to be committed.

The default `main` branch builds the game. During import, choose **Other** if Vercel suggests **Python** based on the repository’s analysis scripts. If the project already exists with the Python preset, set **Framework Preset** to **Other** in its Build and Deployment settings and deploy the latest commit on `main`. The build installs Pillow, downloads Godot 4.7 and its single-threaded Web templates from the official release, rebuilds the overworld atlases, validates the project, then exports the game. The first build downloads the full Godot export template archive.

When the deployment is Ready, open its URL in a WebGL 2 browser and wait for the title screen. Check **Quick Battle** to verify that the game is playable. If the build fails, open its build log. The script prints Godot import errors before attempting the export.

For a local export from a clean checkout, run `bash tools/build_mobile_preview.sh` from the repository root. Serve the resulting `build/web` directory over HTTP to test the game.
