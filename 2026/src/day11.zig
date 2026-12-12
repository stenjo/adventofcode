const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

/// One line of the logistics software:
/// `acc = acc + X` or `acc = X - acc`, optionally followed by `if acc < Y` / `if acc > Y`.
const Instr = struct {
    op: enum { add, sub_from },
    x: i64,
    cond: ?Cond = null,

    const Cond = struct { op: enum { lt, gt }, y: i64 };

    fn parse(line: []const u8) !Instr {
        var tokens = std.mem.tokenizeScalar(u8, line, ' ');
        var t: [9][]const u8 = undefined;
        var n: usize = 0;
        while (tokens.next()) |tok| : (n += 1) {
            if (n == t.len) return error.BadInstruction;
            t[n] = tok;
        }
        // acc = <a> <+|-> <b> [if acc <<|>> Y]
        if (n != 5 and n != 9) return error.BadInstruction;
        if (!std.mem.eql(u8, t[0], "acc") or !std.mem.eql(u8, t[1], "=")) return error.BadInstruction;

        var instr: Instr = undefined;
        if (std.mem.eql(u8, t[2], "acc") and std.mem.eql(u8, t[3], "+")) {
            instr = .{ .op = .add, .x = try std.fmt.parseInt(i64, t[4], 10) };
        } else if (std.mem.eql(u8, t[3], "-") and std.mem.eql(u8, t[4], "acc")) {
            instr = .{ .op = .sub_from, .x = try std.fmt.parseInt(i64, t[2], 10) };
        } else return error.BadInstruction;

        if (n == 9) {
            if (!std.mem.eql(u8, t[5], "if") or !std.mem.eql(u8, t[6], "acc")) return error.BadInstruction;
            const op: @FieldType(Cond, "op") = if (std.mem.eql(u8, t[7], "<"))
                .lt
            else if (std.mem.eql(u8, t[7], ">"))
                .gt
            else
                return error.BadInstruction;
            instr.cond = .{ .op = op, .y = try std.fmt.parseInt(i64, t[8], 10) };
        }
        return instr;
    }

    fn apply(self: Instr, acc: i64) !i64 {
        if (self.cond) |c| {
            const holds = switch (c.op) {
                .lt => acc < c.y,
                .gt => acc > c.y,
            };
            if (!holds) return acc;
        }
        return switch (self.op) {
            .add => std.math.add(i64, acc, self.x),
            .sub_from => std.math.sub(i64, self.x, acc),
        };
    }
};

/// Parses the program, one instruction per line. Caller frees the slice.
fn parseProgram(allocator: std.mem.Allocator, data: []const u8) ![]Instr {
    var program: std.ArrayList(Instr) = .empty;
    errdefer program.deinit(allocator);
    var lines = std.mem.tokenizeScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \r");
        if (line.len == 0) continue;
        try program.append(allocator, try Instr.parse(line));
    }
    return program.toOwnedSlice(allocator);
}

fn run(program: []const Instr, start: i64) !i64 {
    var acc = start;
    for (program) |instr| acc = try instr.apply(acc);
    return acc;
}

const item_number = 2026;

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !i64 {
    const program = try parseProgram(allocator, data);
    defer allocator.free(program);
    return run(program, item_number);
}

/// An inclusive range of acc values.
const Range = struct {
    lo: i64,
    hi: i64,

    const all: Range = .{ .lo = std.math.minInt(i64), .hi = std.math.maxInt(i64) };

    fn intersect(self: Range, other: Range) ?Range {
        const r: Range = .{ .lo = @max(self.lo, other.lo), .hi = @min(self.hi, other.hi) };
        return if (r.lo <= r.hi) r else null;
    }

    fn len(self: Range) u64 {
        return @intCast(@as(i128, self.hi) - self.lo + 1);
    }
};

/// Sorts `ranges` and joins overlapping or touching ones, in place.
/// Returns the merged prefix.
fn merge(ranges: []Range) []Range {
    if (ranges.len == 0) return ranges;
    std.mem.sort(Range, ranges, {}, struct {
        fn lessThan(_: void, a: Range, b: Range) bool {
            return a.lo < b.lo;
        }
    }.lessThan);
    var n: usize = 0;
    for (ranges[1..]) |r| {
        const cur = &ranges[n];
        if (@as(i128, r.lo) <= @as(i128, cur.hi) + 1) {
            cur.hi = @max(cur.hi, r.hi);
        } else {
            n += 1;
            ranges[n] = r;
        }
    }
    return ranges[0 .. n + 1];
}

/// Adds to `out` every acc value that `instr` turns into a value in `target`.
/// That is the values where the condition holds and the operation lands in
/// `target`, plus, if there is a condition, the values in `target` where it fails
/// (those pass through unchanged).
fn preimage(allocator: std.mem.Allocator, instr: Instr, target: Range, out: *std.ArrayList(Range)) !void {
    var holds = Range.all;
    var fails: ?Range = null;
    if (instr.cond) |c| switch (c.op) {
        .lt => {
            holds.hi = c.y -| 1;
            fails = .{ .lo = c.y, .hi = std.math.maxInt(i64) };
        },
        .gt => {
            holds.lo = c.y +| 1;
            fails = .{ .lo = std.math.minInt(i64), .hi = c.y };
        },
    };

    // acc + x lands in target  <=>  acc in target - x
    // x - acc lands in target  <=>  acc in x - target (mirrored, so the ends swap)
    const moved: Range = switch (instr.op) {
        .add => .{ .lo = try std.math.sub(i64, target.lo, instr.x), .hi = try std.math.sub(i64, target.hi, instr.x) },
        .sub_from => .{ .lo = try std.math.sub(i64, instr.x, target.hi), .hi = try std.math.sub(i64, instr.x, target.lo) },
    };
    if (moved.intersect(holds)) |r| try out.append(allocator, r);
    if (fails) |f| if (target.intersect(f)) |r| try out.append(allocator, r);
}

/// Counts the starting values that make `program` end at `result`.
/// Works backwards from `{result}`: each instruction's preimage of a range is at
/// most two ranges, and merging keeps the list short.
fn countInputs(allocator: std.mem.Allocator, program: []const Instr, result: i64) !u64 {
    var current: std.ArrayList(Range) = .empty;
    defer current.deinit(allocator);
    var previous: std.ArrayList(Range) = .empty;
    defer previous.deinit(allocator);

    try current.append(allocator, .{ .lo = result, .hi = result });
    var i = program.len;
    while (i > 0) {
        i -= 1;
        previous.clearRetainingCapacity();
        for (current.items) |r| try preimage(allocator, program[i], r, &previous);
        previous.shrinkRetainingCapacity(merge(previous.items).len);
        std.mem.swap(std.ArrayList(Range), &current, &previous);
    }

    var total: u64 = 0;
    for (current.items) |r| total = try std.math.add(u64, total, r.len());
    return total;
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const program = try parseProgram(allocator, data);
    defer allocator.free(program);
    return countInputs(allocator, program, item_number);
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    std.debug.print("Part 1: {d}\n", .{try part1(allocator, input)});
    std.debug.print("Part 2: {d}\n", .{try part2(allocator, input)});
}

test "parse instructions" {
    try std.testing.expectEqual(Instr{ .op = .add, .x = -8, .cond = .{ .op = .gt, .y = 1554 } }, try Instr.parse("acc = acc + -8 if acc > 1554"));
    try std.testing.expectEqual(Instr{ .op = .sub_from, .x = 1538 }, try Instr.parse("acc = 1538 - acc"));
    try std.testing.expectError(error.BadInstruction, Instr.parse("acc = acc * 2"));
}

test "part 1 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: i64 = 3545;
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "every counted sample ID runs to 2026" {
    const program = try parseProgram(std.testing.allocator, sample);
    defer std.testing.allocator.free(program);
    // The 40 IDs listed in the puzzle text.
    const ids = [_]i64{
        412, 415, 416, 421, 422, 423, 424, 429, 430, 433, 438, 441, 442, 447,
        448, 449, 450, 455, 456, 459, 460, 463, 464, 469, 470, 471, 472, 477,
        478, 481, 486, 489, 490, 495, 496, 497, 498, 503, 504, 507,
    };
    for (ids) |id| try std.testing.expectEqual(item_number, try run(program, id));
    // Neighbours that are not listed must not.
    for ([_]i64{ 411, 413, 414, 417, 508 }) |id| try std.testing.expect(try run(program, id) != item_number);
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 40;
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
