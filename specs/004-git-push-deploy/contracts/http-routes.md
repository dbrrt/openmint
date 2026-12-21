# HTTP contract: Git Push to Deploy (D04)

| Method, path | Auth | Effect |
|--------------|------|--------|
| GET `/settings/project/git-settings` | session | Git settings form |
| POST `/settings/project/git-settings` | session | save settings and start a deployment |
| POST `/hooks/<slug>` | webhook secret | start or queue a deployment for a push to the deployment branch |
