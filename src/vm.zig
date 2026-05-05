const std = @import("std");
const CallInfo = @import("callinfo.zig").CallInfo;
const Value = @import("value.zig").Value;
const Prototype = @import("prototype.zig").Prototype;
const UpvalueIndex = @import("prototype.zig").UpvalueIndex;
const Instruction = @import("instruction.zig");
const Upvalue = @import("object.zig").Upvalue;
const ObjectHeader = @import("object.zig").ObjectHeader;
const ObjectType = @import("object.zig").ObjectType;
const Closure = @import("object.zig").Closure;

const GC_THRESHOLD: comptime_int = 1024;

const RuntimeError = error{
    type_error,
};

pub const VM = struct {
    allocator: std.mem.Allocator,
    call_info_stack: std.ArrayList(CallInfo),
    function_prototypes: std.ArrayList(Prototype),
    stack: std.ArrayList(Value),
    upvalues: std.ArrayList(*Upvalue),
    objects: std.SinglyLinkedList,
    bytes_allocated: u64,
    threshold: u64,

    pub fn init(allocator: std.mem.Allocator, main_function: Prototype) !VM {
        var vm = VM{
            .allocator = allocator,
            .call_info_stack = .empty,
            .stack = .empty,
            .upvalues = .empty,
            .function_prototypes = .empty,
            .objects = .{},
            .bytes_allocated = 0,
            .threshold = GC_THRESHOLD,
        };

        try vm.stack.appendNTimes(allocator, Value.nil, 1024);

        try vm.call_info_stack.append(allocator, CallInfo{
            .bottom = vm.stack.items.ptr,
            .top = vm.stack.items.ptr,
            .function = undefined,
            .program_counter = undefined,
        });

        try vm.function_prototypes.append(allocator, main_function);
        try vm.callFunction(vm.stack.items.ptr, try vm.createClosure(0));

        return vm;
    }

    pub fn deinit(self: *VM) !void {
        self.call_info_stack.deinit(self.allocator);

        for (self.function_prototypes.items) |*prototype| {
            prototype.deinit(self.allocator);
        }

        self.function_prototypes.deinit(self.allocator);
        self.stack.deinit(self.allocator);
        self.upvalues.deinit(self.allocator);

        try self.sweep();
    }

    pub fn getCurrentCallInfo(self: *VM) *CallInfo {
        return &self.call_info_stack.items[self.call_info_stack.items.len - 1];
    }

    pub fn getNextInstruction(self: *VM) Instruction.Instruction {
        var call_info: *CallInfo = self.getCurrentCallInfo();
        const instruction: Instruction.Instruction = call_info.program_counter[0];
        call_info.program_counter += 1;
        return instruction;
    }

    fn getRegister(self: *VM, index: u8) *Value {
        const call_info = self.getCurrentCallInfo();
        const value = &call_info.bottom[index];

        return value;
    }

    fn setRegister(self: *VM, index: u8, value: Value) void {
        const call_info = self.getCurrentCallInfo();
        call_info.bottom[index] = value;
    }

    fn getStackRange(self: *VM) usize {
        return @intFromPtr(self.getCurrentCallInfo().top) - @intFromPtr(self.call_info_stack.items[0].bottom);
    }

    fn mark(self: *VM) !void {
        var work_list: std.ArrayList(*Value) = .empty;
        defer work_list.deinit(self.allocator);
        for (self.stack.items[0..self.getStackRange()]) |*value| {
            try work_list.append(self.allocator, value);
        }

        while (work_list.items.len > 0) {
            const value = work_list.pop() orelse break;
            switch (value.*) {
                .function => {
                    value.function.object_header.marked = true;
                    for (value.function.upvalues) |upvalue| {
                        if (!upvalue.object_header.marked) {
                            upvalue.object_header.marked = true;
                            try work_list.append(self.allocator, upvalue.v);
                        }
                    }
                },
                else => {},
            }
        }
    }

    fn sweep(self: *VM) !void {
        var it = self.objects.first;
        while (it) |node| {
            const next = node.next;
            const obj: *ObjectHeader = @fieldParentPtr("node", node);
            if (!obj.marked) {
                self.objects.remove(node);
                switch (obj.type) {
                    .closure => {
                        const closure: *Closure = @fieldParentPtr("object_header", obj);
                        closure.deinit();
                        self.allocator.destroy(closure);
                        self.bytes_allocated -= @sizeOf(Closure);
                    },
                    .upvalue => {
                        const upvalue: *Upvalue = @fieldParentPtr("object_header", obj);
                        self.allocator.destroy(upvalue);
                        self.bytes_allocated -= @sizeOf(Upvalue);
                    },
                }
            } else {
                obj.marked = false;
            }
            it = next;
        }
    }

    fn markAndSweep(self: *VM) !void {
        if (self.bytes_allocated <= self.threshold) return;
        try self.mark();
        try self.sweep();
    }

    fn createUpvalue(self: *VM, stack_index: u8) !*Upvalue {
        const upvalue: *Upvalue = try self.allocator.create(Upvalue);
        upvalue.object_header = ObjectHeader{
            .marked = false,
            .node = std.SinglyLinkedList.Node{ .next = null },
            .type = ObjectType.upvalue,
        };
        upvalue.v = self.getRegister(stack_index);
        upvalue.value = undefined;

        self.objects.prepend(&upvalue.object_header.node);
        self.bytes_allocated += @sizeOf(Closure);
        try self.markAndSweep();

        return upvalue;
    }

    fn getUpvalue(self: *VM, upvalue_index: UpvalueIndex) !*Upvalue {
        if (upvalue_index == .upvalue) return self.getCurrentCallInfo().function.upvalues[upvalue_index.upvalue];

        const value: *Value = self.getRegister(upvalue_index.local);

        var index = self.upvalues.items.len;
        while (index > 0) {
            index -= 1;

            const upvalue = self.upvalues.items[index];
            if (@intFromPtr(upvalue.v) < @intFromPtr(self.getCurrentCallInfo().bottom)) break;
            if (upvalue.v == value) return upvalue;
        }

        return try self.createUpvalue(upvalue_index.local);
    }

    fn createClosure(self: *VM, proto_index: u8) !*Closure {
        const closure: *Closure = try self.allocator.create(Closure);

        closure.allocator = self.allocator;
        closure.function_prototype = &self.function_prototypes.items[proto_index];
        closure.object_header = ObjectHeader{ .marked = false, .node = std.SinglyLinkedList.Node{ .next = null }, .type = ObjectType.closure };

        var upvalues: std.ArrayList(*Upvalue) = .empty;

        for (closure.function_prototype.upvalues) |upvalue_index| {
            const upvalue: *Upvalue = try self.getUpvalue(upvalue_index);
            try upvalues.append(self.allocator, upvalue);
            try self.upvalues.append(self.allocator, upvalue);
        }

        closure.upvalues = try upvalues.toOwnedSlice(self.allocator);

        self.objects.prepend(&closure.object_header.node);
        self.bytes_allocated += @sizeOf(Closure);
        try self.markAndSweep();

        return closure;
    }

    pub fn callFunction(self: *VM, bottom: [*]Value, function: *Closure) !void {
        try self.call_info_stack.append(self.allocator, CallInfo{
            .function = function,
            .program_counter = function.function_prototype.instructions.ptr,
            .bottom = bottom,
            .top = bottom + function.function_prototype.register_count + 1,
        });
    }

    pub fn returnFromFunction(self: *VM, return_index: u8) void {
        const call_info: *CallInfo = self.getCurrentCallInfo();

        var index = self.upvalues.items.len;
        while (index > 0) {
            index -= 1;

            const upvalue = self.upvalues.items[index];
            if (@intFromPtr(upvalue.v) < @intFromPtr(call_info.bottom)) break;

            // Since only the value pointer is ever accessed
            // The value pointer must now point to the value inside the upvalue
            upvalue.value = upvalue.v.*;
            upvalue.v = &upvalue.value;

            _ = self.upvalues.pop();
        }

        const return_value_address: [*]Value = call_info.bottom - 1; // Offset might change if I decide to add var args
        return_value_address[0] = self.getRegister(return_index).*;

        _ = self.call_info_stack.pop();
    }

    pub fn closeUpvalues(self: *VM, amount: u8) !void {
        var i = amount;
        while (true) : (i -= 1) {
            const upvalue: *Upvalue = self.upvalues.pop() orelse return;

            upvalue.value = upvalue.v.*;
            upvalue.v = &upvalue.value;

            if (i == 0) break;
        }
    }

    pub fn run(self: *VM) !void {
        while (true) {
            const instruction = self.getNextInstruction();

            const opcode = instruction.opcode;
            switch (opcode) {
                Instruction.Opcode.halt => {
                    return;
                },
                Instruction.Opcode.echo => {
                    const value: *Value = self.getRegister(instruction.operand.ad.a);
                    switch (value.*) {
                        .number => {
                            std.debug.print("Number: {}\n", .{value.number});
                        },
                        .character => {
                            std.debug.print("Character: {c}\n", .{value.character});
                        },
                        .boolean => {
                            std.debug.print("Boolean: {}\n", .{value.boolean});
                        },
                        .nil => {
                            std.debug.print("Nil\n", .{});
                        },
                        else => {
                            std.debug.print("Cannot print\n", .{});
                        },
                    }
                },
                Instruction.Opcode.move => {
                    const destination: *Value = self.getRegister(instruction.operand.abc.a);
                    const source: *Value = self.getRegister(instruction.operand.abc.b);

                    destination.* = source.*;
                },
                Instruction.Opcode.load_integer => {
                    const register = instruction.operand.ad.a;
                    const value: i48 = instruction.operand.ad.d;

                    self.setRegister(register, Value{ .number = @as(f64, (@floatFromInt(value))) });
                },
                Instruction.Opcode.add,
                Instruction.Opcode.subtract,
                Instruction.Opcode.multiply,
                Instruction.Opcode.divide,
                Instruction.Opcode.less,
                Instruction.Opcode.less_equals,
                Instruction.Opcode.equals,
                Instruction.Opcode.not_equals,
                => {
                    const a: *Value = self.getRegister(instruction.operand.abc.a);
                    const b: *Value = self.getRegister(instruction.operand.abc.b);
                    const c: *Value = self.getRegister(instruction.operand.abc.c);

                    if (b.* != .number or c.* != .number) {
                        return RuntimeError.type_error;
                    }

                    a.* = switch (opcode) {
                        Instruction.Opcode.add => Value{ .number = b.number + c.number },
                        Instruction.Opcode.subtract => Value{ .number = b.number - c.number },
                        Instruction.Opcode.multiply => Value{ .number = b.number * c.number },
                        Instruction.Opcode.divide => Value{ .number = b.number / c.number },
                        Instruction.Opcode.less => Value{ .boolean = b.number < c.number },
                        Instruction.Opcode.less_equals => Value{ .boolean = b.number <= c.number },
                        Instruction.Opcode.equals => Value{ .boolean = std.meta.eql(b, c) },
                        Instruction.Opcode.not_equals => Value{ .boolean = !std.meta.eql(b, c) },
                        else => unreachable,
                    };
                },
                Instruction.Opcode.not => {
                    const a: *Value = self.getRegister(instruction.operand.ad.a);

                    if (a.* != .boolean) {
                        return RuntimeError.type_error;
                    }

                    a.boolean = !a.boolean;
                },
                Instruction.Opcode.jump => {
                    self.getCurrentCallInfo().program_counter += @as(usize, @bitCast(@as(isize, instruction.operand.e)));
                },
                Instruction.Opcode.jump_equals, Instruction.Opcode.jump_not_equals => {
                    const a: *Value = self.getRegister(instruction.operand.ad.a);

                    if (a.* != .boolean) {
                        return RuntimeError.type_error;
                    }

                    if (a.boolean and opcode == .jump_equals or !a.boolean and opcode == .jump_not_equals) {
                        self.getCurrentCallInfo().program_counter += @as(usize, @bitCast(@as(isize, instruction.operand.ad.d)));
                    }
                },
                Instruction.Opcode.create_closure => {
                    const destination: *Value = self.getRegister(instruction.operand.abc.a);
                    destination.* = Value{ .function = try self.createClosure(instruction.operand.abc.b) };
                },
                Instruction.Opcode.call => {
                    // Convert to many item pointer to perform arithmetic
                    const a: [*]Value = self.getRegister(instruction.operand.ad.a)[0..1];

                    if (a[0] != .function) return RuntimeError.type_error;

                    try self.callFunction(a + 1, a[0].function);
                },
                Instruction.Opcode.ret => {
                    self.returnFromFunction(instruction.operand.ad.a);
                },
                Instruction.Opcode.close_upvalues => {
                    try self.closeUpvalues(instruction.operand.ad.a);
                },
                Instruction.Opcode.get_upvalue => {
                    const destination: *Value = self.getRegister(instruction.operand.abc.a);
                    const source: *Upvalue = self.getCurrentCallInfo().function.upvalues[instruction.operand.abc.b];

                    destination.* = source.v.*;
                },
                Instruction.Opcode.set_upvalue => {
                    const destination: *Upvalue = self.getCurrentCallInfo().function.upvalues[instruction.operand.abc.a];
                    const source: *Value = self.getRegister(instruction.operand.abc.b);

                    destination.v.* = source.*;
                },
            }
        }
    }
};
