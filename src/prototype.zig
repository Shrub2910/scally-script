const Instruction = @import("instruction.zig").Instruction;
const Value = @import("value.zig").Value;
const std = @import("std");

pub const UpvalueIndex = union(enum) {
    local: u8,
    upvalue: u8,
};

pub const Prototype = struct {
    allocator: std.mem.Allocator,
    instructions: []Instruction,
    constants: []Value,
    upvalues: []UpvalueIndex,
    arity: u8,
    register_count: u8,

    pub fn deinit(self: *Prototype) void {
        self.allocator.free(self.instructions);
        self.allocator.free(self.constants);
        self.allocator.free(self.upvalues);
    }
};
