const std = @import("std");
const ui = @import("root.zig");
const t = std.testing;
const a = t.allocator;

test "the seven public variants and explicit null keep the class order" {
    const expected = [_][]const u8{ "default", "secondary", "outline", "success", "warning", "destructive", "muted" };
    inline for (std.enums.values(ui.Variant), expected) |variant, name| {
        const names = try ui.classes(a, variant, "tag  tail");
        defer a.free(names);
        try t.expectEqualStrings("sui-badge sui-badge-" ++ name ++ " tag  tail", names);
    }
    const plain = try ui.classes(a, null, "");
    defer a.free(plain);
    try t.expectEqualStrings("sui-badge", plain);
}

test "text and attribute values use React's five substitutions once" {
    const result = try ui.badge(a, .{
        .text = "✓ &lt; '<\">",
        .options = .{ .class_name = "x&y", .attributes = &.{
            .{ .name = "title", .value = "a'\"<b>" },
            .{ .name = "lang", .value = "ja" },
        } },
    });
    defer a.free(result);
    try t.expectEqualStrings(
        \\<span data-slot="badge" class="sui-badge sui-badge-default x&amp;y" title="a&#x27;&quot;&lt;b&gt;" lang="ja">✓ &amp;lt; &#x27;&lt;&quot;&gt;</span>
    , result);
}

test "missing status and empty status are distinct" {
    const missing = try ui.statusPill(a, .{});
    defer a.free(missing);
    try t.expectEqualStrings(
        \\<span data-slot="badge" class="sui-badge sui-badge-muted"><span aria-hidden="true" class="sui-status-dot"></span>Unknown</span>
    , missing);
    const blank = try ui.statusPill(a, .{ .status = "", .label = "", .with_dot = false });
    defer a.free(blank);
    try t.expectEqualStrings(
        \\<span data-slot="badge" class="sui-badge sui-badge-muted" data-status=""></span>
    , blank);
}

test "label and tone use normalized text while data-status keeps its source" {
    const result = try ui.statusPill(a, .{ .status = " WaItiNg_Approval ", .with_dot = false });
    defer a.free(result);
    try t.expectEqualStrings(
        \\<span data-slot="badge" class="sui-badge sui-badge-warning" data-status=" WaItiNg_Approval ">Waiting for approval</span>
    , result);
}

test "an override keeps the inherited position and null removes the attribute" {
    const result = try ui.statusPill(a, .{
        .status = "running",
        .label = "Now",
        .with_dot = false,
        .options = .{ .attributes = &.{
            .{ .name = "role", .value = "status" },
            .{ .name = "data-status", .value = null },
            .{ .name = "data-slot", .value = "workflow-node-status" },
            .{ .name = "aria-label", .value = "Running" },
        } },
    });
    defer a.free(result);
    try t.expectEqualStrings(
        \\<span data-slot="workflow-node-status" class="sui-badge sui-badge-default" role="status" aria-label="Running">Now</span>
    , result);
}

test "all five status tones choose the right badge" {
    for ([_][]const u8{ "ok", "waiting", "failed", "pending", "running" }, [_][]const u8{ "success", "warning", "destructive", "muted", "default" }) |status, suffix| {
        const result = try ui.statusPill(a, .{ .status = status, .with_dot = false });
        defer a.free(result);
        const expected = try std.fmt.allocPrint(a, "sui-badge-{s}\"", .{suffix});
        defer a.free(expected);
        try t.expect(std.mem.find(u8, result, expected) != null);
    }
}

test "attributes accept a bounded, distinct set of supported names" {
    for ([_][]const u8{ "", "data-", "data-a ", "class", "style", "aria-Label", "type-name", "aria-" ++ "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxy" }) |name| {
        try t.expectError(error.UnsupportedAttribute, ui.badge(a, .{
            .text = "",
            .options = .{ .attributes = &.{.{ .name = name, .value = "text" }} },
        }));
    }
    const attr: ui.Attribute = .{ .name = "title", .value = null };
    var attrs: [ui.max_attributes + 1]ui.Attribute = undefined;
    @memset(&attrs, attr);
    try t.expectError(error.TooManyAttributes, ui.badge(a, .{ .text = "", .options = .{ .attributes = &attrs } }));
    try t.expectError(error.DuplicateAttribute, ui.badge(a, .{ .text = "", .options = .{ .attributes = attrs[0..2] } }));
}

test "invalid UTF-8 and malformed status text never produce a completed tag" {
    try t.expectError(error.InvalidUtf8, ui.badge(a, .{ .text = "\xc0" }));
    try t.expectError(error.InvalidUtf8, ui.classes(a, .outline, "\xff"));
    try t.expectError(error.InvalidUtf8, ui.statusPill(a, .{ .status = "\xff", .label = "valid" }));
    try t.expectError(error.InvalidUtf8, ui.statusPill(a, .{ .status = "ok", .label = "\xff" }));
}

test "the final byte limit counts the expanded markup including closing tags" {
    const empty = try ui.badge(a, .{ .text = "" });
    defer a.free(empty);
    const text = try a.alloc(u8, ui.max_bytes + 1);
    defer a.free(text);
    @memset(text, 'z');
    const len = ui.max_bytes - empty.len;
    const exact = try ui.badge(a, .{ .text = text[0..len] });
    defer a.free(exact);
    try t.expectEqual(ui.max_bytes, exact.len);
    try t.expectError(error.TooLarge, ui.badge(a, .{ .text = text[0 .. len + 1] }));
    try t.expectError(error.TooLarge, ui.classes(a, .muted, text[0..ui.max_bytes]));
    try t.expectError(error.TooLarge, ui.badge(a, .{ .text = text }));
    text[0] = '&';
    try t.expectError(error.TooLarge, ui.badge(a, .{ .text = text[0..len] }));
}

fn allocate(allocator: std.mem.Allocator) !void {
    const result = try ui.statusPill(allocator, .{
        .status = "missing_ßeta",
        .options = .{ .class_name = "custom", .attributes = &.{.{ .name = "title", .value = "OK" }} },
    });
    defer allocator.free(result);
    try t.expect(std.mem.endsWith(u8, result, "Missing SSeta</span>"));
}

test "all allocation failure paths release partial markup" {
    try t.checkAllAllocationFailures(a, allocate, .{});
}

test "profile selection changes only the labels and tones introduced since release" {
    const cases = [_]struct {
        raw: []const u8,
        old_suffix: []const u8,
        old_text: []const u8,
        current_suffix: []const u8,
        current_text: []const u8,
        added_in_035: bool = false,
    }{
        .{ .raw = "HeAltHy", .old_suffix = "muted", .old_text = "Healthy", .current_suffix = "success", .current_text = "Healthy" },
        .{ .raw = "awaiting-human", .old_suffix = "muted", .old_text = "Awaiting Human", .current_suffix = "warning", .current_text = "Needs attention" },
        .{ .raw = "WEDGED_NODE", .old_suffix = "muted", .old_text = "Wedged Node", .current_suffix = "destructive", .current_text = "Node stalled" },
        .{ .raw = "runaway-loop", .old_suffix = "muted", .old_text = "Runaway Loop", .current_suffix = "destructive", .current_text = "Runaway loop" },
        .{ .raw = "no-capacity", .old_suffix = "muted", .old_text = "No Capacity", .current_suffix = "warning", .current_text = "No capacity" },
        .{ .raw = "succeeded-with-failures", .old_suffix = "muted", .old_text = "Succeeded With Failures", .current_suffix = "warning", .current_text = "Completed with failures", .added_in_035 = true },
        .{ .raw = "stalled", .old_suffix = "muted", .old_text = "Stalled", .current_suffix = "destructive", .current_text = "Stalled", .added_in_035 = true },
        .{ .raw = "ok", .old_suffix = "success", .old_text = "Complete", .current_suffix = "success", .current_text = "Complete" },
        .{ .raw = "constructor", .old_suffix = "default", .old_text = "", .current_suffix = "muted", .current_text = "Constructor" },
    };
    for (cases) |case| {
        for (std.enums.values(ui.Profile)) |profile| {
            const current = profile == .workspace or (profile == .registry_035 and case.added_in_035);
            const expected = try std.fmt.allocPrint(a, "<span data-slot=\"badge\" class=\"sui-badge sui-badge-{s}\" data-status=\"{s}\">{s}</span>", .{
                if (current) case.current_suffix else case.old_suffix,
                case.raw,
                if (current) case.current_text else case.old_text,
            });
            defer a.free(expected);
            const actual = try ui.statusPill(a, .{ .profile = profile, .status = case.raw, .with_dot = false });
            defer a.free(actual);
            try t.expectEqualStrings(expected, actual);
        }
    }
}

test "explicit registry labels have priority over fallback spellings" {
    const actual = try ui.statusPill(a, .{ .profile = .registry_033, .status = "wedged-node", .label = "Retry" });
    defer a.free(actual);
    try t.expect(std.mem.endsWith(u8, actual, "Retry</span>"));
    try t.expectError(error.InvalidUtf8, ui.statusPill(a, .{ .profile = .registry_035, .status = "\xc0" }));
}
