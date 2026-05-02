const std = @import("std");
const CallInfo = @import("callinfo.zig").CallInfo;
const Value = @import("value.zig").Value;
const Prototype = @import("prototype.zig").Prototype;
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
    upvalues: std.ArrayList(Upvalue),
    objects: std.SinglyLinkedList,
    bytes_allocated: u64,
    threshold: u64,

    pub fn callFunction(self: *VM, function: *Prototype) !void {
        try self.call_info_stack.append(self.allocator, CallInfo{
            .function = function,
            .program_counter = function.instructions.ptr,
            .bottom = self.getCurrentCallInfo().top,
            .top = self.getCurrentCallInfo().top + function.register_count + 1,
        });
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
        try vm.callFunction(&vm.function_prototypes.items[0]);

        return vm;
    }

    pub fn deinit(self: *VM) void {
        self.call_info_stack.deinit(self.allocator);

        for (self.function_prototypes.items) |*prototype| {
            prototype.deinit(self.allocator);
        }

        self.function_prototypes.deinit(self.allocator);
        self.stack.deinit(self.allocator);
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

    fn mark(self: *VM) !void {
        var work_list: std.ArrayList(*Value) = .empty;
        defer work_list.deinit(self.allocator);
        for (self.stack.items[0..self.getStackRange()]) |*value| {
            try work_list.append(self.allocator, value);
        }

        while (work_list.items.len > 0) {
            const value = work_list.pop();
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
                if (obj.type == .closure) {
                    const closure: Closure = @fieldParentPtr("object_header", obj);
                    closure.deinit();
                }
                self.allocator.destroy(obj);
                self.bytes_allocated -= @sizeOf(switch (obj.type) {
                    ObjectType.closure => Closure,
                    ObjectType.upvalue => Upvalue,
                });
            } else {
                obj.marked = false;
            }
            it = next;
        }
    }

    fn getStackRange(self: *VM) void {
        return @intFromPtr(self.getCurrentCallInfo().top) - @intFromPtr(self.call_info_stack.items[0].bottom);
    }

    fn markAndSweep(self: *VM) void {
        self.mark();
        self.sweep(self.objects);
    }

    fn createClosure(self: *VM, proto_index: u8) !*Closure {
        const closure: *Closure = self.allocator.create(self.allocator, Closure);
        self.objects.prepend(closure.object_header);

        self.bytes_allocated += @sizeOf(Closure);
        if (self.bytes_allocated > self.threshold) {
            self.markAndSweep();
        }

        closure.allocator = self.allocator;
        closure.function_prototype = self.function_prototypes[proto_index];
        closure.object_header = ObjectHeader{ .marked = false, .node = null, .type = Closure };

        const upvalues: std.ArrayList(*Upvalue) = .empty;

        for (closure.function_prototype.upvalues) |upvalue_index| {
            try upvalues.append(self.allcoator, &self.upvalues.items[upvalue_index]);
        }

        closure.upvalues = try upvalues.toOwnedSlice();

        return closure;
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
            }
        }
    }
};
