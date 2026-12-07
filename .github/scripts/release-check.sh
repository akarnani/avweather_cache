#!/usr/bin/env bash
# Decide whether the default branch can be released automatically.
#
# Shared across akarnani's hobby repos (avweather_cache, webcal_sync,
# mealie-backup): keep this file identical in each. Per-repo settings live in
# .github/release.env. See .github/RELEASING.md.
#
# A release is automatic only when every commit since the latest vX.Y.Z tag is
# a dependency update, CI-only, or a merge commit:
#   dep    authored by Dependabot or Renovate, or carrying an
#          "Auto-Release: patch" trailer (the weekly patching PRs add it).
#   ci     touches nothing but .github/ and Markdown files, so it doesn't
#          change what gets shipped.
#   merge  "Merge pull request #N ...": no changes of its own; the commits it
#          brings in are judged one by one.
# Anything else ("other") needs a human to cut the release.
#
# Writes these key=value lines to $GITHUB_OUTPUT (or stdout):
#   status        none | patch-only | needs-manual | skip
#   last_tag      latest vX.Y.Z tag reachable from HEAD_REF
#   next_version  last_tag with the patch component bumped (no "v")
# and a Markdown list of the commits in the range to $COMMITS_FILE.
#
# Optional env:
#   HEAD_REF      ref to evaluate (default HEAD)
#   PUSH_BEFORE   on push events, the previous tip; if the pushed commits hold
#                 no dependency update the run reports "skip", so ordinary
#                 pushes (feature work, release commits) never notify anyone.
set -euo pipefail

HEAD_REF=${HEAD_REF:-HEAD}
COMMITS_FILE=${COMMITS_FILE:-/dev/null}
OUT=${GITHUB_OUTPUT:-/dev/stdout}
REPO_URL=${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}

BOT_EMAIL_RE='(dependabot|renovate)\[bot\]@users\.noreply\.github\.com$'
# Matched against the whole message, so it still counts after a squash merge
# (GitHub copies the squashed commits' messages into the body).
TRAILER_RE='^[[:space:]]*(\*[[:space:]]*)?Auto-Release:[[:space:]]*patch[[:space:]]*$'
DEPENDABOT_SIGNOFF_RE='^[[:space:]]*Signed-off-by: dependabot\[bot\]'
CI_ONLY_RE='^(\.github/|.*\.md$)'

emit() { echo "$1=$2" >> "$OUT"; }

is_dep_commit() {
  local sha=$1
  git log -1 --format='%ae' "$sha" | grep -Eq "$BOT_EMAIL_RE" && return 0
  git log -1 --format='%B' "$sha" | grep -Eiq "$TRAILER_RE|$DEPENDABOT_SIGNOFF_RE"
}

# Prints "merge", "dep", "ci" or "other".
classify_commit() {
  local sha=$1 parents files
  parents=$(git log -1 --format='%p' "$sha" | wc -w)
  if [[ $parents -gt 1 ]]; then echo merge; return; fi
  if is_dep_commit "$sha"; then echo dep; return; fi
  files=$(git diff-tree --no-commit-id --name-only -r "$sha")
  if [[ -n $files ]] && ! grep -Evq "$CI_ONLY_RE" <<< "$files"; then echo ci; return; fi
  echo other
}

if [[ -n ${PUSH_BEFORE:-} && ! ${PUSH_BEFORE} =~ ^0+$ ]] && git cat-file -e "${PUSH_BEFORE}^{commit}" 2>/dev/null; then
  found=false
  while read -r sha; do
    if is_dep_commit "$sha"; then found=true; break; fi
  done < <(git rev-list --no-merges "${PUSH_BEFORE}..${HEAD_REF}")
  if [[ $found != true ]]; then
    echo "Push contains no dependency updates; nothing to do."
    emit status skip
    exit 0
  fi
fi

last_tag=$(git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --merged "$HEAD_REF" --sort=-v:refname | head -n1)
if [[ -z $last_tag ]]; then
  echo "No vX.Y.Z tag found; a manual release is needed to set a baseline."
  emit status needs-manual
  emit last_tag ""
  emit next_version ""
  exit 0
fi

ver=${last_tag#v}
IFS=. read -r major minor patch <<< "$ver"
next_version="${major}.${minor}.$((patch + 1))"
emit last_tag "$last_tag"
emit next_version "$next_version"

mapfile -t shas < <(git rev-list --reverse "${last_tag}..${HEAD_REF}")
: > "$COMMITS_FILE"
if [[ ${#shas[@]} -eq 0 ]]; then
  echo "No commits since ${last_tag}."
  emit status none
  exit 0
fi

deps=0 others=0
for sha in "${shas[@]}"; do
  kind=$(classify_commit "$sha")
  desc=$(git log -1 --format='%s (%an)' "$sha")
  link="[\`${sha:0:7}\`](${REPO_URL}/commit/${sha})"
  printf '  %-6s %s %s\n' "$kind" "${sha:0:7}" "$desc"
  case $kind in
    dep)   echo "- [x] ${link} ${desc}" >> "$COMMITS_FILE"; deps=$((deps + 1)) ;;
    ci)    echo "- [x] ${link} ${desc} _(CI/docs only)_" >> "$COMMITS_FILE" ;;
    merge) echo "- [x] ${link} ${desc} _(merge)_" >> "$COMMITS_FILE" ;;
    *)     echo "- [ ] ${link} ${desc} **(not a dependency update)**" >> "$COMMITS_FILE"
           others=$((others + 1)) ;;
  esac
done

if [[ $others -gt 0 ]]; then
  status=needs-manual
elif [[ $deps -gt 0 ]]; then
  status=patch-only
else
  status=none
fi
echo "Since ${last_tag}: ${#shas[@]} commit(s), ${deps} dependency update(s), ${others} other; status=${status}, next=v${next_version}"
emit status "$status"
