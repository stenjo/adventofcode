const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    // Count how often each number appears.
    var counts: std.AutoHashMapUnmanaged(u64, u64) = .empty;
    defer counts.deinit(allocator);

    var lines = std.mem.tokenizeAny(u8, data, "\r\n");
    while (lines.next()) |line| {
        const n = try std.fmt.parseInt(u64, std.mem.trim(u8, line, " \t"), 10);
        const entry = try counts.getOrPut(allocator, n);
        if (!entry.found_existing) entry.value_ptr.* = 0;
        entry.value_ptr.* += 1;
    }

    // Sort the distinct numbers by count, most frequent first.
    const Pair = struct { value: u64, count: u64 };
    const pairs = try allocator.alloc(Pair, counts.count());
    defer allocator.free(pairs);

    var it = counts.iterator();
    var i: usize = 0;
    while (it.next()) |e| : (i += 1) {
        pairs[i] = .{ .value = e.key_ptr.*, .count = e.value_ptr.* };
    }
    std.mem.sort(Pair, pairs, {}, struct {
        fn lessThan(_: void, a: Pair, b: Pair) bool {
            if (a.count != b.count) return a.count > b.count;
            return a.value > b.value; // tie-break: larger number first
        }
    }.lessThan);

    // Multiply the three most frequent numbers.
    var product: u64 = 1;
    for (pairs[0..@min(3, pairs.len)]) |p| product *= p.value;
    return product;
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    // Count how often each number appears.
    var counts: std.AutoHashMapUnmanaged(u64, u64) = .empty;
    defer counts.deinit(allocator);

    var lines = std.mem.tokenizeAny(u8, data, "\r\n");
    while (lines.next()) |line| {
        const n = try std.fmt.parseInt(u64, std.mem.trim(u8, line, " \t"), 10);
        const entry = try counts.getOrPut(allocator, n);
        if (!entry.found_existing) entry.value_ptr.* = 0;
        entry.value_ptr.* += 1;
    }

    // Sort the distinct numbers by count, least frequent first.
    const Pair = struct { value: u64, count: u64 };
    const pairs = try allocator.alloc(Pair, counts.count());
    defer allocator.free(pairs);

    var it = counts.iterator();
    var i: usize = 0;
    while (it.next()) |e| : (i += 1) {
        pairs[i] = .{ .value = e.key_ptr.*, .count = e.value_ptr.* };
    }
    std.mem.sort(Pair, pairs, {}, struct {
        fn lessThan(_: void, a: Pair, b: Pair) bool {
            if (a.count != b.count) return a.count < b.count;
            return a.value < b.value; // tie-break: smaller number first
        }
    }.lessThan);

    // Multiply the three least frequent numbers.
    var product: u64 = 1;
    for (pairs[0..@min(3, pairs.len)]) |p| product *= p.value;
    return product;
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
    const expected: u64 = 193050; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
