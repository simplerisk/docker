#!/usr/bin/env bash
# Regression checks for generate_dockerfile.sh version/source-mode decoupling.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

# generate_dockerfile.sh hardcodes its output to the tracked Dockerfile in this
# directory; back it up and restore it on exit (pass or fail) so this checker
# never leaves the committed Dockerfile overwritten.
cp Dockerfile "/tmp/Dockerfile.bak.$$" 2>/dev/null || true
trap 'cp "/tmp/Dockerfile.bak.$$" Dockerfile 2>/dev/null || git checkout -- Dockerfile 2>/dev/null || true; rm -f "/tmp/Dockerfile.bak.$$"' EXIT

fail=0
check() { if grep -qF "$2" Dockerfile; then echo "ok: $1"; else echo "FAIL: $1 (missing: $2)"; fail=1; fi; }
absent() { if grep -qF "$2" Dockerfile; then echo "FAIL: $1 (should be absent: $2)"; fail=1; else echo "ok: $1"; fi; }

# context mode with a real version: no downloader, COPY-from-context, real ENV version
./generate_dockerfile.sh 20260709-001 context
check  "context: real ENV version"      "ENV version=20260709-001"
check  "context: COPY app from context" "COPY ./simplerisk/ /var/www/simplerisk"
check  "context: COPY schema"           "COPY common/simplerisk.sql /simplerisk.sql"
absent "context: no downloader stage"   "FROM alpine/curl"
check  "context: ubuntu default noble"  "ARG ubuntu_version_code=noble"

# download mode (explicit): downloader present, COPY-from-downloader, real ENV version
./generate_dockerfile.sh 20260709-001 download
check  "download: downloader stage"     "FROM alpine/curl"
check  "download: COPY from downloader" "COPY --from=downloader /var/www/simplerisk /var/www/simplerisk"
check  "download: real ENV version"     "ENV version=20260709-001"
# --fail on the schema fetch: without it curl writes the 404 body into
# /simplerisk.sql and the image ships an HTML error page as its schema.
# Single-quoted on purpose: $DB_LANG must stay literal, it is a Dockerfile ARG.
# shellcheck disable=SC2016
check  "download: schema fetch uses -fsSL" 'curl -fsSL "https://github.com/simplerisk/database/raw/master/simplerisk-$DB_LANG-20260709-001.sql"'

# back-compat: literal "testing" with no mode arg still selects the context recipe
./generate_dockerfile.sh testing
absent "testing back-compat: no downloader" "FROM alpine/curl"
check  "testing back-compat: COPY context"  "COPY ./simplerisk/ /var/www/simplerisk"

# back-compat: a bare version with no mode arg still selects the download recipe
./generate_dockerfile.sh 20260709-001
check  "version back-compat: downloader stage" "FROM alpine/curl"

# the key directory is pre-created in the image, so a new named volume mounted there
# is writable by the web server user
for mode in context download; do
  ./generate_dockerfile.sh 20260709-001 "$mode"
  check "$mode: creates the encryption key directory" "mkdir -p /var/www/simplerisk/includes/Components/Encryption/key"
  check "$mode: key directory is group-writable"      "chmod 770 /var/www/simplerisk/includes/Components/Encryption/key"
done

# invalid source-mode is rejected
if ./generate_dockerfile.sh 20260709-001 bogus >/tmp/bogus-mode.out.$$ 2>&1; then
  echo "FAIL: invalid source-mode should be rejected (exited 0)"; fail=1
else
  echo "ok: invalid source-mode rejected"
fi
rm -f "/tmp/bogus-mode.out.$$"

# idempotence: re-running the same context args does not double anything
./generate_dockerfile.sh 20260709-001 context
copy_count=$(grep -cF "COPY ./simplerisk/ /var/www/simplerisk" Dockerfile)
if [ "$copy_count" -eq 1 ]; then
  echo "ok: idempotence (single COPY ./simplerisk/ line after re-run)"
else
  echo "FAIL: idempotence (expected 1 COPY ./simplerisk/ line, found $copy_count)"; fail=1
fi

exit $fail
