const std = @import("std");
const aoc = @import("aoc");

const input = @embedFile("input");
const sample = @embedFile("sample");

const Password = struct {
    seed: []const u8, // points into the input text
    start: usize,
    length: usize,

    /// Reads the three `Label: value` lines, in order.
    fn parse(data: []const u8) !Password {
        var lines = aoc.lines(data);
        const seed = try field(&lines, "Seed: ");
        const start = try field(&lines, "Password start: ");
        const length = try field(&lines, "Password length: ");
        return .{
            .seed = seed,
            .start = try std.fmt.parseInt(usize, start, 10),
            .length = try std.fmt.parseInt(usize, length, 10),
        };
    }

    /// The text after `label` on the next line.
    fn field(lines: *std.mem.TokenIterator(u8, .scalar), label: []const u8) ![]const u8 {
        const line = std.mem.trimEnd(u8, lines.next() orelse return error.MissingLine, "\r");
        if (!std.mem.startsWith(u8, line, label)) return error.BadLine;
        return line[label.len..];
    }

    /// Extends the seed until it reaches the password, then copies the password out.
    /// Step n (from 1) takes the n letters starting at the nth letter and appends them
    /// in reverse. `start` counts from 1. The caller frees the result.
    fn getPassword(self: Password, allocator: std.mem.Allocator) ![]u8 {
        if (self.start == 0) return error.BadStart;
        const end = self.start - 1 + self.length; // one past the password's last letter

        var string: std.ArrayList(u8) = .empty;
        defer string.deinit(allocator);
        try string.appendSlice(allocator, self.seed);

        var n: usize = 1;
        while (string.items.len < end) : (n += 1) {
            const first = n - 1; // the nth letter, counting from 0
            if (first + n > string.items.len) return error.SeedTooShort;
            // Walk the block backwards; read each letter by index, since appending can
            // move the list's memory.
            var i = first + n;
            while (i > first) {
                i -= 1;
                try string.append(allocator, string.items[i]);
            }
        }
        return allocator.dupe(u8, string.items[end - self.length .. end]);
    }

    /// The letter at `pos` (counting from 0) of the fully extended string, without
    /// building it. Step n appends n letters, so after step n the string is
    /// seed.len + n(n+1)/2 long. A letter past the seed was copied in by some step n, at
    /// offset k of that step's block, which is letters n-1 .. 2n-2 reversed: it is the
    /// letter at 2n-2-k. That position is far earlier, so a few rounds reach the seed.
    fn letterAt(self: Password, pos: u64) !u8 {
        var p = pos;
        while (p >= self.seed.len) {
            const m = p - self.seed.len; // position among the appended letters
            // The step n whose block holds m: tri(n-1) <= m < tri(n).
            var n: u64 = std.math.sqrt(2 * m);
            while (tri(n) <= m) n += 1;
            while (n > 1 and tri(n - 1) > m) n -= 1;
            const k = m - tri(n - 1);
            const source = 2 * n - 2 - k;
            // The block must already exist when step n runs.
            if (source >= self.seed.len + tri(n - 1)) return error.SeedTooShort;
            p = source;
        }
        return self.seed[@intCast(p)];
    }

    fn tri(n: u64) u64 {
        return n * (n + 1) / 2;
    }

    /// The password, read letter by letter with `letterAt`. The caller frees the result.
    fn passwordAt(self: Password, allocator: std.mem.Allocator, start: u64) ![]u8 {
        if (start == 0) return error.BadStart;
        const password = try allocator.alloc(u8, self.length);
        errdefer allocator.free(password);
        for (password, 0..) |*letter, i| letter.* = try self.letterAt(start - 1 + i);
        return password;
    }
};

test "getPassword - steps from the puzzle" {
    // After 3 steps abcde becomes abcdeacbedc; read the 11 letters from the 1st.
    const p: Password = .{ .seed = "abcde", .start = 1, .length = 11 };
    const got = try p.getPassword(std.testing.allocator);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings("abcdeacbedc", got);
}

test "parse" {
    if (sample.len == 0) return error.SkipZigTest;
    const password = try Password.parse(sample);
    try std.testing.expectEqualStrings("abcde", password.seed);
    try std.testing.expectEqual(60, password.start);
    try std.testing.expectEqual(8, password.length);
}

/// The password, allocated with `allocator`; the caller frees it.
pub fn part1(allocator: std.mem.Allocator, data: []const u8) ![]u8 {
    const password = try Password.parse(data);
    return password.getPassword(allocator);
}

/// The security protocol now adds this to the password start.
const start_offset: u64 = 100_000_000_000_000;

/// The password, allocated with `allocator`; the caller frees it.
pub fn part2(allocator: std.mem.Allocator, data: []const u8) ![]u8 {
    const password = try Password.parse(data);
    return password.passwordAt(allocator, password.start + start_offset);
}

test "letterAt - agrees with building the string" {
    const p: Password = .{ .seed = "abcde", .start = 1, .length = 2000 };
    const built = try p.getPassword(std.testing.allocator);
    defer std.testing.allocator.free(built);
    for (built, 0..) |letter, i| try std.testing.expectEqual(letter, try p.letterAt(i));
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    std.debug.print("Part 1: {s}\n", .{try part1(allocator, input)});
    std.debug.print("Part 2: {s}\n", .{try part2(allocator, input)});
}

test "part 1 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const password = try part1(std.testing.allocator, sample);
    defer std.testing.allocator.free(password);
    try std.testing.expectEqualStrings("dceacbed", password);
}

test "part 2 - sample" {
    if (sample.len == 0) return error.SkipZigTest;
    const password = try part2(std.testing.allocator, sample);
    defer std.testing.allocator.free(password);
    try std.testing.expectEqualStrings("edebcaac", password);
}
