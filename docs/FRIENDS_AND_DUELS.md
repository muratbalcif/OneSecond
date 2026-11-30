# Friends and duels

Friends use exact, case-insensitive public-code lookup. Canonical pairs keep
friendships unique. A simultaneous reverse request accepts the pending pair
in a serializable transaction. Invitations respect profile controls, player
blocks and outgoing request limits. Requests expire after seven days.

Duel invitations are restricted to friends, can be accepted only by the
invitee and expire after 48 hours. A participant can start one attempt. The
server creates a run and the participant reservation in the same
transaction. Both participants receive the same seed and duration. The
opponent's score is withheld until the viewer has an accepted score. A tie
creates a draw with no winner ID.
