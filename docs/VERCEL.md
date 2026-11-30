# Import Crestbound Duelists into Vercel

Import the GitHub repository in Vercel and give the Vercel GitHub app access to it. Select the repository root. The committed `vercel.json` sets the framework to **Other**, runs `bash tools/build_mobile_preview.sh`, and publishes `build/web`. No environment variables or prebuilt export need to be committed.

For the combat preview, use the `crestbound-combat-vercel-preview` branch. If Vercel imports a different production branch first, select this branch when creating a preview deployment. The build installs Pillow, downloads Godot 4.3 and its single-threaded Web templates from the official release, rebuilds the overworld atlases, validates the project, then exports the game. The first build downloads the full Godot export template archive.

When the deployment is Ready, open its URL in a WebGL 2 browser and wait for the title screen. Check **Quick Battle** to verify the combat preview. If the build fails, open its build log. The script prints Godot import errors before attempting the export.

For a local export from a clean checkout, run `bash tools/build_mobile_preview.sh` from the repository root. Serve the resulting `build/web` directory over HTTP to test the game.
