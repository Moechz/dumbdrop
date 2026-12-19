# Security scan record — retained high/critical CVEs in the upstream image

This file records the **T1** finding of the App Center review of 2026.12.03
(`dumbwareio/dumbdrop:sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960`,
89 unique HIGH/CRITICAL advisories in the reviewer's Trivy 0.76.2 scan with the
vulnerability DB of 2026-12-03) and what this package does about it.

**The finding is not fixed.** No upstream rebuild exists, the image is used
unmodified and pinned by commit, and a packaging-only change cannot update the
Node, Python or Alpine packages inside it. What follows is the measured
evidence, a reachability analysis and the compensating controls, so the risk is
documented rather than silently carried.

## 0. This review (2026-12-19)

The 2026-12-18 x86_64 review raised **T1 again** against the same pinned image
(`dumbwareio/dumbdrop:sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960`). A fresh
check on 2026-12-19 found the same upstream state: `main` HEAD is still
`ff8f813f493e89c7da056e7a3101ce2ef48e3960` (2025-11-10), there are no tags or
releases, and the Docker Hub commit tag / `latest` still resolve to the same OCI
index. An OSV inventory re-query on 2026-12-19 returned 121 unique advisories
(up from 114 on 2026-12-04 because the database grows); the image digest is
unchanged. The detailed high/critical breakdown in §3 is the 2026-12-04 score;
no newer image is available to upgrade to. **T1 remains open and is not claimed
as fixed.**

## 1. Is there a newer upstream build? (checked first)

| Source | Result |
|---|---|
| `DumbWareio/DumbDrop` default branch `main` | HEAD = `ff8f813f493e89c7da056e7a3101ce2ef48e3960` (2025-11-10) — **the pinned commit** |
| other branches | `dev` HEAD = `5f597714…` (2025-05-07, **older**), `s3`, `fix/*`, `demo` — none newer than `main` |
| git tags / releases | none |
| Docker Hub tags of `dumbwareio/dumbdrop` (52 tags, read through the registry mirror) | the newest commit tag is `sha-ff8f813f…`; `latest` and `dev` resolve to images built from older commits or the same index |
| image build date | `2025-11-10`, Node 22.21.1, Alpine 3.22.2, Apprise 1.9.5 (Python 3.12.12) |

So the package already runs the newest upstream build. A "rebuild on a patched
base" would mean re-publishing a forked GPL image, changing the delivery model
from "official image, unmodified" to "vendor rebuild" (and a rebuild on this
NAS cannot be validated on aarch64 hardware). That decision is out of scope for
a review remediation; it is recorded in the follow-up plan.

## 2. How the scan was reproduced

The reviewer's Trivy binary and database are not reachable from this NAS
(`registry-1.docker.io` / `hub.docker.com` are DNS-poisoned here), so the same
image was scanned with **OSV.dev**, matching the installed package inventory
exactly:

1. the image root filesystem was exported (`docker export`) and the package
   inventory taken from the authoritative databases inside it:
   - `/lib/apk/db/installed` → **41 Alpine 3.22.2 packages**
   - `/usr/src/app/node_modules/*/package.json` → **94 installed npm packages**
   - `/opt/venv/lib/python3.12/site-packages/*.dist-info` → **12 PyPI packages**
   - additionally `/usr/src/app/package-lock.json` → **216 npm versions**
     (this is what a Trivy "lockfile" scan also reads; see §4)
2. every `(name, version, ecosystem)` was sent to `https://api.osv.dev/v1/querybatch`
   (Alpine v3.22 / npm / PyPI);
3. each advisory was scored with its CVSS v3.1 or v4.0 vector (the official
   vector, evaluated with the `cvss` 3.6 reference library) and with the
   GHSA/NVD severity where the advisory carries one. Bands: ≥9.0 critical,
   7.0–8.9 high, 4.0–6.9 medium, <4.0 low.

Raw output kept with the scan: 114 distinct advisories, 170+ package–advisory
records — the same order of magnitude as the reviewer's "89 unique, 170 raw".

## 3. Numbers

| Scope | Advisories | critical | high | high+critical |
|---|---|---|---|---|
| packages actually installed in the image | 91 | 6 | 38 | **44** |
| installed + the shipped `package-lock.json` | 114 | 7 | 53 | **60** |
| reviewer (Trivy 0.76.2, DB 2026-12-03) | 89 | 5 | 84 | **89** |

The gap to the reviewer's 89 is a severity-source difference, not hidden
packages: Trivy rates the Alpine/Python records with the Alpine/NVD CVSS v3
score, while the OSV Alpine records now carry CVSS **v4.0** vectors, which score
several Python-stdlib and zlib issues as medium where v3 called them high. The
component list below is the complete list of everything flagged high/critical
in either view, so nothing is omitted from this record.

### Components with high/critical advisories (installed packages)

| Component | Version | high/crit | Worst | Fixed in | Reached at runtime? |
|---|---|---|---|---|---|
| `python3` (Alpine) | 3.12.12-r0 | 12 (2 critical) | 9.4 | 3.12.16-r0 | only through Apprise (§5) |
| `urllib3` (PyPI) | 2.5.0 | 11 | 8.9 | 2.6.x / 2.8.0 | only through Apprise |
| `multer` (npm) | 2.0.2 | 7 | 8.7 | 2.1.0–2.5.0 | **no** — see §5 |
| `zlib` (Alpine) | 1.3.1-r2 | 3 (1 critical) | 9.4 | 1.3.2-r0 / 1.4-r0 | yes (gzip in Node) |
| `musl` (Alpine) | 1.2.5-r10 | 2 | 8.1 | 1.2.5-r12 | yes (libc) |
| `oauthlib` (PyPI) | 3.3.1 | 2 | 8.5 | 4.0.0 | only through Apprise |
| `certifi` (PyPI) | 2025.10.5 | 2 (1 critical) | 9.5 | 2026.10.18 | only through Apprise |
| `body-parser` (npm) | 1.20.3 | 1 | 7.5 | 1.20.9 | **yes** (`express.json()`) |
| `path-to-regexp` (npm) | 0.1.12 | 1 | 7.5 | 0.1.13 | **yes** (Express routing) |
| `proxy-addr` (npm) | 2.0.7 | 1 (critical) | 9.5 | 2.0.8 | **no** — trust proxy disabled |
| `busybox` (Alpine) | 1.37.0-r19 | 1 | 8.7 | 1.37.0-r15+ | healthcheck `wget`, entrypoint shell |
| `pip` (Alpine) | 25.0.1 | 1 | 8.0 | 26.1.2 | **no** — build-time only |

### Development-only packages (in `package-lock.json`, not installed)

`brace-expansion` (5), `minimatch` (3), `js-yaml` (3), `cross-spawn` (2),
`flatted` (2), `picomatch` (2) are **not present in `node_modules`** of the
published image (verified by directory search): the image is built with
`npm ci --only=production`. A scanner that also reads `package-lock.json`
reports them, but there is no code from those packages in the container.

## 4. Why the count differs from the reviewer's

1. **Severity source**: Trivy's Alpine records use the Alpine/NVD CVSS v3
   rating; OSV's Alpine records now ship CVSS v4.0 vectors. v4 scores are
   systematically lower for local/UI-dependent issues, which is most of the
   Python-stdlib set.
2. **Lockfile scope**: Trivy's Node analyzer reads `package-lock.json`, which
   still lists the development dependencies (eslint/prettier/nodemon chain).
   Those are 6 of the components above and account for ~17 advisories; none of
   them is installed.
3. **Date drift**: the reviewer's DB is 2026-12-03; this scan ran 2026-12-04 and
   OSV's Alpine feed was regenerated on 2026-12-03. Individual advisories move
   between severity bands as vectors are revised.

## 5. Reachability analysis

`src/` of the image (`ff8f813f`) was read to decide which components can
actually execute:

- **`multer` is not on any request path.** It is `require`d only by
  `src/utils/demoMode.js`, which builds an unused memory storage object
  ("storage configured for multer but not directly used"); uploads are handled
  by `POST /api/upload/init` + `POST /api/upload/chunk/:id` with
  `express.raw()`. No multipart parser is mounted, so the multer CVEs
  (multipart DoS) cannot be triggered.
- **`proxy-addr` is disabled.** `config.trustProxy` defaults to false and
  `app.set('trust proxy', false)` runs on every start (the container log prints
  `Proxy trust disabled (secure default mode)`), so the `X-Forwarded-For`
  parsing path that CVE-2026-90711 abuses is never used.
- **`pip` runs only at image build time** (`pip install apprise`); the runtime
  never invokes it.
- **Python (`python3`, `urllib3`, `oauthlib`, `certifi`, `requests`, `apprise`)
  runs only for notifications.** `src/services/notifications.js` spawns
  `apprise <APPRISE_URL> -b <message>` **only when `APPRISE_URL` is set**, only
  after a successful upload, with a fixed argument vector (no parsing of
  uploaded files). With the default configuration (no `APPRISE_URL`) no Python
  process is started at all. The Python stdlib CVEs need calls into
  `tempfile`/`tarfile`/`ssl` client paths that Apprise only reaches when sending
  to a user-chosen destination.
- **`body-parser` and `path-to-regexp` are reachable** through
  `express.json()` and Express 4 routing. Both are denial-of-service classes
  (compressed-body trailing bytes; catastrophic backtracking in a crafted path):
  they do not execute code, read data or bypass the PIN. Mitigations already in
  place: global 1 MB request-size limit (`express.json` default is 100 kB; body
  parser limit 1 GB only for upload chunks), rate limiters on
  `/api/upload/init`, `/api/auth` and downloads, and a single-process container
  whose restart is handled by `restart: unless-stopped`.
- **`zlib` / `musl` are part of the base image** and are reachable in
  principle (gzip decoding, DNS). The zlib critical is a heap overflow in
  `inflate` with a crafted stream: a remote uploader cannot force the server to
  inflate attacker data (upload bodies are stored raw, not decompressed), the
  Node HTTP parser handles compression only for request bodies with
  `Content-Encoding`, and `express.json()` caps that body at 100 kB. A local
  process in the container could still trigger it, so it stays a residual risk.
- **`busybox`** is used by the healthcheck (`wget`) and by the non-root wrapper
  shell, with fixed arguments; the flagged issue (CVE-2026-140044) needs a
  crafted invocation of a busybox applet that this package never performs.

## 6. Compensating controls (already in this package)

- Runs as the unprivileged uid `1000` on both architectures, with
  `cap_drop: ALL` and `no-new-privileges`; there is no root entry step, no
  `cap_add`, no `chown` and no `su`. The arm64 root-owned application tree is
  handled by copying the small `public/` directory to a writable temporary run
  tree (see `docs/NON-ROOT.md`).
- No `network_mode: host`, no Docker socket, one published port, plain HTTP on
  the LAN — do not expose it to the internet (documented in README/help page).
- Optional `DUMBDROP_PIN` (4–10 digits) gates every upload/list/download/delete
  route; set it on shared networks.
- Built-in rate limiters (`express-rate-limit`) on PIN verification, upload
  init and downloads; JSON bodies capped by `express.json()`; upload size capped
  by `MAX_FILE_SIZE`.
- No telemetry; the only outbound path is the user-configured Apprise endpoint.
- Uploaded files are stored as data and never executed.

## 7. Follow-up plan

| When | What |
|---|---|
| daily (issue-watch) | re-check `DumbWareio/DumbDrop` `main` HEAD and the Docker Hub tag list; if a commit tag newer than `ff8f813f…` exists, rebuild the package with it (pinned by digest), re-scan, resubmit |
| every release | re-run the OSV inventory scan of the image and refresh the numbers in this file |
| if upstream stays silent | evaluate a maintainer rebuild (`FROM node:22-alpine` + `npm ci` + `pip install apprise` from the same commit, published to Docker Hub under the maintainer account, multi-arch), which is the only way to clear the base-image and dependency CVEs; that is a new delivery model and needs aarch64 hardware validation first |
| if a CVE becomes exploited in the wild | delist the affected version (`store.py delist`) until a rebuilt image is available |

## 8. References

- Reviewer data: Trivy 0.76.2, vulnerability DB 2026-12-03, 89 unique
  HIGH/CRITICAL (84 high + 5 critical, 170 raw records), all with a fixed
  version available upstream.
- This scan: OSV.dev `querybatch` 2026-12-04, 41 Alpine + 94 npm + 12 PyPI
  installed packages + 216 lockfile entries, 114 advisories, CVSS 3.1/4.0 via
  `cvss` 3.6.
- Upstream source used for the reachability analysis:
  `https://github.com/DumbWareio/DumbDrop/tree/ff8f813f493e89c7da056e7a3101ce2ef48e3960`
