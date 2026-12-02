const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

/// The letters round the wheel; a letter's index is its slot (0 = 'r' … 5 = 'v').
const wheel = "roygbv";

/// The wheel slot for `letter`, or null if it isn't on the wheel.
fn slotOf(letter: u8) ?u64 {
    return std.mem.indexOfScalar(u8, wheel, letter);
}

/// Steps moving forward from slot `from` to slot `to`: 1 to 6, where landing on
/// the slot you're already on is a full turn.
fn stepsBetween(from: u64, to: u64) u64 {
    return (to + wheel.len - from - 1) % wheel.len + 1;
}

/// Steps from `position` to `letter`, without moving. Unknown letters take 0 steps.
fn stepsTo(letter: u8, position: u64) u64 {
    const slot = slotOf(letter) orelse return 0;
    return stepsBetween(position, slot);
}

/// Moves `position` to `letter`'s slot and returns the steps taken.
/// Unknown letters take 0 steps and leave `position` unchanged.
fn getSteps(letter: u8, position: *u64) u64 {
    const slot = slotOf(letter) orelse return 0;
    const steps = stepsBetween(position.*, slot);
    position.* = slot;
    return steps;
}

/// Index of the first letter in `letters` that is the most steps from `position`.
fn farthestIndex(letters: []const u8, position: u64) usize {
    var best: usize = 0;
    var bestSteps: u64 = 0;
    for (letters, 0..) |letter, i| {
        const steps = stepsTo(letter, position);
        if (steps > bestSteps) {
            best = i;
            bestSteps = steps;
        }
    }
    return best;
}

/// Visit the letters in the order given.
pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    _ = allocator;

    var distance: u64 = 0;
    var position: u64 = 0;
    for (std.mem.trimEnd(u8, data, "\r\n")) |letter| {
        distance += getSteps(letter, &position);
    }
    return distance;
}

/// Visit every letter once, each time picking the letter for the current slot if one is
/// left, otherwise the remaining letter that is the most steps away.
pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    var remaining: std.ArrayList(u8) = .empty;
    defer remaining.deinit(allocator);
    try remaining.appendSlice(allocator, std.mem.trimEnd(u8, data, "\r\n"));

    var distance: u64 = 0;
    var position: u64 = 0;
    while (remaining.items.len > 0) {
        const next = std.mem.indexOfScalar(u8, remaining.items, wheel[position]) orelse
            farthestIndex(remaining.items, position);
        distance += getSteps(remaining.orderedRemove(next), &position);
    }
    return distance;
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    std.debug.print("Part 1: {d}\n", .{try part1(allocator, input)});
    std.debug.print("Part 2: {d}\n", .{try part2(allocator, input)});
}

// ---- Tests ----

/// Checks the steps `getSteps` returns for `letter` from `start`, and where it ends up.
fn expectSteps(letter: u8, start: u64, steps: u64, end: u64) !void {
    var position = start;
    try std.testing.expectEqual(steps, getSteps(letter, &position));
    try std.testing.expectEqual(end, position);
}

test "getSteps" {
    //                letter, start, steps, end
    try expectSteps('r', 0, 6, 0);
    try expectSteps('o', 0, 1, 1);
    try expectSteps('y', 0, 2, 2);
    try expectSteps('g', 0, 3, 3);
    try expectSteps('b', 0, 4, 4);
    try expectSteps('v', 0, 5, 5);
    try expectSteps('r', 5, 1, 0);
    try expectSteps('r', 4, 2, 0);
    try expectSteps('r', 1, 5, 0);
    try expectSteps('x', 0, 0, 0);
}

test "part 1 - sample" {
    try std.testing.expectEqual(30, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    try std.testing.expectEqual(6, try part2(std.testing.allocator, "r"));
    try std.testing.expectEqual(33, try part2(std.testing.allocator, "vrvbvg"));
    try std.testing.expectEqual(55, try part2(std.testing.allocator, "groovyyoyo"));
    try std.testing.expectEqual(103, try part2(std.testing.allocator, "roygbvroygbvroygbv"));
}
