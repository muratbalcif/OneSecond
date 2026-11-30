# OS-10 online architecture

The Godot client starts locally with features disabled. When an API origin is
configured, discovery fetches server feature flags. Online requests have their
own lifecycle and do not run inside the local round timer. Online tickets and
scores use separate storage from the existing save profile.

```mermaid
flowchart LR
    Local[Godot local gameplay] --> Save[Atomic local save]
    Online[Godot online client] --> API[NestJS API]
    Online --> Auth[Firebase Authentication]
    API --> Auth
    API --> DB[PostgreSQL]
    API --> Cache[Redis]
```

The server binds validated Firebase identities to server-controlled player IDs.
Online endpoints independently enforce feature flags, resource ownership and
explicit visibility. The persisted public code is for discovery.

Ranked attempts use a separate fixed, versioned Tap Target contract. The
standard six local modes and all 30 local microgames retain their existing
rules. See [competitive validation](COMPETITIVE_VALIDATION.md).
