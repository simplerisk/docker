#!/usr/bin/env bash
# DB_SETUP=automatic stays in the container's environment, so db_setup runs on every
# start. Checks that it leaves an installed database alone, refuses one it cannot use,
# and that automatic-only still fails on an existing database. `mysql` is faked.
# Requires bash >= 4.
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")" || exit 1

fail=0
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"

# The fake answers from EXISTS (schema count), ROW (db_version) and APP_OK, and logs
# any CREATE it is sent. CREATE DATABASE fails when the schema exists, as in MySQL.
cat > "$work/bin/mysql" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  *--help*) echo "--ssl-mode=name"; exit 0 ;;
  *db_version*) [ "$APP_OK" = yes ] || exit 1; [ -z "$ROW" ] || echo "$ROW"; exit 0 ;;
esac
sql=$(cat)
[ "$SERVER" = down ] && exit 1
case "$sql" in
  *information_schema.schemata*) echo "$EXISTS" ;;
  *"CREATE DATABASE"*) [ "$EXISTS" = 0 ] || exit 1; echo CREATED >> "$LOG" ;;
esac
FAKE
printf '#!/bin/sh\nexit 0\n' > "$work/bin/curl"
chmod +x "$work/bin/"*

eval "$(sed -n '/^exec_cmd(){/,/^}/p;/^exec_cmd_nobail() {/,/^}/p;/^fatal_error(){/,/^}/p;/^sql_str_escape() {/,/^}/p;/^sql_ident_escape() {/,/^}/p;/^mysql_setup() {/,/^}/p;/^mysql_client_supports_ssl_mode() {/,/^}/p;/^mysql_verify_flags() {/,/^}/p;/^app_db_tls_flags() {/,/^}/p;/^db_exists() {/,/^}/p;/^db_is_installed() {/,/^}/p;/^db_setup(){/,/^}/p;/^previous_db_password() {/,/^}/p' common/entrypoint.sh)"
# shellcheck disable=SC2329
print_log() { echo "$2"; }

# run <DB_SETUP> <EXISTS> <APP_OK> <ROW> [SERVER]: prints "<exit code> <created|untouched>"
run() {
  : > "$work/log"
  ( export PATH="$work/bin:$PATH" LOG="$work/log" EXISTS="$2" APP_OK="$3" ROW="$4" SERVER="${5:-up}"
    # shellcheck disable=SC2034
    DB_SETUP="$1" DB_SETUP_WAIT=0 DB_SETUP_USER=root DB_SETUP_PASS=x version=20260101-001 \
    SIMPLERISK_DB_HOSTNAME=h SIMPLERISK_DB_PORT=3306 SIMPLERISK_DB_USERNAME=simplerisk \
    SIMPLERISK_DB_PASSWORD=x SIMPLERISK_DB_DATABASE=simplerisk
    db_setup ) > "$work/out" 2>&1
  local rc=$?
  if [ -s "$work/log" ]; then echo "$rc created"; else echo "$rc untouched"; fi
}
check() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (expected '$2', got '$3')"; cat "$work/out"; fail=1; fi; }

check "automatic, no database: installs"                       "0 created"   "$(run automatic 0 no '')"
check "automatic, installed database: skips"                   "0 untouched" "$(run automatic 1 yes 20260101-001)"
check "automatic, app user cannot connect: fails"              "1 untouched" "$(run automatic 1 no '')"
check "automatic, database without a version row: fails"       "1 untouched" "$(run automatic 1 yes '')"
check "automatic, server unreachable: fails"                   "1 untouched" "$(run automatic 0 no '' down)"
check "automatic-only, no database: installs"                  "0 created"   "$(run automatic-only 0 no '')"
check "automatic-only, installed database: still fails"        "1 untouched" "$(run automatic-only 1 yes 20260101-001)"

if command -v php >/dev/null 2>&1; then
  prev() { printf "<?php\ndefine('DB_PASSWORD', '%s');\n" "$1" > "$work/config.php"; previous_db_password "$work/config.php"; }
  check "previous password is read back"        "a'b\\c" "$(prev "a\\'b\\\\c")"
  check "placeholder is not a password"         ""       "$(prev __DB_PASSWORD__)"
  check "old default is not a password"         ""       "$(prev simplerisk)"
  check "no config.php: nothing"                ""       "$(previous_db_password "$work/none.php")"
else
  echo "skip: php not installed (previous_db_password checks)"
fi
exit $fail
