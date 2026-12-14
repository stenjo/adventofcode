const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

// Doors of a room, one in the middle of each side.
const north = 0;
const east = 1;
const south = 2;
const west = 3;

const infinity = std.math.maxInt(u64);

/// Fewest steps between each pair of a room's doors, staying inside the room.
const Doors = [4][4]u64;

/// Every room type, each with its recursive template and its mundane shape.
const Schematic = struct {
    size: usize, // rooms and shapes are size x size
    names: []u8,
    templates: [][]u8, // templates[r][y * size + x] = index of the room there
    shapes: [][]const u8, // shapes[r][y * size + x] = '#' or '.'
    root: usize, // the workshop, room "T"

    fn parse(arena: std.mem.Allocator, data: []const u8) !Schematic {
        var names: std.ArrayList(u8) = .empty;
        var template_text: std.ArrayList([]u8) = .empty;
        var shapes: std.ArrayList([]const u8) = .empty;
        var size: usize = 0;

        // Blank lines carry no meaning, so skip them all.
        var lines = std.mem.tokenizeAny(u8, data, "\r\n");
        while (lines.next()) |header| {
            if (header.len != 9 or !std.mem.startsWith(u8, header, "Room \"") or !std.mem.endsWith(u8, header, "\":"))
                return error.BadHeader;
            try names.append(arena, header[6]);

            const first = lines.next() orelse return error.Truncated;
            if (size == 0) size = first.len;
            try template_text.append(arena, try readGrid(arena, &lines, first, size));
            const shape = try readGrid(arena, &lines, lines.next() orelse return error.Truncated, size);
            for (shape) |c| if (c != '#' and c != '.') return error.BadShape;
            try shapes.append(arena, shape);
        }
        if (names.items.len == 0) return error.Empty;

        var index: [256]?u8 = @splat(null);
        for (names.items, 0..) |name, i| {
            if (index[name] != null) return error.DuplicateRoom;
            index[name] = @intCast(i);
        }
        for (template_text.items) |template| {
            for (template) |*c| c.* = index[c.*] orelse return error.UnknownRoom;
        }
        return .{
            .size = size,
            .names = names.items,
            .templates = template_text.items,
            .shapes = shapes.items,
            .root = index['T'] orelse return error.NoWorkshop,
        };
    }

    /// Reads `size` rows of `size` characters, the first of which is `first`.
    fn readGrid(arena: std.mem.Allocator, lines: *std.mem.TokenIterator(u8, .any), first: []const u8, size: usize) ![]u8 {
        const grid = try arena.alloc(u8, size * size);
        var row = first;
        for (0..size) |y| {
            if (y > 0) row = lines.next() orelse return error.Truncated;
            if (row.len != size) return error.BadRow;
            @memcpy(grid[y * size ..][0..size], row);
        }
        return grid;
    }

    /// The cell holding door `side`, in a size x size grid.
    fn doorCell(self: Schematic, side: usize) usize {
        const n = self.size;
        const c = n / 2;
        return switch (side) {
            north => c,
            east => c * n + n - 1,
            south => (n - 1) * n + c,
            west => c * n,
            else => unreachable,
        };
    }

    /// Door-to-door distances of every mundane shape. Each shape must have
    /// exactly one opening per side, in the middle.
    fn shapeDoors(self: Schematic, arena: std.mem.Allocator) ![]Doors {
        const n = self.size;
        const tables = try arena.alloc(Doors, self.shapes.len);
        const dist = try arena.alloc(u64, n * n);
        const queue = try arena.alloc(usize, n * n);

        for (self.shapes, tables) |shape, *table| {
            for (0..n) |i| {
                const edges = [4]usize{ i, i * n + n - 1, (n - 1) * n + i, i * n };
                for (edges, 0..) |cell, side| {
                    const is_door = i == n / 2;
                    if ((shape[cell] == '.') != is_door) return error.UnexpectedOpening;
                    _ = side;
                }
            }
            for (0..4) |from| {
                @memset(dist, infinity);
                const start = self.doorCell(from);
                dist[start] = 0;
                queue[0] = start;
                var head: usize = 0;
                var tail: usize = 1;
                while (head < tail) : (head += 1) {
                    const i = queue[head];
                    const y = i / n;
                    const x = i % n;
                    const steps = [4]?usize{
                        if (y > 0) i - n else null,
                        if (x + 1 < n) i + 1 else null,
                        if (y + 1 < n) i + n else null,
                        if (x > 0) i - 1 else null,
                    };
                    for (steps) |step| {
                        const j = step orelse continue;
                        if (shape[j] != '.' or dist[j] != infinity) continue;
                        dist[j] = dist[i] + 1;
                        queue[tail] = j;
                        tail += 1;
                    }
                }
                for (0..4) |to| table[from][to] = dist[self.doorCell(to)];
            }
        }
        return tables;
    }

    /// Door-to-door distances one level up: each room is now its template,
    /// a size x size grid of rooms whose door tables are `below`.
    ///
    /// The graph's nodes are the four doors of every sub-room. A sub-room's
    /// table links its own doors; facing doors of neighbouring sub-rooms are
    /// adjacent cells, one step apart. The room's own doors are the outer doors
    /// of its middle edge sub-rooms.
    fn templateDoors(self: Schematic, arena: std.mem.Allocator, below: []const Doors) ![]Doors {
        const n = self.size;
        const tables = try arena.alloc(Doors, self.templates.len);
        const dist = try arena.alloc(u64, n * n * 4);

        const Entry = struct { d: u64, node: u32 };
        const Queue = std.PriorityQueue(Entry, void, struct {
            fn order(_: void, a: Entry, b: Entry) std.math.Order {
                return std.math.order(a.d, b.d);
            }
        }.order);
        var queue: Queue = .empty;

        for (self.templates, tables) |template, *table| {
            for (0..4) |from| {
                @memset(dist, infinity);
                const start = self.doorCell(from) * 4 + from;
                dist[start] = 0;
                try queue.push(arena, .{ .d = 0, .node = @intCast(start) });

                while (queue.pop()) |entry| {
                    if (entry.d > dist[entry.node]) continue; // already settled more cheaply
                    const cell = entry.node / 4;
                    const side = entry.node % 4;
                    const y = cell / n;
                    const x = cell % n;

                    // Across the sub-room to its other doors.
                    const inside = below[template[cell]][side];
                    var edges: [4]?struct { node: usize, cost: u64 } = @splat(null);
                    for (0..4) |to| {
                        if (to != side and inside[to] != infinity) edges[to] = .{ .node = cell * 4 + to, .cost = inside[to] };
                    }
                    // Through the doorway into the neighbouring sub-room.
                    const facing: ?usize = switch (side) {
                        north => if (y > 0) (cell - n) * 4 + south else null,
                        east => if (x + 1 < n) (cell + 1) * 4 + west else null,
                        south => if (y + 1 < n) (cell + n) * 4 + north else null,
                        west => if (x > 0) (cell - 1) * 4 + east else null,
                        else => unreachable,
                    };
                    if (facing) |f| edges[side] = .{ .node = f, .cost = 1 };

                    for (edges) |edge| {
                        const e = edge orelse continue;
                        const d = entry.d + e.cost;
                        if (d >= dist[e.node]) continue;
                        dist[e.node] = d;
                        try queue.push(arena, .{ .d = d, .node = @intCast(e.node) });
                    }
                }
                for (0..4) |to| table[from][to] = dist[self.doorCell(to) * 4 + to];
            }
        }
        return tables;
    }
};

/// Fewest steps across the workshop, west edge to east edge, after
/// `expansions` recursive expansions and a mundane deployment.
///
/// Builds the door tables level by level: mundane shapes first, then one
/// template level per expansion, plus one for the workshop's own template.
/// Each room only ever enters or leaves through the door in the middle of a
/// side; that matches an exact cell-by-cell search wherever one is feasible.
fn crossing(allocator: std.mem.Allocator, data: []const u8, expansions: usize) !u64 {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const schematic = try Schematic.parse(arena, data);
    var tables = try schematic.shapeDoors(arena);
    for (0..expansions + 1) |_| tables = try schematic.templateDoors(arena, tables);

    const steps = tables[schematic.root][west][east];
    return if (steps == infinity) error.NoPath else steps;
}

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    return crossing(allocator, data, 8);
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

/// Builds the whole map cell by cell and searches it: only for small maps.
fn exactCrossing(allocator: std.mem.Allocator, data: []const u8, expansions: usize) !u64 {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const s = try Schematic.parse(arena, data);

    const rooms_per_side = std.math.pow(usize, s.size, expansions + 1);
    const w = rooms_per_side * s.size;
    const grid = try arena.alloc(u8, w * w);
    for (0..w) |y| for (0..w) |x| {
        const ry = y / s.size;
        const rx = x / s.size;
        var room = s.root;
        var p = rooms_per_side / s.size;
        while (true) : (p /= s.size) {
            room = s.templates[room][(ry / p) % s.size * s.size + (rx / p) % s.size];
            if (p == 1) break;
        }
        grid[y * w + x] = s.shapes[room][(y % s.size) * s.size + x % s.size];
    };

    const dist = try arena.alloc(u64, w * w);
    @memset(dist, infinity);
    const queue = try arena.alloc(usize, w * w);
    var head: usize = 0;
    var tail: usize = 0;
    for (0..w) |y| if (grid[y * w] == '.') {
        dist[y * w] = 0;
        queue[tail] = y * w;
        tail += 1;
    };
    while (head < tail) : (head += 1) {
        const i = queue[head];
        const y = i / w;
        const x = i % w;
        if (x == w - 1) return dist[i];
        const steps = [4]?usize{
            if (y > 0) i - w else null,
            if (x + 1 < w) i + 1 else null,
            if (y + 1 < w) i + w else null,
            if (x > 0) i - 1 else null,
        };
        for (steps) |step| {
            const j = step orelse continue;
            if (grid[j] != '.' or dist[j] != infinity) continue;
            dist[j] = dist[i] + 1;
            queue[tail] = j;
            tail += 1;
        }
    }
    return error.NoPath;
}

test "door model matches an exact search on small maps" {
    // 25x25 is the puzzle's worked example: 40 steps.
    try std.testing.expectEqual(40, try crossing(std.testing.allocator, sample, 0));
    for (0..3) |e| {
        try std.testing.expectEqual(try exactCrossing(std.testing.allocator, sample, e), try crossing(std.testing.allocator, sample, e));
    }
    try std.testing.expectEqual(try exactCrossing(std.testing.allocator, input, 0), try crossing(std.testing.allocator, input, 0));
}

test "a shape with an extra opening is rejected" {
    const bad =
        \\Room "T":
        \\
        \\TTT
        \\TTT
        \\TTT
        \\
        \\...
        \\...
        \\#.#
    ;
    try std.testing.expectError(error.UnexpectedOpening, crossing(std.testing.allocator, bad, 0));
}

test "part 1 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 19472200;
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 0; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
