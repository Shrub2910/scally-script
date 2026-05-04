const Closure = @import("object.zig").Closure;
pub const Value = union(enum) {
    number: f64,
    character: u8,
    boolean: bool,
    function: *Closure,
    nil,
};
