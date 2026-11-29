# Roadmap

## OS-01 Foundation

Bootstrap, persistent preferences and high score, scene navigation, round timing, seeded selection, EN/TR interface, and a single playable target challenge.

## OS-02 Microgames

Add a small set of original microgames through the registry. Test gesture ownership and cancellation per microgame. Tune telegraphing and difficulty on hardware while measuring input and display latency. Verify Android and iOS touch input, notches, audio, vibration, and background lifecycle.

## OS-03 First ten Classic microgames

Integrate all ten registered challenges, deterministic generation, shared swipe and tap input, pause-safe active motion, and EN/TR layout checks. [Microgame catalog](MINIGAME_CATALOG.md)

## OS-04.1 First twenty Classic microgames

Add memory preview, no-input deadline success, multi-tap input, and ten new deterministic challenges. Extend lifecycle, generator, and layout coverage. [Microgame catalog](MINIGAME_CATALOG.md)

## OS-04.2

Complete the thirty-game Classic catalog with shared physical-pointer tracking, deterministic active updates, and optional multitouch. Validate native touch, display cutouts, lifecycle transitions, and frame pacing on Android and iOS devices before release tuning.

## OS-05 Adaptive difficulty

Extend the fixed score-based levels with the adaptive difficulty system.
