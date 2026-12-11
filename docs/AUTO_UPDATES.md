# Home · macOS icon and automatic updates

This is one macOS app, using the stable bundle identifier `work.lucascruz.home` and the single installation path `~/Applications/Home.app`.

## First install

1. Extract `Home-macOS.zip` completely.
2. Double-click `Install-Home.command`. It installs or replaces the same `Home.app`, locally re-signs the custom icon on macOS, and registers a per-user LaunchAgent.
3. Drag `~/Applications/Home.app` to the Dock once. On subsequent updates the installed path and bundle identifier remain unchanged.

The per-user updater checks GitHub Releases every 6 hours. It installs an update only when Home is *not* running, checks a SHA-256 sidecar file, compares version numbers, validates the bundle identifier and verifies the code signature before replacement. The updater keeps an immediate rollback copy during the swap and writes a history file to `~/Library/Application Support/HomeSweetHome/updater/history.log`.

**Important:** Automatic updates do not work until a public GitHub Release is published with `Home-macOS.zip` and `Home-macOS.zip.sha256`. The workflow `.github/workflows/release-home.yml` is configured to produce releases on pushes to `main` (provided GitHub Actions are enabled and the job succeeds); it has not been run or validated on GitHub. No release has been published by this change. Do not assume an auto-update already happened. An ad-hoc signed app is not Apple-notarized and may trigger macOS Gatekeeper warnings. A smoother future experience can use a paid Apple Developer ID and notarization.

## Automatic release pipeline

Pushing the new source to `main` should trigger the GitHub Actions workflow, which downloads Godot 4.7.2 and its export templates, exports a universal Mac app, signs it ad hoc, and publishes version `0.4.<run number>` as the latest GitHub release together with its checksum. If the workflow fails, no update is made available; inspect the Actions log. GitHub Actions settings must permit workflow runs and release creation. The app remains installed and the user data is unaffected. A future change to the version scheme will be needed if publishing beyond `0.4.x`.

## Publishing an update manually

1. Change the application version consistently in `project.godot` (`config/version`) and `export_presets.cfg` (`application/version` and `application/short_version`).
2. Export the project **on a Mac with the matching Godot version and macOS export templates installed**:
   `bash tools/export-home-macos.sh`.
3. Produce the checksum alongside the ZIP:
   `shasum -a 256 builds/Home-macOS.zip > builds/Home-macOS.zip.sha256`.
4. Test the exported `.app` and `codesign --verify --deep Home.app` on macOS.
5. Create a version tag matching the app version, such as `v0.3.1`, and publish a release with **exactly** these assets: `Home-macOS.zip` and `Home-macOS.zip.sha256`. For an authenticated `gh` CLI, an example is:
   `gh release create v0.3.1 builds/Home-macOS.zip builds/Home-macOS.zip.sha256 --title 'Home v0.3.1' --notes 'Home update'`.

No force-push, root permission, Apple account, new app identifier, or second app bundle is required. The installed layout is stored outside the app at `~/Library/Application Support/HomeSweetHome` and persists across updates.

## Limitations

- The current installer can be prepared on Linux, but code signing and execution need macOS. Only macOS runtime testing can establish the installer, Dock, and scheduled updater behavior.
- Updates are checked every six hours, **not continuously**. They install after Home is closed, not during a running session.
- The current update design targets the *same Mac*, not remote devices.
- The updater is configured to install under `~/Applications` to avoid administrator privileges. Do not run two copies from different Applications folders.
- Never add credentials, keys, or private household data to a public release.
