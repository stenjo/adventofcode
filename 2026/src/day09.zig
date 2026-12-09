const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

/// The four sides of a tile, in the order used by `shapes`.
const Dir = enum(u2) { north, east, south, west };

/// One edge between two neighbouring tiles: is there a trace across it?
const Edge = enum(u2) { unknown, on, off };

const Shape = struct { tile: u8, connects: [4]bool, cost: u64 };

/// Every trace shape: which sides it connects (north, east, south, west) and its base cost.
const shapes = [_]Shape{
    .{ .tile = '|', .connects = .{ true, false, true, false }, .cost = 2 },
    .{ .tile = '-', .connects = .{ false, true, false, true }, .cost = 3 },
    .{ .tile = 'F', .connects = .{ false, true, true, false }, .cost = 5 },
    .{ .tile = '7', .connects = .{ false, false, true, true }, .cost = 7 },
    .{ .tile = 'L', .connects = .{ true, true, false, false }, .cost = 11 },
    .{ .tile = 'J', .connects = .{ true, false, false, true }, .cost = 13 },
};

fn shapeOf(tile: u8) ?Shape {
    for (shapes) |shape| if (shape.tile == tile) return shape;
    return null;
}

/// The board as edges between tiles. Two neighbours share one edge, so they always agree.
const Board = struct {
    rows: usize,
    cols: usize,
    tiles: []const u8, // row-major copy of the input, without line breaks
    /// Edges between horizontal neighbours: the west side of (r, c) is
    /// horizontal[r * (cols + 1) + c], its east side the next entry.
    horizontal: []Edge,
    /// Edges between vertical neighbours: the north side of (r, c) is vertical[r * cols + c],
    /// its south side vertical[(r + 1) * cols + c].
    vertical: []Edge,

    fn parse(allocator: std.mem.Allocator, data: []const u8) !Board {
        var tiles: std.ArrayList(u8) = .empty;
        errdefer tiles.deinit(allocator);
        var rows: usize = 0;
        var cols: usize = 0;
        var lines = aoc.lines(data);
        while (lines.next()) |raw| {
            const line = std.mem.trimEnd(u8, raw, "\r");
            if (rows == 0) cols = line.len else if (line.len != cols) return error.RaggedBoard;
            for (line) |t| if (t != '#' and t != '.' and shapeOf(t) == null) return error.BadTile;
            try tiles.appendSlice(allocator, line);
            rows += 1;
        }

        const horizontal = try allocator.alloc(Edge, rows * (cols + 1));
        errdefer allocator.free(horizontal);
        const vertical = try allocator.alloc(Edge, (rows + 1) * cols);
        errdefer allocator.free(vertical);
        @memset(horizontal, .unknown);
        @memset(vertical, .unknown);

        var board: Board = .{
            .rows = rows,
            .cols = cols,
            .tiles = try tiles.toOwnedSlice(allocator),
            .horizontal = horizontal,
            .vertical = vertical,
        };
        errdefer allocator.free(board.tiles);
        try board.setKnownEdges();
        return board;
    }

    fn deinit(self: Board, allocator: std.mem.Allocator) void {
        allocator.free(self.tiles);
        allocator.free(self.horizontal);
        allocator.free(self.vertical);
    }

    fn tile(self: Board, r: usize, c: usize) u8 {
        return self.tiles[r * self.cols + c];
    }

    fn edge(self: Board, r: usize, c: usize, dir: Dir) *Edge {
        return switch (dir) {
            .north => &self.vertical[r * self.cols + c],
            .south => &self.vertical[(r + 1) * self.cols + c],
            .west => &self.horizontal[r * (self.cols + 1) + c],
            .east => &self.horizontal[r * (self.cols + 1) + c + 1],
        };
    }

    /// Sets an unknown edge; true if it changed. Setting it to the opposite of what is
    /// already known means the board has no solution.
    fn set(e: *Edge, value: Edge) !bool {
        if (e.* == .unknown) {
            e.* = value;
            return true;
        }
        if (e.* != value) return error.Contradiction;
        return false;
    }

    /// The board's border, the sides of every obstruction, and every intact trace.
    fn setKnownEdges(self: *Board) !void {
        for (0..self.rows) |r| {
            _ = try set(self.edge(r, 0, .west), .off);
            _ = try set(self.edge(r, self.cols - 1, .east), .off);
        }
        for (0..self.cols) |c| {
            _ = try set(self.edge(0, c, .north), .off);
            _ = try set(self.edge(self.rows - 1, c, .south), .off);
        }
        for (0..self.rows) |r| for (0..self.cols) |c| {
            const t = self.tile(r, c);
            if (t == '#') {
                for (std.enums.values(Dir)) |d| _ = try set(self.edge(r, c, d), .off);
            } else if (shapeOf(t)) |shape| {
                for (std.enums.values(Dir), shape.connects) |d, on| {
                    _ = try set(self.edge(r, c, d), if (on) .on else .off);
                }
            }
        };
    }

    /// Every trace connects exactly two sides: once two sides are on, the rest are off;
    /// once two are off, the rest are on. Repeats until a full pass changes nothing.
    fn deduce(self: *Board) !void {
        var changed = true;
        while (changed) {
            changed = false;
            for (0..self.rows) |r| for (0..self.cols) |c| {
                if (self.tile(r, c) == '#') continue;
                var on: usize = 0;
                var off: usize = 0;
                for (std.enums.values(Dir)) |d| switch (self.edge(r, c, d).*) {
                    .on => on += 1,
                    .off => off += 1,
                    .unknown => {},
                };
                if (on > 2 or off > 2) return error.Contradiction;
                const fill: Edge = if (on == 2) .off else if (off == 2) .on else continue;
                for (std.enums.values(Dir)) |d| {
                    if (self.edge(r, c, d).* == .unknown) changed = try set(self.edge(r, c, d), fill) or changed;
                }
            };
        }
    }

    /// The shape at (r, c) if all four of its sides are known, else null.
    fn shapeAt(self: Board, r: usize, c: usize) !?Shape {
        if (self.tile(r, c) == '#') return null;
        var connects: [4]bool = undefined;
        for (std.enums.values(Dir), &connects) |d, *on| switch (self.edge(r, c, d).*) {
            .unknown => return null,
            .on => on.* = true,
            .off => on.* = false,
        };
        for (shapes) |shape| if (std.mem.eql(bool, &shape.connects, &connects)) return shape;
        return error.Contradiction;
    }

    /// The board as text, with deduced shapes filled in. The caller frees it.
    fn render(self: Board, allocator: std.mem.Allocator) ![]u8 {
        const out = try allocator.alloc(u8, self.rows * (self.cols + 1));
        errdefer allocator.free(out);
        for (0..self.rows) |r| {
            for (0..self.cols) |c| {
                const t = self.tile(r, c);
                out[r * (self.cols + 1) + c] = if (try self.shapeAt(r, c)) |shape| shape.tile else t;
            }
            out[r * (self.cols + 1) + self.cols] = '\n';
        }
        return out;
    }

    /// Base cost times position factor (1, plus 1 per row down, plus 1000 per column
    /// across), summed over every known trace.
    fn printTime(self: Board) !u64 {
        var total: u64 = 0;
        for (0..self.rows) |r| for (0..self.cols) |c| {
            const shape = try self.shapeAt(r, c) orelse continue;
            total += shape.cost * (1 + r + 1000 * c);
        };
        return total;
    }

    /// An edge between two trace tiles inside the board, and the tiles it joins
    /// (as indices into `tiles`). Edges on the border or next to `#` are always off.
    const Link = struct { edge: *Edge, a: usize, b: usize };

    /// Calls `visit(context, link)` for every edge between two neighbouring tiles.
    fn forEachLink(self: Board, context: anytype, comptime visit: anytype) !void {
        for (0..self.rows) |r| for (1..self.cols) |c| {
            const a = r * self.cols + c - 1;
            try visit(context, Link{ .edge = self.edge(r, c, .west), .a = a, .b = a + 1 });
        };
        for (1..self.rows) |r| for (0..self.cols) |c| {
            const b = r * self.cols + c;
            try visit(context, Link{ .edge = self.edge(r, c, .north), .a = b - self.cols, .b = b });
        };
    }

    /// Like `deduce`, plus the rule that all traces form one closed circuit: an edge that
    /// would close a loop before the loop covers every trace tile must be off. Returns
    /// error.Ambiguous if the board still is not fully known afterwards.
    fn deduceCircuit(self: *Board, allocator: std.mem.Allocator) !void {
        var traces: usize = 0;
        for (self.tiles) |t| traces += @intFromBool(t != '#');

        var paths = try Paths.init(allocator, self.tiles.len);
        defer paths.deinit(allocator);

        while (true) {
            try self.deduce();

            // Group the tiles into the path pieces that the known edges form so far.
            paths.reset();
            try self.forEachLink(&paths, Paths.joinIfOn);
            for (0..self.tiles.len) |i| {
                // A piece with as many edges as tiles is a closed loop: fine only if it is
                // the whole circuit.
                if (paths.find(i) == i and paths.edges[i] == paths.size[i] and paths.size[i] > 1 and
                    paths.size[i] < traces) return error.Contradiction;
            }

            // Turn off every unknown edge that would close a piece into a loop too early.
            const Closer = struct {
                paths: *Paths,
                traces: usize,
                changed: bool = false,
                fn visit(ctx: *@This(), link: Link) !void {
                    if (link.edge.* != .unknown) return;
                    const root = ctx.paths.find(link.a);
                    if (root != ctx.paths.find(link.b) or ctx.paths.size[root] == ctx.traces) return;
                    link.edge.* = .off;
                    ctx.changed = true;
                }
            };
            var closer: Closer = .{ .paths = &paths, .traces = traces };
            try self.forEachLink(&closer, Closer.visit);
            if (!closer.changed) break;
        }

        for (self.horizontal) |e| if (e == .unknown) return error.Ambiguous;
        for (self.vertical) |e| if (e == .unknown) return error.Ambiguous;
        // Every tile now has two edges on, so the traces form loops; the check above has
        // ruled out loops smaller than the whole circuit.
    }
};

/// Union–find over tiles: which tiles the "on" edges join into one path piece, with each
/// piece's tile count and edge count kept at its root.
const Paths = struct {
    parent: []usize,
    size: []usize,
    edges: []usize,

    fn init(allocator: std.mem.Allocator, n: usize) !Paths {
        const parent = try allocator.alloc(usize, n);
        errdefer allocator.free(parent);
        const size = try allocator.alloc(usize, n);
        errdefer allocator.free(size);
        return .{ .parent = parent, .size = size, .edges = try allocator.alloc(usize, n) };
    }

    fn deinit(self: Paths, allocator: std.mem.Allocator) void {
        allocator.free(self.parent);
        allocator.free(self.size);
        allocator.free(self.edges);
    }

    fn reset(self: *Paths) void {
        for (self.parent, 0..) |*p, i| p.* = i;
        @memset(self.size, 1);
        @memset(self.edges, 0);
    }

    fn find(self: *Paths, i: usize) usize {
        var x = i;
        while (self.parent[x] != x) {
            self.parent[x] = self.parent[self.parent[x]];
            x = self.parent[x];
        }
        return x;
    }

    fn joinIfOn(self: *Paths, link: Board.Link) !void {
        if (link.edge.* != .on) return;
        const a = self.find(link.a);
        const b = self.find(link.b);
        if (a == b) {
            self.edges[a] += 1;
            return;
        }
        self.parent[a] = b;
        self.size[b] += self.size[a];
        self.edges[b] += self.edges[a] + 1;
    }
};

pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    var board = try Board.parse(allocator, data);
    defer board.deinit(allocator);
    try board.deduce();
    return board.printTime();
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    var board = try Board.parse(allocator, data);
    defer board.deinit(allocator);
    try board.deduceCircuit(allocator);
    return board.printTime();
}

test "deduceCircuit - example 1 board" {
    var board = try Board.parse(std.testing.allocator, example1);
    defer board.deinit(std.testing.allocator);
    try board.deduceCircuit(std.testing.allocator);
    const text = try board.render(std.testing.allocator);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(
        \\F-7#F7
        \\L7|FJ|
        \\FJLJFJ
        \\L7F7L7
        \\FJ|L7|
        \\L-J#LJ
        \\
    , text);
}

test "deduceCircuit - a board with two separate loops has no single circuit" {
    var board = try Board.parse(std.testing.allocator,
        \\F7#F7
        \\LJ#LJ
    );
    defer board.deinit(std.testing.allocator);
    try std.testing.expectError(error.Contradiction, board.deduceCircuit(std.testing.allocator));
}

const example1 =
    \\...#..
    \\......
    \\F...F.
    \\L..7..
    \\......
    \\...#..
;

test "deduce - example 1 board" {
    var board = try Board.parse(std.testing.allocator, example1);
    defer board.deinit(std.testing.allocator);
    try board.deduce();
    const text = try board.render(std.testing.allocator);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(
        \\F-7#F7
        \\L.....
        \\F..JF.
        \\L..7..
        \\F.....
        \\L-J#LJ
        \\
    , text);
}

test "part 1 - examples 1 and 2" {
    try std.testing.expectEqual(290521, try part1(std.testing.allocator, example1));
    try std.testing.expectEqual(50104, try part1(std.testing.allocator,
        \\F-7
        \\|#|
        \\L-J
    ));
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
    const expected: u64 = 1853455; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    // Worked out (and cross-checked in Python), not from the puzzle text.
    const expected: u64 = 2663193;
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
