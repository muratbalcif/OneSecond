# Shared session engine

GameController composes a mode policy, immutable session configuration, a shared RoundController, and an independent SessionClock when needed. The snapshot records mode, duration, initial lives, category, difficulty policy, capabilities, seed and record ruleset. Restart preserves the snapshot and allocates new round, score, combo, lives and session state. Mode policy chooses the next action after round settlement. RoundController remains the single round outcome owner.

## Marathon timing

The 60-second session clock starts with the first active challenge. It includes subsequent preparation, preview, transitions and feedback. Both session and applicable round clocks freeze during explicit pause and suspension. On return, the player must resume.

Session expiry takes precedence over a simultaneous round expiry. At and after expiry, gameplay input cannot score. Input admitted before expiry can settle synchronously. Scene or feedback processing cannot award a second result.

Final-round admission keeps the chosen duration. Common unmodified single-choice and tap challenges can enter with at least 400 ms of active session time after preview. Other challenges require their full active budget. After preparation and again at activation the engine checks the remaining session time. If a safe challenge cannot fit, the session ends cleanly.

## Survival and practice

The outcome gate checks state and round ID before removing a life or updating statistics. Nonfatal Survival failures and ordinary Marathon misses use normal round feedback. Zen feedback waits for retry or skip after failure. Retry uses the same challenge parameters with new round ownership. Mode-specific audio follows presentation state and cannot change timing or scoring.
