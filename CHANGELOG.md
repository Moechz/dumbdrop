# Changelog

All notable user-visible changes to the DumbDrop TOS application package.

## 2026.11.14-7 — 2026-12-19

Remediation of the App Center listing review for `2026.11.14-6`
(x86_64 message-id `<f0a02c2416cfd6673c55a56863f56516@127.0.0.1>`, aarch64
message-id `<5288c15d345596ad14698efab9217d4a@127.0.0.1>`). The x86_64 review
listed **C9** and **T1** in the mail and, in the attached report,
F11/F2/F6/F7/G8/S11. The aarch64 review listed **V1** only and recorded a
successful install/start-up. The blocking finding was the x86_64 App Center
start-up: it installed, but the page served when opened was the NAS login page.
This release removes the last root start-up and makes the non-root service
independent of a stale, root-owned data directory.

### Fixed

- **V1 — aarch64 root start-up (and x86_64 consistency).** Both packages now
  start with `user: "1000:1000"`, `cap_drop: ALL`, `no-new-privileges:true`, no
  `cap_add`, no `chown`, no `su` and no root entrypoint. The arm64 image ships
  `/usr/src/app` and `public/` owned by `0/0`; instead of chowning the image
  tree, the wrapper copies the 112 KB `public/` directory to a writable run tree
  under `/tmp`, symlinks `src/`, `node_modules/` and `package.json`, and starts
  node with `--preserve-symlinks` so `__dirname` resolves to the writable copy.
  Measured on a throwaway image with the application tree chowned to `0:0`:
  PID 1 is `node`, uid `1000`, HTTP 200, `/usr/src/app` still root-owned.
  See `docs/NON-ROOT.md`. No V1 exemption is required.
- **F2 / open failed (x86_64).** The live uploads directory is now mounted from
  a fresh `/Volume1/DockerAppData/dumbdropdocker/data-v2` (top-level, so the
  installer creates it like any other application data directory); the previous
  `data/` directory is mounted read-only at `/legacy` and readable uploads are
  copied once when the new directory is empty. A stale root-owned
  `data/uploads` from an older root-based release can no longer make uid 1000
  exit 1, and a root-owned image tree cannot cause the public-manifest EACCES
  either. The reviewer's device state could not be replayed; the package was
  measured against both conditions (see `docs/NON-ROOT.md`). Port stays **8162**.
- **C9 — description.** The English, `zh-cn` and `zh-hk` descriptions now state
  the out-of-box behaviour (page open by default, uploads do not expire) and
  name each optional environment setting explicitly. The previous
  architecture-specific runtime claim was replaced by the now-true statement
  that the container runs as uid 1000. All 23 language sections were regenerated.
- **T1 — high/critical CVEs.** Not fixed and not claimed as fixed. A 2026-12-19
  re-check found the upstream `main` HEAD, tags/releases and Docker Hub image
  unchanged from the pinned commit, so there is no newer build to upgrade to.
  An OSV inventory re-query on 2026-12-19 returned 121 unique advisories; the
  image digest is unchanged and the 2026-12-04 component/reachability analysis in
  `SECURITY.md` still applies. Compensating controls and the follow-up plan are
  in `SECURITY.md`.
- **S11.** The service runs as uid 1000 with all capabilities dropped and the
  wrapper sets `umask 077`, so files and directories it creates are restricted.
- **G8 and F11.** The app cannot terminate TLS itself. `important` now states
  that it is intended for a trusted LAN and that no default account or password
  is shipped; use a VPN or TLS reverse proxy off-LAN. Docker packages have no
  uninstall hook, so README and the help page document both data folders and
  manual deletion.

### Changed

- Version `2026.11.14-6` → **`2026.11.14-7`** (upstream base and image unchanged,
  `dumbwareio/dumbdrop:sha-ff8f813f…`).
- Both architectures build from the same non-root `src/docker-compose.yml`;
  `src/docker-compose-aarch64.yml`, `docs/ROOT-PRIVILEGE.md` and
  `docs/EXEMPTION-V1-aarch64.md` were removed. `docs/NON-ROOT.md` records the
  per-architecture ownership evidence and the measured run-tree result.
- `tosapp.json`: `mode: wrapper`, `init_root: false`, `entrypoint_file` for both
  architectures; data volume `data-v2` plus the read-only legacy mount.
- Port stays **8162** (RUNBOOK §12: a port clash is not a defect). The platform
  still lists `alertmanagerdocker` on the same host port; this was not changed.
- Help URL stays the rendered GitHub Pages page <https://moechz.github.io/dumbdrop/>.

## 2026.11.14-6 — 2026-12-14

Remediation of the App Center listing review for `2026.11.14-5` (x86_64,
`message-id <64f4606c618c306e4c0cc93ceece18cb@127.0.0.1>`). The CODE list in
that mail was **empty**; the body carried exactly one finding:

> Privilege (Root) / Application runs as root / **V1** / Application runs as
> root / Apply for an exemption (see Option 1 below).

The body also recorded that **no App Center self-test record** was found for
that version. This release fixes the x86_64 finding by removing root entirely
from the amd64 package and does not reintroduce the arm64 crash.

### Fixed — V1: the x86_64 package ran as root

- **Root cause:** `2026.11.14-5` used one compose file for both architectures.
  It started with the image default user (root), repaired ownership and then
  dropped to uid `1000` — the F2 fix for arm64. The amd64 package shared that
  root start-up even though it does not need it, so the reviewer recorded V1.
- **Fix (x86_64 only):** the amd64 package now pins `user: "1000:1000"` from the
  first instruction, keeps `cap_drop: ALL`, `no-new-privileges:true`, and uses
  `command: ["node", "src/server.js"]` with **no entrypoint wrapper, no
  `cap_add`, no `chown`, no `su` and no root step**. The amd64 image already
  ships `/usr/src/app` and `public/` owned by `node:node` (uid 1000), and the
  official installer chowns the bind-mount source to the container user, so the
  service writes `/data` and `public/*.json` directly as uid 1000.
- **aarch64 stays working, not regressed:** the arm64 image still ships the same
  tree owned by `0/0`. Pinning uid 1000 there reproduces the documented F2
  restart loop (`EACCES` on `public/asset-manifest.json`). The aarch64 package
  therefore keeps the narrow root-init wrapper: it `chown`s two paths, then
  `exec`s node as uid `1000`, with only `CHOWN`/`SETUID`/`SETGID` and
  `no-new-privileges`. Evidence and the V1 exemption material are in
  `docs/ROOT-PRIVILEGE.md` and `docs/EXEMPTION-V1-aarch64.md`.
- **Build:** `scripts/build.sh` now selects `src/docker-compose.yml` for x86_64
  and `src/docker-compose-aarch64.yml` for aarch64, so the two models cannot
  leak into each other. `tosapp.json` records `mode: plain` / `init_root: false`
  for the canonical x86_64 build and `mode: wrapper` / `init_root: true` while
  building aarch64.

### Changed

- Version `2026.11.14-5` → **`2026.11.14-6`** (upstream base and image unchanged,
  still `dumbwareio/dumbdrop:sha-ff8f813f…`).
- Port stays **8162** (RUNBOOK §12: a port clash is not a defect).
- `help` stays the rendered GitHub Pages page <https://moechz.github.io/dumbdrop/>
  (no blob/tree/raw URL); the page now describes the per-architecture runtime.
- No T1 item was raised in this review; `SECURITY.md` and its evidence are
  unchanged.

## 2026.11.14-5 — 2026-12-04

Remediation of the App Center listing review for `2026.11.14-4` (aarch64,
`message-id <4ee3ccd3b94ca1486dc0ccb5aaa6899a@127.0.0.1>`). The CODE list in
that mail named only **T1**, but the body carried two more blockers, **P2** (the
`help` field pointed at a code-browsing page) and **F2** (the aarch64 container
restart-looped). All three are addressed or documented here.

### Fixed — F2: the aarch64 container restart-looped (`ExitCode=1`)

- **Root cause:** the upstream OCI index does **not** ship identical file
  ownership per architecture. The `linux/amd64` manifest has
  `/usr/src/app` + `/usr/src/app/public` owned by `node:node`; the
  `linux/arm64` layers have them owned by `0/0` (read from the registry layer
  tarballs). DumbDrop rewrites `public/asset-manifest.json` and
  `public/manifest.json` **after** the HTTP server starts
  (`src/scripts/pwa-manifest-generator.js`), so as uid `1000` the arm64
  container died with `EACCES` one moment after binding the port — exactly the
  reviewer's "default root starts with HTTP 200, forced uid 1000 exits 1".
- **Fix:** the container now starts with the image default user, the wrapper
  takes ownership of `/usr/src/app/public` (only when uid 1000 cannot write it)
  and of `/data` (only when the data folder is not writable by uid 1000), and
  then `exec`s the server through `su node`, so **PID 1 runs as uid 1000**.
  `cap_drop: ALL` plus exactly `CHOWN`/`SETUID`/`SETGID` and
  `no-new-privileges:true`. Evidence and reasoning: `docs/ROOT-PRIVILEGE.md`.
- `uploads/` is now created **as uid 1000**, so a first start can never leave a
  root-owned uploads directory that makes the service listen but not store.

### Fixed — P2: the help link opened a raw source-file view

- `help` (in `config.ini` and `tosapp.json`) now points at the rendered GitHub
  Pages help document <https://moechz.github.io/dumbdrop/>, which covers
  install, usage, every setting, data location, backup/update/removal, privacy
  and troubleshooting. The page source lives in `docs/index.md`; only the
  packaging metadata changed, not the upstream image.

### Fixed — T1: severity of the retained high/critical CVEs documented

- The upstream project has no newer build (main HEAD is still the pinned
  `ff8f813f…`, `dev` is older, no tags/releases, no newer commit tag on Docker
  Hub), so the image is unchanged and **the finding is not fixed**.
- New `SECURITY.md` records the full OSV scan (41 Alpine + 94 npm + 12 PyPI
  installed packages, plus the 216 lockfile entries Trivy also reads), the 114
  advisories (60 high/critical by CVSS 3.1/4.0, 7 critical), the mapping to the
  reviewer's 89 high/critical, a per-component reachability analysis (multer not
  mounted, proxy-addr disabled, Python only used by Apprise notifications,
  body-parser/path-to-regexp denial-of-service only, zlib residual risk), the
  compensating controls and the follow-up plan. No claim of a fix is made.

### Fixed — store description was truncated at the first `;`

- The platform parsed the `.lang` descriptions as INI and cut them at the ASCII
  semicolon, so the store showed `"DumbDrop is a small … non-root container`
  with a stray leading quote. All descriptions, release notes and `important`
  strings were rewritten without ASCII `;` (Simplified and Traditional Chinese
  keep full-width punctuation) and the metadata now renders in full.

### Changed

- Version `2026.11.14-4` → **`2026.11.14-5`** (upstream base unchanged).
- Port stays **8162** (RUNBOOK §12: a port clash is not a defect).
- Added `test/smoke.sh`: a functional probe (home page, PIN status API, a real
  `init → chunk → list → delete` upload round-trip) used by `smoke.py`.
- `stage.py` and `test/install-and-verify.sh` now verify the **running process
  uid** instead of only `Config.User`, so a root entry step that drops to 1000
  is accepted and a real root service is still rejected.
- `tools/verify.py` accepts the documented `init_root` pattern (no `user:` pin,
  `cap_drop: ALL`, only CHOWN/SETUID/SETGID, `no-new-privileges`,
  `docs/ROOT-PRIVILEGE.md`) and GitHub Pages URLs for `help`.

## 2026.11.14-4 — 2026-11-21

Remediation of the App Center listing review for `2026.11.14-3` (aarch64).
That submission was on hold; this build supersedes it and is resubmitted after
withdrawing the old version. The `x86_64` `2026.11.14-3` listing had already
been published and stays in the store history.

### Fixed

- **D18 / F2 — the aarch64 container never reached a running state
  (`exec /bin/sh: exec format error`).** The old image,
  `moechz/dumbdrop:2026.11.14`, is a **single `linux/amd64` OCI manifest**
  (verified against the registry: one image manifest, no `linux/arm64` entry).
  On arm64 the kernel cannot execute its binaries, so the service restarted
  until the install test gave up and the app could not be opened. The package
  now pulls the official upstream image
  `dumbwareio/dumbdrop:sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960`, an OCI
  image index with native `linux/amd64`
  (`sha256:9b4584d1cc4ee456aabd7271428f422dd349d9cc89e923ca42d22732e1cc93ad`)
  and `linux/arm64`
  (`sha256:43b9a29dda1f92fb6b5a92894acb158bb9250186720b872f873215ee204e7d88`)
  manifests; the index digest is
  `sha256:8a377413d4e041410ec734deb1ad085caa3adfeebeab0f6f342272d234b86e52`.
  The tag is a commit tag, never `latest`.
- **First-start copy removed.** The old wrapper copied the whole image tree
  (`/usr/src/app`, about 355 MB with `node_modules`) into `/data/app` on first
  start. That wasted disk space, slowed start-up and contributed to the install
  test timing out. The wrapper now starts the application directly from the
  image tree and only prepares `/data/uploads` and `HOME=/data`.
- **Start-up configuration.** `HOME` and `UPLOAD_DIR` are now set explicitly
  (`/data`, `/data/uploads`) for the non-root uid 1000, so the service never
  resolves its data directory to an unwritable location.

### Added

- **Privacy policy** (`PRIVACY.md`): what is stored (uploaded files, upload
  metadata, PIN cookie, container logs), the exact storage paths, the absence of
  outbound traffic and third-party sharing by default, the optional Apprise
  notification path, the retention period (no automatic expiry; stale upload
  metadata is cleaned after ~30 minutes), user rights, security measures and the
  deletion channel. The package `help` field and `config.ini` point to
  <https://github.com/Moechz/dumbdrop/blob/main/PRIVACY.md>, so the document
  opens from App Center and from the public repository (C3/C4/C5).
- **Licence notice** (`NOTICE.md`): upstream DumbDrop is **GPL-3.0** (the old
  metadata incorrectly said MIT), the upstream copyright, the pinned image tag
  and all three digests, the components inside the image (Node.js, Alpine,
  Apprise) and a trademark/affiliation statement (C2). The full GPL-3.0 text is
  included as `LICENSE-GPL-3.0`; the packaging itself stays MIT (`LICENSE`).
- **Complete source repository and README** (`README.md`): what the package is,
  the full repository layout, architecture support, privacy summary, notices,
  install/upgrade/removal notes, security limitations, build and verification
  commands, and a table mapping every review item to its fix (C10). The public
  repository previously contained only a README with no source.

### Fixed (continued)

- **C9 — description inconsistent with delivered functionality.** The English
  description now lists what DumbDrop actually does (drag files or folders onto
  the page, folder structure preserved, optional 4–10 digit PIN, size limit,
  extension allow-list, auto-upload, optional file list with download/delete,
  Apprise notifications) and states that files do not expire automatically. The
  Simplified and Traditional Chinese descriptions and install notes were
  leftover text from a **different application (a habit tracker, including a
  `beaverhabitsdocker` data path)**; they now describe DumbDrop, its upload
  directory and its optional PIN. All 23 language sections were regenerated with
  the corrected release note.
- **C2 metadata.** `tosapp.json` now declares GPL-3.0 for the upstream
  application instead of the incorrect MIT value.
- Stale build metadata in `tosapp.json` was removed: a `probe` block that
  belonged to another application (BeaverHabits: image digest, ports, health
  check and log tail), a healthcheck for a non-existent `healthcheck.py`, an
  `entrypoint_file` pointing outside this repository, and `UPLOAD_DIR` without
  the matching `HOME`. The spec now matches the files that are built.

### Security

- **T1 — high/critical CVE in the upstream image, retained with reason.** The
  upstream DumbDrop repository has **no release, tag or commit newer than**
  `ff8f813f493e` (2025-11-10); Docker Hub has no image built from a newer commit
  either. The official multi-arch image pinned above is that build (Node.js
  22.21.1 on Alpine 3.22.2). There is no newer upstream image to upgrade to, and
  this package does not redistribute or rebuild the application, so the affected
  runtime components cannot be patched from this repository without forking the
  upstream image. The finding remains tracked: it will be re-checked on the next
  upstream release, and the package will be rebuilt on the fixed image as soon
  as one exists. Mitigations available today: keep the app on the LAN, do not
  expose port 8162, and set `DUMBDROP_PIN`.

### Changed

- Version bumped from `2026.11.14-3` to `2026.11.14-4` (upstream base
  unchanged).
- Image changed from the maintainer's amd64-only mirror to the official
  upstream multi-arch commit tag.
- Host port remains **8162** (port collisions between App Center applications
  are expected and are not treated as a package defect).

## 2026.11.14-3 — 2026-11-20 (aarch64 withdrawn)

**Superseded by `2026.11.14-4`.** The aarch64 submission was placed on hold by
the listing review; the store version was withdrawn and replaced. The x86_64
package had already been published and remains in the store history.

### Known issue

- Used `moechz/dumbdrop:2026.11.14`, a single `linux/amd64` manifest. The
  aarch64 package could not start (`exec format error`), and the app could not
  be opened during the install test.

## 2026.11.14-1 — 2026-11-14

### Added

- First release. DumbDrop (`moechz/dumbdrop:2026.11.14`, Docker Hub, used
  unmodified) packaged as a TOS 7 Docker application, published on port 8162 and
  running as a non-root user (1000:1000).
- Persistent data is kept under `/Volume1/DockerAppData/dumbdropdocker/`.
