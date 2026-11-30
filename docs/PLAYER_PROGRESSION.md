# Player progression

GameController emits typed progression events after the shared round engine settles
a round or completes a run. The gameplay screen queues those events in
ProgressionService. The service applies them outside the input callback and stores
the resulting profile and reward ledger through the existing SaveStore. Dedicated
daily records, base-mode records and personalized statistics have separate storage.

Progression observes the score, monotonic active time, and pinned run settings.
The gameplay controller owns score, deadlines, difficulty and mode rules.

OS-10 can supply a different UTC clock source and consume the typed events.
The local profile has a device-generated identifier. Local records use device
time and remain unverified.

## Reference

- [XP and levels](XP_AND_LEVELS.md)
- [Daily challenges](DAILY_CHALLENGES.md)
- [Weekly challenges](WEEKLY_CHALLENGES.md)
- [Mission system](MISSION_SYSTEM.md)
- [Achievement catalog](ACHIEVEMENTS.md)
- [Reward ledger](REWARD_LEDGER.md)
- [Progression clock](PROGRESSION_CLOCK.md)
- [Save migration](SAVE_MIGRATION.md)
