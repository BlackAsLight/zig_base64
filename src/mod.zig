const std = @import("std");
const allocator = std.heap.WasmAllocator;
const alphabet: *const [64]u8 =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

export fn alloc(len: usize) ?[*]u8 {
    const ptr = allocator.vtable
        .alloc(undefined, len, .of(u64), @returnAddress()) orelse return null;
    return @ptrCast(@alignCast(ptr));
}

export fn free(ptr: [*]u8, len: usize) void {
    allocator.vtable.free(undefined, ptr[0..len], .of(u64), @returnAddress());
}

export fn encode(ptr: [*]u8, iEnd: usize, oEnd: usize) usize {
    var i = iEnd;
    var o = oEnd;
    switch (iEnd % 3) {
        1 => {
            i -= 1;
            o -= 4;
            const x: u32 = ptr[iEnd - 1];
            const b0: u32 = alphabet[x >> 2 & 0x3F];
            const b1: u32 = alphabet[x << 4 & 0x3F];
            std.mem.writeInt(
                u32,
                ptr[o..][0..4],
                b0 | (b1 << 8) | '=' << 16 | '=' << 24,
                .little,
            );
        },
        2 => {
            i -= 2;
            o -= 4;
            const x: u32 = @as(u32, ptr[iEnd - 2]) << 8 | ptr[iEnd - 1];
            const b0: u32 = alphabet[x >> 10 & 0x3F];
            const b1: u32 = alphabet[x >> 4 & 0x3F];
            const b2: u32 = alphabet[x << 2 & 0x3F];
            std.mem.writeInt(
                u32,
                ptr[o..][0..4],
                b0 | b1 << 8 | b2 << 16 | '=' << 24,
                .little,
            );
        },
        else => {},
    }

    {
        const remainder = i % 48;
        encodeScalar(ptr[i - remainder ..], remainder, o - i + remainder);
        i -= remainder;
        o -= remainder / 3 * 4;
    }

    {
        while (i > 0) : ({
            i -= 48;
            o -= 64;
        }) {
            const c: @Vector(16, u8) = ptr[i - 16 ..][0..16].*;
            const b: @Vector(16, u8) = ptr[i - 32 ..][0..16].*;
            const a: @Vector(16, u8) = ptr[i - 48 ..][0..16].*;

            ptr[o - 16 ..][0..16].* = encodeSIMD(@shuffle(
                u8,
                c,
                undefined,
                @Vector(16, i8){ 6, 5, 4, 0, 9, 8, 7, 0, 12, 11, 10, 0, 15, 14, 13, 0 },
            ));

            ptr[o - 32 ..][0..16].* = encodeSIMD(@shuffle(
                u8,
                b,
                c,
                @Vector(16, i8){ 10, 9, 8, 0, 13, 12, 11, 0, -1, 15, 14, 0, -4, -3, -2, 0 },
            ));

            ptr[o - 48 ..][0..16].* = encodeSIMD(@shuffle(
                u8,
                a,
                b,
                @Vector(16, i8){ 14, 13, 12, 0, -2, -1, 15, 0, -5, -4, -3, 0, -8, -7, -6, 0 },
            ));

            ptr[o - 64 ..][0..16].* = encodeSIMD(@shuffle(
                u8,
                a,
                undefined,
                @Vector(16, i8){ 2, 1, 0, 0, 5, 4, 3, 0, 8, 7, 6, 0, 11, 10, 9, 0 },
            ));
        }
    }

    return o;
}

fn encodeScalar(ptr: [*]u8, i_: usize, o_: usize) void {
    var i = i_;
    var o = o_;
    while (i > 0) {
        i -= 3;
        o -= 4;
        const x = std.mem.readInt(u32, ptr[i..][0..4], .big);
        const b0: u32 = alphabet[x >> 26 & 0x3F];
        const b1: u32 = alphabet[x >> 20 & 0x3F];
        const b2: u32 = alphabet[x >> 14 & 0x3F];
        const b3: u32 = alphabet[x >> 8 & 0x3F];
        std.mem.writeInt(
            u32,
            ptr[o..][0..4],
            b0 | b1 << 8 | b2 << 16 | b3 << 24,
            .little,
        );
    }
}

fn encodeSIMD(x: @Vector(16, u8)) @Vector(16, u8) {
    const a: @Vector(4, u32) = @bitCast(x);

    const b: @Vector(16, u8) = @bitCast(
        (a >> v4(18) & v4(0x3F)) |
            (a >> v4(4) & v4(0x3F00)) |
            (a << v4(10) & v4(0x3F0000)) |
            (a << v4(24) & v4(0x3F000000)),
    );

    return (mask(b < v16(26)) & b +% v16(65)) |
        (mask(b >= v16(26)) & mask(b < v16(52)) & b +% v16(71)) |
        (mask(b >= v16(52)) & mask(b < v16(62)) & b -% v16(4)) |
        (mask(b == v16(62)) & v16(43)) |
        (mask(b == v16(63)) & v16(47));
}

inline fn v4(n: u32) @Vector(4, u32) {
    return @splat(n);
}

inline fn v16(n: u8) @Vector(16, u8) {
    return @splat(n);
}

inline fn mask(v: @Vector(16, bool)) @Vector(16, u8) {
    return v16(0) -% @as(@Vector(16, u8), @intCast(@intFromBool(v)));
}
