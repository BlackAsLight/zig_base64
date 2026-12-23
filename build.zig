const std = @import("std");

pub fn build(b: *std.Build) void {
    const typecheck = b.addSystemCommand(&.{ "npx", "tsc", "--pretty" });

    const esbuild = b.addSystemCommand(&.{ "npx", "esbuild" });
    esbuild.addFileArg2(b.path("src/mod.ts"), .{});
    esbuild.addArgs(&.{
        "--platform=browser",
        "--packages=external",
        "--format=esm",
        "--bundle",
        "--sourcemap",
        "--log-level=warning",
    });
    const esbuild_js = esbuild.addOutputFileArg2("mod.js", .{ .prefix = "--outfile=" });
    const esbuild_map = esbuild_js.dirname().path(b, "mod.js.map");
    esbuild.has_side_effects = true;
    esbuild.step.dependOn(&typecheck.step);

    const wasm = b.addLibrary(.{
        .name = "zig_base64",
        .linkage = .dynamic,
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/mod.zig"),
            .target = b.resolveTargetQuery(.{
                .cpu_arch = .wasm32,
                .os_tag = .freestanding,
                .cpu_features_add = std.Target.wasm.featureSet(&.{.simd128}),
            }),
            .optimize = .fast,
            .strip = true,
            .pic = true,
        }),
    });
    wasm.entry = .disabled;
    wasm.rdynamic = true;
    wasm.import_memory = true;

    const wasm_opt = b.addSystemCommand(&.{"wasm-opt"});
    wasm_opt.addFileArg2(wasm.getEmittedBin(), .{});
    wasm_opt.addArgs(&.{ "-O3", "--enable-simd", "-o" });
    const optimised_wasm = wasm_opt.addOutputFileArg2("mod.wasm", .{});

    const staging = b.addWriteFiles();
    _ = staging.addCopyFile(esbuild_js, "mod.js");
    _ = staging.addCopyFile(esbuild_map, "mod.js.map");
    _ = staging.addCopyFile(optimised_wasm, "mod.wasm");

    const rollup = b.addSystemCommand(&.{ "npx", "rollup" });
    rollup.addFileArg2(staging.getDirectory().path(b, "mod.js"), .{});
    rollup.addArgs(&.{
        "--format",
        "es",
        "--sourcemap",
        "--failAfterWarnings",
        "-p",
        "node-resolve",
        "-p",
        "@web/rollup-plugin-import-meta-assets",
        "-p",
        "rollup-plugin-sourcemaps2",
        "-p",
        "terser",
        "-p",
        "{resolveFileUrl:({relativePath})=>JSON.stringify(relativePath)+\",import.meta.url\"}",
        "--dir",
    });
    const rollup_dir = rollup.addOutputDirectoryArg2(".", .{});
    rollup.has_side_effects = true;

    b.installDirectory(.{
        .source_dir = rollup_dir,
        .install_dir = .prefix,
        .install_subdir = "",
    });
}
