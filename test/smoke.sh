#!/bin/bash
# ===========================================================================
# Functional smoke test for the DumbDrop TOS package.
#
#   bash test/smoke.sh http://127.0.0.1:<port>
#
# Runs against the isolated staging container (never the production instance):
# the upload it creates lives in the staging data directory and is deleted
# again. Exit code != 0 means the package is not usable.
#
# Checks:
#   1. the home page is served and is not an empty shell
#   2. the PIN status API answers with JSON
#   3. a real upload round-trip: init -> chunk -> file listed -> delete
#   4. deleted files disappear from the listing
# ===========================================================================
set -u

BASE="${1:-}"
[ -n "$BASE" ] || { echo "usage: $0 <base-url>" >&2; exit 2; }
BASE="${BASE%/}"
TMP="$(mktemp)"
FAIL=0
cleanup_file=""

ok()  { echo "  [ok] $*"; }
bad() { echo "  [FAIL] $*"; FAIL=1; }

# req <curl args...> -> prints the HTTP status, body lands in $TMP
req() {
  curl -sS -m 15 -o "$TMP" -w '%{http_code}' "$@" 2>/dev/null
}

json_str() {   # json_str <key>  (single-line JSON responses only)
  sed -n "s/.*\"$1\":\"\\([^\"]*\\)\".*/\\1/p" "$TMP" | head -1
}

cleanup() {
  [ -n "$cleanup_file" ] && rm -f "$TMP"
  rm -f "$TMP"
}
trap cleanup EXIT

# --- 1. home page -----------------------------------------------------------
code=$(req "$BASE/")
size=$(wc -c <"$TMP")
if [ "$code" = "200" ]; then
  ok "GET / -> 200"
else
  bad "GET / -> $code"
fi
if grep -qi "dumbdrop" "$TMP" && [ "$size" -ge 1000 ]; then
  ok "home page is the DumbDrop UI (${size} bytes)"
else
  bad "home page looks like an empty shell (${size} bytes)"
fi

# --- 2. PIN status API ------------------------------------------------------
code=$(req "$BASE/api/auth/pin-required")
if [ "$code" = "200" ] && grep -q '"required"' "$TMP"; then
  ok "GET /api/auth/pin-required -> $(cat "$TMP" | head -c 120)"
else
  bad "GET /api/auth/pin-required -> $code $(head -c 120 "$TMP")"
fi

# --- 3. upload round-trip ---------------------------------------------------
NAME="tos_smoke_$$.txt"
BODY="dumbdrop smoke test"
SIZE=${#BODY}
code=$(req -H 'Content-Type: application/json' \
           -d "{\"filename\":\"$NAME\",\"fileSize\":$SIZE}" \
           "$BASE/api/upload/init")
UPLOAD_ID=$(json_str uploadId)
if [ "$code" = "200" ] && [ -n "$UPLOAD_ID" ]; then
  ok "POST /api/upload/init -> uploadId ${UPLOAD_ID:0:8}..."
  cleanup_file="$NAME"
else
  bad "POST /api/upload/init -> $code $(head -c 200 "$TMP")"
  UPLOAD_ID=""
fi

if [ -n "$UPLOAD_ID" ]; then
  code=$(req -X POST -H 'Content-Type: application/octet-stream' \
             --data-binary "$BODY" "$BASE/api/upload/chunk/$UPLOAD_ID")
  if [ "$code" = "200" ] && grep -q '"bytesReceived"' "$TMP"; then
    ok "POST /api/upload/chunk -> $(head -c 120 "$TMP")"
  else
    bad "POST /api/upload/chunk -> $code $(head -c 200 "$TMP")"
  fi

  code=$(req "$BASE/api/files")
  if [ "$code" = "200" ] && grep -q "$NAME" "$TMP"; then
    ok "GET /api/files lists the uploaded file"
  else
    bad "GET /api/files does not list $NAME (code $code)"
  fi

  code=$(req -X DELETE "$BASE/api/files/$NAME")
  if [ "$code" = "200" ]; then
    ok "DELETE /api/files/$NAME -> 200"
  else
    bad "DELETE /api/files/$NAME -> $code $(head -c 160 "$TMP")"
  fi

  code=$(req "$BASE/api/files")
  if [ "$code" = "200" ] && ! grep -q "$NAME" "$TMP"; then
    ok "the deleted file is gone from the listing"
  else
    bad "the deleted file is still listed (code $code)"
  fi
  cleanup_file=""
fi

echo
if [ "$FAIL" = "0" ]; then
  echo "smoke: OK"
else
  echo "smoke: FAILED"
fi
exit "$FAIL"
