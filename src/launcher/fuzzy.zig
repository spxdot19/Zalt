const std = @import("std");

/// Returns a score if `query` fuzzy-matches `target`, or null if no match.
/// Higher score = better match.
pub fn score(query: []const u8, target: []const u8) ?u32 {
    if (query.len == 0) return 1000;

    var lower_q: [256]u8 = undefined;
    var lower_t: [256]u8 = undefined;
    const q = toLower(query, &lower_q);
    const t = toLower(target, &lower_t);

    // Exact prefix match: highest priority
    if (std.mem.startsWith(u8, t, q)) return 3000;

    // Substring match: medium priority
    if (std.mem.indexOf(u8, t, q) != null) return 2000;

    // Fuzzy: all query chars appear in order in target
    var ti: usize = 0;
    var qi: usize = 0;
    while (qi < q.len and ti < t.len) {
        if (q[qi] == t[ti]) qi += 1;
        ti += 1;
    }
    if (qi < q.len) return null;

    // Score by how compact the match is (fewer gaps = higher score)
    const match_density: u32 = @intCast(1000 * q.len / ti);
    return match_density;
}

fn toLower(src: []const u8, buf: []u8) []const u8 {
    const n = @min(src.len, buf.len);
    for (src[0..n], 0..) |c, i| buf[i] = std.ascii.toLower(c);
    return buf[0..n];
}
