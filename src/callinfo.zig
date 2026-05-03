const Instruction = @import("instruction.zig").Instruction;
const Value = @import("value.zig").Value;
const Closure = @import("object.zig").Closure;

pub const CallInfo = struct {
    program_counter: [*]Instruction,
    top: [*]Value,
    bottom: [*]Value,
    function: *Closure,
};
