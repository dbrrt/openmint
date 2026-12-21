# Research: Publishes Overview (D03)

- Background builds use a thread so `/publishes` can show **Updating** before the build finishes.
- The log is stored on the deployment and exposed at `/publishes/deployments/<id>/log`.
- The detail page polls that address while the status is **Updating**.
- Synchronous `createAndBuild` stays available for D02 tests.
