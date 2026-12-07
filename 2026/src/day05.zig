const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

/// One microwave button.
const Op = union(enum) {
    append: u8, // [A]: append digit A (replaces a lone 0)
    mul: u64, // [*A]
    div: u64, // [/A]: rounded down
    replace: [2]u8, // [A->B]: every digit A becomes B (as ASCII digits)
    oct, // [oct]: show the value's octal digits, read as a decimal number
    bksp, // [bksp]: drop the rightmost digit

    fn parse(token: []const u8) !Op {
        const t = std.mem.trim(u8, token, "[]");
        if (std.mem.eql(u8, t, "oct")) return .oct;
        if (std.mem.eql(u8, t, "bksp")) return .bksp;
        if (t[0] == '*') return .{ .mul = try std.fmt.parseInt(u64, t[1..], 10) };
        if (t[0] == '/') return .{ .div = try std.fmt.parseInt(u64, t[1..], 10) };
        if (std.mem.indexOf(u8, t, "->")) |i| return .{ .replace = .{ t[0], t[i + 2] } };
        return .{ .append = try std.fmt.parseInt(u8, t, 10) };
    }

    fn apply(op: Op, v: u64) !u64 {
        var buf: [64]u8 = undefined;
        return switch (op) {
            .append => |a| if (v == 0) a else v * 10 + a,
            .mul => |a| v * a,
            .div => |a| v / a,
            .bksp => v / 10,
            .oct => try std.fmt.parseInt(u64, try std.fmt.bufPrint(&buf, "{o}", .{v}), 10),
            .replace => |r| blk: {
                const s = try std.fmt.bufPrint(&buf, "{d}", .{v});
                for (s) |*c| {
                    if (c.* == r[0]) c.* = r[1];
                }
                break :blk try std.fmt.parseInt(u64, s, 10);
            },
        };
    }
};

test "Op.apply" {
    try std.testing.expectEqual(11, try Op.apply(.oct, 9));
    try std.testing.expectEqual(4, try Op.apply(.{ .append = 4 }, 0));
    try std.testing.expectEqual(0, try Op.apply(.bksp, 9));
    try std.testing.expectEqual(89, try Op.apply(.{ .replace = .{ '1', '9' } }, 81));
    try std.testing.expectEqual(4, try Op.apply(.{ .replace = .{ '0', '4' } }, 0));
    try std.testing.expectEqual(5, try Op.apply(.{ .replace = .{ '1', '0' } }, 15));
}

fn parseOps(allocator: std.mem.Allocator, data: []const u8) ![]Op {
    var ops: std.ArrayList(Op) = .empty;
    errdefer ops.deinit(allocator);
    var tokens = std.mem.tokenizeAny(u8, data, " \r\n");
    while (tokens.next()) |token| try ops.append(allocator, try Op.parse(token));
    return ops.toOwnedSlice(allocator);
}

/// Sum of every distinct value reachable from 0. `presses` caps the number of presses
/// (null: no cap, search until nothing new appears). A press whose result would exceed
/// `max_value` has no effect, so that result is simply skipped.
fn sumReachable(allocator: std.mem.Allocator, ops: []const Op, presses: ?usize, max_value: u64) !u64 {
    var seen: std.AutoHashMapUnmanaged(u64, void) = .empty;
    defer seen.deinit(allocator);
    var frontier: std.ArrayList(u64) = .empty;
    defer frontier.deinit(allocator);

    try seen.put(allocator, 0, {});
    try frontier.append(allocator, 0);

    // Breadth-first: only values seen for the first time are expanded further.
    var depth: usize = 0;
    while (frontier.items.len > 0 and (presses == null or depth < presses.?)) : (depth += 1) {
        var next: std.ArrayList(u64) = .empty;
        errdefer next.deinit(allocator);
        for (frontier.items) |v| {
            for (ops) |op| {
                const n = try op.apply(v);
                if (n > max_value) continue;
                if (!(try seen.getOrPut(allocator, n)).found_existing) try next.append(allocator, n);
            }
        }
        frontier.deinit(allocator);
        frontier = next;
    }

    var sum: u64 = 0;
    var it = seen.keyIterator();
    while (it.next()) |k| sum += k.*;
    return sum;
}

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const ops = try parseOps(allocator, data);
    defer allocator.free(ops);
    return sumReachable(allocator, ops, 3, std.math.maxInt(u64));
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const ops = try parseOps(allocator, data);
    defer allocator.free(ops);
    // The display holds at most 4 digits; any number of presses.
    return sumReachable(allocator, ops, null, 9999);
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
    const expected: u64 = 4268;
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 35332647; // computed (cross-checked in Python), not from the puzzle text
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
