#!/usr/bin/env bash
# List commits on the upstream branch (default origin/main) that have no
# equivalent content on the target branch (default origin/develop).
#
# Cherry-picks rewrite SHAs, so `git log target..upstream` always over-reports.
# Each non-merge commit is classified instead:
#
#   SAME      a commit with an identical patch (git patch-id) is on the target.
#   PORTED    no identical patch, but the target has a commit with the same PR
#             number "(#1234)" or the same subject. Usually a cherry-pick with
#             conflict fixes. The two patches are then compared line by line
#             (ignoring whitespace) and the result is one of:
#               PORTED  identical content, only context lines differ
#               DRIFT   the target's version changes different lines than the
#                       upstream one; the target is ahead, nothing to port
#               GAP     the target's version drops lines the upstream one adds;
#                       this is content that still needs a decision
#   MISSING   no candidate on the target at all. This is what still needs a
#             decision.
#
# Exit status: 0 nothing missing, 1 at least one MISSING or GAP commit,
#              2 usage/git error.
#
# Usage:
#   scripts/check-upstream-sync.sh [--fetch] [--verbose] [--upstream REF] [--target REF]
#
#   --fetch      run `git fetch origin --prune` first
#   --verbose    also list SAME commits, and for PORTED/DRIFT/GAP commits show
#                the target commit, which files differ, and the first lines of
#                the patch difference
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
    -h|--help) sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

# Changed lines of a commit's patch, without whitespace differences. This is
# what "same content" means here: cherry-picking into a branch whose context
# differs (a version bump, a CI pin) shifts context lines but must not change
# the lines a commit adds or removes.
changed_lines() { git show --format= "$1" | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)' | sed -e 's/[[:space:]]\+/ /g' -e 's/^ //' -e 's/ $//'; }

same=0; ported=0; drift=0; gap=0; missing=0
: > "$tmp/missing.txt"
: > "$tmp/gap.txt"
: > "$tmp/drift.txt"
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

  if [ -z "$match" ]; then
    missing=$((missing + 1))
    echo "$line" >> "$tmp/missing.txt"
    continue
  fi

  # Candidate found by PR number or subject. Confirm it by content: compare the
  # changed lines of the two patches.
  changed_lines "$sha"   > "$tmp/up.lines"
  changed_lines "$match" > "$tmp/tg.lines"
  if diff -q "$tmp/up.lines" "$tmp/tg.lines" >/dev/null; then
    verdict="PORTED"
    ported=$((ported + 1))
  else
    # Lines the upstream patch changes that the target's does not.
    only_up="$(comm -23 <(sort -u "$tmp/up.lines") <(sort -u "$tmp/tg.lines"))"
    only_tg="$(comm -13 <(sort -u "$tmp/up.lines") <(sort -u "$tmp/tg.lines"))"
    if [ -z "$only_up" ]; then
      # Target changes a superset: it already has everything upstream adds.
      verdict="DRIFT"
      drift=$((drift + 1))
    else
      verdict="GAP"
      gap=$((gap + 1))
    fi
  fi

  detail=" -> target $(git rev-parse --short "$match")"
  if [ "$verbose" -eq 1 ]; then
    only_files="$(comm -23 <(files_of "$sha") <(files_of "$match") | tr '\n' ' ')"
    only_files_tg="$(comm -13 <(files_of "$sha") <(files_of "$match") | tr '\n' ' ')"
    [ -n "$only_files" ] && detail="$detail"$'\n'"      files only in upstream commit: $only_files"
    [ -n "$only_files_tg" ] && detail="$detail"$'\n'"      files only in target commit:   $only_files_tg"
  fi
  if [ "$verdict" != "PORTED" ]; then
    # Show the content difference itself, capped so the summary stays readable.
    n_up="$(printf '%s\n' "$only_up" | grep -c . || true)"
    n_tg="$(printf '%s\n' "$only_tg" | grep -c . || true)"
    detail="$detail"$'\n'"      lines only in upstream patch: $n_up   only in target patch: $n_tg"
    if [ "$verbose" -eq 1 ]; then
      detail="$detail"$'\n'"$(printf '%s\n' "$only_up" | head -n 20 | sed 's/^/        /')"
      [ "$n_up" -gt 20 ] && detail="$detail"$'\n'"        ... ($((n_up - 20)) more)"
    fi
  fi

  printf '%s [%s]%s\n' "$line" "$verdict" "$detail" >> "$tmp/$verdict.txt"
done < <(git cherry "$target" "$upstream")

# The report is built in a file first and printed at the end, so a closed
# pipe (e.g. `| head`) only ends `cat`, never a shell builtin's write.
{
echo "upstream: $upstream ($(git rev-parse --short "$upstream"))"
echo "target:   $target ($(git rev-parse --short "$target"))"
echo "merge-base: $(git rev-parse --short "$(git merge-base "$upstream" "$target")")"
echo
echo "SAME: $same   PORTED: $ported   DRIFT: $drift   GAP: $gap   MISSING: $missing"

for kind in MISSING GAP DRIFT PORTED; do
  [ -s "$tmp/$kind.txt" ] || continue
  echo
  case "$kind" in
    MISSING) echo "MISSING (no equivalent content on $target):" ;;
    GAP)     echo "GAP (ported, but the target's version drops lines the upstream patch adds):" ;;
    DRIFT)   echo "DRIFT (ported, target's version changes more lines):" ;;
    PORTED)  echo "PORTED (same PR/subject on $target, content confirmed identical):" ;;
  esac
  sed 's/^/  /' "$tmp/$kind.txt"
done

if [ "$verbose" -eq 1 ] && [ "$same" -gt 0 ]; then
  echo
  echo "SAME (identical patch on $target):"
  sed 's/^/  /' "$tmp/same.txt"
fi
} > "$tmp/report.txt"
cat "$tmp/report.txt" 2>/dev/null || true

[ "$missing" -eq 0 ] && [ "$gap" -eq 0 ]
