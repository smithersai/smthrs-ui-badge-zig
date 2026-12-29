import { createRequire } from "node:module";
import { resolve } from "node:path";

for (const name of ["gui", "smithers", "0.33.0", "0.35.0"]) {
  const dir = resolve("reference", name);
  const require = createRequire(resolve(dir, "package.json"));
  const { build } = require("esbuild");
  await build({
    absWorkingDir: dir,
    stdin: {
      resolveDir: dir,
      loader: "tsx",
      contents: `
        import { StatusPill } from "./src/status-pill";
        import { Badge } from "./src/badge";
        import { renderToStaticMarkup } from "react-dom/server";
        import { version } from "react";

        export { version };
        export function render({ op, attributes = {}, text, ...props }) {
          return renderToStaticMarkup(op === "badge"
            ? <Badge {...props} {...attributes}>{text}</Badge>
            : <StatusPill {...props} {...attributes} />);
        }
      `,
    },
    jsx: "automatic",
    bundle: true,
    platform: "node",
    packages: "external",
    alias: {
      "@smthrs/ui-css": resolve(dir, "ui-css/src/index.ts"),
      "@smthrs/ui-styleguide": resolve(dir, "ui-styleguide/src/index.ts"),
    },
    outfile: "render.cjs",
  });
}
