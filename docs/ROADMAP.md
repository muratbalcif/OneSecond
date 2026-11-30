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

Ship five selectable durations, independent Classic records and ten fixed levels. Add Adaptive Practice, local performance summaries, streak feedback and compatible challenge modifiers.

## OS-06

Build on the existing menu, HUD and results model for the premium presentation pass. Profile on Android and iOS to tune layout and motion against physical-device input latency.

## OS-07

Build advanced motion, sound design and haptic feedback on the OS-06 screen and component system. Preserve the reduced-motion contract and profile on Android and iOS.

OS-07 completes local audio, semantic haptics and bounded presentation feedback. Device QA should verify mixer balance, physical vibration and frame pacing before performance claims. The existing OS-08 mode implementation remains compatible.

OS-08 adds six modes with shared timing, independent records and local analytics. OS-09 can build on validated mode configuration and record partitions.

## OS-09 Player progression

Add offline XP, profiles, deterministic challenges and mission rotation,
achievements, streaks and reward claims. Preserve the base-mode engine and local
record partitions. [Player progression](PLAYER_PROGRESSION.md)

## OS-10

Define the authoritative calendar and challenge verification integration.
OS-09 exposes an injectable UTC clock and records all challenge scores locally.

OS-10 adds the first optional online client and backend. The ranked server
validates a versioned Tap Target ruleset. Native provider linking, secure
storage verification and verified cross-device progression remain release
gates. [Online architecture](ONLINE_ARCHITECTURE.md)

## OS-11 Cosmetics and soft currency

Adds a 120-item local catalog, EN/TR shop and customization routes, persisted
loadouts, offline SC ledger, runtime themes, bounded effect/audio pack hooks and
an authenticated PostgreSQL economy API. Online client wallet/catalog sync,
server-earned reward verification, complete shape rendering across all 30
microgames, mission/weekly SC claims, public cosmetics, and on-device visual
QA remain follow-up work.

## OS-12 Monetization foundation

Adds provider contracts, fail-closed default services, consent/frequency/reward
transaction state, local idempotent SC rewards, verified-entitlement boundaries,
backend feature-gated routes and schema, and localized privacy/store UI. Native
ad/store SDK adapters, publisher credentials, Google/Apple transaction verifiers,
AdMob SSV signature verification, mediation networks and signed device builds
remain release blockers. See [monetization architecture](MONETIZATION_ARCHITECTURE.md).
