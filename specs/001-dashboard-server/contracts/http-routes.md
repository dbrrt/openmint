# HTTP contract: Dashboard Server (D01)

Server-rendered HTML. Unless stated, GET returns `200 text/html; charset=utf-8` with `cache-control: no-store`. All POSTs are form-encoded (`application/x-www-form-urlencoded`, body at most 64 KiB) and include hidden field `csrf`.

## Command

`openmint serve [--data DIR] [--port N] [--host ADDR] [--secure-cookies]`

| Flag | Default | Meaning |
|------|---------|---------|
| `--data` | `.openmint/data` | data directory, created if missing |
| `--port` | `4100` | listen port |
| `--host` | `127.0.0.1` | listen address |
| `--secure-cookies` | off | add `Secure` to the session cookie |

Exit 1 with one line on: port in use, data dir not writable or a file, another server holds `LOCK`, `format` newer than supported.

## Pre-session routes

| Method, path | Instance not set up | Instance set up |
|--------------|---------------------|-----------------|
| GET `/setup` | setup form | 303 to `/sign-in` |
| POST `/setup` | validates name, email, password, organization name; creates all; sets session; 303 to `/publishes` | 409 page "already set up" |
| GET `/sign-in` | 303 to `/setup` | sign-in form (`?next=` same-site path only) |
| POST `/sign-in` | 303 to `/setup` | success: set cookie, 303 to `next` or `/publishes`; failure: 200 form with one generic message; limited: 429 with `retry-after` |
| POST `/sign-out` | 303 to `/setup` | clears session and cookie, 303 to `/sign-in` |
| GET `/_/app.css`, `/_/app.js` | served | served (`cache-control: public, max-age=31536000, immutable`, hash in query) |

Any other path with no valid session: 303 to `/setup` (not set up) or `/sign-in?next=<path>` (set up).

## Signed-in routes (valid session required)

| Path | Area / section title | Sidebar rows (current in bold) | Breadcrumb |
|------|----------------------|-------------------------------|------------|
| `/` | redirect 303 to `/publishes` | | |
| `/publishes` | Publishes | **Overview**, Previews | Publishes > Overview |
| `/publishes/previews` | Publishes | Overview, **Previews** | Publishes > Previews |
| `/editor` | Editor | Files | Editor |
| `/analytics` | Analytics | Overview | Analytics |
| `/settings/account` | Settings | Account group: **Profile**, Notifications; Organization: General, Members, API keys; Project: Details, Publishing, Git settings | Settings > Profile |
| `/settings/personal/notifications` | Settings | same, **Notifications** current | Settings > Notifications |
| `/settings/organization/general` | Settings | same, **General** | Settings > General |
| `/settings/organization/members` | Settings | same, **Members** | Settings > Members |
| `/settings/organization/api-keys` | Settings | same, **API keys** | Settings > API keys |
| `/settings/project/details` | Settings | same, **Details** | Settings > Details |
| `/settings/project/publishing` | Settings | same, **Publishing** | Settings > Publishing |
| `/settings/project/git-settings` | Settings | same, **Git settings** | Settings > Git settings |
| anything else | 404 page inside the shell | | |

Every page above except `/settings/account` shows a one-paragraph empty state. `/settings/account` contains the profile form (name) and password form (current, new).

| Method, path | Effect |
|--------------|--------|
| POST `/settings/account/profile` | updates name; 303 back |
| POST `/settings/account/password` | requires current password; deletes the user's other sessions; 303 back |
| POST `/sidebar` | sets `omsb=collapsed|expanded` cookie (non-JS toggle); 303 back |

## Cookies

| Name | Content | Attributes |
|------|---------|------------|
| `omsid` | session token | `HttpOnly; SameSite=Lax; Path=/; Max-Age=1209600`; `Secure` with `--secure-cookies` |
| `omsb` | `collapsed` or `expanded` | `SameSite=Lax; Path=/; Max-Age=31536000` |
| `omcsrf` | pre-session CSRF token | `HttpOnly; SameSite=Lax; Path=/; Max-Age=3600` |

## Status codes

`200` page, `303` redirect, `400` invalid form (page re-rendered with field errors, 200 is used for re-rendered forms), `403` bad CSRF token or foreign origin, `404` unknown path, `409` setup already done, `413` body too large, `429` rate limited.
