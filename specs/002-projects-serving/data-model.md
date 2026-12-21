# Data Model: Projects and Site Serving (D02)

File in the data directory: `projects.json`, replaced atomically.

## Project

| Field | Type | Rules |
|-------|------|-------|
| `id` | string | random hex |
| `name` | string | 1 to 100 characters, trimmed |
| `slug` | string | 1 to 63 characters, `[a-z0-9-]`, unique |
| `source` | string | `local` or `git` |
| `local_path` | string | required when `source` is `local`; must exist and contain `docs.json` or `docs/docs.json` |
| `git_url` | string | required when `source` is `git` |
| `branch` | string | default `main` |
| `content_dir` | string | optional relative path, no trailing slash, no `..` |
| `live_deployment_id` | string | empty until the first successful build |
| `created_at` | RFC 3339 string | |

## Deployment

| Field | Type | Rules |
|-------|------|-------|
| `id` | string | random hex |
| `project_id` | string | must exist |
| `status` | string | `succeeded` or `failed` |
| `artifact_path` | string | directory under `builds/<slug>/<id>/` |
| `error` | string | empty on success |
| `created_at` | RFC 3339 string | |

## State transitions

- Project created → first build starts.
- Build `succeeded` → `live_deployment_id` becomes this deployment.
- Build `failed` → `live_deployment_id` stays unchanged.
