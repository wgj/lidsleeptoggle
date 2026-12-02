# Lid Sleep Toggle

Add **Lid Sleep Toggle** to macOS Control Center. On sets `pmset disablesleep 1`. Off sets `pmset disablesleep 0` so the Mac can sleep according to its power settings. The control reads the system-wide setting each time WidgetKit requests its state. It applies on battery and external power.

## Build

Use macOS 26 or later and Xcode 26 or later. The included Xcode project uses the owner's Apple Development signing team. To build for another team, change the project's Development Team and use an Apple Development certificate for that team.

```sh
./script/build_and_run.sh --build-only
```

The signed app is at `build/Build/Products/Debug/LidSleepToggle.app`. To open the development copy, run `./script/build_and_run.sh` or use the Codex **Run** action. The project builds directly in Xcode. If you change `project.yml`, regenerate the project with `xcodegen generate`.

## Approve Lid Sleep Toggle once

1. Copy **LidSleepToggle.app** into **Applications** and open it. The app registers its bundled helper with macOS.
2. If the app shows **Open Login Items Settings**, click it. Allow the app’s background item and authenticate when macOS asks.
3. Open **Control Center → Edit Controls**, then add **Lid Sleep Toggle**. You can quit the app and use the tile directly.

macOS launches the helper on demand. Only the signed app and its control can ask the helper to set the system sleep override. The helper checks the resulting setting and exits after inactivity. To disable this access, turn off the app’s background item in System Settings.

A highlighted tile means the override is on. To check independently, run `pmset -g` and look for `SleepDisabled`.
