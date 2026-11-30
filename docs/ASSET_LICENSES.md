# Asset licenses

## OS-11 cosmetic art and sounds

`assets/cosmetics/icons/*.svg` are generated in-repository by `tools/generate_os11_catalog.py` from original geometric SVG paths, colors and simple symbols. Avatar designs are generic original silhouettes; no named or copyrighted characters, brand logos, fonts or remote images are embedded.

`assets/cosmetics/audio/*/*.wav` are synthesized from simple sine waves and envelopes by the same script. They are original generated source assets; no third-party sample library is required. Godot imports and all cue references are checked by `tests/os11_appearance.gd`.

OS-07 sound effects and the three music loops are original synthetic recordings generated with `tools/generate_feedback_audio.py`. They are supplied as project assets under the repository owner's project terms. No stock sound, commercial recording or external sample was incorporated. FFmpeg is a build-time encoder and is not distributed with the game.

The OS-06 vector branding and icon paths are original project assets. The UI uses Godot's bundled Open Sans SemiBold under the SIL Open Font License 1.1. Godot's engine distribution uses the MIT license and includes bundled notices. [Design system and font notices](DESIGN_SYSTEM.md)
