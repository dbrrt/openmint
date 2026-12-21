# HTTP contract: Publishes Overview (D03)

| Method, path | Effect |
|--------------|--------|
| GET `/publishes` | project card and publishes table |
| GET `/publishes?page=N` | later table page |
| POST `/projects/<slug>/rebuild` | **Manual update** |
| GET `/publishes/deployments/<id>` | deployment detail |
| GET `/publishes/deployments/<id>/log` | build log text |
