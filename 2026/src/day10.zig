const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");
const Region = struct {
    width: usize,
    height: usize,
    cells: []const u8, // flat, row-major: cells[r * width + c], newlines dropped
    robots: []usize, // indices of '@'
    shelters: []usize, // indices of 'S'

    /// Parses one region: rows of equal width, newline-separated.
    /// Caller frees with `deinit`.
    fn parse(allocator: std.mem.Allocator, text: []const u8) !Region {
        var cells: std.ArrayList(u8) = .empty;
        errdefer cells.deinit(allocator);
        var robots: std.ArrayList(usize) = .empty;
        errdefer robots.deinit(allocator);
        var shelters: std.ArrayList(usize) = .empty;
        errdefer shelters.deinit(allocator);

        var width: usize = 0;
        var height: usize = 0;
        var lines = std.mem.tokenizeAny(u8, text, "\r\n");
        while (lines.next()) |line| : (height += 1) {
            if (height == 0) width = line.len;
            if (line.len != width) return error.UnevenRows;
            for (line, cells.items.len..) |c, i| switch (c) {
                '#', '.' => {},
                '@' => try robots.append(allocator, i),
                'S' => try shelters.append(allocator, i),
                else => return error.UnknownTile,
            };
            try cells.appendSlice(allocator, line);
        }
        if (height == 0) return error.EmptyRegion;

        return .{
            .width = width,
            .height = height,
            .cells = try cells.toOwnedSlice(allocator),
            .robots = try robots.toOwnedSlice(allocator),
            .shelters = try shelters.toOwnedSlice(allocator),
        };
    }

    fn deinit(self: Region, allocator: std.mem.Allocator) void {
        allocator.free(self.cells);
        allocator.free(self.robots);
        allocator.free(self.shelters);
    }

    fn open(self: Region, i: usize) bool {
        return self.cells[i] != '#'; // '.', '@' and 'S' are all walkable
    }

    /// The cells one step up, down, left and right of `i`, in that order.
    /// The '#' border means these never leave the grid.
    fn neighbours(self: Region, i: usize) [4]usize {
        return .{ i - self.width, i + self.width, i - 1, i + 1 };
    }

    const unreachable_dist = std.math.maxInt(u32);

    /// Distance from every cell to its nearest shelter, moving only through
    /// open cells. Walls and cells no shelter can reach get `unreachable_dist`.
    /// Caller owns the returned slice.
    fn distances(self: Region, allocator: std.mem.Allocator) ![]u32 {
        const dist = try allocator.alloc(u32, self.cells.len);
        errdefer allocator.free(dist);
        @memset(dist, unreachable_dist);

        // Each cell is queued at most once, so a fixed array works as the queue.
        const queue = try allocator.alloc(usize, self.cells.len);
        defer allocator.free(queue);
        var head: usize = 0;
        var tail: usize = 0;

        for (self.shelters) |s| {
            dist[s] = 0;
            queue[tail] = s;
            tail += 1;
        }

        while (head < tail) : (head += 1) {
            const i = queue[head];
            for (self.neighbours(i)) |n| {
                if (!self.open(n) or dist[n] != unreachable_dist) continue;
                dist[n] = dist[i] + 1;
                queue[tail] = n;
                tail += 1;
            }
        }
        return dist;
    }

    /// Shortest route length from each robot to its nearest shelter,
    /// in the order the robots appear. Caller owns the returned slice.
    fn shortestRoutes(self: Region, allocator: std.mem.Allocator) ![]u32 {
        const dist = try self.distances(allocator);
        defer allocator.free(dist);

        const routes = try allocator.alloc(u32, self.robots.len);
        errdefer allocator.free(routes);
        for (self.robots, routes) |r, *route| {
            if (dist[r] == unreachable_dist) return error.NoShelter;
            route.* = dist[r];
        }
        return routes;
    }
};

/// Parses every region; regions are separated by blank lines.
/// Caller frees with `freeRegions`.
fn parseRegions(allocator: std.mem.Allocator, data: []const u8) ![]Region {
    var regions: std.ArrayList(Region) = .empty;
    errdefer {
        for (regions.items) |r| r.deinit(allocator);
        regions.deinit(allocator);
    }

    var blocks = std.mem.tokenizeSequence(u8, data, "\n\n");
    while (blocks.next()) |block| {
        if (std.mem.trim(u8, block, " \r\n").len == 0) continue;
        const region = try Region.parse(allocator, block);
        errdefer region.deinit(allocator);
        try regions.append(allocator, region);
    }
    return regions.toOwnedSlice(allocator);
}

fn freeRegions(allocator: std.mem.Allocator, regions: []Region) void {
    for (regions) |r| r.deinit(allocator);
    allocator.free(regions);
}

fn sum(values: []const u32) u64 {
    var total: u64 = 0;
    for (values) |v| total += v;
    return total;
}

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const regions = try parseRegions(allocator, data);
    defer freeRegions(allocator, regions);
    var product: u64 = 1;
    for (regions) |r| {
        const routes = try r.shortestRoutes(allocator);
        defer allocator.free(routes);
        const steps = sum(routes);
        product *= steps;
    }
    return product;
}

const none = std.math.maxInt(u16);

/// One robot's maze as a small automaton: each instruction maps a cell to the
/// cell the robot ends up in (itself, if a wall is in the way). Cells are
/// numbered locally, 0 being the robot's start.
const Maze = struct {
    len: usize,
    next: [4][]u16, // next[instruction][cell]
    shelter: []bool,
    // Reverse of `next`, as compressed lists: the cells that `instruction`
    // moves into `cell` are prev_cells[d][prev_start[d][cell]..prev_start[d][cell + 1]].
    prev_start: [4][]u32,
    prev_cells: [4][]u16,

    fn build(arena: std.mem.Allocator, region: Region, robot: usize) !Maze {
        const local = try arena.alloc(u16, region.cells.len);
        @memset(local, none);
        var cells: std.ArrayList(usize) = .empty;
        local[robot] = 0;
        try cells.append(arena, robot);
        var i: usize = 0;
        while (i < cells.items.len) : (i += 1) {
            for (region.neighbours(cells.items[i])) |n| {
                if (!region.open(n) or local[n] != none) continue;
                if (cells.items.len >= none) return error.MazeTooLarge;
                local[n] = @intCast(cells.items.len);
                try cells.append(arena, n);
            }
        }

        const len = cells.items.len;
        var maze: Maze = undefined;
        maze.len = len;
        maze.shelter = try arena.alloc(bool, len);
        for (cells.items, maze.shelter) |c, *s| s.* = region.cells[c] == 'S';

        for (0..4) |d| {
            const next = try arena.alloc(u16, len);
            for (cells.items, next, 0..) |c, *to, from| {
                const n = region.neighbours(c)[d];
                to.* = if (region.open(n)) local[n] else @intCast(from);
            }
            maze.next[d] = next;

            const start = try arena.alloc(u32, len + 1);
            @memset(start, 0);
            for (next) |to| start[to + 1] += 1;
            for (1..start.len) |k| start[k] += start[k - 1];
            const from_cells = try arena.alloc(u16, len);
            const fill = try arena.dupe(u32, start[0..len]);
            for (next, 0..) |to, from| {
                from_cells[fill[to]] = @intCast(from);
                fill[to] += 1;
            }
            maze.prev_start[d] = start;
            maze.prev_cells[d] = from_cells;
        }
        return maze;
    }

    fn prev(self: Maze, d: usize, cell: usize) []const u16 {
        return self.prev_cells[d][self.prev_start[d][cell]..self.prev_start[d][cell + 1]];
    }
};

/// For two robots `a` and `b`, the exact fewest broadcast instructions from every
/// pair of their positions to both being in shelters: index `pa * b.len + pb`.
/// A backward breadth-first search from all shelter pairs.
fn pairDistances(arena: std.mem.Allocator, a: Maze, b: Maze) ![]u16 {
    const dist = try arena.alloc(u16, a.len * b.len);
    @memset(dist, none);
    const queue = try arena.alloc(u32, dist.len);
    var head: usize = 0;
    var tail: usize = 0;
    for (0..a.len) |pa| for (0..b.len) |pb| {
        if (!a.shelter[pa] or !b.shelter[pb]) continue;
        dist[pa * b.len + pb] = 0;
        queue[tail] = @intCast(pa * b.len + pb);
        tail += 1;
    };
    while (head < tail) : (head += 1) {
        const s = queue[head];
        for (0..4) |d| {
            for (a.prev(d, s / b.len)) |pa| for (b.prev(d, s % b.len)) |pb| {
                const p = pa * b.len + pb;
                if (dist[p] != none) continue;
                dist[p] = dist[s] + 1;
                queue[tail] = @intCast(p);
                tail += 1;
            };
        }
    }
    return dist;
}

/// Fewest broadcast instructions that leave every robot in the region in a
/// shelter at once. Robots never meet (each has its own maze), so the joint
/// state is just their positions, packed into a u128.
///
/// A* search over joint states. The lower bound is the largest exact answer
/// for any pair of robots alone: the whole group needs at least that many. It
/// never drops by more than 1 per instruction, so the first time the goal
/// leaves the queue its count is the minimum.
fn broadcastInstructions(allocator: std.mem.Allocator, region: Region) !u16 {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const m = region.robots.len;
    const mazes = try arena.alloc(Maze, m);
    for (mazes, region.robots) |*maze, r| maze.* = try Maze.build(arena, region, r);

    // Bit layout of a packed state: robot i's cell sits at shift[i].
    const shift = try arena.alloc(u7, m);
    var total_bits: usize = 0;
    for (mazes, shift) |maze, *s| {
        if (total_bits > 127) return error.TooManyRobots;
        s.* = @intCast(total_bits);
        total_bits += std.math.log2_int_ceil(usize, @max(maze.len, 2));
    }
    if (total_bits > 128) return error.TooManyRobots;

    const Pair = struct { a: usize, b: usize, dist: []u16 };
    var pairs: std.ArrayList(Pair) = .empty;
    for (0..m) |a| for (a + 1..m) |b| {
        try pairs.append(arena, .{ .a = a, .b = b, .dist = try pairDistances(arena, mazes[a], mazes[b]) });
    };

    const pos = try arena.alloc(u16, m);
    const next = try arena.alloc(u16, m);
    const State = u128;
    const Entry = struct { state: State, steps: u16 };

    const S = struct {
        fn pack(cells: []const u16, shifts: []const u7) State {
            var s: State = 0;
            for (cells, shifts) |c, sh| s |= @as(State, c) << sh;
            return s;
        }
        fn unpack(s: State, shifts: []const u7, out: []u16) void {
            for (shifts, out, 0..) |sh, *c, i| {
                const end: u8 = if (i + 1 < shifts.len) shifts[i + 1] else 128;
                const bits: u8 = end - sh;
                const mask: State = if (bits == 0) 0 else (@as(State, 1) << @intCast(bits)) - 1;
                c.* = @intCast((s >> sh) & mask);
            }
        }
        /// Lower bound on the instructions left, or `none` if some pair can never finish.
        fn bound(cells: []const u16, ps: []const Pair, ms: []const Maze) u16 {
            var h: u16 = 0;
            for (ps) |p| h = @max(h, p.dist[@as(usize, cells[p.a]) * ms[p.b].len + cells[p.b]]);
            return h;
        }
    };

    // Bucket queue indexed by steps + bound; that sum never decreases along a path.
    var buckets: std.ArrayList(std.ArrayList(Entry)) = .empty;
    var best: std.AutoHashMapUnmanaged(State, u16) = .empty;

    @memset(pos, 0);
    const start = S.pack(pos, shift);
    const h0 = S.bound(pos, pairs.items, mazes);
    if (h0 == none) return error.Unsolvable;
    try best.put(arena, start, 0);
    try buckets.appendNTimes(arena, .empty, h0 + 1);
    try buckets.items[h0].append(arena, .{ .state = start, .steps = 0 });

    var f: usize = h0;
    while (f < buckets.items.len) : (f += 1) {
        while (buckets.items[f].pop()) |entry| {
            if (entry.steps > best.get(entry.state).?) continue; // a shorter way was found later
            S.unpack(entry.state, shift, pos);
            const done = for (mazes, pos) |maze, c| {
                if (!maze.shelter[c]) break false;
            } else true;
            if (done) return entry.steps;

            for (0..4) |d| {
                for (mazes, pos, next) |maze, c, *n| n.* = maze.next[d][c];
                const state = S.pack(next, shift);
                const steps = entry.steps + 1;
                const seen = try best.getOrPut(arena, state);
                if (seen.found_existing and seen.value_ptr.* <= steps) continue;
                seen.value_ptr.* = steps;
                const h = S.bound(next, pairs.items, mazes);
                if (h == none) continue;
                const nf = steps + h;
                if (nf >= buckets.items.len) try buckets.appendNTimes(arena, .empty, nf + 1 - buckets.items.len);
                try buckets.items[nf].append(arena, .{ .state = state, .steps = steps });
            }
        }
    }
    return error.Unsolvable;
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const regions = try parseRegions(allocator, data);
    defer freeRegions(allocator, regions);
    var product: u64 = 1;
    for (regions) |r| product *= try broadcastInstructions(allocator, r);
    return product;
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    std.debug.print("Part 1: {d}\n", .{try part1(allocator, input)});
    std.debug.print("Part 2: {d}\n", .{try part2(allocator, input)});
}

test "parse sample regions" {
    const regions = try parseRegions(std.testing.allocator, sample);
    defer freeRegions(std.testing.allocator, regions);

    try std.testing.expectEqual(3, regions.len);
    const sizes = [_][4]usize{ .{ 19, 7, 3, 3 }, .{ 25, 7, 4, 4 }, .{ 25, 9, 3, 3 } };
    for (regions, sizes) |r, s| {
        try std.testing.expectEqual(s[0], r.width);
        try std.testing.expectEqual(s[1], r.height);
        try std.testing.expectEqual(r.width * r.height, r.cells.len);
        try std.testing.expectEqual(s[2], r.robots.len);
        try std.testing.expectEqual(s[3], r.shelters.len);
    }
    // First robot in region 1 sits at row 1, column 1.
    try std.testing.expectEqual(1 * 19 + 1, regions[0].robots[0]);
}

test "shortest routes in sample regions" {
    const regions = try parseRegions(std.testing.allocator, sample);
    defer freeRegions(std.testing.allocator, regions);

    const expected = [_][]const u32{ &.{ 8, 8, 12 }, &.{ 8, 8, 8, 12 }, &.{ 12, 24, 12 } };
    for (regions, expected) |r, want| {
        const routes = try r.shortestRoutes(std.testing.allocator);
        defer std.testing.allocator.free(routes);
        try std.testing.expectEqualSlices(u32, want, routes);
    }
}

test "part 1 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 48384; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "broadcast instructions per sample region" {
    const regions = try parseRegions(std.testing.allocator, sample);
    defer freeRegions(std.testing.allocator, regions);

    // 21 is from the puzzle text (RRRRDLLLLDDDDRRUURRDD); 16 and 34 were
    // computed here and cross-checked with a Python breadth-first search.
    const expected = [_]u16{ 21, 16, 34 };
    for (regions, expected) |r, want| {
        try std.testing.expectEqual(want, try broadcastInstructions(std.testing.allocator, r));
    }
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    // Assumes the answer multiplies the regions' counts, like part 1: 21 * 16 * 34.
    const expected: u64 = 11424;
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
