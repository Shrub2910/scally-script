const std = @import("std");
const Value = @import("value.zig").Value;
const Prototype = @import("prototype.zig").Prototype;

pub const ObjectType = enum {
    closure,
    upvalue,
};

pub const Upvalue = struct {
    object_header: ObjectHeader,
    v: *Value,
    value: Value,
};

pub const Closure = struct {
    object_header: ObjectHeader,
    allocator: std.mem.Allocator,
    function_prototype: *Prototype,
    upvalues: []*Upvalue,

    pub fn deinit(self: Closure) void {
        self.allocator.free(self.upvalues);
    }
};

pub const ObjectHeader = struct {
    type: ObjectType,
    node: std.SinglyLinkedList.Node,
    marked: bool,
};
