const std = @import("std");
const CallInfo = @import("callinfo.zig").CallInfo;
const Value = @import("value.zig").Value;
const Prototype = @import("prototype.zig").Prototype;
const Instruction = @import("instruction.zig");
pub const VM = struct {
    allocator: std.mem.Allocator,
    call_info_stack: std.ArrayList(CallInfo),
    function_prototypes: std.ArrayList(Prototype),
    stack: std.ArrayList(Value),

    pub fn callFunction(self: *VM, function: *Prototype) !void {
        try self.call_info_stack.append(self.allocator, CallInfo{
            .function = function,
            .program_counter = function.instructions.ptr,
            .bottom = self.getCurrentCallInfo().top,
            .top = self.getCurrentCallInfo().top + function.register_count + 1,
        });
    }

    pub fn getCurrentCallInfo(self: *VM) CallInfo {
        return self.call_info_stack.items[self.call_info_stack.items.len - 1];
    }

    pub fn getNextInstruction(self: *VM) Instruction.Instruction {
        var call_info = self.getCurrentCallInfo();
        const instruction: Instruction.Instruction = call_info.program_counter[0];
        call_info.program_counter += 1;
        return instruction;
    }

    pub fn init(allocator: std.mem.Allocator, main_function: Prototype) !VM {
        var vm = VM{
            .allocator = allocator,
            .call_info_stack = .empty,
            .stack = .empty,
            .function_prototypes = .empty,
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

    pub fn run(self: *VM) void {
        while (true) {
            const instruction = self.getNextInstruction();

            const opcode = instruction.opcode;
            switch (opcode) {
                Instruction.Opcode.halt => {
                    return;
                },
            }
        }
    }
};
