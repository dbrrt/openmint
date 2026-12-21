# HTTP contract: Projects and Site Serving (D02)

Dashboard routes require a session. Site routes do not.

## Dashboard

| Method, path | Effect |
|--------------|--------|
| GET `/projects/new` | new-project form |
| POST `/projects/new` | creates the project and starts a build; 303 to `/publishes` |
| POST `/projects/<slug>/rebuild` | starts another build; 303 to `/publishes` |

## Site

| Request | Response |
|---------|----------|
| GET `/sites/<slug>/` | live `index.html`, or a not-published page if there is no live build |
| GET `/sites/<slug>/<path>` | the matching artifact file |
| GET `/sites/<slug>/<page>.md` | the Markdown file when present |
| unknown path under `/sites/<slug>/` | `404.html` with status 404 |
