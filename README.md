# Render a badge in Zig

Create a plain-text Badge or StatusPill as static HTML. The markup uses
the same classes, optional dot and accessibility attributes as the pinned
Smithers components. Supply the [matching styles](https://github.com/smithersai/smthrs-ui-css-zig)
once in the host document. Keep interactive children, event handlers,
Radix slots, refs, style injection and hydration in the host.

## Try it

Start in an empty directory with Git, Bash and Zig 0.17.1 on x86-64
Linux. Zig fetches [status labels](https://github.com/smithersai/smthrs-ui-status-zig)
and [class variants](https://github.com/smithersai/class-variance-authority-zig)
with their dependencies. The executable runs without Node.

```bash
git clone https://github.com/smithersai/smthrs-ui-badge-zig.git
cd smthrs-ui-badge-zig
zig build
tool=./zig-out/bin/ui-badge
printf '%s' '[{"op":"badge","text":"A & B","variant":"outline"}]' | "$tool"
```

Expect exit 0 and one JSON line.

```json
[{"ok":true,"value":"<span data-slot=\"badge\" class=\"sui-badge sui-badge-outline\">A &amp; B</span>"}]
```

Now send a malformed batch with `printf '[' | "$tool"`. Expect exit 2,
empty standard output and a parse diagnostic on standard error. Repeat
the original command to verify recovery.

## Choose the caller's vocabulary

The same status can have a different label or color depending on the
installed UI release. Choose the profile from the lockfile. These are
static markup comparisons against the following sources.

| Profile | Component source | `healthy` | `stalled` | `awaiting-human` |
|---|---|---|---|---|
| `workspace` (default) | [GUI](https://github.com/smithersai/gui/tree/bcd3244796bf8a13a4ef16332c828aa6b3bcd739/web/packages/smithers/ui) and [Smithers](https://github.com/smithersai/smithers/tree/892bd157809d517228612aaa33dcb62b3f4d60da/packages/smithers/ui) | success | destructive | Needs attention |
| `registry_035` | [@smthrs/ui 0.35.0](https://www.npmjs.com/package/@smthrs/ui/v/0.35.0) | muted | destructive | Awaiting Human |
| `registry_033` | [@smthrs/ui 0.33.0](https://www.npmjs.com/package/@smthrs/ui/v/0.33.0) | muted | muted | Awaiting Human |

The old versions also render the literal status `constructor` as an
empty label on the default badge. The workspace displays `Constructor`
on a muted badge. An explicit label takes precedence in every profile.
Do not infer whether a job has finished from any of these colors.

## Use the library

From the checkout create a sibling consumer.

```bash
cd ..
mkdir badge_consumer
cd badge_consumer
zig init
```

Add this entry to `.dependencies` in `build.zig.zon`.

```zig
.smthrs_ui_badge = .{ .path = "../smthrs-ui-badge-zig" },
```

Immediately after the `exe` declaration in the consumer's `build.zig`,
add the dependency and module import.

```zig
const dep = b.dependency("smthrs_ui_badge", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("badge", dep.module("badge"));
```

Replace the consumer's `src/main.zig` with this program.

```zig
const std = @import("std");
const ui = @import("badge");

pub fn main() !void {
    const a = std.heap.page_allocator;
    const html = try ui.statusPill(a, .{
        .status = "healthy",
        .profile = .workspace,
        .with_dot = false,
    });
    defer a.free(html);
    std.debug.print("{s}\n", .{html});
}
```

Run `zig build run`. Expect this line on standard error.

```html
<span data-slot="badge" class="sui-badge sui-badge-success" data-status="healthy">Healthy</span>
```

Change `.workspace` to `.registry_033`. The class `sui-badge-success`
should change to `sui-badge-muted`. Restore `.workspace` and verify the
original output. Return with `cd ../smthrs-ui-badge-zig`. Remove only
the scratch directory `../badge_consumer`. In an application, keep the
existing component and matching styles available until you have checked
the HTML and rendered appearance together.

## Input and ownership

The functions `badge`, `statusPill` and `classes` borrow all inputs.
Free each returned byte slice with the same allocator. All text must be
valid UTF-8. The final markup limit is 1 MiB, including escaped text,
attributes and closing tags.

- For `op: "badge"`, provide `text` as a string. Optional `variant`
  accepts `default`, `secondary`, `outline`, `success`, `warning`,
  `destructive` or `muted`. Omitting it selects the default.
  An explicit null leaves only the base and caller classes.
- For `op: "status"`, provide optional `status`, `profile`, `label`
  and boolean `withDot` (default true). The unmodified status goes into
  `data-status`. Omission removes that attribute. A null label requests
  automatic formatting and an empty label keeps the text empty.
- Both operations accept `className` and an `attributes` object. In
  Zig these are `.options.class_name` and `.options.attributes`.
  Attribute order follows the caller, with replacements retaining their
  original positions. A null value removes an attribute.
- Up to 64 distinct names are accepted. Use `role`, `id`, `lang`,
  `dir`, `title` or a `data-` or `aria-` prefix followed by lowercase
  ASCII letters, digits, underscores or hyphens. Prefixed names may be
  up to 128 bytes. Use string values. JSON booleans also work for
  prefixed attributes. Keep names and class choices under host control.
- The CLI accepts one JSON array of at most 256 items, 1 MiB and 64
  nesting levels. Bad items report `ok: false` in their own positions.
  Malformed, duplicate-key or oversized batches fail before any results.

## Verify a change

For the comparisons use Node 24.22.2 with npm, curl, tar, sha256sum and
sha512sum in the library checkout. The reference script fetches pinned
component sources and installs isolated test dependencies with scripts
disabled. It replaces the disposable `tests/reference` directory.

```bash
zig fmt --check build.zig build.zig.zon src tests
zig build
zig build test --summary all
zig build test -Doptimize=ReleaseSafe --summary all
bash tests/fetch.sh
bash tests/compare.sh
```

Expect 13 tests per build mode and 16,368 static comparisons for each of
the four reference packages. The [oracle](tests/oracle.mjs) also checks
invalid requests, size limits and recovery. React 19.2.8 renders GUI and
the registry releases. React 19.3.1 renders Smithers. CI repeats the
comparisons on Node 26.15.1. To clean up, run
`rm -rf zig-out .zig-cache zig-pkg tests/reference`.

[Change log](CHANGELOG.md) · [MIT license](LICENSE)
