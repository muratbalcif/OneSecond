# Online authentication

The local profile exists independently of any Firebase identity. When the
server advertises online authentication, the client can request a Firebase
anonymous account and bootstrap the server player. All backend identity
resolution uses a verified Firebase ID token. The server never accepts a
Firebase UID from the request body as proof of ownership.

```mermaid
sequenceDiagram
    participant G as Godot client
    participant F as Firebase Authentication
    participant A as OneSecond API
    G->>F: Request anonymous identity
    F-->>G: ID token and refresh token
    G->>A: POST /auth/bootstrap with bearer token
    A->>F: Verify token
    A-->>G: Stable player ID and public code
```

Refresh tokens may be retained only through a validated platform secure
storage adapter. Verify provider sign-in, linking, deletion and secure
storage on each native device before enabling the corresponding UI.

Set Godot's `online/api_base_url` to the HTTPS server origin without the API
prefix and `online/firebase_api_key` to the Firebase Authentication client API
key for the selected Firebase project. Desktop test runs may supply
`ONESECOND_API_BASE_URL` and `ONESECOND_FIREBASE_API_KEY` in the environment.
The backend requires the matching Firebase project and service credentials.
Android exports declare Internet access for these optional flows.
