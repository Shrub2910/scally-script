const std = @import("std");
const Value = @import("value.zig").Value;
const Instruction = @import("instruction.zig");
const Prototype = @import("prototype.zig").Prototype;
const UpvalueIndex = @import("prototype.zig").UpvalueIndex;
const Upvalue = @import("object.zig").Upvalue;

pub const ByteCodeBuilder = struct {
    allocator: std.mem.Allocator,
    constants: std.ArrayList(Value),
    instructions: std.ArrayList(Instruction.Instruction),
    upvalues: std.ArrayList(UpvalueIndex),

    pub fn init(allocator: std.mem.Allocator) ByteCodeBuilder {
        const byte_code_builder = ByteCodeBuilder{
            .allocator = allocator,
            .constants = .empty,
            .instructions = .empty,
            .upvalues = .empty,
        };

        return byte_code_builder;
    }

    pub fn finalize(self: *ByteCodeBuilder, arity: u8, register_count: u8) !Prototype {
        const prototype = Prototype{
            .allocator = self.allocator,
            .arity = arity,
            .constants = try self.constants.toOwnedSlice(self.allocator),
            .instructions = try self.instructions.toOwnedSlice(self.allocator),
            .upvalues = try self.upvalues.toOwnedSlice(self.allocator),
            .register_count = register_count,
        };

        self.constants = .empty;
        self.instructions = .empty;
        self.upvalues = .empty;

        return prototype;
    }

    pub fn emitABC(self: *ByteCodeBuilder, opcode: Instruction.Opcode, a: u8, b: u8, c: u8, aux: u32) !void {
        const instruction = Instruction.Instruction{ .opcode = opcode, .operand = Instruction.Operand{ .abc = Instruction.ABC{
            .a = a,
            .b = b,
            .c = c,
            .aux = aux,
        } } };

        try self.instructions.append(self.allocator, instruction);
    }

    pub fn emitAD(self: *ByteCodeBuilder, opcode: Instruction.Opcode, a: u8, d: i48) !void {
        const instruction = Instruction.Instruction{ .opcode = opcode, .operand = Instruction.Operand{ .ad = Instruction.AD{
            .a = a,
            .d = d,
        } } };

        try self.instructions.append(self.allocator, instruction);
    }

    pub fn emitE(self: *ByteCodeBuilder, opcode: Instruction.Opcode, e: i56) !void {
        const instruction = Instruction.Instruction{ .opcode = opcode, .operand = Instruction.Operand{ .e = e } };

        try self.instructions.append(self.allocator, instruction);
    }

    pub fn addConstant(self: *ByteCodeBuilder, constant: Value) !void {
        try self.constants.append(self.allocator, constant);
    }

    pub fn addUpvalueIndex(self: *ByteCodeBuilder, upvalue_index: UpvalueIndex) !void {
        try self.upvalues.append(self.allocator, upvalue_index);
    }
};
