#!/bin/sh
# ===========================================================================
# TOS wrapper for DumbDrop - fully non-root on both architectures.
# ===========================================================================
# The upstream image is used unmodified. Its application tree is NOT ownership
# identical per architecture: linux/amd64 ships /usr/src/app owned by node:node,
# linux/arm64 ships the same tree owned by root:root. DumbDrop regenerates
# public/asset-manifest.json and public/manifest.json after the HTTP server
# starts (src/scripts/pwa-manifest-generator.js). A non-root process cannot
# write into a root-owned public/ and cannot chown it (chown needs CAP_CHOWN,
# and a container started as uid 1000 has no effective capabilities).
#
# Instead of starting as root just to chown, this wrapper builds a tiny
# writable run tree under /tmp and keeps the image tree read-only:
#   - public/ is copied (about 112 KB) so the manifests can be rewritten as
#     uid 1000;
#   - src/, node_modules/ and package.json are symlinks to the image tree;
#   - node runs with --preserve-symlinks and --preserve-symlinks-main, so
#     __dirname stays under /tmp/dumbdrop and ../public resolves to the
#     writable copy instead of /usr/src/app/public.
# No root, no chown, no capabilities; PID 1 is node as uid 1000.
#
# Uploads are on /data/uploads. The package points that mount at a fresh host
# directory (data-v2) so a pre-existing root-owned uploads/ from an older
# root-based release cannot make the non-root service fail with EACCES. If the
# old data folder is mounted at /legacy, readable uploads are migrated once
# when the new uploads directory is still empty.
# ===========================================================================
set -eu
umask 077

APP=/usr/src/app
SHIM=/tmp/dumbdrop
UPLOADS=/data/uploads
LEGACY=/legacy/uploads
MARKER="$UPLOADS/.legacy-migrated"

# 1. Writable run tree: copy only public/; link the read-only code.
mkdir -p "$SHIM"
rm -rf "$SHIM/public" "$SHIM/src" "$SHIM/node_modules" "$SHIM/package.json"
cp -R "$APP/public" "$SHIM/public"
ln -s "$APP/src" "$SHIM/src"
ln -s "$APP/node_modules" "$SHIM/node_modules"
ln -s "$APP/package.json" "$SHIM/package.json"

# 2. Fresh uploads directory. The package mounts data-v2 here, so this works
#    even if the old data/ was owned by root.
mkdir -p "$UPLOADS"

# 3. One-time, best-effort copy of uploads from the old data folder. This is
#    a read-only mount; failures are logged and do not prevent start-up.
if [ ! -e "$MARKER" ]; then
  if [ -d "$LEGACY" ]; then
    if [ -z "$(find "$UPLOADS" -mindepth 1 -maxdepth 1 ! -name '.legacy-migrated' -print -quit)" ]; then
      echo "dumbdrop: migrating legacy uploads from $LEGACY" >&2
      cp -R "$LEGACY/." "$UPLOADS/" 2>/dev/null || \
        echo "dumbdrop: WARNING: legacy upload migration was incomplete" >&2
    else
      echo "dumbdrop: $UPLOADS is not empty - skipping legacy upload migration" >&2
    fi
  fi
  : > "$MARKER"
fi

# 4. Start the unmodified application as the unprivileged user. The main
#    module is run from the writable shim so the manifest writes succeed.
cd "$SHIM"
exec node --preserve-symlinks --preserve-symlinks-main src/server.js
