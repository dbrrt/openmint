# Research: Git Push to Deploy (D04)

- Webhook URL is `/hooks/<slug>` on the instance origin.
- Secret checks: GitHub `X-Hub-Signature-256` HMAC-SHA256, GitLab `X-Gitlab-Token`, or `X-OpenMint-Token`.
- The push branch is read from JSON `ref` (`refs/heads/<branch>`) or GitLab `ref`.
- A token is inserted into an HTTPS clone URL and is not written to the build log.
- One queued flag per project; the queued build starts when the running build finishes.
