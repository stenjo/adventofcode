const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

/// True if a pattern of length `p`, repeated, can produce `barcode`:
/// all characters a multiple of `p` apart agree, and '?' matches anything.
fn repeatsEvery(barcode: []const u8, p: usize) bool {
    for (0..p) |start| {
        var letter: ?u8 = null; // the first real letter seen at start, start+p, start+2p, …
        var i = start;
        while (i < barcode.len) : (i += p) {
            const b = barcode[i];
            if (b == '?') continue;
            if (letter) |l| {
                if (b != l) return false;
            } else letter = b;
        }
    }
    return true;
}

/// Length of the shortest pattern that, repeated, matches the barcode.
fn getInstructions(barcode: []const u8) u64 {
    for (1..barcode.len) |p| {
        if (repeatsEvery(barcode, p)) return p;
    }
    return barcode.len;
}

test "getInstructions" {
    try std.testing.expectEqual(3, getInstructions("rgbrgbrgbr"));
    try std.testing.expectEqual(2, getInstructions("?rv"));
    try std.testing.expectEqual(1, getInstructions("???"));
    try std.testing.expectEqual(3, getInstructions("r?v")); // '?' between two different letters
}

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    _ = allocator;

    var total: u64 = 0;
    var barCodes = aoc.lines(data);
    while (barCodes.next()) |line| {
        const barcode = std.mem.trimEnd(u8, line, "\r");
        total += getInstructions(barcode);
    }
    return total;
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    // Join all the lines into one long barcode.
    var barcode: std.ArrayList(u8) = .empty;
    defer barcode.deinit(allocator);

    var barCodes = aoc.lines(data);
    while (barCodes.next()) |line| {
        try barcode.appendSlice(allocator, std.mem.trimEnd(u8, line, "\r"));
    }
    return getInstructions(barcode.items);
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
    const expected: u64 = 16; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 16; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
