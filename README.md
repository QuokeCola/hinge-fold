# hinge-fold

The iPhone Duo fold animation for a Linux laptop lid, as a Quickshell overlay driven by the real hinge angle.

Close the lid and the desktop stays pinned to the plane the screen was resting on while the glass tilts over it, frosting and darkening from the top edge toward the hinge. Open it and the picture comes back.

There is also an easter egg: wiggle the lid five times in a row and the screen "breaks" the way early iPhone Duo panels did.

## Requirements

- A laptop whose sensor hub exposes a hinge angle through IIO (`/sys/bus/iio/devices/iio:device*/name` reads `hinge`, kernel module `hid_sensor_custom_intel_hinge`). Developed on a Dell XPS 14.
- A wlroots-style Wayland compositor with layer-shell and screencopy (developed on Hyprland).
- [Quickshell](https://quickshell.org) 0.3+.
- `qsb` from Qt 6 Shader Tools, only if you edit the shaders.

## Run

```sh
qs -p /path/to/hinge-fold              # follow the lid
HINGE_SIM=1 qs -p /path/to/hinge-fold  # scripted close and reopen, no lid needed
HINGE_SIM=2 qs -p /path/to/hinge-fold  # scripted wiggle (easter egg)
qs -p /path/to/hinge-fold/plot.qml     # live plot of the three sensor angles
```

The overlay is click-through and only covers the built-in display (`eDP-1`; change `builtin` in `shell.qml`).

## How it works

The sensor reports three angles: `hinge`, `screen` and `keyboard`. On the XPS 14 the screen and keyboard angles are gravity-referenced and `hinge` is simply `screen - keyboard`, so shaking or carrying the laptop produces large fake hinge motion. The overlay therefore only trusts readings while the keyboard half is stationary.

- **Gate.** A fold starts when the keyboard angle has stayed within 10° over the last 0.5 s and both the hinge and screen angles have moved more than 20° from where the lid last rested.
- **Rest.** When the lid moves less than 2° for 1.5 s, that angle becomes the new rest and the desktop unfolds, so you can work at any angle.
- **Motion.** The sensor reports whole degrees at about 10 Hz; a critically damped spring smooths it.
- **Picture.** The desktop is captured once when the fold starts and stays frozen until it clears (a live capture would film its own overlay).
- **Shader.** `fold.frag` casts a ray from the eye through each pixel of the tilted glass onto the resting plane, then blurs and darkens by the gap between the two.

All tuning values are properties at the top of `shell.qml`.

## Editing the shaders

```sh
qsb --qt6 -o fold.frag.qsb fold.frag
qsb --qt6 -o crack.frag.qsb crack.frag
```

## Credits

Inspired by the macOS ports [Hingewave](https://github.com/Ant-lib/hingewave) and [Duo](https://github.com/fx-xf/duo). No code is shared with them.
