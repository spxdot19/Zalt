pub const packages = struct {
    pub const @"12200d1ce5f9733a9437415d85665ad5fbc85a4d27689fd337fecad8014acffe3aa5" = struct {
        pub const build_root = "/home/spxdot19/.cache/zig/p/zg-0.1.0-AAAAANht7QINHOX5czqUN0FdhWZa1fvIWk0naJ_TN_7K";
        pub const build_zig = @import("12200d1ce5f9733a9437415d85665ad5fbc85a4d27689fd337fecad8014acffe3aa5");
        pub const deps: []const struct { []const u8, []const u8 } = &.{
        };
    };
    pub const @"12207b7a5b538ffb7fb18f954ae17d2f8490b6e3778a9e30564ad82c58ee8da52361" = struct {
        pub const available = false;
    };
    pub const @"1220a55aedabdd10578d0c514719ea39ae1bc6d7ed990f508dc100db7f0ccf391437" = struct {
        pub const available = false;
    };
    pub const @"1220dd654ef941fc76fd96f9ec6adadf83f69b9887a0d3f4ee5ac0a1a3e11be35cf5" = struct {
        pub const available = false;
    };
    pub const @"vaxis-0.1.0-AAAAALtzBQBZucRbJtWiVhJLVFsSrzdIQHUakwuvul9J" = struct {
        pub const build_root = "/home/spxdot19/.cache/zig/p/vaxis-0.1.0-AAAAALtzBQBZucRbJtWiVhJLVFsSrzdIQHUakwuvul9J";
        pub const build_zig = @import("vaxis-0.1.0-AAAAALtzBQBZucRbJtWiVhJLVFsSrzdIQHUakwuvul9J");
        pub const deps: []const struct { []const u8, []const u8 } = &.{
            .{ "zigimg", "1220dd654ef941fc76fd96f9ec6adadf83f69b9887a0d3f4ee5ac0a1a3e11be35cf5" },
            .{ "zg", "12200d1ce5f9733a9437415d85665ad5fbc85a4d27689fd337fecad8014acffe3aa5" },
            .{ "libxev", "12207b7a5b538ffb7fb18f954ae17d2f8490b6e3778a9e30564ad82c58ee8da52361" },
            .{ "aio", "1220a55aedabdd10578d0c514719ea39ae1bc6d7ed990f508dc100db7f0ccf391437" },
        };
    };
};

pub const root_deps: []const struct { []const u8, []const u8 } = &.{
    .{ "vaxis", "vaxis-0.1.0-AAAAALtzBQBZucRbJtWiVhJLVFsSrzdIQHUakwuvul9J" },
};
