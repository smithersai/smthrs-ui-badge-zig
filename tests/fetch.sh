#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d .reference.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
for name in gui smithers; do
  if [[ $name == gui ]]; then
    pin=bcd3244796bf8a13a4ef16332c828aa6b3bcd739
    root="gui-$pin/web/packages/smithers/ui"
    strip=5
  else
    pin=892bd157809d517228612aaa33dcb62b3f4d60da
    root="smithers-$pin/packages/smithers/ui"
    strip=4
  fi
  dest="$work/$name"
  mkdir "$dest"
  cp "$name"/{package.json,package-lock.json} "$dest/"
  npm ci --prefix "$dest" --ignore-scripts --no-audit --no-fund
  files=(src/badge.tsx src/status-pill.tsx src/styles.tsx ui-css/src ui-styleguide/src)
  if [[ $name == smithers ]]; then files+=(src/design/variants.ts); fi
  curl --retry 3 --max-time 180 -fsSL "https://codeload.github.com/smithersai/$name/tar.gz/$pin" \
    -o "$work/archive.tar.gz"
  tar -xzf "$work/archive.tar.gz" -C "$dest" --strip-components="$strip" "${files[@]/#/$root/}"
  rm "$work/archive.tar.gz"
done
(cd "$work" && sha256sum -c ../sources.sha256)
# The registry releases use relative imports for status and class names.
for name in 0.33.0 0.35.0; do
  dest="$work/$name"
  mkdir "$dest"
  cp gui/{package.json,package-lock.json} "$dest/"
  npm ci --prefix "$dest" --ignore-scripts --no-audit --no-fund
  for pkg in ui ui-styleguide; do
    file="smthrs-$pkg-$name.tgz"
    curl -fsSL --retry 3 --max-time 60 "https://registry.npmjs.org/@smthrs/$pkg/-/$pkg-$name.tgz" -o "$work/$file"
    (cd "$work" && grep -F "  $file" ../npm.sha512 | sha512sum -c -)
    root="$dest"
    if [[ $pkg == ui-styleguide ]]; then
      root="$dest/ui-styleguide"
      mkdir "$root"
    fi
    tar -xzf "$work/$file" -C "$root" --strip-components=1 package/src
    rm "$work/$file"
  done
done
rm -rf -- reference
mv "$work" reference
node build-reference.mjs
