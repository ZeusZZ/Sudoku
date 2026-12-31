#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
repo="$root/Sudoku App"
mkdir -p "$repo/Scripts"
cp Scripts/set_git_build_number.sh "$repo/Scripts/"
git -C "$repo" init -q -b main
git -C "$repo" config user.name Tests
git -C "$repo" config user.email tests@example.com
git -C "$repo" config commit.gpgsign false

check_number() {
    local path=$1 expected=$2
    [[ $(bash "$path/Scripts/set_git_build_number.sh") == "$expected" ]]
    [[ $(cat "$path/build/Generated-BuildNumber.xcconfig") == "CURRENT_PROJECT_VERSION = $expected" ]]
}

git -C "$repo" add Scripts
git -C "$repo" commit -qm first
check_number "$repo" 1
original=$(stat -f %i "$repo/build/Generated-BuildNumber.xcconfig")
check_number "$repo" 1
[[ $(stat -f %i "$repo/build/Generated-BuildNumber.xcconfig") == "$original" ]]
git -C "$repo" switch -qc feature
git -C "$repo" commit -q --allow-empty -m feature
check_number "$repo" 2
git -C "$repo" switch -q main
check_number "$repo" 1
git -C "$repo" commit -q --allow-empty -m main
git -C "$repo" merge -q --no-ff -m merge feature
check_number "$repo" 4
git -C "$repo" worktree add -q --detach "$root/other" HEAD~1
check_number "$root/other" 2

git clone -q --depth=1 "file://$repo" "$root/shallow"
if bash "$root/shallow/Scripts/set_git_build_number.sh" > "$root/out" 2>&1; then
    echo "Unexpected success with shallow history" >&2
    exit 1
fi
grep -q 'unshallow' "$root/out"
[[ ! -e $root/shallow/build/Generated-BuildNumber.xcconfig ]]

# An exported copy inside someone else's repository must not inherit its history.
mkdir -p "$repo/export/Scripts"
cp Scripts/set_git_build_number.sh "$repo/export/Scripts/"
if bash "$repo/export/Scripts/set_git_build_number.sh" > "$root/out" 2>&1; then
    echo "Unexpected success without Sudoku Git metadata" >&2
    exit 1
fi
[[ ! -e $repo/export/build/Generated-BuildNumber.xcconfig ]]
echo 'PASS: repeated builds, branch switch, merge, detached worktree, shallow and missing history'
