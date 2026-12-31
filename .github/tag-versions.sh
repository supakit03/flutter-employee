#!/usr/bin/env bash
# Marks released versions with tags (vX.Y.Z) on the commit of main where each one arrived.
#   tag-versions.sh new   tags every version on main that has no tag yet
#   tag-versions.sh old   tags the versions listed in .github/old-version-tags.txt
# It only adds tags. An existing tag is never moved or removed.
set -euo pipefail

version_file=pubspec.yaml
old_list=.github/old-version-tags.txt
failed=0

has_tag() { git rev-parse --quiet --verify "refs/tags/$1" >/dev/null; }

in_old_list() { [ -f "$old_list" ] && grep -q "^$1 " "$old_list"; }

add_tag() {
  if gh api -X POST "repos/$GITHUB_REPOSITORY/git/refs" -f "ref=refs/tags/$1" -f "sha=$2" >/dev/null; then
    echo "Tagged $1 at $2"
  else
    echo "::error::GitHub refused the tag $1 at $2"
    failed=$((failed + 1))
  fi
}

tag_new() {
  local commit version name
  local -A first_commit=()
  # From the newest commit back, until a version that is already tagged or in the old list.
  for commit in $(git rev-list --first-parent HEAD -- "$version_file"); do
    version=$(git show "$commit:$version_file" | sed -nE 's/^ *"?version"?: *"?([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' | sed -n 1p)
    [ -n "$version" ] || continue
    name="v$version"
    if has_tag "$name" || in_old_list "$name"; then break; fi
    first_commit[$name]=$commit # an older commit with the same version replaces a newer one
  done
  for name in "${!first_commit[@]}"; do add_tag "$name" "${first_commit[$name]}"; done
}

tag_old() {
  local name commit
  while read -r name commit; do
    if has_tag "$name"; then continue; fi
    add_tag "$name" "$commit"
    sleep "${PAUSE:-1}" # GitHub limits how fast one job may create things
  done < <(grep '^v' "$old_list")
}

"tag_$1"
if [ "$failed" -gt 0 ]; then
  echo "$failed tag(s) were refused."
  exit 1
fi
