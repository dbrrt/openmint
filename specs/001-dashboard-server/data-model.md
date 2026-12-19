# Data Model: Dashboard Server (D01)

Files in the data directory (all JSON, UTF-8, replaced atomically):

| File | Contents |
|------|----------|
| `LOCK` | held open with an exclusive lock for the process lifetime; contains the pid |
| `state.json` | `format`, `instance`, `organization`, `users` (one combined file so setup is one rename) |
| `sessions.json` | `sessions` array |

## Instance (in `state.json`)

| Field | Type | Rules |
|-------|------|-------|
| `format` | integer | 1; server refuses larger values |
| `id` | string | random 16 bytes, hex, created at setup |
| `setup_complete` | boolean | false means setup is the only reachable page |
| `secret` | string | 32 random bytes base64url; keys CSRF tokens; never shown |
| `created_at` | RFC 3339 string | |
| `version` | string | server version at creation |

## Organization

| Field | Type | Rules |
|-------|------|-------|
| `id` | string | random hex |
| `name` | string | 1 to 100 characters, trimmed |
| `owner_user_id` | string | exactly one owner |

## User

| Field | Type | Rules |
|-------|------|-------|
| `id` | string | random hex |
| `name` | string | 1 to 100 characters |
| `email` | string | lower-cased, valid address form, unique, at most 254 characters |
| `password_hash` | string | argon2id PHC string; password 8 to 256 characters at input |
| `created_at` | RFC 3339 string | |

## Session (in `sessions.json`)

| Field | Type | Rules |
|-------|------|-------|
| `token_hash` | string | SHA-256 of the cookie token, hex; primary key |
| `user_id` | string | must exist |
| `created_at`, `last_seen_at` | RFC 3339 string | `last_seen_at` refreshed at most hourly |
| `expires_at` | RFC 3339 string | last_seen + 14 days; expired rows dropped on load and on write |

## State transitions

- Instance: `setup_complete: false` → `true` once, by the setup submit; never back.
- Session: created at sign-in or setup; deleted at sign-out, expiry, or password change (all of that user's other sessions are deleted on password change).

## Relationships

Instance 1—1 Organization; Organization 1—1 owner User (more users arrive with D05); User 1—N Session.
