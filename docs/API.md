# Online API

All routes are under `/api/v1`. Endpoints accept JSON. Authenticated
endpoints use `Authorization: Bearer <Firebase ID token>`. Failures return
`{ "error": { "code", "message", "requestId" } }`. Health and feature
discovery are available without authentication.

| Area | Endpoints |
| --- | --- |
| Health and feature discovery | `GET /health/live`, `GET /health/ready`, `GET /config` |
| Identity | `POST /auth/bootstrap`, `GET /players/me`, `PATCH /players/me`, `GET /players/:publicCode`, `POST /players/me/export`, `DELETE /players/me` |
| Rankings | `GET /leaderboards`, `GET /leaderboards/me`, `GET /leaderboards/near-me` |
| Seasons and challenges | `GET /seasons`, `GET /seasons/current`, `GET /challenges/daily`, `GET /challenges/weekly`, `GET /challenges/:id`, `GET /challenges/:id/leaderboard` |
| Ranked attempts | `POST /competitive-runs/start`, `POST /competitive-runs/:id/evidence`, `POST /competitive-runs/:id/submit`, `GET /competitive-runs/:id/status` |
| Friends | `GET /friends`, `POST /friends/requests`, `GET /friends/requests/incoming`, `GET /friends/requests/outgoing`, `POST /friends/requests/:id/accept`, `POST /friends/requests/:id/decline`, `DELETE /friends/requests/:id`, `DELETE /friends/:id` |
| Duels | `GET /duels`, `POST /duels`, `GET /duels/:id`, `POST /duels/:id/accept`, `POST /duels/:id/decline`, `POST /duels/:id/cancel`, `POST /duels/:id/start`, `GET /duels/:id/result` |
| Sync | `POST /sync/push`, `GET /sync/pull` |
| Safety | `POST /players/:id/block`, `DELETE /players/:id/block`, `POST /players/:id/report` |
