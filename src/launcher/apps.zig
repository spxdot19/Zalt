const std = @import("std");

pub const AppEntry = struct {
    name: []const u8,
    exec: []const u8,
    is_terminal: bool = false,

    pub fn deinit(self: AppEntry, alloc: std.mem.Allocator) void {
        alloc.free(self.name);
        alloc.free(self.exec);
    }
};

/// Discover all launchable apps: XDG .desktop files + PATH executables.
/// Caller owns the returned slice; use `freeApps` to release it.
pub fn discoverApps(alloc: std.mem.Allocator) ![]AppEntry {
    var apps: std.ArrayList(AppEntry) = .empty;
    errdefer {
        for (apps.items) |app| app.deinit(alloc);
        apps.deinit(alloc);
    }

    var seen = std.StringHashMap(void).init(alloc);
    defer seen.deinit();

    try scanDesktopFiles(alloc, &apps, &seen);
    try scanPath(alloc, &apps, &seen);

    return apps.toOwnedSlice(alloc);
}

pub fn freeApps(alloc: std.mem.Allocator, apps: []AppEntry) void {
    for (apps) |app| app.deinit(alloc);
    alloc.free(apps);
}

fn scanDesktopFiles(
    alloc: std.mem.Allocator,
    apps: *std.ArrayList(AppEntry),
    seen: *std.StringHashMap(void),
) !void {
    var dirs_buf: [64][]const u8 = undefined;
    var dirs_len: usize = 0;

    const home = std.posix.getenv("HOME");
    var local_path: [std.fs.max_path_bytes]u8 = undefined;
    if (home) |h| {
        const p = std.fmt.bufPrint(&local_path, "{s}/.local/share", .{h}) catch "";
        if (p.len > 0) {
            dirs_buf[dirs_len] = p;
            dirs_len += 1;
        }
    }

    const xdg = std.posix.getenv("XDG_DATA_DIRS") orelse "/usr/local/share:/usr/share";
    var xdg_it = std.mem.splitScalar(u8, xdg, ':');
    while (xdg_it.next()) |d| {
        if (dirs_len >= dirs_buf.len) break;
        dirs_buf[dirs_len] = d;
        dirs_len += 1;
    }

    for (dirs_buf[0..dirs_len]) |base| {
        var path_buf: [std.fs.max_path_bytes]u8 = undefined;
        const apps_path = std.fmt.bufPrint(&path_buf, "{s}/applications", .{base}) catch continue;

        var apps_dir = std.fs.openDirAbsolute(apps_path, .{ .iterate = true }) catch continue;
        defer apps_dir.close();

        var it = apps_dir.iterate();
        while (it.next() catch null) |entry| {
            if (entry.kind != .file) continue;
            if (!std.mem.endsWith(u8, entry.name, ".desktop")) continue;

            var file_buf: [std.fs.max_path_bytes]u8 = undefined;
            const file_path = std.fmt.bufPrint(&file_buf, "{s}/{s}", .{ apps_path, entry.name }) catch continue;
            parseDesktopFile(alloc, file_path, apps, seen) catch continue;
        }
    }
}

fn parseDesktopFile(
    alloc: std.mem.Allocator,
    path: []const u8,
    apps: *std.ArrayList(AppEntry),
    seen: *std.StringHashMap(void),
) !void {
    const file = try std.fs.openFileAbsolute(path, .{});
    defer file.close();

    var buf: [16384]u8 = undefined;
    const len = try file.readAll(&buf);

    var in_entry = false;
    var name: ?[]const u8 = null;
    var exec: ?[]const u8 = null;
    var no_display = false;
    var is_terminal = false;
    var entry_type: ?[]const u8 = null;

    var lines = std.mem.splitScalar(u8, buf[0..len], '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;

        if (line[0] == '[') {
            in_entry = std.mem.eql(u8, line, "[Desktop Entry]");
            continue;
        }
        if (!in_entry or line[0] == '#') continue;

        if (kv(line, "Name")) |v| { if (name == null) name = v; }
        else if (kv(line, "Exec")) |v| exec = v
        else if (kv(line, "Type")) |v| entry_type = v
        else if (kv(line, "NoDisplay")) |v| no_display = std.mem.eql(u8, v, "true")
        else if (kv(line, "Terminal")) |v| is_terminal = std.mem.eql(u8, v, "true");
    }

    if (no_display) return;
    const n = name orelse return;
    const e = exec orelse return;
    if (entry_type) |t| if (!std.mem.eql(u8, t, "Application")) return;
    if (seen.contains(n)) return;

    const clean = try stripFieldCodes(alloc, e);
    errdefer alloc.free(clean);
    const owned_name = try alloc.dupe(u8, n);
    errdefer alloc.free(owned_name);

    try seen.put(owned_name, {});
    try apps.append(alloc, .{ .name = owned_name, .exec = clean, .is_terminal = is_terminal });
}

fn kv(line: []const u8, key: []const u8) ?[]const u8 {
    if (!std.mem.startsWith(u8, line, key)) return null;
    if (line.len <= key.len or line[key.len] != '=') return null;
    return line[key.len + 1 ..];
}

fn stripFieldCodes(alloc: std.mem.Allocator, exec: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < exec.len) {
        if (exec[i] == '%' and i + 1 < exec.len) {
            i += 2;
        } else {
            try out.append(alloc, exec[i]);
            i += 1;
        }
    }
    while (out.items.len > 0 and out.items[out.items.len - 1] == ' ')
        out.items.len -= 1;
    return out.toOwnedSlice(alloc);
}

fn scanPath(
    alloc: std.mem.Allocator,
    apps: *std.ArrayList(AppEntry),
    seen: *std.StringHashMap(void),
) !void {
    const path_env = std.posix.getenv("PATH") orelse return;
    var it = std.mem.splitScalar(u8, path_env, ':');
    while (it.next()) |dir| {
        if (dir.len == 0) continue;
        var d = std.fs.openDirAbsolute(dir, .{ .iterate = true }) catch continue;
        defer d.close();

        var dit = d.iterate();
        while (dit.next() catch null) |entry| {
            if (entry.kind != .file and entry.kind != .sym_link) continue;
            if (seen.contains(entry.name)) continue;

            const stat = d.statFile(entry.name) catch continue;
            if (stat.mode & 0o111 == 0) continue;

            const owned_name = try alloc.dupe(u8, entry.name);
            errdefer alloc.free(owned_name);

            var path_buf: [std.fs.max_path_bytes]u8 = undefined;
            const full = std.fmt.bufPrint(&path_buf, "{s}/{s}", .{ dir, entry.name }) catch {
                alloc.free(owned_name);
                continue;
            };
            const owned_exec = try alloc.dupe(u8, full);
            errdefer alloc.free(owned_exec);

            try seen.put(owned_name, {});
            try apps.append(alloc, .{ .name = owned_name, .exec = owned_exec });
        }
    }
}
