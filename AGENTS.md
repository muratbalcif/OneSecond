# Reflex Rush workspace

- Use typed GDScript and keep run state owned by the gameplay scene.
- Keep resources and scene scripts in their domain directories. Register microgames with unique stable IDs in `data/game_rules.tres`.
- Send input through the gameplay controller and outcomes through the microgame contract. Keep timers monotonic.
- Add both English and Turkish messages for new UI text and failure keys.
- Preserve the local profile format with explicit version handling when evolving the schema.
- Run `./tests/run.sh` from the repository root. Cover device-specific behavior separately on Android and iOS.
