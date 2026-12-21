# Quickstart: Git push to deploy (D04)

```bash
zig build test
python3 .claude/skills/mintlify-parity/scripts/parity_check.py
```

Baseline at the start of D04: required identifiers mentioned 175/507 (35%).

Open `/settings/project/git-settings`, copy the webhook URL and secret, then POST a signed push for the deployment branch and confirm a new publish starts.
