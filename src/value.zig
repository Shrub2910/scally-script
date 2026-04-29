pub const Value = union(enum) {
    number: f64,
    character: u16,
    boolean: bool,
    nil,
};
