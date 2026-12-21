# Data Model: Publishes Overview (D03)

Deployment fields added to `projects.json`:

| Field | Type | Rules |
|-------|------|-------|
| `update` | string | **Creating your site** for the first publish, otherwise **Manual update** |
| `changes` | string | em dash when unknown |
| `commit_message` | string | from Git when available |
| `author` | string | from Git when available |
| `status` | string | `building`, `succeeded`, `partially_failed`, or `failed` |
| `log` | string | newline-separated build log |
| `failed_pages` | string | newline-separated, at most 10 shown |
| `skipped_pages` | string | newline-separated, at most 10 shown |
