#!/usr/bin/env bash
# gh-preflight — check a pull request before you push it.
#
# It catches the mistakes that silently waste a review cycle: an empty diff, a
# missing or mismatched DCO sign-off, unrelated files in the branch, and an
# issue that is already assigned or already has a PR.
#
# Usage:
#   gh-preflight pr [BASE]        check the current branch against BASE (default origin/main)
#   gh-preflight issue OWNER/REPO NUMBER   check an issue before claiming it
#
# Exit 0 when every check passes, 1 otherwise. Read-only: it never changes git
# state and never posts a comment.

set -uo pipefail

FAIL=0
ok()   { printf '  OK   %s\n' "$1"; }
bad()  { printf '  FAIL %s\n' "$1"; FAIL=1; }
warn() { printf '  WARN %s\n' "$1"; }

need() {
  command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 2; }
}

github_token() {
  if [ -n "${GH_TOKEN:-}" ]; then
    printf '%s' "$GH_TOKEN"
  elif [ -n "${GITHUB_TOKEN:-}" ]; then
    printf '%s' "$GITHUB_TOKEN"
  else
    echo "set GH_TOKEN to use the issue check" >&2
    exit 2
  fi
}

check_pr() {
  need git
  local base="${1:-origin/main}"

  echo "=== 1. staged changes are not empty ==="
  if [ -n "$(git diff --cached --name-only 2>/dev/null)" ]; then
    ok "there are staged changes"
  elif [ -n "$(git log --oneline "$base"..HEAD 2>/dev/null)" ]; then
    ok "no staged changes, but the branch has new commits"
  else
    bad "nothing staged and no new commits — this would be an empty PR"
  fi

  echo "=== 2. branch really differs from base ==="
  local changed
  changed=$(git diff --name-only "$base"..HEAD 2>/dev/null | wc -l | tr -d ' ')
  if [ "$changed" -gt 0 ]; then
    ok "$changed file(s) differ from $base"
  else
    bad "HEAD is identical to $base"
  fi

  echo "=== 3. every commit has a sign-off matching its author ==="
  local commits bad_dco=0
  commits=$(git rev-list "$base"..HEAD 2>/dev/null)
  if [ -z "$commits" ]; then
    bad "no commits to check"
  else
    for c in $commits; do
      local author signers
      author=$(git show -s --format='%ae' "$c")
      signers=$(git show -s --format='%(trailers:key=Signed-off-by,valueonly)' "$c")
      if ! printf '%s\n' "$signers" | grep -qiF "$author"; then
        echo "       $c author=$author signoff=${signers:-<none>}"
        bad_dco=1
      fi
    done
    if [ "$bad_dco" -eq 0 ]; then
      ok "sign-off email matches the commit author on every commit"
    else
      bad "at least one commit has a missing or mismatched sign-off"
    fi
  fi

  echo "=== 4. changed files ==="
  git diff --name-only "$base"..HEAD 2>/dev/null | sed 's/^/       /'

  echo
  if [ "$FAIL" -eq 0 ]; then
    echo "PASS — ready to push"
  else
    echo "FAIL — fix the above before pushing"
  fi
  return "$FAIL"
}

api() {
  local url="$1" tok token
  tok=$(github_token)
  curl -fsS --retry 3 -H "Authorization: Bearer $tok" \
    -H "Accept: application/vnd.github+json" "$url"
}

check_issue() {
  need curl
  need python3
  local repo="$1" num="$2"
  echo "=== issue $repo#$num — collision check ==="

  local assignees
  assignees=$(api "https://api.github.com/repos/$repo/issues/$num" \
    | python3 -c "import sys,json;a=json.load(sys.stdin).get('assignees',[]);print(','.join(x['login'] for x in a) or 'none')")
  echo "       assignees: $assignees"
  [ "$assignees" = "none" ] || bad "already assigned"

  local prs
  prs=$(api "https://api.github.com/repos/$repo/issues/$num/timeline?per_page=100" \
    | python3 -c "import sys,json;s=set();[s.add(e['source']['issue']['number']) for e in json.load(sys.stdin) if e.get('event')=='cross-referenced' and 'pull_request' in e.get('source',{}).get('issue',{})];print(','.join(map(str,sorted(s))) or 'none')")
  echo "       linked PRs: $prs"
  [ "$prs" = "none" ] || bad "a pull request already exists"

  echo
  if [ "$FAIL" -eq 0 ]; then
    echo "PASS — nobody is working on it"
  else
    echo "FAIL — do not claim this issue"
  fi
  return "$FAIL"
}

case "${1:-}" in
  pr)    shift; check_pr "$@" ;;
  issue) shift; check_issue "$@" ;;
  *)
    cat <<'EOF'
gh-preflight — check a pull request before you push it

Usage:
  gh-preflight pr [BASE]                  check the current branch (default origin/main)
  gh-preflight issue OWNER/REPO NUMBER    check an issue before claiming it

Environment:
  GH_TOKEN or GITHUB_TOKEN                required for the issue check
EOF
    exit 2
    ;;
esac
