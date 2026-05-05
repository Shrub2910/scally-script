const std = @import("std");
const Text = []const u8;

pub const TokenType = union(enum) {
    add,
    minus,
    multiply,
    divide,

    lbracket,
    rbracket,

    echo,

    number: f64,
};

pub const Token = struct {
    token_type: TokenType,
    row: usize,
    column: usize,
};

pub const Lexer = struct {
    allocator: std.mem.Allocator,
    input: Text,
    count: usize,
    row: usize,
    column: usize,
    tokens: std.ArrayList(Token),

    pub fn init(allocator: std.mem.Allocator, input: Text) Lexer {
        const lexer = Lexer{
            .allocator = allocator,
            .input = input,
            .count = 0,
            .row = 0,
            .column = 0,
            .tokens = .empty,
        };

        return lexer;
    }
};
