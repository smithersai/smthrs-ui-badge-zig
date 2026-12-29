//! One JSON batch on standard input and one result per request.
const std = @import("std");
const ui = @import("badge");
const Text = []const u8;
const Value = std.json.Value;
const Writer = std.Io.Writer;
const Allocator = std.mem.Allocator;

fn optionalText(value: Value) !?Text {
    return switch (value) {
        .string => value.string,
        .null => null,
        else => error.ExpectedText,
    };
}

fn text(request: Value, key: Text) !?Text {
    return optionalText(request.object.get(key) orelse return null);
}

fn checkKeys(request: Value, allowed: []const Text) !void {
    for (request.object.keys()) |key| {
        for (allowed) |name| {
            if (std.mem.eql(u8, key, name)) break;
        } else return error.UnsupportedProp;
    }
}

fn run(a: Allocator, w: *Writer, request: Value) !void {
    if (request != .object) return error.ExpectedRequest;
    const op = try text(request, "op") orelse return error.UnknownOperation;
    var attributes: [ui.max_attributes]ui.Attribute = undefined;
    var count: usize = 0;
    if (request.object.get("attributes")) |values| {
        if (values != .object) return error.ExpectedAttributes;
        if (values.object.count() > attributes.len) return error.TooManyAttributes;
        var it = values.object.iterator();
        while (it.next()) |entry| {
            const v = entry.value_ptr.*;
            if (v == .bool and !std.mem.startsWith(u8, entry.key_ptr.*, "aria-") and
                !std.mem.startsWith(u8, entry.key_ptr.*, "data-")) return error.ExpectedText;
            attributes[count] = .{
                .name = entry.key_ptr.*,
                .value = if (v == .bool) (if (v.bool) "true" else "false") else try optionalText(v),
            };
            count += 1;
        }
    }
    const options: ui.Options = .{
        .class_name = try text(request, "className") orelse "",
        .attributes = attributes[0..count],
    };
    const rendered = if (std.mem.eql(u8, op, "badge")) badge: {
        try checkKeys(request, &.{ "op", "text", "variant", "className", "attributes" });
        var variant: ?ui.Variant = .default;
        if (request.object.get("variant")) |item| {
            variant = if (try optionalText(item)) |v|
                std.meta.stringToEnum(ui.Variant, v) orelse return error.UnknownVariant
            else
                null;
        }
        break :badge try ui.badge(a, .{
            .text = try text(request, "text") orelse return error.ExpectedText,
            .variant = variant,
            .options = options,
        });
    } else if (std.mem.eql(u8, op, "status")) pill: {
        try checkKeys(request, &.{ "op", "profile", "status", "label", "withDot", "className", "attributes" });
        const dot = request.object.get("withDot") orelse Value{ .bool = true };
        if (dot != .bool) return error.ExpectedBoolean;
        const profile = try text(request, "profile") orelse "workspace";
        break :pill try ui.statusPill(a, .{
            .profile = std.meta.stringToEnum(ui.Profile, profile) orelse return error.UnknownProfile,
            .status = try text(request, "status"),
            .label = try text(request, "label"),
            .with_dot = dot.bool,
            .options = options,
        });
    } else return error.UnknownOperation;
    defer a.free(rendered);
    try std.json.Stringify.value(.{ .ok = true, .value = rendered }, .{}, w);
}

fn batch(a: Allocator, io: std.Io) !Text {
    var buf: [4096]u8 = undefined;
    var input = std.Io.File.stdin().readerStreaming(io, &buf);
    const bytes = try input.interface.allocRemaining(a, .limited(ui.max_bytes));
    // Bound nesting before constructing JSON values, including ignored fields.
    var scanner = std.json.Scanner.initCompleteInput(a, bytes);
    defer scanner.deinit();
    while (try scanner.next() != .end_of_document) {
        if (scanner.stackHeight() > 64) return error.TooDeep;
    }
    const requests = try std.json.parseFromSliceLeaky([]const Value, a, bytes, .{ .duplicate_field_behavior = .@"error" });
    if (requests.len > 256) return error.BatchTooLarge;
    var out: Writer.Allocating = .init(a);
    try out.writer.writeByte('[');
    for (requests, 0..) |request, i| {
        if (i != 0) try out.writer.writeByte(',');
        run(a, &out.writer, request) catch |err| switch (err) {
            error.OutOfMemory, error.WriteFailed => return err,
            else => try std.json.Stringify.value(.{ .ok = false, .@"error" = "TypeError", .message = @errorName(err) }, .{}, &out.writer),
        };
    }
    try out.writer.writeAll("]\n");
    return out.written();
}

pub fn main(init: std.process.Init) !u8 {
    const a = init.arena.allocator();
    if ((try init.minimal.args.toSlice(a)).len != 1) {
        std.debug.print("Expected a JSON array on standard input.\n", .{});
        return 2;
    }
    const bytes = batch(a, init.io) catch |err| {
        std.debug.print("{s}\n", .{@errorName(err)});
        return 2;
    };
    try std.Io.File.stdout().writeStreamingAll(init.io, bytes);
    return 0;
}
