# Research: Projects and Site Serving (D02)

## R1. Storage

- **Decision**: keep the D01 JSON store and add `projects.json`. Artifacts live under `<data>/builds/<slug>/<deployment-id>/`. The live pointer is a field on the project record, written atomically with the project file.
- **Rationale**: D02 still holds a handful of records. The constitution's database-file wording was already deferred in D01; D02 does not yet need relational queries.
- **Alternatives**: SQLite amalgamation (still a C compile and about 9 MB before queries need it).

## R2. Build

- **Decision**: call the existing `pipeline.build` and `pipeline.emit` into the artifact directory. Do not change the generator.
- **Rationale**: the D02 check is byte equality with `openmint build`.

## R3. Git fetch

- **Decision**: run `git clone --depth 1 --branch <branch> <url> <dest>` with `std.process.run`. A missing `git` or a failed clone fails the build.
- **Rationale**: standard library has no Git client; the operator already has Git for docs repositories.

## R4. Site serving

- **Decision**: requests under `/sites/<slug>/` are public. Map `/` to `index.html`, `/page` to `page/index.html` or `page.html`, and unknown paths to `404.html`. Serve `.md` when that file exists. Do not rewrite redirect documents into HTTP redirects.
- **Rationale**: matches static hosting of the build output.

## R5. Concurrency

- **Decision**: one in-memory flag per project. A second build request waits until the first finishes.
- **Rationale**: FR-012; a queue table is D04.
