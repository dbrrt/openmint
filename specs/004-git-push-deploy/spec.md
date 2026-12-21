# Feature Specification: Git Push to Deploy (D04)

**Feature Branch**: `004-git-push-deploy` (no git branch created; no git extension installed)

**Created**: 2026-12-20

**Status**: Draft

**Input**: User description: "Deploy on push: per-project webhook endpoint with secret verification, deployment branch and content directory settings, deploy key or token credentials, and the rule that one build runs per project and branch while later triggers queue."

## Parity Scope *(mandatory)*

**Roadmap entry**: D04 Git push to deploy (`references/spec-roadmap.md`)

**References read**: `references/deploy.md` sections 2, 3, 4; `references/dashboard.md` section 6.9; `references/dashboard-ui.md` section 4; `.specify/memory/constitution.md` principles III, IV, V

**Surface area**: deploy, dashboard

**Tier**: required for Git settings names, deployment branch behaviour, and push-to-deploy; OpenMint-specific for the self-hosted webhook URL and token

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Connect a repository and see the webhook (Priority: P1)

A signed-in owner opens **Git settings**, sets the repository, deployment branch, and content directory, and copies the webhook URL and secret into the Git host.

**Why this priority**: Nothing can deploy on push until the connection and secret exist.

**Independent Test**: Open `/settings/project/git-settings`, save a repository URL and branch `main`, and confirm the page shows the webhook URL and secret.

**Acceptance Scenarios**:

1. **Given** a project, **When** the owner opens **Git settings**, **Then** the page shows repository, deployment branch, content directory, webhook URL, and webhook secret.
2. **Given** the form, **When** the owner saves branch `main` and a content directory, **Then** those values are kept after reload.
3. **Given** a content directory with a trailing slash, **When** the form is saved, **Then** the stored path has no trailing slash.
4. **Given** saved Git settings, **When** the save succeeds, **Then** a new deployment starts.

---

### User Story 2 - Deploy when the deployment branch is pushed (Priority: P1)

The Git host sends a push event to the project webhook. If the secret matches and the branch is the deployment branch, the server builds that commit and publishes it.

**Why this priority**: This is the deploy-on-push behaviour.

**Independent Test**: POST a signed push payload for `refs/heads/main` and confirm a new publish starts; POST the same payload with a bad secret and confirm it is rejected.

**Acceptance Scenarios**:

1. **Given** a configured webhook secret, **When** a push to the deployment branch arrives with a valid secret, **Then** a deployment starts.
2. **Given** a push with a missing or wrong secret, **When** the webhook is called, **Then** the request is rejected and no deployment starts.
3. **Given** a push to another branch, **When** the webhook is called with a valid secret, **Then** no production deployment starts.
4. **Given** a private repository token, **When** a deploy runs, **Then** the server uses that token to fetch the repository.

---

### User Story 3 - Queue a push that arrives during a build (Priority: P2)

A second push arrives while a build for the same project and branch is running. The second trigger waits and runs after the first build finishes.

**Why this priority**: The documented rule is one build at a time, with later triggers queued.

**Independent Test**: Start a build, send a second valid push, and confirm the second deployment starts only after the first finishes.

**Acceptance Scenarios**:

1. **Given** a running build, **When** another valid push to the same branch arrives, **Then** that trigger is queued.
2. **Given** a queued trigger, **When** the running build finishes, **Then** the queued build starts.

---

### Edge Cases

- The webhook body is not valid JSON: the request is rejected.
- The payload has no branch ref: no deployment starts.
- The project has no webhook secret yet: the webhook is rejected.
- A local-path project can still receive Git settings later and switch to the Git URL.
- The token is never written into the build log or the published site.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: `/settings/project/git-settings` MUST let a signed-in user set the repository URL, deployment branch, content directory, and access token.
- **FR-002**: The deployment branch MUST default to `main`.
- **FR-003**: The content directory MUST be stored without a trailing slash.
- **FR-004**: Each project MUST have a webhook URL and a webhook secret of at least 32 characters.
- **FR-005**: `POST` to the project webhook MUST reject a request whose secret does not match.
- **FR-006**: A verified push to the deployment branch MUST start a production deployment.
- **FR-007**: A verified push to any other branch MUST NOT start a production deployment.
- **FR-008**: Saving Git settings MUST start a deployment.
- **FR-009**: At most one build MUST run at a time for a project and branch; a later trigger MUST queue and start when the running build finishes.
- **FR-010**: An access token MUST be used when fetching the repository and MUST NOT appear in logs or the published site.
- **FR-011**: The webhook MUST NOT require a dashboard session.

### Parity Contract *(mandatory unless Tier is OpenMint-specific)*

| ID | Identifier or rule | Kind | Type / accepted values | Default | Required behaviour | Source | Verified by |
|----|--------------------|------|------------------------|---------|--------------------|--------|-------------|
| PC-001 | `/settings/project/git-settings` | path | route | n/a | Git settings page | `dashboard.md` 1.2, 6.9 | request test |
| PC-002 | Deployment branch | setting | branch name | `main` | pushes to this branch deploy | `deploy.md` 2, 4 | webhook test |
| PC-003 | **docs.json is in a subdirectory** / content directory | setting | relative path, no trailing slash | docs root | build reads `docs.json` from this path | `deploy.md` 2, 3.2 | settings test |
| PC-004 | Push to deployment branch triggers a production build | behaviour | n/a | n/a | verified push starts a deployment | `deploy.md` 1, 4 | webhook test |
| PC-005 | Saving Git settings triggers a deployment | behaviour | n/a | n/a | save starts a build | `deploy.md` 4 | request test |
| PC-006 | One build per project and branch; later triggers queue | behaviour | n/a | n/a | second trigger waits | roadmap D04 | queue test |
| PC-007 | Webhook secret | setting | string, 32+ characters | generated | request without the secret is rejected | `deploy.md` 2.2, 2.3 | webhook test |

### Deviations from Mintlify *(mandatory, write "None" if there are none)*

| ID | What differs | Mintlify behaviour | OpenMint behaviour | Reason |
|----|--------------|--------------------|--------------------|--------|
| DV-001 | Repository connection | GitHub App or provider OAuth | Git URL, access token, and a webhook the operator installs | self-hosting: no vendor GitHub App |
| DV-002 | Webhook URL | provider-specific hosted URLs | `/hooks/<slug>` on the instance origin | self-hosting |
| DV-003 | Preview builds from other branches | pull request creates a preview | ignored in this release | deferred: D06 |
| DV-004 | Status checks on the Git host | check or commit status | not reported back | deferred: later deploy work |
| DV-005 | Git settings field list | not fully specified upstream | repository, branch, content directory, token, webhook URL, secret | upstream ambiguity: `dashboard.md` 6.9 and Gaps |

### Key Entities

- **Project Git settings**: repository URL, deployment branch, content directory, access token, webhook secret.
- **Queued trigger**: one pending deploy for a project and branch.

## Success Criteria *(mandatory)*

- **SC-001**: An owner can save Git settings and copy the webhook URL and secret in under 2 minutes.
- **SC-002**: A correctly signed push to the deployment branch starts a deployment; a bad secret never does.
- **SC-003**: Every one of the 7 Parity Contract rows passes its check, and required coverage does not drop.
- **SC-004**: A push that arrives during a build is deployed after that build finishes.

## Assumptions

- The operator adds the webhook URL and secret to the Git host by hand.
- GitHub `X-Hub-Signature-256` and GitLab `X-Gitlab-Token` are both accepted, and a shared `X-OpenMint-Token` header is accepted for a generic host.
- One queued trigger is kept; a newer queued push replaces an older queued push for the same project and branch.
- Preview deployments from other branches wait for D06.
