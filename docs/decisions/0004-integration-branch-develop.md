# 0004. Integration branch: develop, releases from master

## Context

Changes arrive from several branches, some of them partly finished. A release must be a state that was tested as a
whole, and `master` is where released code is kept. Without a separate integration branch, unfinished work reaches
`master` as soon as it is merged.

## Decision

- Feature and fix branches start from `develop`, and their pull requests target `develop`.
- `develop` is the integration branch. CI (`.github/workflows/ci.yml`) runs `scripts/check.sh` on pushes and pull
  requests to `develop` and `master`.
- `master` receives merges from `develop` when a release is ready. Release tags (`v<version>`) are made on `master`.
- Hotfixes follow the same path: a branch into `develop`, then a merge into `master` and a new patch version.

## Consequences

- Contributors know where to aim a pull request. `CONTRIBUTING.md` says so.
- `master` moves only at release time, so the tag and the released code stay the same commit.
- Two long-lived branches need merges in both directions after a hotfix. That cost is accepted for a small project.
- The release workflow builds from a tag, so the tag must match `VERSION` (checked by the workflow).
