# Releasing

This repo uses the shared release flow from
[akarnani/release-actions](https://github.com/akarnani/release-actions), like
akarnani's other hobby repos. The README there has the full rules.

- **Dependency updates release themselves.** When a PR merges to `main`, Auto
  Release releases the next patch version if every commit since the last
  `vX.Y.Z` tag is a dependency update (Dependabot/Renovate, or a message with an
  `Auto-Release: patch` line), a CI/docs-only change, or a merge. Otherwise it
  opens a `release-needed` issue.
- **Don't bump the chart version in a dependency PR.** The release does that.
- **Release by hand:** Actions → Release → Run workflow (patch / minor / major).
- **Settings:** `.github/release.env` (charts to version, GitHub Release on/off,
  publish workflows to start on the tag).
