# Online deployment

The Compose stack in `infra/production` runs NestJS, PostgreSQL and Redis.
Storage services are reachable only on the internal Docker network. The API
binds to loopback port 3501 by default. An HTTPS reverse proxy forwards
`/api/v1/` to it. Use the Nginx template with a domain and certificates
specific to your environment.

Fill a local `.env` using the template, set a database connection URL using
the same password as the mounted password file, and supply secrets only
through the deployment environment or mounted secret files. Keep all online
features disabled until their clients and permissions are verified. Check
availability of the host bind port before starting the stack. Run
`deploy.sh --apply` only for the confirmed deployment target. It builds the
backend, applies committed migrations and waits for readiness.

Use `backup.sh` to write a new PostgreSQL custom-format backup. Use
`restore.sh` with a new database named under `restore_` to verify a backup.
A restore never replaces the live application database. Validate restored data
and retention requirements before a separate, deliberate cutover.

Monitor readiness, request latency, rejection rates, Redis health, database
connections and backup freshness. The test harness starts isolated PostgreSQL
and Redis listeners with disposable storage, then applies the actual
migrations. `backend/test/load.cjs` measures 100 concurrent requests on a
local backend. It reports measured wall time, latency percentiles and failures
alongside load-generator resource usage. It can benchmark a read endpoint
using a test token supplied through the environment.
