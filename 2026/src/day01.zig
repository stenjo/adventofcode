const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    _ = allocator;

    for (data) |c| {
        _ = c;
    }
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
    const expected: u64 = 186276; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 0; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
