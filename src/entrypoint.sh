#!/bin/sh
# ===========================================================================
# TOS wrapper for DumbDrop - ownership fix, then drop to the application user.
# ===========================================================================
# The upstream image is used unmodified. What it is NOT is identical across
# architectures: the linux/amd64 manifest ships /usr/src/app owned by node:node,
# the linux/arm64 manifest ships the same tree owned by root:root (verified from
# the registry layer tarballs - see docs/ROOT-PRIVILEGE.md).
#
# DumbDrop regenerates asset-manifest.json and manifest.json inside
# <app>/public on every start, *after* the HTTP server starts listening
# (src/scripts/pwa-manifest-generator.js). As uid 1000 that write fails with
# EACCES on aarch64, node exits 1 and the container restarts in a loop - the
# review item F2 ("default root starts with HTTP 200, forced uid 1000 exits 1").
#
# So the container starts with the image default user only long enough to take
# ownership of the two writable paths, then exec()s the server as uid 1000.
# The compose service keeps cap_drop: ALL plus exactly CHOWN/SETUID/SETGID (the
# capabilities chown and su need) and no-new-privileges. No long-lived process
# runs as root - see docs/ROOT-PRIVILEGE.md.
#
# DumbDrop only needs writable paths on the persistent volume:
#   /data/uploads   uploaded files and the .metadata/ upload-session folder
#   /data           HOME for node/npm and for optional Apprise state
# ===========================================================================
set -eu

APP_UID=1000
APP_GID=1000

# 1. The application tree must be writable by the application user. Ask the
#    target user, not root: with cap_drop ALL, root's own access() check no
#    longer implies "everybody can write".
if ! su node -s /bin/sh -c 'test -w /usr/src/app/public' 2>/dev/null; then
  echo "dumbdrop: /usr/src/app/public is not writable by uid ${APP_UID} - correcting ownership" >&2
  chown "${APP_UID}:${APP_GID}" /usr/src/app/public
fi

# 2. The data volume may have been created by an older (root) install. Create
#    uploads/ as the application user, never as root: a root-owned uploads/
#    would leave the service able to listen but unable to store anything.
if ! su node -s /bin/sh -c 'mkdir -p /data/uploads' 2>/dev/null; then
  echo "dumbdrop: /data is not writable by uid ${APP_UID} - correcting ownership" >&2
  chown -R "${APP_UID}:${APP_GID}" /data
  su node -s /bin/sh -c 'mkdir -p /data/uploads'
fi

# 3. Start the unmodified application as the unprivileged application user.
#    `su` exec()s, so PID 1 is node itself and SIGTERM reaches the graceful
#    shutdown handler in src/server.js directly.
exec su node -s /bin/sh -c \
  'cd /usr/src/app && HOME=/data UPLOAD_DIR=/data/uploads exec node src/server.js'
