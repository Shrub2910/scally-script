const std = @import("std");
const Value = @import("value.zig").Value;
const Prototype = @import("prototype.zig").Prototype;

const ObjectType = enum {
    closure,
    upvalue,
};

const Upvalue = struct {
    object_header: ObjectHeader,
    p: *Value,
    value: Value,
};

const Closure = struct {
    allocator: std.mem.Allocator,
    object_header: ObjectHeader,
    function_prototype: *Prototype,
    upvalues: []Upvalue,

    pub fn deinit(self: Closure) void {
        self.allocator.free(self.upvalues);
    }
};

const ObjectHeader = struct {
    type: ObjectType,
    marked: bool,
};
