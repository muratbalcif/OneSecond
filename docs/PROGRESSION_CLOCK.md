# Progression clock

`ProgressionClock` reads Unix seconds through an injectable callable. Gameplay uses monotonic clocks independently of all calendar decisions. A daily period is the canonical UTC date, rolling over at midnight UTC. A weekly period is the ISO week-year and week number, rolling over Monday at midnight UTC. ISO week years follow the year of the week's Thursday.

A running daily challenge retains its original date on rollover. Calendar progress uses a persisted high-water date to avoid reopening older reward periods after a device clock rollback. Forward jumps advance the visible period without granting rewards for skipped periods. Existing XP, claims and completed objectives remain local and available. UTC calculations are independent of the device's local timezone and daylight-saving changes.

The device controls offline UTC and local records are unverified. A future authoritative time source can supply Unix seconds through the same callable while round timing remains monotonic.
