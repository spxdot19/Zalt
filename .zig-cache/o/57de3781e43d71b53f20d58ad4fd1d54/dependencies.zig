pub const packages = struct {
    pub const @"vendor/vaxis" = struct {
        pub const build_root = "/home/spxdot19/personal/projects/zig-application-launcher-tui/vendor/vaxis";
        pub const build_zig = @import("vendor/vaxis");
        pub const deps: []const struct { []const u8, []const u8 } = &.{
            .{ "zg", "vendor/zg" },
        };
    };
    pub const @"vendor/zg" = struct {
        pub const build_root = "/home/spxdot19/personal/projects/zig-application-launcher-tui/vendor/zg";
        pub const build_zig = @import("vendor/zg");
        pub const deps: []const struct { []const u8, []const u8 } = &.{
        };
    };
};

pub const root_deps: []const struct { []const u8, []const u8 } = &.{
    .{ "vaxis", "vendor/vaxis" },
};
