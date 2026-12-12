# mixLauncher

The native SwiftUI launcher for [mixVI](https://github.com/mixVITeam/mixVI) on Apple Silicon Macs. It moved here from mixVI's `tools/macos/launcher/` with its history.

It has presets for Apple Silicon Macs, MetalFX resolution and sharpening sliders, a Storage page with a disk bar, a Controls page with a live controller tester (touchpad and rumble included), shader prewarm progress and run history. A controller can move through the window, and the controller icon beside the chip opens a full-screen controller mode; `--controller-mode` opens the launcher in it. It keeps no game data: it edits `game_dir` in mixVI's `mix.toml` and starts mixVI's `tools/macos/play-main-mac.sh`.

## Build and open

You need the Xcode command line tools and a mixVI checkout. Put this repository next to it, or point `MIXVI_ROOT` at it:

```sh
./launcher.sh                              # build if changed, then open
./launcher.sh --build                      # build only
./launcher.sh --check                      # print the checks the window shows
MIXVI_ROOT=~/code/mixVI ./launcher.sh      # a checkout somewhere else
```

Without `MIXVI_ROOT` the script looks for `../mixVI` and then `../src`. The app is built into `<mixVI>/target/mixLauncher.app`, so it finds that checkout on its own. A checkout chosen in the window wins over that one.

## Contributing

Use the same rules as mixVI: one fix per commit with a `mac:` prefix, and new runtime behaviour behind a `MIX_*` switch that stays off until a run shows it helps. Check that the sources still build with `./launcher.sh --build` before opening a pull request.
