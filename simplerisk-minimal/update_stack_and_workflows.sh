#!/usr/bin/env bash

set -euo pipefail

SCRIPT_LOCATION="$(dirname "$(readlink -f "$0")")"
readonly SCRIPT_LOCATION

[ -z "${1:-}" ] && echo "No release version provided. Aborting." && exit 1 || release=$1

# Fixed bootstrap password for the bundled MySQL. It is the root password used
# ONLY for first-run schema setup; mysql is not exposed outside the stack
# network. Override DB_SETUP_PASS + MYSQL_ROOT_PASSWORD below for any
# non-trial deployment. Kept literal (not randomized) so the committed
# stack.yml is deterministic across releases.
readonly bootstrap_pass="simplerisk_setup"

# Fixed application password. It has to outlive the container: the database is on
# a volume, and a container recreated without the old config.php cannot recover a
# generated password. Same exposure as bootstrap_pass above; override it too.
readonly app_pass="simplerisk_app"

cat << EOF > "$SCRIPT_LOCATION/stack.yml"
# Compose file generated automatically

version: '3.6'

services:
  simplerisk:
    environment:
    - DB_SETUP=automatic
    - DB_SETUP_PASS=$bootstrap_pass
    - SIMPLERISK_DB_HOSTNAME=mysql
    - SIMPLERISK_DB_PASSWORD=$app_pass
    image: simplerisk/simplerisk-minimal:$release
    ports:
    - "80:80"
    - "443:443"
    volumes:
    # Encryption key. Keep it with the database: neither is usable without the other.
    - simplerisk-key:/var/www/simplerisk/includes/Components/Encryption/key

  mysql:
    command: mysqld --sql_mode="NO_ENGINE_SUBSTITUTION"
    environment:
    - MYSQL_ROOT_PASSWORD=$bootstrap_pass
    image: mysql:8.0
    volumes:
    - simplerisk-db:/var/lib/mysql

  smtp:
    image: namshi/smtp

volumes:
  simplerisk-key:
  simplerisk-db:
EOF
