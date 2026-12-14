# Root Privilege (V1) exemption application — DumbDrop aarch64 package

Draft material for the maintainer to send to the review team. It covers the
items the review email asks for; the package itself is not emailed by the build
and this file changes no runtime behaviour.

## 1. Application identification

| Field | Value |
|---|---|
| Application name | DumbDrop |
| Application ID | `dumbdropdocker` |
| Architecture / platform | `aarch64` (linux/arm64) |
| Submitted version | `2026.11.14-6` |
| Package | `dumbdropdocker_aarch64.tar.gz` |
| Package SHA-256 | `67cbb817de9dd7fdfdbfb8f7bf1fb5c93d3bcb8b941613cfa906311a6e5a8b25` |
| Date of application | 2026-12-14 |
| Exemption item | **V1 — Application runs as root** |
| Contact | Moechz, GitHub <https://github.com/Moechz>, issue tracker <https://github.com/Moechz/dumbdrop/issues> |

The **x86_64** package for the same version is fully non-root
(`user: "1000:1000"`, `cap_drop: ALL`, no root step) and needs no exemption.
This application concerns the aarch64 package only.

## 2. What actually runs as root, and for how long

The container starts with the image default user only to repair ownership of
two paths inside the image, then `exec`s the application as uid `1000`:

```
sh (root)  ->  chown 1000:1000 /usr/src/app/public   (only if uid 1000 cannot write)
           ->  chown -R 1000:1000 /data              (only if uid 1000 cannot write)
           ->  exec su node -c 'exec node src/server.js'
```

After `exec`, PID 1 is `node` running as uid `1000`; no root process remains.
The root phase is a few hundred milliseconds on first start and is a no-op on
later starts because the paths are already owned by uid 1000.

## 3. Usage scenario and technical justification

DumbDrop is a self-hosted file drop. On start-up it regenerates two files inside
its own application tree, after the HTTP server begins listening
(`src/scripts/pwa-manifest-generator.js` called from `src/server.js`):

- `/usr/src/app/public/asset-manifest.json`
- `/usr/src/app/public/manifest.json`

The official upstream image is a multi-architecture OCI index whose arm64
manifest is **not** ownership-identical to the amd64 one:

| Path | linux/amd64 | linux/arm64 |
|---|---|---|
| `/usr/src/app` | `node:node` (uid 1000) | `0/0` (root) |
| `/usr/src/app/public` | `node:node` (uid 1000) | `0/0` (root) |

Read from the public registry layer tarballs, index
`sha256:8a377413d4e041410ec734deb1ad085caa3adfeebeab0f6f342272d234b86e52`,
arm64 manifest
`sha256:43b9a29dda1f92fb6b5a92894acb158bb9250186720b872f873215ee204e7d88`
(<https://hub.docker.com/v2/repositories/dumbwareio/dumbdrop/tags/sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960>).

Starting the arm64 container as uid `1000` fails one moment after the port is
bound:

```
Error: EACCES: permission denied, open '/usr/src/app/public/asset-manifest.json'
    at generateAssetManifest (/usr/src/app/src/scripts/pwa-manifest-generator.js:25:6)
```

`node` exits 1 and the container restart-loops. This is the failure the previous
review recorded as F2 ("default root starts with HTTP 200, forced uid 1000 exits
1"), reproduced on amd64 by chowning the tree to root before starting the
entrypoint. It is not a preference: pinning `user: "1000:1000"` on arm64 is the
crash.

### Why no non-privileged alternative exists under the TOS permission model

- The write happens inside the **image tree**, not in the data volume. The
  application computes the path from `__dirname`; there is no supported setting
  that redirects it (verified in the pinned upstream source; the generator
  module exports only `generatePWAManifest` and the path is hard-coded).
- `chown` requires `CAP_CHOWN`. A container started with a non-root user gets
  no effective capabilities; adding `cap_add: [CHOWN]` to a `user: 1000:1000`
  service leaves `CapEff: 0000000000000000` (measured on this host with the same
  image). File capabilities would require rebuilding the image.
- Mounting a writable volume over `/usr/src/app/public` would shadow the static
  assets the application serves, so the UI would break.
- Rebuilding the upstream image as a local multi-arch image with the tree
  already owned by uid 1000 would remove the need for root, but it replaces the
  official upstream image and requires a maintained multi-arch build pipeline.
  It is the long-term option once upstream resumes releases; it is not a safe
  change to make in a review-remediation release.

## 4. Least-privilege plan (aarch64 package)

| Control | Setting |
|---|---|
| Container user | image default (root) only for the ownership repair; `node` (uid 1000) for the service via `exec su node` |
| Group | `node` (gid 1000) for the service |
| `cap_drop` | `ALL` |
| `cap_add` | `CHOWN`, `SETUID`, `SETGID` only (the three calls the wrapper makes) |
| `CapabilityBoundingSet` effect | all other capabilities removed before any code runs |
| `NoNewPrivileges` | `true` (`security_opt: no-new-privileges:true`) |
| Network | bridge, one published port, no host network |
| Docker socket | not mounted |
| Devices / privileged | none |
| Persistent writes | only `/data` (bind mount) and `/usr/src/app/public` inside the container layer |

## 5. Root service inventory

| Unit / process | Function | Communication | Write paths | Read-only? |
|---|---|---|---|---|
| `/bin/sh` entrypoint (PID 1, root, milliseconds) | ownership repair, then `exec su node` | none (no network, no socket) | `/usr/src/app/public` (chown only), `/data` (chown only) | no, but only `chown`; no file content is written |
| `node src/server.js` (PID 1 after `exec`, uid 1000) | the DumbDrop HTTP service | TCP 3000 (published as 8162) | `/data/uploads`, `/data/uploads/.metadata`, `/data` (HOME), `/usr/src/app/public/*.json` | no |

There is no root daemon, timer, socket or helper that stays alive.

## 6. Security hardening measures

- **Audit logging:** both ownership corrections print to stderr, so they are in
  `docker logs dumbdropdocker`; the `chown` targets are fixed paths and are
  visible in `src/entrypoint.sh`.
- **Write-path allowlist:** the root phase only calls `chown` on
  `/usr/src/app/public` and `/data`; it never writes file content and never
  touches the host outside the declared bind mount.
- **Backup and rollback:** application data is a plain folder
  (`/Volume1/DockerAppData/dumbdropdocker/data`); back it up before upgrade and
  restore it after reinstall. Package rollback is a reinstall of the previous
  version, which reuses the same data folder.
- **User disable switch:** stop the app in App Center, or `docker stop
  dumbdropdocker`; no root process survives the stop. The app can also be
  removed with data retention.
- **Blast radius:** no host network, no Docker socket, no devices, no
  privileged mode, and the service runs as uid 1000 with all capabilities
  dropped. A compromised service cannot chown or regain root
  (`no-new-privileges`).

## 7. Follow-up

- If upstream publishes a newer commit image, rebuild both packages from it and
  re-check per-architecture ownership; if both flavours are uid 1000-owned, the
  aarch64 wrapper is removed and this exemption becomes unnecessary.
- The measured evidence and the reproduction command are kept in
  [`ROOT-PRIVILEGE.md`](ROOT-PRIVILEGE.md).
