#!/usr/bin/env bash
#
# Build this branch and publish the built package as a git tag that the
# Beleger app installs directly:
#
#   "@nozbe/watermelondb": "github:belegerapp/WatermelonDB#<tag>"
#
#   scripts/release-beleger.sh v0.28.0-beleger.2
#
# The npm package is the BUILT output (dist/), not this repo, so a plain
# `github:` dependency on a source branch would not work. This script builds
# dist/, strips what npm strips on publish (yarn.lock, .gitignore files),
# commits it as a single commit on the orphan-history branch `release` and
# tags it. The source commit is recorded in the commit message.
set -euo pipefail

TAG="${1:?usage: $0 <tag, e.g. v0.28.0-beleger.2>}"
cd "$(dirname "$0")/.."

[ -z "$(git status --porcelain)" ] || { echo "working tree not clean" >&2; exit 1; }
SRC_SHA="$(git rev-parse HEAD)"
SRC_BRANCH="$(git rev-parse --abbrev-ref HEAD)"

npx -y yarn@1.22.22 install --frozen-lockfile --ignore-scripts --silent
rm -rf dist
NODE_ENV=production node ./scripts/make.mjs
# make.mjs copies the .d.ts files asynchronously after it returns
for _ in $(seq 1 30); do [ -f dist/index.d.ts ] && break; sleep 1; done
sleep 2
rm -f dist/yarn.lock
find dist -name .gitignore -delete

WORK="$(mktemp -d)"
git worktree add --detach "$WORK" >/dev/null
(
  cd "$WORK"
  if git show-ref --verify --quiet refs/remotes/origin/release; then
    git checkout -q -B release origin/release
  else
    git checkout -q --orphan release
  fi
  git rm -rfq --ignore-unmatch . >/dev/null
  git clean -fdxq
  cp -a "$OLDPWD/dist/." .
  git add -A
  git commit -q -m "Build ${TAG} from ${SRC_BRANCH}@${SRC_SHA}"
  git tag -a "$TAG" -m "Built package ${TAG} (source: ${SRC_BRANCH}@${SRC_SHA})"
  git push -q origin release "$TAG"
)
git worktree remove --force "$WORK"
echo "published ${TAG}"
