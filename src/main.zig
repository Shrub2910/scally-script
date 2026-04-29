const std = @import("std");
const ByteCodebuilder = @import("bytecodebuilder.zig").ByteCodeBuilder;
const Opcode = @import("instruction.zig").Opcode;
const VM = @import("vm.zig").VM;

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    const allocator = gpa.allocator();
    defer _ = gpa.deinit();

    var byte_code_builder = ByteCodebuilder.init(allocator);
    try byte_code_builder.emitE(Opcode.halt, 0);

    const main_function = try byte_code_builder.finalize(0, 0);

    var vm = try VM.init(allocator, main_function);
    defer vm.deinit();

    vm.run();
}
