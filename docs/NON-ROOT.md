# Running DumbDrop without root on both architectures

Both architecture packages now start as uid `1000` from the first instruction:

```yaml
user: "1000:1000"
cap_drop:
  - ALL
security_opt:
  - no-new-privileges:true
```

There is no `cap_add`, no `chown`, no `su`, no root entrypoint and no V1
exemption. This document records why the upstream image made that hard and how
the package handles it.

## The per-architecture ownership difference

The upstream OCI index is not ownership-identical per architecture:

| Platform | Manifest | `/usr/src/app` | `/usr/src/app/public` |
|---|---|---|---|
| index | `sha256:8a377413d4e041410ec734deb1ad085caa3adfeebeab0f6f342272d234b86e52` | — | — |
| `linux/amd64` | `sha256:9b4584d1cc4ee456aabd7271428f422dd349d9cc89e923ca42d22732e1cc93ad` | `node:node` | `node:node` |
| `linux/arm64` | `sha256:43b9a29dda1f92fb6b5a92894acb158bb9250186720b872f873215ee204e7d88` | `0/0` | `0/0` |

DumbDrop regenerates `public/asset-manifest.json` and `public/manifest.json` at
every start, **after** the HTTP server binds (`src/scripts/pwa-manifest-generator.js`).
On arm64 a plain `user: "1000:1000"` container therefore exits 1 with:

```
Error: EACCES: permission denied, open '/usr/src/app/public/asset-manifest.json'
```

The previous release started the container as root just long enough to `chown`
that directory, then `exec su node`. That was the V1 finding. A container started
as uid 1000 has no effective capabilities (`CapEff: 0`), so `chown` is not an
option; a packaging change must instead avoid writing into the image tree.

## The run-tree shim

`src/entrypoint.sh` keeps the image tree read-only and builds a small writable
run tree under `/tmp` as uid 1000:

1. copy only `public/` (112 KB) to `/tmp/dumbdrop/public`;
2. symlink `src/`, `node_modules/` and `package.json` to `/usr/src/app`;
3. `cd /tmp/dumbdrop` and run
   `node --preserve-symlinks --preserve-symlinks-main src/server.js`.

The two Node flags make the main module (and the modules it requires) keep the
symlinked path, so `__dirname` is `/tmp/dumbdrop/src` and the app's
`path.join(__dirname, '..', 'public')` resolves to the writable copy instead of
`/usr/src/app/public`. `express.static('public')` uses the same working
directory. The first start copies 112 KB; there is no 355 MB image copy.

## Measured result (2026-12-19)

The arm64 ownership state was reproduced by chowning `/usr/src/app` to `0:0` in
a throwaway image and then running the final entrypoint with:

```
docker run --user 1000:1000 --cap-drop ALL \
  --security-opt no-new-privileges:true \
  -v <fresh-uploads>:/data -v <old-root-owned-data>:/legacy:ro \
  <image-with-root-owned-tree> /entrypoint.sh
```

Observed:

```
Status: Up
PID  USER  COMMAND
1    node  node --preserve-symlinks --preserve-symlinks-main src/server.js
/usr/src/app         root:root   (untouched, no chown)
/usr/src/app/public  root:root   (untouched, no chown)
/tmp/dumbdrop/public node:node   (manifest files written here)
GET / -> 200, 69175 bytes, contains "DumbDrop"
/data/uploads/old.txt  migrated from the root-owned legacy folder
Config.User=1000:1000  CapDrop=[ALL]  CapAdd=[]  SecurityOpt=[no-new-privileges:true]
```

The legacy upload directory in the test was `0:0 0755`; the migrated file was
created as uid `1000` mode `0600` (the wrapper sets `umask 077`). No root
process, no capability and no root entry step are needed for either the arm64
image tree or the data migration.

## Data directory migration

Older versions stored uploads in
`/Volume1/DockerAppData/dumbdropdocker/data/uploads`. A non-root container
cannot repair an old root-owned data directory, so this release mounts a fresh
directory for the live data:

| Volume | Host | Container |
|---|---|---|
| data (writable) | `/Volume1/DockerAppData/dumbdropdocker/data-v2` | `/data` |
| legacy (read-only) | `/Volume1/DockerAppData/dumbdropdocker/data` | `/legacy` |

At first start the wrapper copies `/legacy/uploads` into the empty
`/data/uploads` and writes a hidden `.legacy-migrated` marker. The old folder is
never modified or deleted. If the copy is interrupted, the next start resumes
(it only runs while the marker is absent) and failure is non-fatal. The old
folder can be deleted manually after the user has verified the migrated files.

This removes the two non-root failure modes that can make a newly installed
package unreachable: a root-owned application tree (arm64) and a stale
root-owned uploads directory (including the x86_64 review case).
