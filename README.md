# zig_base64

A small experiment in exploring the [Zig](https://ziglang.org) language and how
it compiles to WebAssembly, using a Base64 encoder as the example project.

This isn't meant to be a production library. It's a place to see how Zig code
turns into WASM, how the output can be optimised, and how it can be wired up to
a TypeScript wrapper for use in the browser.

## How it works

- **Zig** (`src/mod.zig`) is compiled to `wasm32-freestanding` with the
  `simd128` feature enabled.
- **wasm-opt** (from [Binaryen](https://github.com/WebAssembly/binaryen)) runs
  `-O3` over the output to clean up and speed up what Zig and LLVM emit.
- **TypeScript** (`src/mod.ts`) is the wrapper around the WASM module. It's
  typechecked with `tsc` and bundled with [esbuild](https://esbuild.github.io).

The build runs in this order:

```
tsc (typecheck) -> zig (compile to wasm) -> wasm-opt -> esbuild
```

A type error stops the build before anything else runs.

## Requirements

- [Zig](https://ziglang.org/download/)
- [Node.js](https://nodejs.org) and npm
- [wasm-opt](https://github.com/WebAssembly/binaryen) (part of Binaryen) on your
  `PATH`

## Building

```sh
npm install
zig build
```

The optimised WASM module and the bundled JavaScript are written to `out/`.

## License

[MIT](LICENSE)
