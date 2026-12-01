#!/bin/bash
# Usage: ./new_day.sh <day_number>
set -euo pipefail
cd "$(dirname "$0")"

if [ $# -ne 1 ] || ! [[ "$1" =~ ^[0-9]+$ ]] || [ "$((10#$1))" -lt 1 ] || [ "$((10#$1))" -gt 25 ]; then
    echo "Usage: ./new_day.sh <day_number>  (1-25)"
    exit 1
fi

NAME=$(printf "day%02d" "$((10#$1))")
SRC="src/${NAME}.zig"

if [ -e "$SRC" ]; then
    echo "$SRC already exists"
    exit 1
fi

mkdir -p src data
touch "data/${NAME}.txt" "data/${NAME}_sample.txt"

cat > "$SRC" <<'EOF'
const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    _ = allocator;
    _ = data;
    return 0;
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    _ = allocator;
    _ = data;
    return 0;
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    std.debug.print("Part 1: {d}\n", .{try part1(allocator, input)});
    std.debug.print("Part 2: {d}\n", .{try part2(allocator, input)});
}

test "part 1 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 0; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 0; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
EOF

awk -v day="$NAME" '/new_day.sh adds days above this line/ { print "    \"" day "\"," } { print }' build.zig > build.zig.tmp
mv build.zig.tmp build.zig

echo "Created $SRC, data/${NAME}.txt and data/${NAME}_sample.txt"
echo "Run:  zig build ${NAME}"
echo "Test: zig build test-${NAME}"
