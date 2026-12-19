---
title: DumbDrop for TerraMaster TOS
---

# DumbDrop for TerraMaster TOS 7

DumbDrop is a small self-hosted file drop: open a web page, drag files or whole
folders in and they are written to your NAS, keeping their folder structure. This
package installs it as a Docker application in the TerraMaster App Center, using
the official upstream image
`dumbwareio/dumbdrop:sha-ff8f813f493e89c7da056e7a3101ce2ef48e3960` from Docker
Hub (multi-arch, pinned by commit, used unmodified).

This page is the end-user help document for the package and the target of the
`help` field in the application metadata.

## Install

1. Open **App Center**, search for **DumbDrop** and choose **Install**.
   DockerEngine is installed automatically when it is missing.
2. The package uses `/Volume1/DockerAppData/dumbdropdocker/data-v2/` with an
   `uploads/` folder below it. Uploads and upload metadata live there and
   survive restarts, updates and reinstalls (choose "keep data" when
   uninstalling). The previous `data/` folder is read and migrated once.
3. Open `http://<NAS-IP>:8162/` — the App Center entry ("Open") does the same.

## Use

- **Upload** — drag files or folders onto the page, or use the file picker.
  Folders keep their relative paths. A progress list shows each file.
- **PIN** (optional) — set `DUMBDROP_PIN` to a 4–10 digit PIN in the Docker
  application's environment. The page then asks for it before accepting
  uploads. The PIN protects the page, not individual files.
- **File list** (optional) — set `SHOW_FILE_LIST=true` to add a list with
  download and delete buttons. Without it the page only accepts uploads; the
  files can still be read on the NAS in **File Manager**.
- **Limits** — `MAX_FILE_SIZE` (MB, default 1024), `ALLOWED_EXTENSIONS`
  (comma-separated allow-list), `AUTO_UPLOAD` (start uploading as soon as files
  are dropped).
- **Notifications** (optional) — `APPRISE_URL` sends a message through Apprise
  (file name, size and total storage). Off by default; nothing leaves the NAS
  unless you configure it.
- **Title** — `DUMBDROP_TITLE` changes the heading and PWA name.

## Settings reference

| Variable | Default | Meaning |
|---|---|---|
| `TZ` | `Asia/Shanghai` | Container time zone |
| `DUMBDROP_PIN` | *(unset)* | 4–10 digit PIN that protects the upload page |
| `MAX_FILE_SIZE` | `1024` | Maximum size of one upload, in MB |
| `ALLOWED_EXTENSIONS` | *(all)* | Comma-separated extension allow-list |
| `AUTO_UPLOAD` | `false` | Upload immediately when files are dropped |
| `SHOW_FILE_LIST` | `false` | Show the download / delete file list |
| `DUMBDROP_TITLE` | `DumbDrop` | Page title |
| `APPRISE_URL` | *(unset)* | Optional Apprise notification endpoint |
| `APPRISE_MESSAGE` | *(built-in)* | Notification text template |
| `APPRISE_SIZE_UNIT` | *(bytes)* | Size unit used in notifications |
| `BASE_URL` | `http://localhost:3000` | Public base URL used in notifications |

`UPLOAD_DIR=/data/uploads` and `HOME=/data` are set by the package; do not
change them, otherwise uploads stop being persisted in the data folder.

## Ports and data

| | |
|---|---|
| Web UI | `http://<NAS-IP>:8162/` → container port `3000/tcp` |
| Data | `/Volume1/DockerAppData/dumbdropdocker/data-v2/` → `/data` |
| Uploads | `/Volume1/DockerAppData/dumbdropdocker/data-v2/uploads/` |
| Logs | `docker logs dumbdropdocker` |

Uploads do **not** expire automatically. Delete them through the optional file
list, in **File Manager**, or by uninstalling with data removal.

## Backup, update and removal

- **Backup**: copy `/Volume1/DockerAppData/dumbdropdocker/data-v2/` (or snapshot
  the whole `/Volume1/DockerAppData/dumbdropdocker/` folder). The old `data/`
  folder is only used once for migration.
- **Update**: TOS installs a new version as a fresh container. Keep the data
  folder during the uninstall/reinstall; it is reused automatically.
- **Remove**: uninstall the application. Check "delete data" to remove the
  uploads as well, or delete `/Volume1/DockerAppData/dumbdropdocker/` in
  **File Manager** (Docker packages have no uninstall hook).

## Privacy

Short version — the full policy is
[PRIVACY.md](https://github.com/Moechz/dumbdrop/blob/main/PRIVACY.md):

- **Stored on your NAS only**: uploaded files and their metadata under
  `/Volume1/DockerAppData/dumbdropdocker/data-v2/`, plus container logs on the
  Docker data volume. The PIN cookie is stored in your browser.
- **No account, no analytics, no telemetry.** The application does not contact
  the internet by default.
- **The only optional outbound path** is Apprise: if you set `APPRISE_URL`, a
  notification (file name, size, total storage) is sent to the endpoint you
  configured. Nothing is sent to the developer or to TerraMaster.
- **Retention**: uploads stay until you delete them; stale upload-session
  metadata is cleaned automatically after about 30 minutes.
- **Your rights**: the data is a plain folder on your NAS — open, copy or delete
  it at any time in **File Manager**. Uninstalling with data removal deletes it.
- **Contact**: open an issue at
  <https://github.com/Moechz/dumbdrop/issues> (do not include uploads or
  personal data).

## Security notes

- The web UI is plain **HTTP**. Do not expose port 8162 to the internet; use a
  VPN or a TLS reverse proxy for access from outside your LAN.
- Without `DUMBDROP_PIN`, anyone who can reach the port can upload; with
  `SHOW_FILE_LIST=true` they can also list, download and delete files.
- Uploaded files are stored as ordinary files and are never executed by the
  service.
- The server process runs as the unprivileged user `1000` inside the container
  on both architectures (`user: 1000:1000`, `cap_drop: ALL`,
  `no-new-privileges`, no `cap_add`). The arm64 image ships its application
  tree owned by root and DumbDrop regenerates two manifest files there at
  start-up; the wrapper copies the small `public/` directory to a writable
  temporary run tree instead of chowning the image. See
  [NON-ROOT.md](https://github.com/Moechz/dumbdrop/blob/main/docs/NON-ROOT.md).

## Troubleshooting

| Symptom | What to do |
|---|---|
| Page does not open | Check that the container is running: `docker ps -a \| grep dumbdrop`. Check the port: `ss -tln \| grep 8162`. |
| Container restarts | `docker logs dumbdropdocker` — the first lines name the failing path. Uploads use a fresh `data-v2` directory, so a root-owned old `data/` folder cannot break start-up. |
| Uploads fail with 413 | The file is larger than `MAX_FILE_SIZE`; raise it (in MB) and restart the app. |
| PIN forgotten | Change or remove `DUMBDROP_PIN` in the application settings and restart. |
| Files seem gone after an update | Make sure the data folder was kept during uninstall; uploads live in `/Volume1/DockerAppData/dumbdropdocker/data-v2/uploads/`. The old `data/uploads/` folder is migrated at first start. |

## Support

Open an issue at <https://github.com/Moechz/dumbdrop/issues> and include the NAS
model, TOS version, the architecture (x86_64 / aarch64) and the output of
`docker logs dumbdropdocker`.

---

Packaged for TOS 7 by **Moechz**. DumbDrop is developed by DumbWare
(<https://github.com/DumbWareio/DumbDrop>, GPL-3.0). This is an independent
community package, not affiliated with DumbWare or TerraMaster.
