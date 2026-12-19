const std = @import("std");

pub fn build(b: *std.Build) void {
    const tsc = b.addSystemCommand(&.{ "npx", "tsc", "--pretty" });

    const wasm = b.addExecutable(.{
        .name = "zig_base64",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/mod.zig"),
            .target = b.resolveTargetQuery(.{
                .cpu_arch = .wasm32,
                .os_tag = .freestanding,
                .cpu_features_add = std.Target.wasm.featureSet(&.{.simd128}),
            }),
            .optimize = .fast,
            .strip = true,
        }),
    });
    wasm.entry = .disabled;
    wasm.rdynamic = true;
    wasm.max_memory = 2 * 1024 * 1024 * 1024;
    wasm.step.dependOn(&tsc.step);

    const wasm_opt = b.addSystemCommand(&.{"wasm-opt"});
    wasm_opt.addFileArg(wasm.getEmittedBin());
    wasm_opt.addArgs(&.{ "-O3", "--enable-simd", "-o" });
    const optimised = wasm_opt.addOutputFileArg("mod.wasm");

    const update = b.addUpdateSourceFiles();
    update.addCopyFileToSource(optimised, "out/mod.wasm");

    const esbuild = b.addSystemCommand(&.{
        "npx",
        "esbuild",
        "src/mod.ts",
        "--platform=browser",
        "--bundle",
        "--minify",
        "--format=esm",
        "--sourcemap",
        "--outdir=out",
        "--log-level=warning",
    });
    esbuild.step.dependOn(&update.step);

    b.getInstallStep().dependOn(&esbuild.step);
}
