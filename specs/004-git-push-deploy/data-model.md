# Data Model: Git Push to Deploy (D04)

Project fields added to `projects.json`:

| Field | Type | Rules |
|-------|------|-------|
| `git_url` | string | repository URL |
| `branch` | string | default `main` |
| `content_dir` | string | relative path, no trailing slash, no `..` |
| `token` | string | optional access token; never logged |
| `webhook_secret` | string | at least 32 characters |
| `queued` | boolean | true when a later trigger is waiting |
