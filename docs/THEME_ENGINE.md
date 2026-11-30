# Theme engine

Each `ThemeDefinition` supplies background, surface/elevated surface, accents, text, border, reward, success, error, focus and timer colors. The loadout stores a stable theme ID. On load and scene transitions, `CosmeticService` maps its palette into a duplicate of `data/theme.tres`, then applies that theme to the active Control tree. `SafeScreen` updates its background when the theme changes.

Preview reads the theme resource and presents a temporary accent sample; it does not mutate ownership or loadout. Equipping requires an owned item and saves the loadout atomically. Missing resources fall back to `theme_original`; high contrast remains an accessibility override. Theme colors do not feed into microgame semantic answer generation.

No device-specific contrast audit has been performed. Physical Android/iOS checks must verify text and focus visibility for every palette.
