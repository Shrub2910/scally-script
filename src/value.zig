pub const Value = union(enum) {
    number: f64,
    character: u8,
    boolean: bool,
    nil,
};
