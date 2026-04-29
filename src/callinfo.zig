const Instruction = @import("instruction.zig").Instruction;
const Value = @import("value.zig").Value;
const Prototype = @import("prototype.zig").Prototype;

pub const CallInfo = struct {
    program_counter: [*]Instruction,
    top: [*]Value,
    bottom: [*]Value,
    function: *Prototype,
};
