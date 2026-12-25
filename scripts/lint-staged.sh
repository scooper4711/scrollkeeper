#!/bin/sh
# Lints before a commit as CI does, and fails only for the files the commit holds. The pre-commit hook in .githooks
# runs it through `make lint-staged`; `make hooks` turns the hook on for a clone and all its worktrees.
#
# It runs CI's own command over the whole repository, so the configuration's included and excluded folders apply
# exactly as on CI (SwiftLint lints any path it is handed, so naming the staged files would be stricter than CI).
# SwiftLint's cache makes a second run take a fraction of a second. Then:
#   - no Swift file staged: pass, before SwiftLint runs;
#   - SwiftLint passes: pass;
#   - SwiftLint finds problems, none of them in a staged file: pass, and say so;
#   - anything else fails, with SwiftLint's output, including a failure that names no file (a broken configuration).
# The working-tree copy of a file is judged, so a partly staged file can fail on lines the commit doesn't hold.
# CI remains the judge. The same file is in each Tableside Toolkit repository: a fix goes to all of them.
set -u

if git diff --cached --quiet --diff-filter=ACMR -- '*.swift'; then
    exit 0
fi
if ! command -v swiftlint >/dev/null 2>&1; then
    echo "lint-staged: SwiftLint isn't installed. Install it with: brew install swiftlint" >&2
    exit 1
fi

output="$(swiftlint lint --strict --quiet 2>&1)" && exit 0

files="$(printf '%s\n' "$output" | sed -n 's/^\(.*\.swift\):[0-9][0-9]*:.*$/\1/p' | sort -u)"
if [ -z "$files" ]; then
    printf '%s\n' "$output" >&2
    echo "lint-staged: SwiftLint failed without naming a file; see above." >&2
    exit 1
fi

failed=0
while IFS= read -r file; do
    if [ ! -f "$file" ]; then
        printf '%s\n' "$output" >&2
        echo "lint-staged: SwiftLint names $file, which isn't a file here; can't tell whether it is staged." >&2
        exit 1
    fi
    git diff --cached --quiet -- "$file"
    case $? in
        0) ;;
        1)
            printf '%s\n' "$output" | grep -F "$file:" >&2
            failed=1
            ;;
        *)
            echo "lint-staged: can't tell whether $file is staged." >&2
            exit 1
            ;;
    esac
done <<EOF
$files
EOF

if [ "$failed" -ne 0 ]; then
    echo "lint-staged: fix the problems above in the files this commit holds." >&2
    exit 1
fi
echo "lint-staged: SwiftLint finds problems only in files this commit doesn't hold; committing." >&2
