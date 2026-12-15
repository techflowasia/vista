#!/usr/bin/env bash
# List commits on the upstream branch (default origin/main) that have no
# equivalent content on the target branch (default origin/develop).
#
# Cherry-picks rewrite SHAs, so `git log target..upstream` always over-reports.
# Each non-merge commit is classified instead:
#
#   SAME     a commit with an identical patch (git patch-id) is on the target.
#   PORTED   no identical patch, but the target has a commit with the same PR
#            number "(#1234)" or the same subject. Usually a cherry-pick with
#            conflict fixes. Review with --verbose.
#   MISSING  neither. This is what still needs a decision.
#
# Exit status: 0 nothing missing, 1 at least one MISSING commit, 2 usage/git error.
#
# Usage:
#   scripts/check-upstream-sync.sh [--fetch] [--verbose] [--upstream REF] [--target REF]
#
#   --fetch      run `git fetch origin --prune` first
#   --verbose    also list SAME commits, and for PORTED commits show the target
#                commit and which files differ between the two
#   --upstream   branch to read new commits from (default: origin/main)
#   --target     branch that should contain them   (default: origin/develop)
set -uo pipefail

upstream="origin/main"
target="origin/develop"
do_fetch=0
verbose=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --fetch) do_fetch=1 ;;
    --verbose|-v) verbose=1 ;;
    --upstream) upstream="${2:?--upstream needs a ref}"; shift ;;
    --target) target="${2:?--target needs a ref}"; shift ;;
    -h|--help) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

if [ "$do_fetch" -eq 1 ]; then
  git fetch origin --prune || { echo "git fetch failed" >&2; exit 2; }
fi

for ref in "$upstream" "$target"; do
  git rev-parse --verify --quiet "$ref^{commit}" >/dev/null \
    || { echo "unknown ref: $ref (try --fetch)" >&2; exit 2; }
done

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Subjects of everything on the target, for PR number / subject matching.
git log --no-merges --format='%H%x09%s' "$target" > "$tmp/target.tsv"

# Files touched by a commit, sorted.
files_of() { git show --format= --name-only "$1" | sort; }

same=0; ported=0; missing=0
: > "$tmp/missing.txt"
: > "$tmp/ported.txt"
: > "$tmp/same.txt"

# `git cherry target upstream`: "-" = patch-equivalent commit exists on target,
# "+" = it does not. Merge commits are skipped by git cherry.
while read -r mark sha; do
  subject="$(git show -s --format=%s "$sha")"
  short="$(git rev-parse --short "$sha")"
  line="$short $subject"

  if [ "$mark" = "-" ]; then
    same=$((same + 1))
    echo "$line" >> "$tmp/same.txt"
    continue
  fi

  match=""
  pr="$(printf '%s' "$subject" | grep -oE '\(#[0-9]+\)$' | tail -n1)"
  if [ -n "$pr" ]; then
    # $pr already includes the parentheses, e.g. "(#1234)", so "(#12)" cannot
    # match "(#123)".
    match="$(awk -F'\t' -v p="$pr" 'index($2, p) { print $1; exit }' "$tmp/target.tsv")"
  fi
  if [ -z "$match" ]; then
    match="$(awk -F'\t' -v s="$subject" '$2 == s { print $1; exit }' "$tmp/target.tsv")"
  fi

  if [ -n "$match" ]; then
    ported=$((ported + 1))
    detail=""
    if [ "$verbose" -eq 1 ]; then
      detail=" -> target $(git rev-parse --short "$match")"
      only_up="$(comm -23 <(files_of "$sha") <(files_of "$match") | tr '\n' ' ')"
      only_tg="$(comm -13 <(files_of "$sha") <(files_of "$match") | tr '\n' ' ')"
      [ -n "$only_up" ] && detail="$detail"$'\n'"      files only in upstream commit: $only_up"
      [ -n "$only_tg" ] && detail="$detail"$'\n'"      files only in target commit:   $only_tg"
    fi
    printf '%s%s\n' "$line" "$detail" >> "$tmp/ported.txt"
  else
    missing=$((missing + 1))
    echo "$line" >> "$tmp/missing.txt"
  fi
done < <(git cherry "$target" "$upstream")

echo "upstream: $upstream ($(git rev-parse --short "$upstream"))"
echo "target:   $target ($(git rev-parse --short "$target"))"
echo "merge-base: $(git rev-parse --short "$(git merge-base "$upstream" "$target")")"
echo
echo "SAME: $same   PORTED: $ported   MISSING: $missing"

if [ "$missing" -gt 0 ]; then
  echo
  echo "MISSING (no equivalent content on $target):"
  sed 's/^/  /' "$tmp/missing.txt"
fi

if [ "$ported" -gt 0 ]; then
  echo
  echo "PORTED (same PR/subject on $target, patch differs):"
  sed 's/^/  /' "$tmp/ported.txt"
fi

if [ "$verbose" -eq 1 ] && [ "$same" -gt 0 ]; then
  echo
  echo "SAME (identical patch on $target):"
  sed 's/^/  /' "$tmp/same.txt"
fi

[ "$missing" -eq 0 ]
