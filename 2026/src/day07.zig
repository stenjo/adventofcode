const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

const Vec = [2]i64;

/// How one line places a location.
const Rule = union(enum) {
    at: Vec, // `A is at 10606,13707`
    offset: struct { delta: Vec, from: []const u8 }, // `B is +17,-161 from A`
    between: [2][]const u8, // `D is between E and B`: the midpoint, see `midpoint`

    fn parse(text: []const u8) !Rule {
        if (std.mem.startsWith(u8, text, "at ")) return .{ .at = try parseVec(text["at ".len..]) };
        if (std.mem.startsWith(u8, text, "between ")) {
            const rest = text["between ".len..];
            const sep = std.mem.indexOf(u8, rest, " and ") orelse return error.BadLine;
            return .{ .between = .{ rest[0..sep], rest[sep + " and ".len ..] } };
        }
        const sep = std.mem.indexOf(u8, text, " from ") orelse return error.BadLine;
        return .{ .offset = .{ .delta = try parseVec(text[0..sep]), .from = text[sep + " from ".len ..] } };
    }

    fn parseVec(text: []const u8) !Vec {
        const comma = std.mem.indexOfScalar(u8, text, ',') orelse return error.BadLine;
        // parseInt accepts a leading '+' as well as '-'.
        return .{
            try std.fmt.parseInt(i64, text[0..comma], 10),
            try std.fmt.parseInt(i64, text[comma + 1 ..], 10),
        };
    }
};

/// Halfway between `a` and `b`, each coordinate rounded towards zero.
fn midpoint(a: Vec, b: Vec) Vec {
    return .{ @divTrunc(a[0] + b[0], 2), @divTrunc(a[1] + b[1], 2) };
}

test "midpoint rounds towards zero" {
    try std.testing.expectEqual(Vec{ 2, -2 }, midpoint(.{ 1, -1 }, .{ 4, -4 }));
    try std.testing.expectEqual(Vec{ 0, 0 }, midpoint(.{ -1, 1 }, .{ 0, 0 }));
}

/// Every location that the input pins down, by name. Names point into the input text.
const Locations = struct {
    pos: std.StringHashMapUnmanaged(Vec),

    fn parse(allocator: std.mem.Allocator, data: []const u8) !Locations {
        var rules: std.StringArrayHashMapUnmanaged(Rule) = .empty;
        defer rules.deinit(allocator);
        var lines = aoc.lines(data);
        while (lines.next()) |raw| {
            const line = std.mem.trimEnd(u8, raw, "\r");
            const sep = std.mem.indexOf(u8, line, " is ") orelse return error.BadLine;
            try rules.put(allocator, line[0..sep], try Rule.parse(line[sep + " is ".len ..]));
        }

        var pos: std.StringHashMapUnmanaged(Vec) = .empty;
        errdefer pos.deinit(allocator);
        // Lines may refer to locations defined further down, so keep sweeping until a
        // sweep places nothing new. Whatever is left depends on an unknown location.
        var progress = true;
        while (progress) {
            progress = false;
            for (rules.keys(), rules.values()) |name, rule| {
                if (pos.contains(name)) continue;
                const p: Vec = switch (rule) {
                    .at => |v| v,
                    .offset => |o| blk: {
                        const base = pos.get(o.from) orelse continue;
                        break :blk .{ base[0] + o.delta[0], base[1] + o.delta[1] };
                    },
                    .between => |ends| blk: {
                        const a = pos.get(ends[0]) orelse continue;
                        const b = pos.get(ends[1]) orelse continue;
                        break :blk midpoint(a, b);
                    },
                };
                try pos.put(allocator, name, p);
                progress = true;
            }
        }
        return .{ .pos = pos };
    }

    fn deinit(self: *Locations, allocator: std.mem.Allocator) void {
        self.pos.deinit(allocator);
    }

    fn get(self: Locations, name: []const u8) !Vec {
        return self.pos.get(name) orelse error.UnknownLocation;
    }
};

test "locations - parse and get" {
    var locs = try Locations.parse(std.testing.allocator, sample);
    defer locs.deinit(std.testing.allocator);
    try std.testing.expectEqual(Vec{ 10606, 13707 }, try locs.get("A"));
    try std.testing.expectEqual(Vec{ 10623, 13707 - 161 }, try locs.get("B"));
    try std.testing.expectEqual(Vec{ 10501, 13717 }, try locs.get("D")); // between E and B
    try std.testing.expectError(error.UnknownLocation, locs.get("G")); // H is never placed
}

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !Vec {
    var locs = try Locations.parse(allocator, data);
    defer locs.deinit(allocator);

    return locs.get("SHOVEL");
}

/// An exact fraction n/d, kept in lowest terms with d > 0. Overflow is reported, not wrapped.
const Frac = struct {
    n: i128,
    d: i128 = 1,

    const zero: Frac = .{ .n = 0 };
    const one: Frac = .{ .n = 1 };

    fn init(n: i128, d: i128) !Frac {
        if (d == 0) return error.DivisionByZero;
        var a: u128 = @abs(n);
        var b: u128 = @abs(d);
        while (b != 0) {
            const r = a % b;
            a = b;
            b = r;
        }
        const g: i128 = @intCast(a); // gcd; at least 1 since d != 0
        const sign: i128 = if (d < 0) -1 else 1;
        return .{ .n = sign * @divExact(n, g), .d = sign * @divExact(d, g) };
    }

    fn add(x: Frac, y: Frac) !Frac {
        const m = std.math.mul;
        return init(try std.math.add(i128, try m(i128, x.n, y.d), try m(i128, y.n, x.d)), try m(i128, x.d, y.d));
    }
    fn sub(x: Frac, y: Frac) !Frac {
        return x.add(.{ .n = -y.n, .d = y.d });
    }
    fn mul(x: Frac, y: Frac) !Frac {
        return init(try std.math.mul(i128, x.n, y.n), try std.math.mul(i128, x.d, y.d));
    }
    fn div(x: Frac, y: Frac) !Frac {
        return init(try std.math.mul(i128, x.n, y.d), try std.math.mul(i128, x.d, y.n));
    }
    fn isZero(x: Frac) bool {
        return x.n == 0;
    }
};

/// One linear equation: sum of coef[name] * position(name) = rhs, for x and y at once
/// (every line has the same coefficients for both axes, only the right-hand sides differ).
const Row = struct {
    coef: std.AutoArrayHashMapUnmanaged(u32, Frac) = .empty,
    rhs: [2]Frac = .{ Frac.zero, Frac.zero },

    fn addCoef(row: *Row, a: std.mem.Allocator, v: u32, c: Frac) !void {
        const entry = try row.coef.getOrPut(a, v);
        const sum = if (entry.found_existing) try entry.value_ptr.add(c) else c;
        if (sum.isZero()) _ = row.coef.swapRemove(v) else entry.value_ptr.* = sum;
    }

    /// row -= f * other
    fn subScaled(row: *Row, a: std.mem.Allocator, f: Frac, other: Row) !void {
        var it = other.coef.iterator();
        while (it.next()) |e| try row.addCoef(a, e.key_ptr.*, try (try f.mul(e.value_ptr.*)).mul(.{ .n = -1 }));
        for (&row.rhs, other.rhs) |*r, o| r.* = try r.sub(try f.mul(o));
    }
};

/// Solves all the lines together as one system of linear equations (Gauss–Jordan
/// elimination), so a location can be found even when every name in between stays unknown.
/// Midpoints are treated as exact here; positions that come out fractional are reported.
const Solver = struct {
    a: std.mem.Allocator, // an arena: rows are never freed one by one
    index: std.StringHashMapUnmanaged(u32) = .empty,
    /// Pivot variable -> its row, scaled so the pivot's coefficient is 1. No row contains
    /// another row's pivot, so a row with only its pivot left gives that position directly.
    pivots: std.AutoArrayHashMapUnmanaged(u32, Row) = .empty,

    fn variable(self: *Solver, name: []const u8) !u32 {
        const entry = try self.index.getOrPut(self.a, name);
        if (!entry.found_existing) entry.value_ptr.* = self.index.count() - 1;
        return entry.value_ptr.*;
    }

    fn addLine(self: *Solver, name: []const u8, rule: Rule) !void {
        var row: Row = .{};
        const n = try self.variable(name);
        switch (rule) {
            .at => |v| {
                try row.addCoef(self.a, n, Frac.one);
                row.rhs = .{ .{ .n = v[0] }, .{ .n = v[1] } };
            },
            .offset => |o| {
                try row.addCoef(self.a, n, Frac.one);
                try row.addCoef(self.a, try self.variable(o.from), .{ .n = -1 });
                row.rhs = .{ .{ .n = o.delta[0] }, .{ .n = o.delta[1] } };
            },
            .between => |ends| {
                try row.addCoef(self.a, n, .{ .n = 2 });
                for (ends) |end| try row.addCoef(self.a, try self.variable(end), .{ .n = -1 });
            },
        }
        try self.addRow(&row);
    }

    fn addRow(self: *Solver, row: *Row) !void {
        // Remove every known pivot from the new row.
        const vars = try self.a.dupe(u32, row.coef.keys());
        for (vars) |v| {
            const c = row.coef.get(v) orelse continue;
            const pivot = self.pivots.get(v) orelse continue;
            try row.subScaled(self.a, c, pivot);
        }
        if (row.coef.count() == 0) {
            // Follows from earlier lines: fine if it agrees, an error if it contradicts them.
            if (!row.rhs[0].isZero() or !row.rhs[1].isZero()) return error.Contradiction;
            return;
        }

        // Make one of its variables the new pivot, and remove it from the older rows.
        const v = row.coef.keys()[0];
        const f = row.coef.get(v).?;
        for (row.coef.values()) |*c| c.* = try c.div(f);
        for (&row.rhs) |*r| r.* = try r.div(f);
        for (self.pivots.values()) |*other| {
            if (other.coef.get(v)) |g| try other.subScaled(self.a, g, row.*);
        }
        try self.pivots.put(self.a, v, row.*);
    }

    fn position(self: Solver, name: []const u8) !Vec {
        const v = self.index.get(name) orelse return error.UnknownLocation;
        const row = self.pivots.get(v) orelse return error.UnknownLocation;
        if (row.coef.count() != 1) return error.UnknownLocation; // depends on a free name
        var p: Vec = undefined;
        for (&p, row.rhs) |*coord, r| {
            if (r.d != 1) return error.NotWhole;
            coord.* = @intCast(r.n);
        }
        return p;
    }
};

fn solve(allocator: std.mem.Allocator, data: []const u8, name: []const u8) !Vec {
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    var solver: Solver = .{ .a = arena.allocator() };

    var lines = aoc.lines(data);
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        const sep = std.mem.indexOf(u8, line, " is ") orelse return error.BadLine;
        try solver.addLine(line[0..sep], try Rule.parse(line[sep + " is ".len ..]));
    }
    return solver.position(name);
}

test "solver - agrees with following the lines one by one" {
    try std.testing.expectEqual(Vec{ 10185, 13797 }, try solve(std.testing.allocator, sample, "SHOVEL"));
    try std.testing.expectEqual(Vec{ 10616, 13666 }, try solve(std.testing.allocator, sample, "R"));
    try std.testing.expectError(error.UnknownLocation, solve(std.testing.allocator, sample, "K"));
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !Vec {
    return solve(allocator, data, "X");
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const p1 = try part1(allocator, input);
    std.debug.print("Part 1: {d},{d}\n", .{ p1[0], p1[1] });
    const p2 = try part2(allocator, input);
    std.debug.print("Part 2: {d},{d}\n", .{ p2[0], p2[1] });
}

test "part 1 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: Vec = .{ 10185, 13797 };
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    // X is at Q (same offset from the unknown M). R = A + (10,-41) = 10616,13666 is halfway
    // between P and W, so P + W = 2R; K + J = P + W + (264,-434); Q = (K + J) / 2.
    const expected: Vec = .{ 10748, 13449 };
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
