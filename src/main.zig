const std = @import("std");
const ByteCodebuilder = @import("bytecodebuilder.zig").ByteCodeBuilder;
const Opcode = @import("instruction.zig").Opcode;
const VM = @import("vm.zig").VM;
const UpvalueIndex = @import("prototype.zig").UpvalueIndex;

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    const allocator = gpa.allocator();
    defer _ = gpa.deinit();

    var byte_code_builder = ByteCodebuilder.init(allocator);

    try byte_code_builder.emitABC(.create_closure, 0, 1, 0, 0);
    try byte_code_builder.emitAD(.load_integer, 1, 0);
    try byte_code_builder.emitAD(.call, 0, 0);

    try byte_code_builder.emitABC(.move, 1, 0, 0, 0);
    try byte_code_builder.emitAD(.call, 1, 0);
    try byte_code_builder.emitAD(.echo, 1, 0);

    try byte_code_builder.emitABC(.move, 1, 0, 0, 0);
    try byte_code_builder.emitAD(.call, 1, 0);
    try byte_code_builder.emitAD(.echo, 1, 0);

    try byte_code_builder.emitABC(.move, 1, 0, 0, 0);
    try byte_code_builder.emitAD(.call, 1, 0);
    try byte_code_builder.emitAD(.echo, 1, 0);

    try byte_code_builder.emitABC(.create_closure, 2, 1, 0, 0);
    try byte_code_builder.emitAD(.load_integer, 3, 10);
    try byte_code_builder.emitAD(.call, 2, 0);

    try byte_code_builder.emitABC(.move, 3, 2, 0, 0);
    try byte_code_builder.emitAD(.call, 3, 0);
    try byte_code_builder.emitAD(.echo, 3, 0);

    try byte_code_builder.emitABC(.move, 3, 2, 0, 0);
    try byte_code_builder.emitAD(.call, 3, 0);
    try byte_code_builder.emitAD(.echo, 3, 0);

    try byte_code_builder.emitABC(.move, 3, 2, 0, 0);
    try byte_code_builder.emitAD(.call, 3, 0);
    try byte_code_builder.emitAD(.echo, 3, 0);

    try byte_code_builder.emitE(.halt, 0);

    const main_function = try byte_code_builder.finalize(0, 2);

    std.debug.print("Instructions generated: {}\n", .{main_function.instructions.len});

    var vm = try VM.init(allocator, main_function);
    defer vm.deinit() catch {};

    try byte_code_builder.emitABC(.create_closure, 1, 2, 0, 0);
    try byte_code_builder.emitAD(.ret, 1, 0);

    const p1 = try byte_code_builder.finalize(1, 2);

    try vm.function_prototypes.append(vm.allocator, p1);

    try byte_code_builder.emitABC(.get_upvalue, 0, 0, 0, 0);
    try byte_code_builder.emitAD(.load_integer, 1, 1);
    try byte_code_builder.emitABC(.add, 0, 0, 1, 0);
    try byte_code_builder.emitABC(.set_upvalue, 0, 0, 0, 0);
    try byte_code_builder.emitAD(.ret, 0, 0);
    try byte_code_builder.addUpvalueIndex(UpvalueIndex{ .local = 0 });

    const p2 = try byte_code_builder.finalize(0, 2);

    try vm.function_prototypes.append(vm.allocator, p2);

    try vm.run();
}
