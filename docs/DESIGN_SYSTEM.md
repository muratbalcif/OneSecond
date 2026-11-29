# ONE SECOND design system

## Foundation

`ui/design_system/design_tokens.gd` defines the GDScript palette and control scales. `data/theme.tres` applies the visual system through native Godot controls. Scene scripts choose a variation and manage layout or gameplay state. The theme keeps shared color, spacing, shape, focus and press states in one resource.

| Color | Value | Use |
|---|---|---|
| Background | `#141521` | Canvas |
| Surface | `#202231` | Actions, records and panels |
| Elevated surface | `#2C2F43` | Overlays and hover states |
| Primary | `#79E8B0` | Play, success and selected accents |
| Accent | `#79A9FF` | Focus and secondary emphasis |
| Error | `#FF647C` | Error and critical timer |
| Reward | `#FFDB68` | Warnings, records and milestones |
| Primary text | `#F5F6FA` | Values and labels |
| Secondary text | `#A0A3B8` | Supplementary copy |
| Border | `#393D52` | Surface boundaries |

Spacing follows 4, 8, 12, 16, 24, 32, 48 and 64 design pixels. Common radii are 8, 12, 16, 24 and 32. The standard safe-area inset adds 56 design pixels. Primary touch controls aim for 144 design pixels, equivalent to approximately 48 pixels on a 360-pixel-wide display when scaled from the 1080-wide portrait reference.

## Typography

The geometric wordmark uses hand-built polygon paths. Interface labels use the engine's bundled Open Sans SemiBold, which supplies the English and Turkish glyphs without a network font request. Title, score, heading, body and caption scales are 84, 112, 46, 36 and 29 design pixels. `ArcadeTypography.use_tabular()` requests the typeface's OpenType tabular figure feature for numeric labels without changing their locale. [Godot font documentation](https://docs.godotengine.org/en/stable/tutorials/ui/gui_using_fonts.html)

## Reusable theme styles

- `PrimaryButton` is the mint-filled main action with dark ink and an inset focus outline.
- The default button uses a surface, an elevated hover state, a mint pressed outline and a readable disabled state.
- `IconButton` and `DurationButton` use compact horizontal padding and the same visible focus behavior.
- `StatCard` and `OverlayCard` use rounded bordered surfaces, with elevation for overlays. Dialogs use the overlay surface.
- `TapTarget` shares the card surface and mint geometry. The normal progress track and fill are available to native progress bars.
- `ArcadeTheme.high_contrast()` supplies a cached theme variant that strengthens outlines and keeps selected-state and focus differentiation.

## Assets and licensing

The project-authored SVG icons use a consistent 24-unit drawing grid and import at 64 pixels. `ArcadeIcons.texture()` loads their native Godot textures on demand. Icon-only controls need a translated accessible name or tooltip. The play, pause, restart, home, settings, trophy, statistics, sound, music, vibration, language, timer, accessibility, back, close, check and warning symbols require no font or emoji glyphs.

The primary, compact and monochrome wordmarks, splash art and stopwatch app mark are original project assets. Android has separate foreground, background and monochrome layers. The scaled foreground keeps essential marks around the center for launcher masks. The iOS source includes an opaque 1024-by-1024 PNG derived from the matching SVG.

The bundled Open Sans font is copyright 2020 The Open Sans Project Authors under the SIL Open Font License 1.1. Godot's other bundled libraries and fallback fonts have their own notices. [Godot copyright and third-party notices](https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt)

Feedback rings, outlined failure marks and small bursts use the existing design tokens. An input-ignoring layer animates button decoration without changing hitboxes. [Game feel](GAME_FEEL.md)
