const std = @import("std");

const days = [_][]const u8{
    "day01",
    "day02",
    "day03",
    "day04",
    "day05",
    "day06",
    "day07",
    "day08",
    "day09",
    "day10",
    "day11",
    "day12",
    // new_day.sh adds days above this line
};

/// Registers the test steps. `-Dtest-file` and `-Dtest-filter` narrow `test` and `debug-test`
/// to one source file and one test, which is how the VS Code Test Explorer runs them.
const Tests = struct {
    b: *std.Build,
    file: ?[]const u8,
    filters: []const []const u8,
    run_all: *std.Build.Step,
    debug: *std.Build.Step,
    matched: bool = false,

    fn add(self: *Tests, comptime name: []const u8, mod: *std.Build.Module) void {
        const b = self.b;
        const compile = b.addTest(.{ .root_module = mod, .filters = self.filters });
        const run = b.addRunArtifact(compile);
        b.step("test-" ++ name, "Test " ++ name).dependOn(&run.step);

        const file = self.file orelse {
            self.run_all.dependOn(&run.step);
            return;
        };
        if (!std.mem.eql(u8, std.fs.path.stem(file), name)) return;
        self.matched = true;
        self.run_all.dependOn(&run.step);
        // The Zig extension starts the debugger on this fixed path.
        const install = b.addInstallArtifact(compile, .{ .dest_sub_path = "debug-unit-tests" });
        self.debug.dependOn(&install.step);
    }
};

/// A ReleaseFast build of src/bench.zig around one day's module (see that file).
fn addBench(
    b: *std.Build,
    comptime day: []const u8,
    target: std.Build.ResolvedTarget,
    aoc: *std.Build.Module,
) *std.Build.Step.Compile {
    const day_mod = b.createModule(.{
        .root_source_file = b.path("src/" ++ day ++ ".zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    day_mod.addImport("aoc", aoc);
    day_mod.addAnonymousImport("input", .{ .root_source_file = b.path("data/" ++ day ++ ".txt") });
    day_mod.addAnonymousImport("sample", .{ .root_source_file = b.path("data/" ++ day ++ "_sample.txt") });

    const options = b.addOptions();
    options.addOption([]const u8, "name", day);

    const root = b.createModule(.{
        .root_source_file = b.path("src/bench.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    root.addImport("day", day_mod);
    root.addOptions("bench_options", options);
    root.addAnonymousImport("input", .{ .root_source_file = b.path("data/" ++ day ++ ".txt") });
    return b.addExecutable(.{ .name = "bench-" ++ day, .root_module = root });
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const test_file = b.option([]const u8, "test-file", "Only test this source file");
    const test_filter = b.option([]const u8, "test-filter", "Only run tests whose name contains this text");

    const aoc = b.createModule(.{
        .root_source_file = b.path("src/aoc.zig"),
        .target = target,
        .optimize = optimize,
    });

    var tests: Tests = .{
        .b = b,
        .file = test_file,
        .filters = if (test_filter) |filter| b.dupeStrings(&.{filter}) else &.{},
        .run_all = b.step("test", "Run the tests for every day"),
        .debug = b.step("debug-test", "Build one file's tests for the debugger (needs -Dtest-file)"),
    };
    tests.add("aoc", aoc);

    // Benchmarks always use ReleaseFast, whatever -Doptimize says.
    const bench_all = b.step("bench", "Benchmark every day (ReleaseFast)");
    const bench_aoc = b.createModule(.{
        .root_source_file = b.path("src/aoc.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    var bench_previous: ?*std.Build.Step = null;

    inline for (days) |day| {
        const mod = b.createModule(.{
            .root_source_file = b.path("src/" ++ day ++ ".zig"),
            .target = target,
            .optimize = optimize,
        });
        mod.addImport("aoc", aoc);
        mod.addAnonymousImport("input", .{ .root_source_file = b.path("data/" ++ day ++ ".txt") });
        mod.addAnonymousImport("sample", .{ .root_source_file = b.path("data/" ++ day ++ "_sample.txt") });

        const exe = b.addExecutable(.{ .name = day, .root_module = mod });
        const run = b.addRunArtifact(exe);

        tests.add(day, mod);

        const bench = addBench(b, day, target, bench_aoc);
        b.step("bench-" ++ day, "Benchmark " ++ day).dependOn(&b.addRunArtifact(bench).step);

        // `zig build dayXX` prints the answers, then a short ReleaseFast timing of each part.
        const quick_bench = b.addRunArtifact(bench);
        quick_bench.addArg("--quick");
        quick_bench.step.dependOn(&run.step);
        b.step(day, "Run " ++ day ++ " and time it").dependOn(&quick_bench.step);
        // `zig build bench` runs the days one after the other, not in parallel, so they do
        // not slow each other down.
        const in_sequence = b.addRunArtifact(bench);
        if (bench_previous) |previous| in_sequence.step.dependOn(previous);
        bench_all.dependOn(&in_sequence.step);
        bench_previous = &in_sequence.step;
    }

    if (!tests.matched) {
        const message = if (test_file) |file|
            b.fmt("no tests are registered for {s}", .{file})
        else
            "debug-test needs -Dtest-file=<path>";
        const fail = &b.addFail(message).step;
        tests.debug.dependOn(fail);
        if (test_file != null) tests.run_all.dependOn(fail);
    }
}
