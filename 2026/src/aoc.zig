const std = @import("std");

/// Non-empty lines of the input.
pub fn lines(data: []const u8) std.mem.TokenIterator(u8, .scalar) {
    return std.mem.tokenizeScalar(u8, data, '\n');
}

/// Blocks separated by a blank line.
pub fn sections(data: []const u8) std.mem.SplitIterator(u8, .sequence) {
    return std.mem.splitSequence(u8, std.mem.trim(u8, data, "\n"), "\n\n");
}

test "lines skips blank lines" {
    var it = lines("a\n\nb\n");
    try std.testing.expectEqualStrings("a", it.next().?);
    try std.testing.expectEqualStrings("b", it.next().?);
    try std.testing.expect(it.next() == null);
}

test "sections splits on blank lines" {
    var it = sections("a\nb\n\nc\n");
    try std.testing.expectEqualStrings("a\nb", it.next().?);
    try std.testing.expectEqualStrings("c", it.next().?);
    try std.testing.expect(it.next() == null);
}
