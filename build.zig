const std = @import("std");
const manifest = @import("build.zig.zon");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const strip = b.option(bool, "strip", "Leave debug information out of the binaries");

    const options = b.addOptions();
    options.addOption([]const u8, "version", manifest.version);

    const mod = b.addModule("openmint", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "build_options", .module = options.createModule() },
        },
    });

    // The server and the original commands.
    const exe = b.addExecutable(.{
        .name = "openmint",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip,
            .imports = &.{
                .{ .name = "openmint", .module = mod },
            },
        }),
    });
    b.installArtifact(exe);

    // The CLI with the command words of `mint`, and the terminal UI.
    // zigtui's published module is still called `zui`.
    const zigtui = b.dependency("zigtui", .{ .target = target, .optimize = optimize });
    const omint = b.addExecutable(.{
        .name = "omint",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/omint.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip,
            .imports = &.{
                .{ .name = "openmint", .module = mod },
                .{ .name = "zigtui", .module = zigtui.module("zui") },
            },
        }),
    });
    const install_omint = b.addInstallArtifact(omint, .{});
    b.getInstallStep().dependOn(&install_omint.step);
    b.step("omint-only", "Compile omint and nothing else").dependOn(&install_omint.step);

    const run_step = b.step("run", "Run the openmint CLI");
    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);
    run_cmd.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_cmd.addArgs(args);

    const omint_step = b.step("omint", "Run the omint CLI, or its terminal UI without arguments");
    const omint_cmd = b.addRunArtifact(omint);
    omint_step.dependOn(&omint_cmd.step);
    omint_cmd.step.dependOn(b.getInstallStep());
    if (b.args) |args| omint_cmd.addArgs(args);

    const schema = b.addExecutable(.{
        .name = "schema",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/schema_main.zig"),
            .target = b.graph.host,
            .imports = &.{
                .{ .name = "openmint", .module = mod },
            },
        }),
    });
    const publish_schema = b.addUpdateSourceFiles();
    publish_schema.addCopyFileToSource(b.addRunArtifact(schema).captureStdOut(.{}), "apps/site/public/docs.json");
    b.step("schema", "Write the JSON Schema of docs.json for the site").dependOn(&publish_schema.step);

    const test_step = b.step("test", "Run tests");
    for ([_]*std.Build.Module{ mod, exe.root_module, omint.root_module }) |module| {
        const tests = b.addTest(.{ .root_module = module });
        test_step.dependOn(&b.addRunArtifact(tests).step);
    }
}
