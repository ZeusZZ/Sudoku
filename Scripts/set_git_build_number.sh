#!/bin/bash
# The shared Xcode scheme runs this before building. stdout is the build number.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
config="$root/build/Generated-BuildNumber.xcconfig"
fail() { echo "error: $*" >&2; exit 1; }

# Do not silently use an enclosing repository when the project was copied without Git.
[[ -e "$root/.git" ]] || fail "当前工程缺少 .git，无法统计 Sudoku 的提交数。"
if ! shallow=$(git -C "$root" rev-parse --is-shallow-repository 2>/dev/null); then
    fail "无法读取 Git 历史，请使用包含 .git 的项目仓库。"
fi
if [[ $shallow == true ]]; then
    fail "浅克隆无法计算完整构建号，请先执行 git fetch --unshallow。"
fi
number=$(git -C "$root" rev-list --count HEAD) || fail "无法统计当前 HEAD 的提交数。"
[[ $number =~ ^[1-9][0-9]*$ ]] || fail "无效的 Git 构建号。"

# Avoid triggering a project reload on every build, even for parallel schemes.
mkdir -p "$(dirname "$config")"
tmp=$(mktemp "$config.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
printf 'CURRENT_PROJECT_VERSION = %s\n' "$number" > "$tmp"
if ! cmp -s "$tmp" "$config"; then
    mv -f "$tmp" "$config"
fi
echo "$number"
