# Root start-up in the aarch64 package only

The **x86_64 package runs fully non-root** and needs no review exception: its
compose pins `user: "1000:1000"` from the first instruction, drops every
capability and sets `no-new-privileges`. The **aarch64 package** has one narrow,
documented exception: it starts with the image default user (root) only long
enough to repair the ownership of the application tree, then `exec`s the server
as uid `1000`. No long-lived process runs as root in either package.

This is not a packaging preference. The upstream OCI image is **not identical
per architecture** in file ownership, and the application writes into its own
image tree at every start-up.

## Measured facts

The upstream image is an OCI index with two platform manifests:

| Platform | Manifest digest |
|---|---|
| index | `sha256:8a377413d4e041410ec734deb1ad085caa3adfeebeab0f6f342272d234b86e52` |
| `linux/amd64` | `sha256:9b4584d1cc4ee456aabd7271428f422dd349d9cc89e923ca42d22732e1cc93ad` |
| `linux/arm64` | `sha256:43b9a29dda1f92fb6b5a92894acb158bb9250186720b872f873215ee204e7d88` |

Registry source (public, no login):
<https://hub.docker.com/v2/repositories/dumbwareio/dumbdrop/tags/sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960>

The two flavours differ in ownership of the application tree:

| Layer | Entry | amd64 | arm64 |
|---|---|---|---|
| `sha256:d53dd0c73605…` | `usr/src/app/src/` | `node:node` | `0/0` (root) |
| `sha256:60526b229287…` | `usr/src/app/public/` | `node:node` | `0/0` (root) |

Read directly from the registry layer tarballs. On this host the amd64 image
reports:

```
$ docker run --rm --entrypoint sh <image> -c 'ls -ld /usr/src/app /usr/src/app/public'
drwxr-xr-x    1 node     node     /usr/src/app
drwxr-xr-x    1 node     node     /usr/src/app/public
```

The arm64 layers show `drwxr-xr-x 0/0` for the same entries. `node` in this
image is uid **1000**, so the amd64 tree is writable by the application user and
the arm64 tree is not.

DumbDrop regenerates two files at start-up, after the HTTP server is already
listening (`src/scripts/pwa-manifest-generator.js`, called unconditionally from
`src/server.js`):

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

A non-root process cannot repair this: `chown` needs `CAP_CHOWN`, and the kernel
does not grant effective capabilities to a container started with a non-root
user (`CapEff: 0000000000000000` for `--user 1000:1000 --cap-add CHOWN`, also
measured here). Pinning `user: "1000:1000"` on arm64 therefore converts a
passing install into a restart loop; that is why the two architecture packages
do **not** share one compose file.

## What each package does

### x86_64 — no root at all

`src/docker-compose.yml` (packaged into `dumbdropdocker_x86_64.tar.gz`):

```yaml
user: "1000:1000"
command: ["node", "src/server.js"]
cap_drop:
  - ALL
security_opt:
  - no-new-privileges:true
```

There is no entrypoint wrapper, no `cap_add`, no root start-up and no `su`.
The amd64 tree is already owned by uid 1000, and the official TOS installer
chowns the bind-mount source to the container user, so the service can write
`/data` and `public/*.json` directly. This is the V1 remediation for the
x86_64 review.

### aarch64 — root for the ownership repair, then uid 1000

`src/docker-compose-aarch64.yml` (packaged into
`dumbdropdocker_aarch64.tar.gz`) starts the image default user and restricts it:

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
   it is not, `chown`s that directory to `1000:1000`;
2. creates `/data/uploads` and, only when uid `1000` cannot write `/data`,
   `chown -R 1000:1000 /data` (covers a data folder left root-owned by an older
   install or by a manual mount);
3. `exec`s `node src/server.js` through `su node`, so PID 1 — the process the
   health check, the logs and `docker stop` see — runs as **uid 1000**.

`scripts/build.sh` selects the compose template from the platform argument, so
the arm64-only wrapper can never leak into the amd64 package (where it is
unnecessary) and the amd64 `user:` pin can never leak into arm64 (where it
would break the app).

## Residual risk (aarch64 package)

- For a few hundred milliseconds the container has a root process with three
  narrowly scoped capabilities. It cannot create devices, change the network,
  load modules, or write to the host outside the two bind mounts.
- `no-new-privileges` prevents setuid/setgid binaries from raising privileges
  again, and no setuid binary is used: `su` only *drops* from root to `node`.
- The application never runs as root: the service, its workers and the upload
  handling all run as uid `1000`, and all files it creates on the NAS are owned
  by `1000:1000`.
- The root step is auditable in the package: `docs/ROOT-PRIVILEGE.md` (this
  file), the entrypoint source and the compose file are public in
  <https://github.com/Moechz/dumbdrop>.

## Verification

`test/install-and-verify.sh` and `stage.py` inspect the **running process uid**
(`/proc/<pid>/status`), not only `Config.User`, and the package gates require it
to be `1000`.

x86_64 package, measured on the staging host:

```
docker inspect dumbdropdocker --format '{{.Config.User}}'   # 1000:1000
docker top dumbdropdocker
UID   PID      PPID   CMD
apple 1158105  1158071  node src/server.js      # apple = uid 1000
```

aarch64 wrapper, measured by reproducing the arm64 ownership on amd64
(`chown -R root:root /usr/src/app` before starting the final entrypoint):

```
state: running exit=0 restarts=0
http: 200
/usr/src/app/public -> 1000:1000   (repaired by the wrapper)
docker top: apple(1000) node src/server.js
```

The real arm64 hardware run remains an App Center install test; this host has
no arm64 CPU, so the ownership simulator above is the closest reproduction.

## Review finding V1

The x86_64 review reported **V1 — application runs as root** against
`2026.11.14-5`, whose single compose file started as root on both
architectures. `2026.11.14-6` fixes it for the x86_64 package by removing the
root start-up entirely (see above). The aarch64 package keeps the documented
root-init wrapper because removing it is the reproduced F2 crash. If the
aarch64 review also records V1, the exemption application material is prepared
in [`docs/EXEMPTION-V1-aarch64.md`](EXEMPTION-V1-aarch64.md).

## Alternatives that were rejected

- **Pin `user: "1000:1000"` in the aarch64 package** — reproduces the F2
  restart loop (`EACCES` on `public/asset-manifest.json`); this is the crash
  the previous review asked us to fix, so it must not be reintroduced.
- **Run the whole service as root permanently** — works, but leaves a real
  root service and is worse than the documented drop.
- **Rebuild and republish the image with `chown -R 1000:1000 /usr/src/app`** —
  would make both architectures truly rootless, but replaces the official
  upstream image with a locally rebuilt one and needs a multi-arch build
  pipeline. It is the preferred long-term fix if the upstream project starts
  publishing releases again (tracked in `SECURITY.md`).
