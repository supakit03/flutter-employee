#!/usr/bin/env bash
# Marks released versions with tags on the commit of main where each one arrived.
# Since 2026 a version has four parts, the year first (v26.1.0.1). Older ones have three (v3.9.4).
#   tag-versions.sh new   tags every version on main that has no tag yet
#   tag-versions.sh old   tags the versions listed in .github/old-version-tags.txt
# It only adds tags. An existing tag is never moved or removed.
set -euo pipefail

version_file=lib/screens/account.dart # holds the version people see in the app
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
    version=$(git show "$commit:$version_file" | sed -nE "s/^.*const appVersion = '([0-9]+(\.[0-9]+)+)'.*/\1/p" | sed -n 1p)
    if ! [[ $version =~ ^([0-9]|1[0-9])(\.[0-9]+){2}$ || $version =~ ^[2-9][0-9](\.[0-9]+){3}$ ]]; then
      echo "::error::\"$version\" in $version_file at $commit is not a version like 26.1.0.1"
      failed=$((failed + 1))
      continue
    fi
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
  echo "$failed problem(s), listed above."
  exit 1
fi
