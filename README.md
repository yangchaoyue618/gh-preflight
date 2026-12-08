# gh-preflight

Check a pull request before you push it.

A lot of review cycles are wasted on mistakes that a script could catch: an
empty diff, a missing or mismatched DCO sign-off, unrelated files in the
branch, or claiming an issue that was already assigned to someone else.

`gh-preflight` is a single read-only shell script for those checks. It never
changes git state and never posts a comment.

## Usage

```sh
# Before pushing a branch
gh-preflight pr [BASE]        # BASE defaults to origin/main

# Before claiming an issue (needs GH_TOKEN or GITHUB_TOKEN)
gh-preflight issue OWNER/REPO NUMBER
```

Exit status is 0 when every check passes and 1 otherwise.

## PR checks

1. staged changes or new commits exist (catches the empty PR from a `write-tree`
   without `git add`)
2. the branch actually differs from the base
3. every commit has a `Signed-off-by` whose email matches the commit author
4. prints the changed files so you can spot stray changes yourself

## Issue checks

- `assignees` is empty
- no pull request is cross-referenced from the issue

Both were learned the hard way: two contributions in a row were closed as
duplicates of issues that were already assigned or already had a PR.

## Requirements

`bash`, `git`, and for the issue check `curl`, `python3`, and a GitHub token in
`GH_TOKEN` or `GITHUB_TOKEN`.

## License

MIT
