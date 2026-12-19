interface WasmExports {
  memory: WebAssembly.Memory;
  alloc(len: number): number;
  free(ptr: number, len: number): void;
  encode(ptr: number, iEnd: number, oEnd: number): number;
}

const exports = (await WebAssembly.instantiateStreaming(
  fetch(new URL("./mod.wasm", import.meta.url)),
)).instance.exports as unknown as WasmExports;
const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

function calc(x: bigint): bigint {
  return (x + 2n) / 3n * 4n;
}

function encode<T>(
  input: string | Uint8Array,
  output: (buffer: Uint8Array) => T,
): T {
  const size = calc(BigInt(input.length * (typeof input === "string" ? 3 : 1)));
  if (size > 2n * 1024n ** 3n) throw new Error("Out of Memory");
  const len = Number(size);
  const ptr = exports.alloc(len) >>> 0;
  if (!ptr) throw new Error("Out of Memory");

  try {
    const buffer = new Uint8Array(exports.memory.buffer, ptr, len);
    const written = typeof input === "string"
      ? textEncoder.encodeInto(input, buffer).written
      : (buffer.set(input), input.length);
    return output(buffer.subarray(exports.encode(ptr, written, len)));
  } finally {
    exports.free(ptr, len);
  }
}

export function encodeToBuffer(
  input: string | Uint8Array,
): Uint8Array<ArrayBuffer> {
  if (!input.length) return new Uint8Array(0);
  return encode(input, (buffer) => buffer.slice());
}

export function encodeToString(input: string | Uint8Array): string {
  if (!input.length) return "";
  return encode(input, (buffer) => textDecoder.decode(buffer));
}
