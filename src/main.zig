const std = @import("std");
const term_mod = @import("tui/term.zig");
const apps_mod = @import("launcher/apps.zig");
const fuzzy = @import("launcher/fuzzy.zig");

const Term = term_mod.Term;
const Key = term_mod.Key;
const Style = term_mod.Style;
const Color = term_mod.Color;
const AppEntry = apps_mod.AppEntry;

// ─── Styles ──────────────────────────────────────────────────────────────────

const style_border: Style = .{ .fg = .bright_black };
const style_normal: Style = .{};
const style_selected: Style = .{ .fg = .bright_white, .bg = .blue, .bold = true };
const style_selected_marker: Style = .{ .fg = .bright_cyan, .bg = .blue, .bold = true };
const style_count: Style = .{ .fg = .cyan };
const style_key: Style = .{ .fg = .yellow, .bold = true };
const style_dim: Style = .{ .fg = .bright_black };

// ─── State ───────────────────────────────────────────────────────────────────

const State = struct {
    alloc: std.mem.Allocator,
    all_apps: []AppEntry,
    filtered: []usize,
    cursor: usize,
    query: std.ArrayList(u8),
    quit: bool,
    launch: ?usize,

    fn init(alloc: std.mem.Allocator, all_apps: []AppEntry) !State {
        const filtered = try alloc.alloc(usize, all_apps.len);
        for (filtered, 0..) |*f, i| f.* = i;
        return .{
            .alloc = alloc,
            .all_apps = all_apps,
            .filtered = filtered,
            .cursor = 0,
            .query = .empty,
            .quit = false,
            .launch = null,
        };
    }

    fn deinit(self: *State) void {
        self.alloc.free(self.filtered);
        self.query.deinit(self.alloc);
    }

    fn refilter(self: *State) !void {
        const q = self.query.items;
        const Pair = struct { idx: usize, sc: u32 };
        var pairs: std.ArrayList(Pair) = .empty;
        defer pairs.deinit(self.alloc);

        for (self.all_apps, 0..) |app, i| {
            if (fuzzy.score(q, app.name)) |sc| {
                try pairs.append(self.alloc, .{ .idx = i, .sc = sc });
            }
        }
        std.sort.pdq(Pair, pairs.items, {}, struct {
            fn lt(_: void, a: Pair, b: Pair) bool {
                return a.sc > b.sc;
            }
        }.lt);

        self.alloc.free(self.filtered);
        self.filtered = try self.alloc.alloc(usize, pairs.items.len);
        for (pairs.items, 0..) |p, i| self.filtered[i] = p.idx;
        if (self.filtered.len == 0) {
            self.cursor = 0;
        } else if (self.cursor >= self.filtered.len) {
            self.cursor = self.filtered.len - 1;
        }
    }

    fn moveCursor(self: *State, delta: i32) void {
        if (self.filtered.len == 0) return;
        const n: i32 = @intCast(self.filtered.len);
        const c: i32 = @intCast(self.cursor);
        self.cursor = @intCast(@mod(c + delta + n, n));
    }

    fn appendChar(self: *State, c: u8) !void {
        try self.query.append(self.alloc, c);
        try self.refilter();
    }

    fn deleteLast(self: *State) !void {
        if (self.query.items.len > 0) {
            self.query.items.len -= 1;
            try self.refilter();
        }
    }

    fn clearQuery(self: *State) !void {
        self.query.clearRetainingCapacity();
        try self.refilter();
    }

    fn deleteWordBefore(self: *State) !void {
        var i = self.query.items.len;
        while (i > 0 and self.query.items[i - 1] == ' ') i -= 1;
        while (i > 0 and self.query.items[i - 1] != ' ') i -= 1;
        self.query.items.len = i;
        try self.refilter();
    }
};

// ─── Rendering ───────────────────────────────────────────────────────────────

fn render(t: *Term, state: *const State) !void {
    const w = t.width;
    const h = t.height;
    if (h < 5 or w < 20) return;

    // Row 1: search bar (blue background)
    try t.fillRow(1, .blue);
    try t.drawText(1, 2, .{ .fg = .bright_white, .bold = true }, "zalt");
    const label = " > ";
    try t.drawText(1, 7, .{ .fg = .bright_cyan }, label);
    const query_col: u16 = 10;
    try t.drawText(1, query_col, .{ .fg = .bright_white, .bold = true }, state.query.items);
    // Cursor indicator
    const cursor_col = query_col + @as(u16, @intCast(state.query.items.len));
    if (cursor_col <= w) {
        try t.drawText(1, cursor_col, .{ .fg = .blue, .bg = .bright_white }, " ");
    }

    // Row 2: top separator
    try t.moveTo(2, 1);
    try t.applyStyle(style_border);
    var i: u16 = 0;
    while (i < w) : (i += 1) try t.write("─");
    try t.resetStyle();

    // Rows 3..(h-2): results list
    const list_rows = h -| 4;
    const list_start: u16 = 3;

    const scroll_top: usize = blk: {
        if (state.cursor < list_rows) break :blk 0;
        break :blk state.cursor - list_rows + 1;
    };

    var row: u16 = 0;
    while (row < list_rows) : (row += 1) {
        const idx = scroll_top + row;
        const screen_row = list_start + row;

        if (idx < state.filtered.len) {
            const app = &state.all_apps[state.filtered[idx]];
            const selected = (idx == state.cursor);

            if (selected) {
                try t.fillRow(screen_row, .blue);
                try t.drawText(screen_row, 2, style_selected_marker, "▶ ");
                try t.drawText(screen_row, 4, style_selected, app.name);
            } else {
                try t.moveTo(screen_row, 1);
                try t.clearLine();
                try t.drawText(screen_row, 4, style_normal, app.name);
            }
        } else {
            try t.moveTo(screen_row, 1);
            try t.clearLine();
        }
    }

    // Row h-1: bottom separator
    try t.moveTo(h - 1, 1);
    try t.applyStyle(style_border);
    i = 0;
    while (i < w) : (i += 1) try t.write("─");
    try t.resetStyle();

    // Row h: status bar
    try t.moveTo(h, 1);
    try t.clearLine();
    var count_buf: [32]u8 = undefined;
    const count_str = std.fmt.bufPrint(&count_buf, " {d} results", .{state.filtered.len}) catch "?";
    try t.applyStyle(style_count);
    try t.write(count_str);
    try t.applyStyle(style_dim);
    try t.write("  ");
    try t.applyStyle(style_key);
    try t.write("↑↓");
    try t.applyStyle(style_dim);
    try t.write(" nav  ");
    try t.applyStyle(style_key);
    try t.write("Enter");
    try t.applyStyle(style_dim);
    try t.write(" launch  ");
    try t.applyStyle(style_key);
    try t.write("Esc");
    try t.applyStyle(style_dim);
    try t.write(" quit");
    try t.resetStyle();

    try t.flush();
}

// ─── Entry point ─────────────────────────────────────────────────────────────

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();

    const all_apps = try apps_mod.discoverApps(alloc);
    defer apps_mod.freeApps(alloc, all_apps);

    var t = try Term.init(alloc);
    // Note: deinit handled manually below to control ordering with launch

    var state = try State.init(alloc, all_apps);
    defer state.deinit();

    // initial render with empty query showing all apps
    try render(&t, &state);

    var launched: ?usize = null;
    while (true) {
        const key = t.readKey() catch .unknown;
        switch (key) {
            .escape, .ctrl_c => break,
            .enter => {
                if (state.filtered.len > 0) launched = state.filtered[state.cursor];
                break;
            },
            .up, .ctrl_p => state.moveCursor(-1),
            .down, .ctrl_n => state.moveCursor(1),
            .page_up => state.moveCursor(-@as(i32, @intCast(t.height -| 4))),
            .page_down => state.moveCursor(@intCast(t.height -| 4)),
            .backspace => try state.deleteLast(),
            .ctrl_u => try state.clearQuery(),
            .ctrl_w => try state.deleteWordBefore(),
            .char => |c| try state.appendChar(c),
            else => {},
        }
        try render(&t, &state);
    }

    t.deinit();

    if (launched) |idx| {
        try launchApp(alloc, &all_apps[idx]);
    }
}

fn launchApp(alloc: std.mem.Allocator, app: *const AppEntry) !void {
    var argv: std.ArrayList([]const u8) = .empty;
    defer argv.deinit(alloc);

    if (app.is_terminal) {
        if (findTerminal()) |term_exe| {
            try argv.append(alloc, term_exe);
            try argv.append(alloc, "-e");
        }
    }

    var it = std.mem.tokenizeScalar(u8, app.exec, ' ');
    while (it.next()) |tok| try argv.append(alloc, tok);
    if (argv.items.len == 0) return;

    var env_map = try std.process.getEnvMap(alloc);
    defer env_map.deinit();

    return std.process.execve(alloc, argv.items, &env_map);
}

fn findTerminal() ?[]const u8 {
    const candidates = [_][]const u8{
        "/usr/bin/kitty",          "/usr/bin/alacritty",
        "/usr/bin/wezterm",        "/usr/bin/foot",
        "/usr/bin/xterm",          "/usr/bin/xfce4-terminal",
        "/usr/bin/gnome-terminal",
    };
    for (candidates) |c| {
        std.fs.accessAbsolute(c, .{}) catch continue;
        return c;
    }
    return null;
}
