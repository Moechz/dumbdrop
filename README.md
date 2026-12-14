# dumbdrop-for-tos

> TerraMaster TOS 7 App Center — **Docker application** package for
> [DumbDrop](https://github.com/DumbWareio/DumbDrop), a small self-hosted file
> drop.

## What this is

A four-file TOS Docker application archive (`dumbdropdocker.tar.gz`) that
installs DumbDrop on TOS 7 through the App Center:

- `config.ini` — TOS application metadata (`application_type: docker`,
  id `dumbdropdocker`)
- `dumbdropdocker.lang` — 23-language superset (TOS requires 14)
- `dumbdropdocker.svg` — application icon (SVG, 411 bytes)
- `docker-compose.yml` — one service, image
  `dumbwareio/dumbdrop:sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960`

The repository also contains the complete source of the package: the `src/`
templates, the deterministic build scripts, the review-standards self-check and
the isolated staging test.

## How it works

| | |
|---|---|
| Container image | `dumbwareio/dumbdrop:sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960` — the **official multi-arch upstream image**, pinned by commit, used unmodified (`linux/amd64` + `linux/arm64`) |
| Open | `http://<NAS-IP>:8162/` (container port 3000) |
| Runs as | **x86_64: fully non-root** — `user: "1000:1000"` from the first instruction, `cap_drop: ALL`, `no-new-privileges`, no root step. **aarch64: root start-up only to repair the root-owned image tree, then `exec`s the server as uid 1000** (`docker top` shows the node process as uid 1000, not root) — see [docs/ROOT-PRIVILEGE.md](docs/ROOT-PRIVILEGE.md) |
| Persistent data | `/Volume1/DockerAppData/dumbdropdocker/data/` → `/data` |
| Uploads | `/Volume1/DockerAppData/dumbdropdocker/data/uploads/` |
| Logs | `docker logs dumbdropdocker` (stdout/stderr) |
| Optional PIN | set `DUMBDROP_PIN` to 4–10 digits |
| Optional file list | set `SHOW_FILE_LIST=true` to get download/delete buttons |
| Optional notifications | set `APPRISE_URL` (off by default) |

DumbDrop is deliberately small: open the page, drag files (or whole folders)
in, and they are saved on the NAS with their folder structure. A PIN gate, a
maximum file size (`MAX_FILE_SIZE`, default 1024 MB), an extension allow-list,
auto-upload, an optional file list and Apprise notifications are configurable.
It is **single-user** in the sense that there are no accounts or permissions per
user — whoever can reach the page (and knows the PIN, if set) can upload and,
with `SHOW_FILE_LIST=true`, list/download/delete files. Uploaded files **do not
expire automatically**. There is no analytics, telemetry or advertising code.

## Repository layout

```text
.
├── README.md                  this file
├── CHANGELOG.md               every published version and its review fixes
├── PRIVACY.md                 privacy policy (linked from the package Help page)
├── SECURITY.md                T1 scan record: CVEs, severity, reachability, follow-up
├── docs/
│   ├── index.md               public help page (GitHub Pages: moechz.github.io/dumbdrop)
│   ├── ROOT-PRIVILEGE.md      why aarch64 needs a root start-up (x86_64 does not)
│   └── EXEMPTION-V1-aarch64.md  V1 exemption application material for the aarch64 build
├── NOTICE.md                  upstream licence, image digests, trademarks
├── LICENSE                    MIT licence for this packaging
├── LICENSE-GPL-3.0            upstream DumbDrop licence (GPL-3.0)
├── tosapp.json                app spec read by the build (id, version, image,
│                              port, volume, translations, licences)
├── src/
│   ├── config.ini             TOS metadata template (@@VERSION@@/@@PLATFORM@@)
│   ├── docker-compose.yml     x86_64: fully non-root, fixed image tag
│   ├── docker-compose-aarch64.yml  aarch64: root-init wrapper, then uid 1000
│   ├── entrypoint.sh          aarch64 start-up wrapper embedded into its compose
│   ├── dumbdropdocker.lang    23-language descriptions
│   └── dumbdropdocker.svg     store icon
├── scripts/
│   ├── build.sh               stage → verify → deterministic tar.gz + sha256
│   └── build-dual.sh          build both architectures and run the official -c
├── test/
│   ├── install-and-verify.sh  on-device install / runtime verification
│   └── smoke.sh               functional probe: home page + upload round-trip
├── tools/
│   └── verify.py              review-standards self-check (runs in build.sh)
├── TOSAppSelfTestingTool      official TerraMaster package checker
└── .gitignore
```

## Architecture support

The previous package used `moechz/dumbdrop:2026.11.14`, which is a **single
`linux/amd64` OCI manifest**. On aarch64 hardware the container therefore died
with `exec /bin/sh: exec format error`, the service never became ready and the
install test could not open the app (review items D18/F2).

This version uses the official upstream image index instead:

| Platform | Manifest |
|---|---|
| OCI index | `sha256:8a377413d4e041410ec734deb1ad085caa3adfeebeab0f6f342272d234b86e52` |
| `linux/amd64` | `sha256:9b4584d1cc4ee456aabd7271428f422dd349d9cc89e923ca42d22732e1cc93ad` |
| `linux/arm64` | `sha256:43b9a29dda1f92fb6b5a92894acb158bb9250186720b872f873215ee204e7d88` |

The two flavours differ in **file ownership**, which caused review item F2:
`linux/amd64` ships `/usr/src/app` owned by `node:node`, `linux/arm64` ships it
owned by `root:root`. Because DumbDrop rewrites `public/*.json` after start-up,
the arm64 container exited 1 as uid 1000. The wrapper therefore repairs the
ownership of the two writable paths and then drops to uid 1000; see
[docs/ROOT-PRIVILEGE.md](docs/ROOT-PRIVILEGE.md).

This difference is also why the two packages do **not** share one compose file:

- `src/docker-compose.yml` → x86_64: `user: "1000:1000"`, no wrapper, no root
  (the amd64 tree is already writable by uid 1000);
- `src/docker-compose-aarch64.yml` → aarch64: root only for the `chown`, then
  `exec su node` so the service runs as uid 1000. Pinning `user: 1000:1000`
  here would reproduce the F2 crash.

`scripts/build-dual.sh` produces both `<appid>_x86_64.tar.gz` and
`<appid>_aarch64.tar.gz`; both are checked with the official
`TOSAppSelfTestingTool -c`.

## Privacy

The full policy is [PRIVACY.md](PRIVACY.md). The package `help` field opens the
rendered help page, which contains a privacy summary and links to the full
policy:

<https://moechz.github.io/dumbdrop/>

Short version: everything stays on your NAS under
`/Volume1/DockerAppData/dumbdropdocker/`; there is no telemetry and no outbound
traffic by default. The only optional outbound path is Apprise notifications,
which you configure yourself and which carry only file name, size and total
storage. Uploads do not expire automatically; delete them with
`SHOW_FILE_LIST=true`, the NAS file manager, or uninstall-with-data-removal.

## Notices and licensing

- Packaging files: **MIT** (see [LICENSE](LICENSE)).
- Upstream DumbDrop: **GPL-3.0** (see [LICENSE-GPL-3.0](LICENSE-GPL-3.0)).
- Image, component licences and trademark statement: [NOTICE.md](NOTICE.md).
- This is an independent community package by **Moechz**; it is not affiliated
  with the upstream project or TerraMaster.

## Build and verification

```bash
# one architecture (defaults to tosapp.json platform)
scripts/build.sh 2026.11.14-6 x86_64

# both architectures + official package check
bash scripts/build-dual.sh 2026.11.14-6

# official checker on a single package
./TOSAppSelfTestingTool -c out/dumbdropdocker_x86_64.tar.gz

# isolated runtime test (separate port and data directory; never touches
# /Volume1/DockerAppData)
python3 ../stage.py . --timeout 300
```

`build.sh` stages the four files, substitutes the version/platform
placeholders, selects the per-architecture compose template and — only for the
aarch64 build — embeds `src/entrypoint.sh` into it (escaping every `$` as `$$`),
removes CRLF/BOM/AppleDouble, runs `tools/verify.py` (archive layout, JSON
validity, required fields, 14+ language coverage, version consistency,
Docker-Hub-only image, fixed tag, port range, non-root service (runtime uid
1000, or a documented root-init that drops to 1000), per-service
healthcheck/TZ/restart, data path below the application data root, `/Volume*`
wildcard ban, comment-free sequence blocks, `x-app-meta` position, no literal
secrets, icon limits), then writes a deterministic `tar.gz` and its `sha256`.

## Install, upgrade and removal

1. Install **DockerEngine** from App Center if it is not installed yet.
2. Install **DumbDrop** from App Center (or the package file). The app listens
   on host port **8162**; open `http://<NAS-IP>:8162/`.
3. Docker applications in the TOS App Center do not support an in-place
   upgrade: to update, uninstall and reinstall. **Keep the application data**
   during uninstall; the uploads in `/Volume1/DockerAppData/dumbdropdocker/`
   are reused after reinstall.
4. To remove all data, uninstall with the "delete data" option, or delete
   `/Volume1/DockerAppData/dumbdropdocker/` in the file manager.

## Security limitations

- The web UI is plain **HTTP**; the package does not ship a TLS certificate.
  Use a VPN or a TLS reverse proxy on untrusted networks, and never expose port
  8162 directly to the internet.
- The PIN is optional and protects the page, not individual files: without a
  PIN, anyone who can reach the port can upload (and, if enabled, list/download
  files). Set `DUMBDROP_PIN` on shared networks.
- Uploaded content is stored as ordinary files and is never executed by the
  service.
- The upstream image is over a year old and has no newer upstream release; the
  high/critical CVE finding (T1) is **not fixed**. The measured evidence, the
  per-component reachability analysis, the compensating controls and the
  follow-up plan are in [SECURITY.md](SECURITY.md).

## Review remediation

### 2026.11.14-6 (this version)

| Code | Item | What changed |
|---|---|---|
| **V1** | application runs as root | x86_64 package now runs fully non-root: `user: "1000:1000"` from the first instruction, `cap_drop: ALL`, `no-new-privileges`, no wrapper and no root step. The aarch64 package keeps the documented root-init wrapper only because its image tree is root-owned; the service still runs as uid 1000 and the technical justification plus exemption material are in [docs/ROOT-PRIVILEGE.md](docs/ROOT-PRIVILEGE.md) and [docs/EXEMPTION-V1-aarch64.md](docs/EXEMPTION-V1-aarch64.md) |
| — | no App Center self-test record | the review had only the package self-test; the package now ships two architecture-specific compose files so the x86_64 install test exercises the real non-root configuration |

### 2026.11.14-5

| Code | Item | What changed |
|---|---|---|
| **P2** | `help` opened a code-browsing page | `help` now points at the rendered help page <https://moechz.github.io/dumbdrop/> (source: `docs/index.md`), covering usage, settings, data, backup, privacy and troubleshooting |
| **F2** | aarch64 container restart-looped (`ExitCode=1`) | root cause was per-architecture ownership: the arm64 image ships `/usr/src/app` owned by root and DumbDrop rewrites `public/*.json` at start-up. The wrapper now repairs the writable paths and drops to uid 1000; `uploads/` is created as uid 1000. See [docs/ROOT-PRIVILEGE.md](docs/ROOT-PRIVILEGE.md) |
| **T1** | high/critical CVEs | not fixed: no newer upstream build exists. [SECURITY.md](SECURITY.md) records the OSV scan, severity mapping, reachability and compensating controls |
| — | store description truncated at `;` | all `.lang` strings rewritten without ASCII semicolons; the store description now renders in full |

### 2026.11.14-4

| Code | Item | What changed |
|---|---|---|
| D18 | aarch64 container never starts (`exec format error`) | official multi-arch image pinned by commit; removed the 355 MB first-start copy; `HOME`/`UPLOAD_DIR` point at the data volume |
| C10 | repository/directory compliance | complete public repository with source, build scripts, tests, README and layout |
| C3 | privacy policy missing | `PRIVACY.md` + `help` link in `config.ini`/`tosapp.json` |
| C4 | privacy policy incomplete | retention, rights, security, third-party sharing and deletion channel sections |
| C5 | privacy policy not accessible | direct public URL in the `help` field |
| C9 | description vs. functionality | accurate English description; Simplified/Traditional Chinese rewritten (they described a habit tracker); all 23 sections regenerated |
| C2 | intellectual property | upstream is GPL-3.0 (was declared MIT); `NOTICE.md`, `LICENSE-GPL-3.0`, corrected metadata |
| T1 | upstream CVE | no newer upstream commit/release/image exists; retained with a written remediation note and user mitigations |

## Support

Open an issue at <https://github.com/Moechz/dumbdrop/issues>. Please include the
NAS model/architecture, TOS version and `docker logs dumbdropdocker` output.

---

Packaged for TOS 7 by Moechz. Upstream image used unmodified from Docker Hub.
