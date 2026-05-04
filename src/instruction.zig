pub const Opcode = enum(u8) {
    halt = 0,
    echo,
    move,
    load_integer,
    add,
    subtract,
    multiply,
    divide,
    equals,
    not_equals,
    less,
    less_equals,
    not,
    jump,
    jump_equals,
    jump_not_equals,
    create_closure,
    call,
    ret,
    get_upvalue,
    set_upvalue,
    close_upvalues,
};

pub const ABC = packed struct {
    a: u8,
    b: u8,
    c: u8,
    aux: u32,
};

pub const AD = packed struct {
    a: u8,
    d: i48,
};

pub const E = i56;

pub const Operand = packed union {
    abc: ABC,
    ad: AD,
    e: E,
};

pub const Instruction = packed struct {
    opcode: Opcode,
    operand: Operand,
};
