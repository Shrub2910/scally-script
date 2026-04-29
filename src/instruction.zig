pub const Opcode = enum(u8) {
    halt = 0,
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

pub const E = u56;

pub const Operand = packed union {
    abc: ABC,
    ad: AD,
    e: E,
};

pub const Instruction = packed struct {
    opcode: Opcode,
    operand: Operand,
};
