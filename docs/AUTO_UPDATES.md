# Home — installation and automatic updates on macOS

Home keeps the bundle identifier `work.lucascruz.home` and updates the **same installed application**. The supported locations are `/Applications/Home.app` and `~/Applications/Home.app`. The updater never creates a second app to work around a folder it cannot write to.

## Installed-app behavior

The exported app now includes `assets/platform/check-updates.sh`. On launch, `scripts/platform/app_updates.gd` reads that resource and starts its `--install-agent` operation for the **actual running application path**.

The operation copies the current updater into `~/Library/Application Support/HomeSweetHome/updater/check-updates.sh` and creates or refreshes the per-user LaunchAgent `work.lucascruz.home.updater`. The agent checks at login/load and every six hours, and installs only while Home is closed. Opening the updated app refreshes the helper, so future helper fixes can arrive with ordinary app updates.

Setup is skipped in the editor, outside macOS, with `--no-save`, and when running from Downloads, a disk image, App Translocation or any unsupported application path. A read-only installed application is left in place; there is no administrator prompt, permission change to the Applications folder or alternative duplicate installation. The helper records a useful reason in its history when a supported path is not writable.

The bootstrap returns `scheduled` after creating the child process. This is not proof of successful launchd registration or an installed update. Registration failures are recorded and retried on a later app launch.

## First installation or an older app without an updater

Extract the release ZIP. The package contains one `Home.app`, `Install-Home.command`, a standalone `check-updates.sh` and the Mac quick-start document.

The installer preserves a registered or existing installation path. For a new installation it uses `~/Applications/Home.app`. It validates the exported bundle, copies it without changing its signed resources, and registers updates. The custom icon is already part of the export; the installer no longer patches or re-signs a separate icon. It will not downgrade a newer installed version or replace a running app.

Alternatively, an exported Home app placed in either supported Applications folder configures its updater when opened. An old build that never had an updater cannot receive this bootstrap until the new build has been installed and opened once. Do not imply that an update already reached the user's Mac merely because a release exists.

## Update checks and recovery

The canonical runtime is `assets/platform/check-updates.sh`. `tools/macos/check-updates.sh` is only a development wrapper; release ZIPs must include the canonical runtime under the top-level name `check-updates.sh`.

Each check:

1. Takes a per-user lock and recovers any recorded interrupted replacement.
2. Checks the installed bundle and whether its exact executable is running.
3. Reads the latest public GitHub release and compares three-part decimal versions, including version parts with leading zeroes.
4. Downloads `Home-macOS.zip` and `Home-macOS.zip.sha256`, verifies the checksum and rejects archive traversal paths.
5. Validates the candidate's bundle identifier, executable, version and code-signature integrity.
6. Stages the app beside the installed copy, checks again that Home is closed, and swaps it into the same path.
7. Verifies the installed candidate and removes the temporary rollback copy after success. A failed swap restores the old app; a process interruption leaves a transaction record and rollback app for the next check.

User layouts and presentation settings are outside the app in `~/Library/Application Support/HomeSweetHome` and are never included in the replacement transaction. The updater keeps its own files in the `updater` subdirectory. Relevant files are `history.log`, the launchd output/error logs, `app-path`, and a temporary `transaction` marker while a swap is in progress.

The process checks are safeguards before replacement, not an operating-system lock against someone launching the app at exactly the same instant. Native update/Dock behavior must still be tested on a real Mac.

## Release pipeline

`.github/workflows/release-home.yml` creates a universal Mac app and publishes the ZIP/checksum pair. The first release, [v0.4.1](https://github.com/lucazcrus/home-sweet-home/releases/tag/v0.4.1), was successfully produced from commit `f28589560aa7b7eaaa425aab70731f04bf8443c2`. Each later release still requires a successful workflow run and verification; publishing is distinct from client installation.

The workflow takes `major.minor` from `project.godot` and uses its run number for the patch, currently `0.12.<workflow run number>`. The project, export preset and release tag contain the same version during export. A failed validation/export job must not publish an update.

The 0.10 source reached `main` at `e782c572206a28252aada313b2140e13e1a5b35f`. Its [native run 48991619894](https://github.com/lucazcrus/home-sweet-home/actions/runs/48991619894) passed the complete Godot gate, native plist validation, export, packaged startup and `codesign` verification, then stopped at the `lipo` invocation: its filename was incorrectly after `-verify_arch`. The source now passes the filename before that option. A package regression exercises this Darwin-only command path on Linux and retains the previous ZIP/checksum on signature or architecture failure. The production checks continue to use the real native tools. Publication and client installation are not implied by this local correction; current evidence is in [VALIDATION.md](VALIDATION.md).

The checker uses public GitHub Releases without tokens. Changing the repository/release visibility requires a deliberate distribution change; private release authentication is not implemented.

## Validation and current limits

`python3 tests/test_macos_updater.py` runs on Linux with native-command doubles and exercises real shell control flow and filesystem transactions. It covers same-path replacement, layout preservation, decimal version comparison, a running app, checksum/bundle/signature rejection, traversal rejection, rollback, interrupted recovery, locks, path escaping, agent refresh and downgrade prevention. The test doubles are intentionally unavailable on macOS, and their fixture paths use a dedicated test variable rather than changing the process HOME.

`bash -n` validates the canonical script, installer and development wrapper. On macOS, `bash assets/platform/check-updates.sh --validate-agent-plist` exercises the actual native plist generator and validates the result in a temporary directory, without installing an agent or writing user settings. Godot validation parses the bootstrap and confirms test runs cannot start background updater setup. These checks do not establish Gatekeeper behavior, actual launchd scheduling, native UI input or Dock persistence on a user's Mac.

The app currently uses **ad-hoc signing**, without Apple notarization. The checksum and `codesign --verify` detect corruption and bundle inconsistencies; they are not a separate authenticated vendor signature on the update manifest. Developer ID signing/notarization or a mature signed update framework remain future improvements.
