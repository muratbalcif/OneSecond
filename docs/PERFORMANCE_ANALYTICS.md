# Local performance analytics

The round controller measures settled active elapsed time and admitted gameplay inputs. The gameplay controller records the microgame ID, category, run duration, difficulty, outcome, failure reason and measurements once per settled round. The run summary accumulates highest difficulty, longest streak, timeout count, incorrect input count and applicable reaction time. The reaction statistic appears once the run has at least three applicable successes.

The active clock starts after countdown and excludes suspended time. The analyzer excludes forced hold and waiting from reaction statistics. For games with a delayed cue, the reaction measurement begins when the cue is available and uses the remaining reaction window. Autonomous outcomes contribute to the round outcome and streak statistics. They do not supply a reaction sample. A collision without an admitted input does not count as an incorrect input.

For adaptation, successful reaction times are normalized against the effective active duration or the shorter cue-to-deadline window. Raw reaction time is retained for the run's local summary. Each of the five durations has a separate rolling window with at most 20 round records. A previous run's windows can inform practice while the current run summary starts empty.

Only completed-round records are persisted as part of the local profile at run boundaries. The records contain gameplay measurements and no personal identifiers. Performance history stays on device and there is no analytics dependency or network activity.
