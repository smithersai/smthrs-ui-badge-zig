//! Text-only Badge and StatusPill markup for static views.
//! The result belongs to the caller. All input slices are borrowed.
const std = @import("std");
const cva = @import("recipe");
const vocabulary = @import("status");
const Text = []const u8;
const Allocator = std.mem.Allocator;
const eql = std.mem.eql;

pub const max_bytes = vocabulary.max_bytes;
pub const max_attributes = 64;
pub const Variant = enum { default, secondary, outline, success, warning, destructive, muted };
pub const Attribute = struct {
    name: Text,
    /// Null removes this attribute, including an inherited data-slot or data-status.
    value: ?Text,
};
pub const Options = struct {
    class_name: Text = "",
    attributes: []const Attribute = &.{},
};
pub const Badge = struct {
    text: Text,
    /// Explicit null suppresses the default variant class.
    variant: ?Variant = .default,
    options: Options = .{},
};
/// Use the profile of the package that supplies the component.
pub const Profile = enum { workspace, registry_033, registry_035 };

pub const StatusPill = struct {
    profile: Profile = .workspace,
    status: ?Text = null,
    /// An empty override intentionally displays no text.
    label: ?Text = null,
    with_dot: bool = true,
    options: Options = .{},
};
pub const Error = vocabulary.Error || error{ TooManyAttributes, UnsupportedAttribute, DuplicateAttribute };

const variants = blk: {
    var values: [std.enums.values(Variant).len]cva.Option = undefined;
    for (std.enums.values(Variant), 0..) |v, i| {
        values[i] = .{ .key = @tagName(v), .value = .{ .text = "sui-badge-" ++ @tagName(v) } };
    }
    break :blk values;
};
const recipe = cva.cva(.{ .text = "sui-badge" }, .{
    .variants = &.{.{ .name = "variant", .options = &variants }},
});

fn check(text: Text) Error!void {
    if (text.len > max_bytes) return error.TooLarge;
    if (!std.unicode.utf8ValidateSlice(text)) return error.InvalidUtf8;
}

/// Resolve the variant recipe and append a caller class. Free the result with a.
pub fn classes(a: Allocator, variant: ?Variant, class_name: Text) Error![]u8 {
    try check(class_name);
    const selected: cva.Selection = if (variant) |v| .{ .string = @tagName(v) } else .none;
    const result = recipe.resolve(a, .{
        .variants = &.{.{ .name = "variant", .value = selected }},
        .class_name = .{ .text = class_name },
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.TooDeep => unreachable, // Both inputs to the fixed recipe are flat strings.
    };
    errdefer a.free(result);
    if (result.len > max_bytes) return error.TooLarge;
    return result;
}

fn supported(name: Text) bool {
    for ([_]Text{ "id", "role", "title", "lang", "dir" }) |known| if (eql(u8, name, known)) return true;
    if (name.len <= 5 or name.len > 128) return false;
    if (!std.mem.startsWith(u8, name, "aria-") and !std.mem.startsWith(u8, name, "data-")) return false;
    for (name[5..]) |ch| switch (ch) {
        'a'...'z', '0'...'9', '-', '_' => {},
        else => return false,
    };
    return true;
}

const Markup = struct {
    a: Allocator,
    bytes: std.ArrayList(u8) = .empty,

    fn raw(self: *Markup, text: Text) Error!void {
        if (text.len > max_bytes - self.bytes.items.len) return error.TooLarge;
        try self.bytes.appendSlice(self.a, text);
    }

    fn escaped(self: *Markup, text: Text) Error!void {
        try check(text);
        var start: usize = 0;
        for (text, 0..) |ch, i| {
            const replacement: Text = switch (ch) {
                '&' => "&amp;",
                '<' => "&lt;",
                '>' => "&gt;",
                '"' => "&quot;",
                '\'' => "&#x27;",
                else => continue,
            };
            try self.raw(text[start..i]);
            try self.raw(replacement);
            start = i + 1;
        }
        try self.raw(text[start..]);
    }

    fn attribute(self: *Markup, name: Text, value: ?Text) Error!void {
        const text = value orelse return;
        try self.raw(" ");
        try self.raw(name);
        try self.raw("=\"");
        try self.escaped(text);
        try self.raw("\"");
    }
};

fn render(a: Allocator, props: Badge, pill: ?StatusPill) Error![]u8 {
    const attrs = props.options.attributes;
    if (attrs.len > max_attributes) return error.TooManyAttributes;
    var slot: ?Text = "badge";
    var state: ?Text = if (pill) |p| p.status else null;
    for (attrs, 0..) |attr, i| {
        if (!supported(attr.name)) return error.UnsupportedAttribute;
        for (attrs[0..i]) |previous| {
            if (eql(u8, previous.name, attr.name)) return error.DuplicateAttribute;
        }
        if (eql(u8, attr.name, "data-slot")) slot = attr.value;
        if (eql(u8, attr.name, "data-status")) state = attr.value;
    }

    const names = try classes(a, props.variant, props.options.class_name);
    defer a.free(names);
    var out: Markup = .{ .a = a };
    errdefer out.bytes.deinit(a);
    try out.raw("<span");
    try out.attribute("data-slot", slot);
    try out.attribute("class", names);
    if (pill != null) try out.attribute("data-status", state);
    for (attrs) |attr| {
        if (eql(u8, attr.name, "data-slot")) continue;
        if (pill != null and eql(u8, attr.name, "data-status")) continue;
        try out.attribute(attr.name, attr.value);
    }
    try out.raw(">");
    if (pill != null and pill.?.with_dot) try out.raw("<span aria-hidden=\"true\" class=\"sui-status-dot\"></span>");
    try out.escaped(props.text);
    try out.raw("</span>");
    return out.bytes.toOwnedSlice(a);
}

/// Render a plain span with text children. Free the result with a.
pub fn badge(a: Allocator, props: Badge) Error![]u8 {
    return render(a, props, null);
}

// Registry versions used the mechanical label and a neutral tone for
// statuses that gained specific presentations in later workspaces.
const Presentation = struct { variant: Variant = .muted, label: ?Text = null };

fn registry(a: Allocator, profile: Profile, raw_status: ?Text) Error!?Presentation {
    if (profile == .workspace) return null;
    const key = try vocabulary.normalizeStatus(a, raw_status);
    defer a.free(key);
    // The old React component renders a blank text child and default badge
    // for this spelling. Reproduce the static output using only plain data.
    if (eql(u8, key, "constructor")) return .{ .variant = .default, .label = "" };
    if (eql(u8, key, "awaiting-human")) return .{ .label = "Awaiting Human" };
    if (eql(u8, key, "wedged-node")) return .{ .label = "Wedged Node" };
    if (eql(u8, key, "runaway-loop")) return .{ .label = "Runaway Loop" };
    if (eql(u8, key, "no-capacity")) return .{ .label = "No Capacity" };
    if (profile == .registry_033) {
        if (eql(u8, key, "succeeded-with-failures")) return .{ .label = "Succeeded With Failures" };
        if (eql(u8, key, "stalled")) return .{};
    }
    const neutral = [_]Text{ "healthy", "degraded", "failing", "parked", "launching", "reconnecting", "quiet", "starting", "suspended" };
    for (neutral) |name| if (eql(u8, key, name)) return .{};
    return null;
}

/// Preserve the original status attribute while normalizing the label and tone.
pub fn statusPill(a: Allocator, props: StatusPill) Error![]u8 {
    const override = try registry(a, props.profile, props.status);
    const v: Variant = if (override) |presentation| presentation.variant else switch (try vocabulary.statusClass(a, props.status)) {
        .ok => .success,
        .warn => .warning,
        .bad => .destructive,
        .muted => .muted,
        .run => .default,
    };
    const custom = props.label orelse if (override) |presentation| presentation.label else null;
    const label = if (custom == null) try vocabulary.formatStatus(a, props.status) else null;
    defer if (label) |s| a.free(s);
    return render(a, .{
        .text = custom orelse label.?,
        .variant = v,
        .options = props.options,
    }, props);
}

test {
    _ = @import("tests.zig");
}
