const std = @import("std");
const posix = std.posix;
const linux = std.os.linux;

pub const Color = enum(u8) {
    black = 0,
    red = 1,
    green = 2,
    yellow = 3,
    blue = 4,
    magenta = 5,
    cyan = 6,
    white = 7,
    bright_black = 8,
    bright_red = 9,
    bright_green = 10,
    bright_yellow = 11,
    bright_blue = 12,
    bright_magenta = 13,
    bright_cyan = 14,
    bright_white = 15,
};

pub const Style = struct {
    fg: ?Color = null,
    bg: ?Color = null,
    bold: bool = false,
    dim: bool = false,
};

pub const Key = union(enum) {
    char: u8,
    up,
    down,
    left,
    right,
    enter,
    backspace,
    delete,
    escape,
    ctrl_c,
    ctrl_u,
    ctrl_w,
    ctrl_n,
    ctrl_p,
    page_up,
    page_down,
    home,
    end,
    unknown,
};

pub const Term = struct {
    tty: std.fs.File,
    orig_termios: posix.termios,
    alloc: std.mem.Allocator,
    buf: std.ArrayList(u8),
    width: u16,
    height: u16,

    pub fn init(alloc: std.mem.Allocator) !Term {
        const tty = try std.fs.openFileAbsolute("/dev/tty", .{ .mode = .read_write });
        errdefer tty.close();

        const orig = try posix.tcgetattr(tty.handle);

        var raw = orig;
        raw.iflag.BRKINT = false;
        raw.iflag.ICRNL = false;
        raw.iflag.INPCK = false;
        raw.iflag.ISTRIP = false;
        raw.iflag.IXON = false;
        raw.oflag.OPOST = false;
        raw.lflag.ECHO = false;
        raw.lflag.ICANON = false;
        raw.lflag.IEXTEN = false;
        raw.lflag.ISIG = false;
        raw.cc[@intFromEnum(posix.V.MIN)] = 1;
        raw.cc[@intFromEnum(posix.V.TIME)] = 0;
        try posix.tcsetattr(tty.handle, .FLUSH, raw);

        var wsz = std.mem.zeroes(posix.winsize);
        const fd_uint: usize = @bitCast(@as(isize, @intCast(tty.handle)));
        _ = linux.syscall3(.ioctl, fd_uint, linux.T.IOCGWINSZ, @intFromPtr(&wsz));

        var self = Term{
            .tty = tty,
            .orig_termios = orig,
            .alloc = alloc,
            .buf = .empty,
            .width = if (wsz.col > 0) wsz.col else 80,
            .height = if (wsz.row > 0) wsz.row else 24,
        };

        try self.buf.appendSlice(alloc, "\x1b[?1049h\x1b[?25l");
        try self.flush();
        return self;
    }

    pub fn deinit(self: *Term) void {
        self.buf.appendSlice(self.alloc, "\x1b[0m\x1b[?25h\x1b[?1049l") catch {};
        self.flush() catch {};
        posix.tcsetattr(self.tty.handle, .FLUSH, self.orig_termios) catch {};
        self.tty.close();
        self.buf.deinit(self.alloc);
    }

    pub fn flush(self: *Term) !void {
        try self.tty.writeAll(self.buf.items);
        self.buf.clearRetainingCapacity();
    }

    pub fn moveTo(self: *Term, row: u16, col: u16) !void {
        try self.buf.writer(self.alloc).print("\x1b[{d};{d}H", .{ row, col });
    }

    pub fn clearLine(self: *Term) !void {
        try self.buf.appendSlice(self.alloc, "\x1b[2K");
    }

    pub fn resetStyle(self: *Term) !void {
        try self.buf.appendSlice(self.alloc, "\x1b[0m");
    }

    pub fn applyStyle(self: *Term, style: Style) !void {
        try self.buf.appendSlice(self.alloc, "\x1b[0m");
        if (style.bold) try self.buf.appendSlice(self.alloc, "\x1b[1m");
        if (style.dim) try self.buf.appendSlice(self.alloc, "\x1b[2m");
        if (style.fg) |fg| try self.buf.writer(self.alloc).print("\x1b[38;5;{d}m", .{@intFromEnum(fg)});
        if (style.bg) |bg| try self.buf.writer(self.alloc).print("\x1b[48;5;{d}m", .{@intFromEnum(bg)});
    }

    pub fn write(self: *Term, text: []const u8) !void {
        try self.buf.appendSlice(self.alloc, text);
    }

    pub fn writeFmt(self: *Term, comptime fmt: []const u8, args: anytype) !void {
        try self.buf.writer(self.alloc).print(fmt, args);
    }

    pub fn fillRow(self: *Term, row: u16, bg: ?Color) !void {
        try self.moveTo(row, 1);
        if (bg) |b| {
            try self.buf.writer(self.alloc).print("\x1b[48;5;{d}m", .{@intFromEnum(b)});
        } else {
            try self.buf.appendSlice(self.alloc, "\x1b[0m");
        }
        var i: u16 = 0;
        while (i < self.width) : (i += 1) try self.buf.append(self.alloc, ' ');
        try self.buf.appendSlice(self.alloc, "\x1b[0m");
    }

    pub fn drawText(self: *Term, row: u16, col: u16, style: Style, text: []const u8) !void {
        try self.moveTo(row, col);
        try self.applyStyle(style);
        const avail = self.width -| (col - 1);
        var written: u16 = 0;
        for (text) |byte| {
            if (written >= avail) break;
            try self.buf.append(self.alloc, byte);
            if (byte >= 0x20) written += 1;
        }
        try self.buf.appendSlice(self.alloc, "\x1b[0m");
    }

    pub fn readKey(self: *Term) !Key {
        var buf: [8]u8 = undefined;
        const n = try posix.read(self.tty.handle, &buf);
        if (n == 0) return .unknown;

        const b0 = buf[0];

        if (b0 == 0x03) return .ctrl_c;
        if (b0 == 0x0D or b0 == 0x0A) return .enter;
        if (b0 == 0x7F or b0 == 0x08) return .backspace;
        if (b0 == 0x15) return .ctrl_u;
        if (b0 == 0x17) return .ctrl_w;
        if (b0 == 0x0E) return .ctrl_n;
        if (b0 == 0x10) return .ctrl_p;

        if (b0 == 0x1B) {
            if (n == 1) return .escape;
            if (n >= 3 and buf[1] == '[') {
                switch (buf[2]) {
                    'A' => return .up,
                    'B' => return .down,
                    'C' => return .right,
                    'D' => return .left,
                    'H' => return .home,
                    'F' => return .end,
                    '3' => if (n >= 4 and buf[3] == '~') return .delete,
                    '5' => if (n >= 4 and buf[3] == '~') return .page_up,
                    '6' => if (n >= 4 and buf[3] == '~') return .page_down,
                    else => {},
                }
            }
            return .unknown;
        }

        if (b0 >= 0x20 and b0 < 0x7F) return .{ .char = b0 };
        return .unknown;
    }
};
