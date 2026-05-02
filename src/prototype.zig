const Instruction = @import("instruction.zig").Instruction;
const Value = @import("value.zig").Value;
const std = @import("std");

pub const Prototype = struct {
    instructions: []Instruction,
    constants: []Value,
    upvalues: []u8,
    arity: u8,
    register_count: u8,

    pub fn deinit(self: *Prototype, allocator: std.mem.Allocator) void {
        allocator.free(self.instructions);
        allocator.free(self.constants);
    }
};
