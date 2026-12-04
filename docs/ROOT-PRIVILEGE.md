# Why the container starts as root (and never keeps it)

This document justifies the one review exception in the DumbDrop package: the
compose service does **not** pin `user: "1000:1000"`. It starts with the image
default user (root), fixes ownership of the two paths the application must
write, and then `exec`s the server as uid `1000`. No long-lived process runs as
root.

## Measured facts

The upstream image is an OCI index with two platform manifests:

| Platform | Manifest digest |
|---|---|
| index | `sha256:8a377413d4e041410ec734deb1ad085caa3adfeebeab0f6f342272d234b86e52` |
| `linux/amd64` | `sha256:9b4584d1cc4ee456aabd7271428f422dd349d9cc89e923ca42d22732e1cc93ad` |
| `linux/arm64` | `sha256:43b9a29dda1f92fb6b5a92894acb158bb9250186720b872f873215ee204e7d88` |

The two flavours are **not** identical in file ownership:

| Layer | Entry | amd64 | arm64 |
|---|---|---|---|
| `sha256:d53dd0c73605…` | `usr/src/app/src/` | `node:node` | `0/0` (root) |
| `sha256:60526b229287…` | `usr/src/app/public/` | `node:node` | `0/0` (root) |

(Read directly from the registry layer tarballs; the amd64 image shows
`drwxr-xr-x node node /usr/src/app/public`, the arm64 layers show
`drwxr-xr-x 0/0`.)

DumbDrop regenerates two files at start-up, after the HTTP server is already
listening (`src/scripts/pwa-manifest-generator.js`):

```
/usr/src/app/public/asset-manifest.json
/usr/src/app/public/manifest.json
```

On `linux/arm64` those writes fail for uid `1000`:

```
Error: EACCES: permission denied, open '/usr/src/app/public/asset-manifest.json'
    at generateAssetManifest (/usr/src/app/src/scripts/pwa-manifest-generator.js:25:6)
```

`node` exits 1 a fraction of a second after binding the port, the container
restarts and the App Center install test reports a restart loop. This is exactly
what the reviewer measured on device 190 ("default root starts with HTTP 200,
forced uid 1000 exits 1", review item **F2**), and it reproduces on amd64 when
the image tree is made root-owned:

```
docker run --rm -u 1000:1000 <image> sh -c \
  'chown -R root:root /usr/src/app && exec su node -s /bin/sh -c "cd /usr/src/app && node src/server.js"'
# -> ExitCode 1, EACCES on /usr/src/app/public/asset-manifest.json
```

A non-root process cannot repair this: chown needs `CAP_CHOWN`, and the kernel
does not grant capabilities to a container that is started with a non-root user
(`CapEff: 0000000000000000` for `--user 1000:1000 --cap-add CHOWN`). The
reviewer's own remediation offers exactly this alternative: *"make the
application tree writable by uid 1000 (for example `chown -R 1000:1000
/usr/src/app` in the wrapper before starting node)"*.

## What the package does instead

`src/docker-compose.yml` starts the image default user and restricts it:

```yaml
cap_drop:
  - ALL
cap_add:
  - CHOWN
  - SETUID
  - SETGID
security_opt:
  - no-new-privileges:true
```

`src/entrypoint.sh` (embedded in the compose file at build time):

1. asks the `node` user whether `/usr/src/app/public` is writable and, only when
   it is not, `chown`s that directory to `1000:1000` (the amd64 flavour already
   ships it owned by `node`, so nothing changes there);
2. creates `/data/uploads` and, only when uid `1000` cannot write `/data`,
   `chown -R 1000:1000 /data` (covers a data folder left root-owned by an older
   install or by a manual mount);
3. `exec`s `node src/server.js` through `su node`, so PID 1 — the process the
   health check, the logs and `docker stop` see — runs as **uid 1000**.

## Residual risk

- For a few hundred milliseconds the container has a root process with three
  narrowly scoped capabilities. It cannot create devices, change the network,
  load modules, or write to the host outside the two bind mounts.
- `no-new-privileges` prevents setuid/setgid binaries from raising privileges
  again, and no setuid binary is used: `su` only *drops* from root to `node`.
- The application never runs as root: the service, its workers and the upload
  handling all run as uid `1000`, and all files it creates on the NAS are owned
  by `1000:1000`.

## Verification

`test/install-and-verify.sh` and `stage.py` inspect the **running process uid**
(`/proc/<pid>/status`), not only `Config.User`, and the package gates require it
to be `1000`. Measured on the staging host:

```
docker top dumbdropdocker
UID   PID      PPID   CMD
apple 1158105  1158071  node src/server.js      # apple = uid 1000
```

## Alternative that was rejected

Running the whole service as root (the reviewer's first suggestion) would work
without capabilities, but TOS review rule S1 asks for a non-root application.
Dropping to `1000` keeps the service unprivileged while still fixing the arm64
ownership gap, so it was preferred over a permanently root container.
