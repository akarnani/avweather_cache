# Releasing

This repo uses the same release flow as akarnani's other hobby repos
(avweather_cache, webcal_sync, mealie-backup). The workflow and script files
listed below are identical across them; only `.github/release.env` differs.

## Dependency updates release themselves

When a dependency PR merges to `main`, **Auto Release**
(`.github/workflows/auto-release.yml`) looks at every commit since the latest
`vX.Y.Z` tag (`.github/scripts/release-check.sh`):

| Commit | Counts as |
| --- | --- |
| Authored by Dependabot or Renovate | dependency update |
| Has an `Auto-Release: patch` trailer (the weekly patching PRs add it) | dependency update |
| Changes only `.github/` or `*.md` files | neutral (doesn't change what ships) |
| `Merge pull request #N ...` | neutral (its commits are judged one by one) |
| Anything else | needs a human |

- If there is at least one dependency update and nothing that needs a human,
  it releases the next **patch** version: sets the Helm chart `version` and
  `appVersion`, commits that to `main`, tags `vX.Y.Z`, and starts the publish
  workflow(s) (`.github/scripts/cut-release.sh`).
- Otherwise it releases nothing and opens (or comments on) a `release-needed`
  issue assigned to the repo owner, listing the commits that blocked it.
- If the release itself fails, it opens a `release-failed` issue.
- Both issues close themselves after the next successful release.

Pushes that contain no dependency update (feature work, the release commit
itself) are ignored, so they never open an issue on their own.

To mark a hand-made commit as a dependency update, end its message with:

```
Auto-Release: patch
```

Don't bump the chart version in a dependency PR; the release does that.

## Releasing by hand

Actions → **Release** → Run workflow, pick `patch` / `minor` / `major` (or type
an exact version). It runs the same `cut-release.sh`. Use it for feature
changes, or when a `release-needed` issue asks for it. A dry run only prints
what it would do.

## Per-repo settings: `.github/release.env`

| Variable | Meaning |
| --- | --- |
| `RELEASE_CHARTS` | `Chart.yaml` files whose `version`/`appVersion` follow the release |
| `RELEASE_GITHUB_RELEASE` | `true` to create a GitHub Release for the tag |
| `RELEASE_PUBLISH_WORKFLOWS` | workflow files that build and publish a tag |

Each publish workflow must accept `workflow_dispatch`: tags and releases made
with the default `GITHUB_TOKEN` don't trigger other workflows, so
`cut-release.sh` dispatches them on the new tag.

## Optional `RELEASE_BOT_TOKEN`

Everything works with the default `GITHUB_TOKEN`. A fine-grained token saved as
the `RELEASE_BOT_TOKEN` Actions secret (Contents, Issues, Actions, Pull
requests and Workflows: read/write) makes the tag push trigger the publish
workflows directly instead. The release commit is pushed straight to `main`,
so branch protection on `main` must allow GitHub Actions (or that token) to
push.
