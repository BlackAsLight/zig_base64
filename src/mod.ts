import { alloc, free, instantiateStreaming, memory } from "@doctor/memory";

interface WasmExports {
  encode(ptr: number, iEnd: number, oEnd: number): number;
}

const wasm = await instantiateStreaming<WasmExports>(
  fetch(new URL("./mod.wasm", import.meta.url)),
);
const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

function encode<T>(
  input: string | Uint8Array,
  output: (buffer: Uint8Array) => T,
): T {
  const len = 4 *
    Math.ceil(typeof input === "string" ? input.length : input.length / 3);
  const ptr = alloc(len) >>> 0;
  if (!ptr) throw new Error("Out of Memory");

  try {
    const buffer = new Uint8Array(memory.buffer, ptr, len);
    const written = typeof input === "string"
      ? textEncoder.encodeInto(input, buffer).written
      : (buffer.set(input), input.length);
    return output(buffer.subarray(wasm.encode(ptr, written, len)));
  } finally {
    free(ptr, len);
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
