# Research: Dashboard Server (D01)

## R1. State storage

- **Decision**: JSON files in the data directory, each replaced atomically (write temp file in the same directory, fsync, rename), guarded by a `LOCK` file held for the process lifetime so a second server on the same directory refuses to start. Behind a narrow `Store` interface (`load`, `createOwner`, `findUserByEmail`, `createSession`, `touchSession`, `revokeSession`, `updateUser`).
- **Rationale**: D01 stores one instance, one organization, one user and a few sessions. Standard library only, no C toolchain, trivially inspectable and backed up. Atomic rename gives the "no half-finished setup" edge case for free (setup writes users and instance in one rename of a single combined state file, see data-model.md).
- **Alternatives**: embedded SQLite via vendored amalgamation (about 9 MB C, needs build.zig C compilation; no system headers here, only the runtime `.so`); linking system libsqlite3 (breaks single-binary goal, headers missing); an append-only log (more code than the data justifies).
- **Consequence**: D02 (projects, deployments) is where relational data starts; its plan chooses the engine and imports D01 files. Recorded in Complexity Tracking.

## R2. Password hashing

- **Decision**: `std.crypto.pwhash.argon2` (`strHash`/`strVerify`, argon2id) with parameters giving roughly 100 to 300 ms on a laptop; PHC string stored in `users.json`.
- **Rationale**: In the standard library (`argon2.zig`, also `scrypt`, `bcrypt`); memory-hard; self-describing string allows later parameter upgrades.
- **Alternatives**: scrypt (also fine), bcrypt (72-byte limit, weaker against GPUs).
- **Note**: confirm `strHash` signature in 0.16 during implementation (it takes an allocator and, in 0.16, an `Io`).

## R3. Session tokens

- **Decision**: 32 random bytes from `std.Io` secure randomness, base64url in the cookie; only the SHA-256 of the token is stored. Cookie `omsid`, `HttpOnly`, `SameSite=Lax`, `Path=/`, `Secure` only when the operator passes `--secure-cookies` (proxy terminates TLS). Server-side expiry after 14 days idle; `last_seen` refreshed at most once per hour to avoid rewriting the file on every request.
- **Rationale**: matches FR-008; hashed tokens mean a leaked data directory does not leak live sessions.
- **Alternatives**: signed stateless cookies (cannot revoke), JWT (same).

## R4. Cross-site request protection

- **Decision**: every POST must carry a form field token equal to an HMAC of the session id (per-instance secret in `instance.json`), and the `Origin` (or `Referer`) header, when present, must match the request host. Pre-session forms (setup, sign-in) use a short-lived token cookie of the same kind.
- **Rationale**: no JavaScript needed (FR-018); two independent checks.
- **Alternatives**: `SameSite=Strict` only (breaks the post-login redirect from external links, and is not a full defence).

## R5. Rate limiting

- **Decision**: in-memory counters keyed by lower-cased email and by client address; 5 failures per 15 minutes per email and 20 per 15 minutes per address, then a 15-minute refusal. Reset on restart.
- **Rationale**: simple, adequate for one operator; persistent limits are not needed for this release.

## R6. HTTP serving and concurrency

- **Decision**: reuse the pattern of `src/server.zig` (`std.http.Server` over `std.Io.net`), but handle each connection on a task via `std.Io.Group.concurrent` with a single mutex around the store, so a slow client cannot block others. Request body limit 64 KiB; header and read timeouts.
- **Rationale**: the dev server's accept-then-handle loop blocks on one slow connection; acceptable for a local dev server, not for a login page that can be reached from a network.
- **Alternatives**: keep the sequential loop (simplest; rejected for the reason above); one OS thread per connection (works, but `Io.Group` is the idiomatic 0.16 route). Fallback if `concurrent` proves unavailable on a target: sequential loop with 5 s read timeout, recorded as a limitation.
- **Note**: confirm `Group.concurrent` behaviour on the single-threaded fallback during implementation.

## R7. Rendering and assets

- **Decision**: HTML built with escaping helpers into an arena per request; stylesheet and the ~30-line script embedded as Zig string constants in `assets.zig`, served at `/_/app.css` and `/_/app.js` with long cache and a content hash in the URL. The script only persists the sidebar collapse state and opens the profile menu; the menu and toggle also work without it (`<details>` for the menu, a checkbox-hack-free link for the toggle that sets a cookie).
- **Rationale**: satisfies FR-018; no build step (constitution VII).

## R8. Visual structure

- **Decision**: CSS custom properties for the three surfaces, border colour, radius 8px, accent, with `prefers-color-scheme` selecting light or dark values; layout via CSS grid with `--rail-width: 56px`, `--sidebar-width: 280px`, content column max `1024px`. Below 900px the sidebar becomes an overlay drawer.
- **Source**: `dashboard-ui.md` section 1 (observed dark screenshot). Light palette is OpenMint's own (spec Assumption). Contrast verified by a test that computes ratios for the declared token pairs.

## R9. Startup behaviour

- **Decision**: `openmint serve [--data DIR] [--port N] [--host ADDR] [--secure-cookies]`. Order: parse flags, create/validate data directory, take LOCK, load state, bind port, print address. Each failure prints one line and exits 1 (FR-020). Data format carries `"format": 1`; a larger number refuses to start.

## R10. Process-compose

- **Decision**: remove `disabled: true` from `dashboard`; command `./zig-out/bin/openmint serve --data .openmint/data --port 4100`; readiness probe `GET /` accepts the 303 redirect to setup or sign-in (probe treats any 2xx/3xx as ready).
- **Rationale**: FR-021; `.openmint/` is already git-ignored.

## Resolved unknowns

None were open in Technical Context; the items above are the decisions the constitution asked this plan to make.
