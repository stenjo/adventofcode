const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

/// The lights as an undirected graph. Light IDs are mapped to dense indices 0..len.
const Grid = struct {
    ids: []u32, // index -> light ID
    adj: [][]u32, // index -> neighbour indices
    side: usize, // the grid is side × side

    fn parse(allocator: std.mem.Allocator, data: []const u8) !Grid {
        var index_of: std.AutoHashMapUnmanaged(u32, u32) = .empty;
        defer index_of.deinit(allocator);
        var ids: std.ArrayList(u32) = .empty;
        errdefer ids.deinit(allocator);
        var lists: std.ArrayList(std.ArrayList(u32)) = .empty;
        defer {
            for (lists.items) |*l| l.deinit(allocator);
            lists.deinit(allocator);
        }

        var it = aoc.lines(data);
        while (it.next()) |raw| {
            const line = std.mem.trimEnd(u8, raw, "\r");
            const dash = std.mem.indexOfScalar(u8, line, '-') orelse return error.BadLine;
            const a = try indexFor(allocator, &index_of, &ids, &lists, line[0..dash]);
            var others = std.mem.tokenizeScalar(u8, line[dash + 1 ..], ',');
            while (others.next()) |other| {
                const b = try indexFor(allocator, &index_of, &ids, &lists, other);
                try lists.items[a].append(allocator, b);
                try lists.items[b].append(allocator, a);
            }
        }

        const adj = try allocator.alloc([]u32, lists.items.len);
        var filled: usize = 0;
        errdefer {
            for (adj[0..filled]) |l| allocator.free(l);
            allocator.free(adj);
        }
        for (lists.items, adj) |*l, *dst| {
            dst.* = try l.toOwnedSlice(allocator);
            filled += 1;
        }

        const side = std.math.sqrt(ids.items.len);
        if (side * side != ids.items.len) return error.NotSquare;
        return .{ .ids = try ids.toOwnedSlice(allocator), .adj = adj, .side = side };
    }

    fn indexFor(
        allocator: std.mem.Allocator,
        index_of: *std.AutoHashMapUnmanaged(u32, u32),
        ids: *std.ArrayList(u32),
        lists: *std.ArrayList(std.ArrayList(u32)),
        text: []const u8,
    ) !u32 {
        const id = try std.fmt.parseInt(u32, text, 10);
        const entry = try index_of.getOrPut(allocator, id);
        if (!entry.found_existing) {
            entry.value_ptr.* = @intCast(ids.items.len);
            try ids.append(allocator, id);
            try lists.append(allocator, .empty);
        }
        return entry.value_ptr.*;
    }

    fn deinit(self: Grid, allocator: std.mem.Allocator) void {
        for (self.adj) |l| allocator.free(l);
        allocator.free(self.adj);
        allocator.free(self.ids);
    }

    /// Steps from `start` to every light (breadth-first search).
    fn distances(self: Grid, allocator: std.mem.Allocator, start: u32) ![]u32 {
        const dist = try allocator.alloc(u32, self.adj.len);
        errdefer allocator.free(dist);
        @memset(dist, std.math.maxInt(u32));
        const queue = try allocator.alloc(u32, self.adj.len);
        defer allocator.free(queue);

        dist[start] = 0;
        queue[0] = start;
        var head: usize = 0;
        var tail: usize = 1;
        while (head < tail) : (head += 1) {
            const v = queue[head];
            for (self.adj[v]) |w| {
                if (dist[w] != std.math.maxInt(u32)) continue;
                dist[w] = dist[v] + 1;
                queue[tail] = w;
                tail += 1;
            }
        }
        return dist;
    }

    fn indexOf(self: Grid, id: u32) !usize {
        return std.mem.indexOfScalar(u32, self.ids, id) orelse error.UnknownLight;
    }

    /// A position for every light (by index), correct up to rotation and flipping.
    /// Corner A is put at (0, 0) and a corner B on the same edge at (side - 1, 0);
    /// a light x along that edge and y away from it is x + y from A and
    /// (side - 1 - x) + y from B, which solves to the formulas below.
    fn coordinates(self: Grid, allocator: std.mem.Allocator) ![]Vec {
        const a = for (self.adj, 0..) |neighbours, i| {
            if (neighbours.len == 2) break i;
        } else return error.MissingCorners;
        const dist_a = try self.distances(allocator, @intCast(a));
        defer allocator.free(dist_a);

        const edge: i64 = @intCast(self.side - 1);
        const b = for (self.adj, 0..) |neighbours, i| {
            if (neighbours.len == 2 and dist_a[i] == edge) break i;
        } else return error.MissingCorners;
        const dist_b = try self.distances(allocator, @intCast(b));
        defer allocator.free(dist_b);

        const coords = try allocator.alloc(Vec, self.adj.len);
        for (coords, dist_a, dist_b) |*c, da, db| {
            const sum = @as(i64, da) + db;
            const diff = @as(i64, da) - db;
            c.* = .{ @divExact(diff + edge, 2), @divExact(sum - edge, 2) };
        }
        return coords;
    }

    /// The light whose distance to all four corners (the lights with two neighbours)
    /// is side - 1: the middle of the grid. Needs an odd side.
    fn center(self: Grid, allocator: std.mem.Allocator) !u32 {
        if (self.side % 2 == 0) return error.NoSingleCenter;
        if (self.side == 1) return self.ids[0];

        var corner_dists: [4][]u32 = undefined;
        var found: usize = 0;
        defer for (corner_dists[0..found]) |d| allocator.free(d);
        for (self.adj, 0..) |neighbours, i| {
            if (neighbours.len != 2) continue;
            if (found == 4) return error.TooManyCorners;
            corner_dists[found] = try self.distances(allocator, @intCast(i));
            found += 1;
        }
        if (found != 4) return error.MissingCorners;

        const half: u32 = @intCast(self.side - 1);
        candidates: for (0..self.adj.len) |i| {
            for (corner_dists) |d| {
                if (d[i] != half) continue :candidates;
            }
            return self.ids[i];
        }
        return error.NoCenter;
    }
};

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const grid = try Grid.parse(allocator, data);
    defer grid.deinit(allocator);
    return try grid.center(allocator);
}

const Vec = [2]i64;

/// Where the puzzle pins lights 1, 2 and 3.
const anchors: [3]Vec = .{ .{ 47, 30 }, .{ 29, 59 }, .{ 56, 35 } };

/// Positions light `target` after rotating, flipping, scaling and shifting the grid so
/// that lights 1, 2 and 3 land on `pins`.
fn place(allocator: std.mem.Allocator, data: []const u8, pins: [3]Vec, target: u32) !Vec {
    const grid = try Grid.parse(allocator, data);
    defer grid.deinit(allocator);
    const coords = try grid.coordinates(allocator);
    defer allocator.free(coords);

    var g: [3]Vec = undefined; // grid positions of lights 1, 2, 3
    for (&g, 1..) |*p, id| p.* = coords[try grid.indexOf(@intCast(id))];
    const t = coords[try grid.indexOf(target)];

    // Find the 2×2 map M with M·(g2 - g1) = pins2 - pins1 and M·(g3 - g1) = pins3 - pins1,
    // i.e. M = W·G⁻¹, where G and W hold those differences as columns.
    const a = g[1][0] - g[0][0];
    const c = g[1][1] - g[0][1];
    const b = g[2][0] - g[0][0];
    const d = g[2][1] - g[0][1];
    const det = a * d - b * c;
    if (det == 0) return error.AnchorsInLine;

    var m: [2][2]i64 = undefined;
    for (0..2) |row| {
        const w12 = pins[1][row] - pins[0][row];
        const w13 = pins[2][row] - pins[0][row];
        // Row of W·adj(G), then divide by det; the map must come out whole.
        m[row][0] = try std.math.divExact(i64, w12 * d - w13 * c, det);
        m[row][1] = try std.math.divExact(i64, w13 * a - w12 * b, det);
    }
    // A rotation or flip, possibly scaled: columns at right angles and the same length.
    if (m[0][0] * m[0][1] + m[1][0] * m[1][1] != 0 or
        m[0][0] * m[0][0] + m[1][0] * m[1][0] != m[0][1] * m[0][1] + m[1][1] * m[1][1])
        return error.NotARigidMap;

    const dx = t[0] - g[0][0];
    const dy = t[1] - g[0][1];
    return .{
        pins[0][0] + m[0][0] * dx + m[0][1] * dy,
        pins[0][1] + m[1][0] * dx + m[1][1] * dy,
    };
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !Vec {
    return place(allocator, data, anchors, 2026);
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    std.debug.print("Part 1: {d}\n", .{try part1(allocator, input)});
    const p2 = try part2(allocator, input);
    std.debug.print("Part 2: {d},{d}\n", .{ p2[0], p2[1] });
}

test "part 1 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 6;
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    // The example pins lights 1, 2, 3 at 11,20 / 10,22 / 12,20; light 7 lands at 12,22.
    const pins: [3]Vec = .{ .{ 11, 20 }, .{ 10, 22 }, .{ 12, 20 } };
    try std.testing.expectEqual(Vec{ 12, 22 }, try place(std.testing.allocator, sample, pins, 7));
}
