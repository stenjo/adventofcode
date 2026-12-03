const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

/// The map's rows. The slices point into `data`; free the returned list with `allocator`.
fn parseForest(allocator: std.mem.Allocator, data: []const u8) ![]const []const u8 {
    var rows: std.ArrayList([]const u8) = .empty;
    errdefer rows.deinit(allocator);
    var it = aoc.lines(data);
    while (it.next()) |line| try rows.append(allocator, std.mem.trimEnd(u8, line, "\r"));
    return rows.toOwnedSlice(allocator);
}

/// True if there is a tree ('#') at `row`, `col`. Positions off the map have no tree.
fn isTree(forestMap: []const []const u8, row: usize, col: usize) bool {
    return row < forestMap.len and col < forestMap[row].len and forestMap[row][col] == '#';
}

/// Counts squares whose four corners are all trees.
pub fn part1(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const forestMap = try parseForest(allocator, data);
    defer allocator.free(forestMap);

    var squareCount: u64 = 0;
    for (forestMap, 0..) |row, rowIndex| {
        for (row, 0..) |_, treeIndex| {
            if (!isTree(forestMap, rowIndex, treeIndex)) continue;
            // This tree is the top-left corner; try every size that still fits on the map.
            var squareSize: usize = 1;
            while (rowIndex + squareSize < forestMap.len and treeIndex + squareSize < row.len) : (squareSize += 1) {
                if (isTree(forestMap, rowIndex + squareSize, treeIndex) and
                    isTree(forestMap, rowIndex, treeIndex + squareSize) and
                    isTree(forestMap, rowIndex + squareSize, treeIndex + squareSize))
                {
                    squareCount += 1;
                }
            }
        }
    }
    return squareCount;
}

fn isSquare(forestMap: []const []const u8, rowIndex: usize, treeIndex: usize, squareSize: usize) bool {
    return isTree(forestMap, rowIndex, treeIndex) and
        isTree(forestMap, rowIndex + squareSize, treeIndex) and
        isTree(forestMap, rowIndex, treeIndex + squareSize) and
        isTree(forestMap, rowIndex + squareSize, treeIndex + squareSize);
}
fn isRotatedSquare(forestMap: []const []const u8, rowIndex: usize, treeIndex: usize, squareSize: usize, rotation: usize) bool {
    // The tree at (rowIndex, treeIndex) is the top corner. The first side goes
    // `down` rows down and `across` columns right; the next side turns a right angle.
    const down = rotation;
    const across = squareSize - rotation;
    if (treeIndex < down) return false; // the left corner would be off the map

    return isTree(forestMap, rowIndex + down, treeIndex + across) and // right corner
        isTree(forestMap, rowIndex + across, treeIndex - down) and // left corner
        isTree(forestMap, rowIndex + squareSize, treeIndex + across - down); // bottom corner
}

pub fn part2(allocator: std.mem.Allocator, data: []const u8) !u64 {
    const forestMap = try parseForest(allocator, data);
    defer allocator.free(forestMap);

    var squareCount: u64 = 0;
    for (forestMap, 0..) |row, rowIndex| {
        for (row, 0..) |_, treeIndex| {
            if (!isTree(forestMap, rowIndex, treeIndex)) continue;
            // This tree is the top corner; try every size whose bottom corner is still on the map.
            var squareSize: usize = 1;
            while (rowIndex + squareSize < forestMap.len) : (squareSize += 1) {
                for (0..squareSize) |rotation| {
                    if (isRotatedSquare(forestMap, rowIndex, treeIndex, squareSize, rotation)) {
                        squareCount += 1;
                    }
                }
            }
        }
    }
    return squareCount;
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
    const expected: u64 = 1; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part1(std.testing.allocator, sample));
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const expected: u64 = 5; // TODO: answer from the puzzle text
    try std.testing.expectEqual(expected, try part2(std.testing.allocator, sample));
}
