#!/usr/bin/env bash
# Cut release v$VERSION from the current checkout of the default branch: bump
# the Helm chart version(s), commit, tag, push, optionally create a GitHub
# Release, and (when pushing with GITHUB_TOKEN) start the publish workflow(s)
# on the tag.
#
# Shared across akarnani's hobby repos: keep this file identical in each.
# Per-repo settings come from .github/release.env:
#   RELEASE_CHARTS             Chart.yaml paths whose version/appVersion are set
#                              to the release version (space-separated, may be empty)
#   RELEASE_GITHUB_RELEASE     "true" to also create a GitHub Release for the tag
#   RELEASE_PUBLISH_WORKFLOWS  workflow files to dispatch on the tag when the
#                              push was made with GITHUB_TOKEN (space-separated)
#
# Env:
#   VERSION        new version, X.Y.Z (no "v")
#   LAST_TAG       previous tag, for the commit message (may be empty)
#   COMMITS_FILE   Markdown commit list from release-check.sh (may be empty)
#   RELEASE_KIND   short label for the commit/tag message, e.g. "automated patch release"
#   HAS_BOT_TOKEN  "true" if pushing with RELEASE_BOT_TOKEN (the tag push or
#                  release then triggers the publish workflows by itself)
#   DRY_RUN        "true" to stop before committing
set -euo pipefail

# shellcheck source=/dev/null
source "$(dirname "$0")/../release.env"
RELEASE_KIND=${RELEASE_KIND:-release}
BRANCH=${BRANCH:-$(git rev-parse --abbrev-ref HEAD)}
TAG="v${VERSION}"

if [[ ! $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::Version '${VERSION}' is not X.Y.Z"; exit 1
fi
if git rev-parse -q --verify "refs/tags/${TAG}" >/dev/null; then
  echo "::error::${TAG} already exists"; exit 1
fi

for chart in ${RELEASE_CHARTS:-}; do
  sed -i -E "s/^version: .*/version: ${VERSION}/; s/^appVersion: .*/appVersion: \"${VERSION}\"/" "$chart"
done
git diff

msg_file="${RUNNER_TEMP:-/tmp}/release-msg.txt"
notes_file="${RUNNER_TEMP:-/tmp}/release-notes.md"
{
  echo "Release ${TAG}"
  echo
  echo "${RELEASE_KIND^}. Changes since ${LAST_TAG:-the beginning}:"
  echo
  if [[ -s ${COMMITS_FILE:-} ]]; then
    # shellcheck disable=SC2016
    sed -E 's/^- \[[x ]\] \[`([0-9a-f]+)`\]\([^)]*\) /- \1 /' "$COMMITS_FILE"
  fi
} > "$msg_file"
{
  echo "${RELEASE_KIND^}. Changes since ${LAST_TAG:-the beginning}:"
  echo
  [[ -s ${COMMITS_FILE:-} ]] && sed -E 's/^- \[[x ]\] /- /' "$COMMITS_FILE"
} > "$notes_file"
cat "$msg_file"

if [[ ${DRY_RUN:-false} == true ]]; then
  echo "Dry run: not committing, tagging or pushing ${TAG}."
  [[ -n ${RELEASE_CHARTS:-} ]] && git checkout -- ${RELEASE_CHARTS}
  exit 0
fi

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
if ! git diff --quiet; then
  git commit -a -F "$msg_file"
fi
git tag -a "$TAG" -m "Release ${TAG} (${RELEASE_KIND})"
git push --atomic origin "HEAD:${BRANCH}" "refs/tags/${TAG}"

if [[ ${RELEASE_GITHUB_RELEASE:-false} == true ]]; then
  gh release create "$TAG" --verify-tag --title "$TAG" --notes-file "$notes_file"
fi

if [[ ${HAS_BOT_TOKEN:-false} != true ]]; then
  # Tags and releases made with GITHUB_TOKEN don't trigger workflows, so
  # start the publish workflows on the new tag explicitly.
  for wf in ${RELEASE_PUBLISH_WORKFLOWS:-}; do
    gh workflow run "$wf" --ref "$TAG"
  done
fi

if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then
  {
    echo "### Released ${TAG}"
    echo
    for wf in ${RELEASE_PUBLISH_WORKFLOWS:-}; do
      echo "- Publishing via [${wf} on ${TAG}](${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/workflows/${wf}?query=branch%3A${TAG})"
    done
    echo
    [[ -s ${COMMITS_FILE:-} ]] && cat "$COMMITS_FILE"
  } >> "$GITHUB_STEP_SUMMARY"
fi
