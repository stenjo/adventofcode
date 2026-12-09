//! Benchmarks one day's `part1` and `part2` on its real input. build.zig builds this file
//! once per day in ReleaseFast, with that day's module imported as "day":
//!   zig build bench          every day, one after the other
//!   zig build bench-day09    one day
//!   zig build day09          runs day09, then this with `--quick`: a shorter timing run
//!                            that leaves out the answers, which day09 just printed
const std = @import("std");
const day = @import("day");
const options = @import("bench_options");

const input = @embedFile("input");

const min_runs = 5;
const max_runs = 100_000;

const Settings = struct {
    /// Keep timing a part until this much time has gone by (or `max_runs` is reached).
    budget_ns: i96 = std.time.ns_per_s,
    show_answers: bool = true,
};

pub fn main(init: std.process.Init) !void {
    var settings: Settings = .{};
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--quick")) {
            settings = .{ .budget_ns = 200 * std.time.ns_per_ms, .show_answers = false };
        } else return error.UnknownArgument;
    }
    try bench(init.io, init.gpa, settings, "part 1", day.part1);
    try bench(init.io, init.gpa, settings, "part 2", day.part2);
}

fn bench(
    io: std.Io,
    gpa: std.mem.Allocator,
    settings: Settings,
    comptime label: []const u8,
    comptime part: anytype,
) !void {
    // Each run gets a fresh arena, so parts that return allocated answers need no freeing
    // and the reset happens outside the timed region.
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();

    // A first, untimed run: shows the answer and warms caches.
    const answer = try part(arena.allocator(), input);
    if (settings.show_answers) {
        std.debug.print("{s} {s}: ", .{ options.name, label });
        printAnswer(answer);
    } else {
        std.debug.print("{s} {s} (ReleaseFast): ", .{ options.name, label });
    }

    var runs: u64 = 0;
    var total: i96 = 0;
    var fastest: i96 = std.math.maxInt(i96);
    while (runs < min_runs or (total < settings.budget_ns and runs < max_runs)) : (runs += 1) {
        _ = arena.reset(.retain_capacity);
        const start = std.Io.Timestamp.now(io, .awake);
        const result = try part(arena.allocator(), input);
        const elapsed = start.durationTo(std.Io.Timestamp.now(io, .awake)).nanoseconds;
        std.mem.doNotOptimizeAway(result);
        total += elapsed;
        fastest = @min(fastest, elapsed);
    }
    std.debug.print("    min {f}  mean {f}  ({d} runs)\n", .{
        Duration{ .ns = fastest },
        Duration{ .ns = @divTrunc(total, runs) },
        runs,
    });
}

/// Answers are numbers, text (`[]u8`) or coordinate pairs (`[2]i64`).
fn printAnswer(answer: anytype) void {
    const T = @TypeOf(answer);
    if (T == []u8 or T == []const u8) {
        std.debug.print("{s:<20}", .{answer});
    } else if (@typeInfo(T) == .array) {
        var buf: [64]u8 = undefined;
        var w: std.Io.Writer = .fixed(&buf);
        for (answer, 0..) |value, i| {
            w.print("{s}{d}", .{ if (i == 0) "" else ",", value }) catch break;
        }
        std.debug.print("{s:<20}", .{w.buffered()});
    } else {
        std.debug.print("{d:<20}", .{answer});
    }
}

/// Nanoseconds, shown in the largest unit that keeps the number at least 1.
const Duration = struct {
    ns: i96,

    pub fn format(self: Duration, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        const ns: f64 = @floatFromInt(self.ns);
        if (ns < std.time.ns_per_us) return writer.print("{d:>7.0} ns", .{ns});
        if (ns < std.time.ns_per_ms) return writer.print("{d:>7.2} µs", .{ns / std.time.ns_per_us});
        if (ns < std.time.ns_per_s) return writer.print("{d:>7.2} ms", .{ns / std.time.ns_per_ms});
        return writer.print("{d:>7.2} s ", .{ns / std.time.ns_per_s});
    }
};
