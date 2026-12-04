# Friends and duels

Friends use exact, case-insensitive public-code lookup. Canonical pairs keep
friendships unique. A simultaneous reverse request accepts the pending pair
in a serializable transaction. Invitations respect profile controls, player
blocks and outgoing request limits. Requests expire after seven days.

Duel invitations are restricted to friends, can be accepted only by the
invitee and expire after 24 hours. After accept, each player has 24 hours to
complete one official catalog-v2 attempt (10 mini-games, shared seed,
3000 ms session envelope). Tickets are issued only after accept. The
opponent's verified score is withheld until the viewer completes. Winner
resolution uses score, then correct answers, timeouts, then reaction time;
ties are draws. Ranked RP is never changed by duels.
