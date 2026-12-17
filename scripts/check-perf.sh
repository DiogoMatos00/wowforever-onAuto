#!/bin/sh
# Fails if an addon Lua file (outside tools/, spec/ and scripts/) uses OnUpdate.
cd "$(dirname "$0")/.." || exit 2
found=$(find . \( -path ./.git -o -path ./.worktrees -o -path ./.release -o -path ./tools -o -path ./spec -o -path ./scripts \) -prune -o -name '*.lua' -type f -print0 | xargs -0 -r grep -n 'OnUpdate')
if [ -n "$found" ]; then
    echo "OnUpdate is not allowed in addon files:"
    echo "$found"
    exit 1
fi
echo "check-perf: ok"
