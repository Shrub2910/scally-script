const std = @import("std");
const ByteCodebuilder = @import("bytecodebuilder.zig").ByteCodeBuilder;
const Opcode = @import("instruction.zig").Opcode;
const VM = @import("vm.zig").VM;

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    const allocator = gpa.allocator();
    defer _ = gpa.deinit();

    var byte_code_builder = ByteCodebuilder.init(allocator);
    try byte_code_builder.emitAD(Opcode.load_integer, 0, 0);
    try byte_code_builder.emitAD(Opcode.load_integer, 1, 1);
    try byte_code_builder.emitAD(Opcode.load_integer, 2, 10);
    try byte_code_builder.emitAD(Opcode.echo, 0, 0);
    try byte_code_builder.emitABC(Opcode.add, 0, 0, 1, 0);
    try byte_code_builder.emitABC(Opcode.less_equals, 3, 0, 2, 0);
    try byte_code_builder.emitAD(Opcode.jump_equals, 3, -4);
    try byte_code_builder.emitE(Opcode.halt, 0);

    const main_function = try byte_code_builder.finalize(0, 1);

    std.debug.print("Instructions generated: {}\n", .{main_function.instructions.len});

    var vm = try VM.init(allocator, main_function);
    defer vm.deinit();

    try vm.run();
}
