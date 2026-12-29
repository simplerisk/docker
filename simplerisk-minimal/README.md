# SimpleRisk Minimal Image

[![Try in PWD](https://raw.githubusercontent.com/play-with-docker/stacks/master/assets/images/button.png)](https://labs.play-with-docker.com/?stack=https://raw.githubusercontent.com/simplerisk/docker/master/simplerisk-minimal/stack.yml)

This image is intended to run SimpleRisk in a 'microservices' approach (database is not included). It uses PHP 8.X with Apache as a base image. Also has the capability of setting properties of the `config.php` file through environment variables.

> **Two passwords, two roles.** `DB_SETUP_PASS` / `MYSQL_ROOT_PASSWORD` is the *bootstrap* credential the entrypoint uses to create the database and the application's DB user during first-run setup — in the bundled `stack.yml` it defaults to `simplerisk_setup` and guards a MySQL that is only reachable inside the stack network. `SIMPLERISK_DB_PASSWORD` is the *application* credential SimpleRisk uses at runtime; if you do not supply one it is randomly generated per deployment and printed to the container log. Set both explicitly for production use.

For any of the executions, it is recommended to map the 80 and 443 ports to be able to access the application.

## Build

To build this image, run the following commands:

```
# From the root directory of the repository
cd simplerisk-minimal
VERSION=8.X
docker build -f php$VERSION/Dockerfile -t simplerisk/simplerisk-minimal:$VERSION .
```

## Run 

There are two ways to run this container:

### Database Setup (Optional)

If this is the first time running the application, the MySQL database needs to be set up with the SimpleRisk schema. You have two options to set it up:

#### New Installer (GUI)

Since the `20220306-001` release, SimpleRisk offers a graphical installation method. You will need to run the container the following way:
```
docker run -d --name simplerisk -e DB_SETUP=manual -p 80:80 -p 443:443 simplerisk/simplerisk-minimal
```

#### Docker Setup (CLI)

You must provide the environment variable `DB_SETUP=automatic|automatic-only` and optionally provide any of the variables from the **Environment variables** section that start with `AUTO_DB_SETUP_*` to customize the setup. The only difference between the `DB_SETUP` values shown before is that `automatic` will configure the database and leave the container running until it stops, while `automatic-stop` will stop the container after configuring the database. The latter might be helpful in a situation where you only want to configure the database.

Another detail to consider is that if the database set up is being executed and the `SIMPLERISK_DB_PASSWORD` variable is not provided, the application will generate a random password and show it on the container logs.

The way to run the container on this mode are the following:
```bash
# Automatic setup (set database and keep running)
docker run -d --name simplerisk -e DB_SETUP=automatic -e DB_SETUP_PASS=test -e SIMPLERISK_DB_HOSTNAME=172.17.0.2 -p 80:80 -p 443:443 simplerisk/simplerisk-minimal

# Automatic-only setup (set database and stop container)
docker run -d --name simplerisk -e DB_SETUP=automatic-only -e DB_SETUP_PASS=test -e SIMPLERISK_DB_HOSTNAME=172.17.0.2 -p 80:80 -p 443:443 simplerisk/simplerisk-minimal
```

### Normal execution

If the database is already set up for SimpleRisk to use it, there is no need to use the `DB_SETUP` variable; you can run the container by just providing the `SIMPLERISK_DB_*` options. For example, if the database is located at `db-server.example.com` on port 45329, the command to run the container would be:
```
docker run -d --name simplerisk -e SIMPLERISK_DB_PASSWORD=pass -e SIMPLERISK_DB_HOSTNAME=db-server.example.com -e SIMPLERISK_DB_PORT=45329 -p 80:80 -p 443:443 simplerisk/simplerisk-minimal
```

## Data to keep

Two things have to outlive the container: the **database**, and the **encryption key directory**, `/var/www/simplerisk/includes/Components/Encryption/key`. Releases that manage their own encryption key write it there and encrypt some data with it on every install. The key is not in a database dump, and encrypted data cannot be read without it. The directory is empty on earlier releases.

The bundled `stack.yml` puts each on a named volume (`simplerisk-db` and `simplerisk-key`). Without Compose, add the key volume yourself:

```
docker run -d --name simplerisk -v simplerisk-key:/var/www/simplerisk/includes/Components/Encryption/key -e SIMPLERISK_DB_PASSWORD=pass -e SIMPLERISK_DB_HOSTNAME=db-server.example.com -p 80:80 -p 443:443 simplerisk/simplerisk-minimal
```

- **Keep them together.** Restore or remove both, never one: a key without its database, or a database without its key, is not a working install. `docker compose down -v` deletes both.
- **Back them up separately.** Anyone holding both can read the encrypted data. To copy the key out: `docker compose -f stack.yml cp simplerisk:/var/www/simplerisk/includes/Components/Encryption/key ./simplerisk-key-backup`
- **Permissions.** A new, empty named volume gets the right owner from the image. A bind mount, or a volume created before the image had this directory, does not. Fix it once with:

```
docker compose -f stack.yml exec -u root simplerisk chown -R simplerisk:www-data /var/www/simplerisk/includes/Components/Encryption/key
```

## Upgrading

Back up the database and the key directory, change the image tag, then recreate the container **with `-V`**:

```
docker compose -f stack.yml up -d -V simplerisk
```

The image also declares `/var/www/simplerisk` as a volume. Without `-V`, Compose carries the old anonymous volume over to the new container, which then keeps running the **old** application code. `-V` replaces only anonymous volumes, so the named ones are kept. Anything else you changed under `/var/www/simplerisk`, such as installed Extras, is on that anonymous volume too: copy it out first.

Then upgrade the database schema by opening SimpleRisk as an administrator, or set `DB_UPGRADE=automatic`.

### If the Encryption Extra is enabled

Up to release `20261105-001`, the Encryption Extra keeps its key in one file, `extras/encryption/includes/init.php`. That file is on the anonymous volume, so both `-V` and `docker compose down` leave it behind. Releases that manage their own encryption key need it once: the database upgrade copies it to `l1.php` in the key directory, which is what reads your existing encrypted data. Without it that upgrade refuses to run, and data the Extra encrypted cannot be read.

1. **Before using `-V` or `down`**, copy the Extras out and check that the key is in the copy:

   ```
   docker compose -f stack.yml cp simplerisk:/var/www/simplerisk/extras ./simplerisk-extras
   grep -c "ENCODED_KEY', '." ./simplerisk-extras/encryption/includes/init.php
   ```

   It must print `1`. If it prints `0` or an error, stop and find the key before you go on. Store the copy as carefully as the key directory: it holds the key.

2. Recreate the container as above, with `DB_UPGRADE` **not** set. Otherwise the upgrade starts before the key is back.

3. Put the Extras back, owned by the web server user:

   ```
   docker compose -f stack.yml exec simplerisk mkdir -p /var/www/simplerisk/extras
   docker compose -f stack.yml cp ./simplerisk-extras/. simplerisk:/var/www/simplerisk/extras/
   docker compose -f stack.yml exec -u root simplerisk chown -R simplerisk:www-data /var/www/simplerisk/extras
   ```

4. Upgrade the database, then check that the key directory has both `k1.php` and `l1.php`, and back it up:

   ```
   docker compose -f stack.yml exec simplerisk ls -l /var/www/simplerisk/includes/Components/Encryption/key
   ```

### If your `stack.yml` has no `volumes` section

Older copies kept the database on an anonymous volume. Switching to the new file starts MySQL on a new, **empty** volume, so move the data over. Before changing anything, with the old stack running:

```
docker compose -f stack.yml exec mysql sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --no-tablespaces simplerisk' > simplerisk.sql
```

Check that the file is complete (its last line says `Dump completed`). Also copy out the key directory if it has files in it, and any Extras. If the Encryption Extra is enabled, do step 1 of [the section above](#if-the-encryption-extra-is-enabled) now: the next commands replace the volume that holds its key. Then switch to the new `stack.yml`, start it once so that it creates the database and its user, and load the dump:

```
docker compose -f stack.yml up -d -V
docker compose -f stack.yml exec -T mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" simplerisk' < simplerisk.sql
```

Keep the same image version for this step and upgrade afterwards. Extras go back after that upgrade's `-V`, not before it.

## Environment variables

| Variable Name | Default Value | Purpose |
|:-------------:|:-------------:|:--------|
| `DB_SETUP` | `null` (Accepts any value) | The container will start as if the database has not been set up. The valid options here are `automatic` (in case you want the container to configure the database), `automatic-only` (the same as `automatic`, but stops the container after finishing the setup), `delete` (removes the SimpleRisk database and user from MySQL) or `manual` (allows the user to run the manual installation). With `automatic`, a database that is already installed is left as it is and the container just starts, so the variable can stay set; the other values do not have this check |
| `DB_SETUP_USER` | `root` | Used when `DB_SETUP=automatic\|automatic-only\|delete`. User name of database privileged user to install SimpleRisk schema and other components |
| `DB_SETUP_PASS` | `root` (the bundled `stack.yml` ships `simplerisk_setup`) | Used when `DB_SETUP=automatic\|automatic-only\|delete`. Password of the privileged MySQL user used **only** to install the SimpleRisk schema and create the app DB user. In `stack.yml` it is also the bundled MySQL root password; since that MySQL is not exposed outside the stack network, a documented default is used for the zero-config trial. Override it (and `MYSQL_ROOT_PASSWORD` in `stack.yml`) for any non-trial deployment. |
| `DB_SETUP_WAIT` | 20 | Used when `DB_SETUP=automatic\|automatic-only`. Time, in seconds, the application is going to wait to set up the database. Useful if you are deploying the database and SimpleRisk at the same time |
| `DB_UPGRADE` | `null` (Accepts any value) | Run SimpleRisk's release-by-release database **schema upgrade** against an already-installed database (as opposed to `DB_SETUP`, which installs a fresh one), then continue running (`automatic`) or stop the container (`automatic-only`, for a one-shot upgrade job). Uses the `SIMPLERISK_DB_*` application credentials — no privileged user. The structured per-release JSON result is written to the container log, and the container exits non-zero if the upgrade fails. Idempotent — a no-op when the schema is already current |
| `DB_SSL_ENABLED` | `false` (off) | Opt-in, used when `DB_SETUP=automatic\|automatic-only\|delete`. Set to exactly `true` to require TLS on the privileged setup/delete MySQL client connection. When the RDS CA bundle is present (`/etc/ssl/rds/global-bundle.pem`, shipped in the image) the server certificate is also **verified**, chain and host name: `--ssl-mode=VERIFY_IDENTITY --ssl-ca=<bundle> --enable-cleartext-plugin` with Oracle's client, `--ssl-ca=<bundle> --ssl-verify-server-cert` with MariaDB's (the arm64 image: Debian has no MySQL client and Oracle's apt repository has no arm64 packages). Without the bundle, or with `DB_SSL_VERIFY=false`, it encrypts without verifying (`--ssl-mode=REQUIRED --enable-cleartext-plugin`, or `--ssl --skip-ssl-verify-server-cert`). Any other value, or unset, leaves the connection unchanged (plaintext-capable) |
| `DB_SSL_VERIFY` | `true` | Only with `DB_SSL_ENABLED=true`. Set to exactly `false` to stop verifying the server certificate and only encrypt, without rebuilding the image (a rollback switch, not a setting to leave on) |
| `RDS_CA_BUNDLE` | `/etc/ssl/rds/global-bundle.pem` | CA file the setup/delete client verifies the server against. The image ships AWS's RDS global bundle there (114 certificates for every region, pinned by `rds-global-bundle.sha256`; see `.github/workflows/rds-bundle-drift.yml`) |
| `SIMPLERISK_DB_HOSTNAME` | `localhost` | Hostname of the database server |
| `SIMPLERISK_DB_PORT` | 3306 | Port to contact the database |
| `SIMPLERISK_DB_USERNAME` |`simplerisk` | User name to be used to access the SimpleRisk database |
| `SIMPLERISK_DB_PASSWORD` | `simplerisk` | Password to be used to access the SimpleRisk database. If not provided while setting up the database, a random password will be generated and shown on the container logs. It is then kept only in the container's `config.php`, so set this variable if the container will ever be recreated without its old volumes, which includes upgrading it |
| `SIMPLERISK_DB_DATABASE` | `simplerisk` | Database name where all SimpleRisk objects are stored |
| `SIMPLERISK_DB_FOR_SESSIONS` | `true` | Indicator that the application will store all sessions on the configured database |
| `SIMPLERISK_DB_SSL_CERT_PATH` | Empty string (`''`) | Path to the CA file the app uses to contact the database. **Empty means the app connects without TLS** (PDO is given no TLS option). Set it, for example to `/etc/ssl/rds/global-bundle.pem` for RDS, and PDO uses TLS and verifies the chain and the host name; calls the entrypoint makes with the app's own credentials (`MAIL_*` settings) use the same CA |
| `SIMPLERISK_CRON_SETUP` | `enabled` | Install the cron job to run in this Docker container |
| `SIMPLERISK_CSRF_SECRET` | Auto-generated | Override the auto-generated CSRF secret |
| `APACHE_MAX_REQUEST_WORKERS` | Apache default (150) | Maximum number of requests Apache serves at once (a whole number from 1 to 2000). Each request holds a database connection, so set this so that `replicas x APACHE_MAX_REQUEST_WORKERS` stays under the database's `max_connections`, leaving room for the cron jobs and for the second connection used when `SIMPLERISK_DB_FOR_SESSIONS` is `true`. Each worker is a full PHP process, so also keep it within the container's memory limit. It applies to the Apache prefork MPM the image ships with. An invalid value is ignored with a warning in the container log |
| `ADMIN_USERNAME` | — | Username for an initial admin user created once during `DB_SETUP`. Requires `ADMIN_PASSWORD` and `ADMIN_EMAIL`. Skipped if the username already exists |
| `ADMIN_PASSWORD` | — | Password for the initial admin user |
| `ADMIN_EMAIL` | — | Email address for the initial admin user |
| `ADMIN_NAME` | `Administrator` | Display name for the initial admin user |

## Secrets (`_FILE` variables)

To keep credentials out of the container environment (and out of compose files), the following variables can instead be supplied as a path to a file, by appending `_FILE` to the name. This works with Docker secrets (`/run/secrets/<name>`), Kubernetes secret mounts, or any mounted file. The entrypoint reads the file, trailing newlines are stripped, and the `_FILE` variable is removed before Apache starts.

`DB_SETUP_USER`, `DB_SETUP_PASS`, `SIMPLERISK_DB_HOSTNAME`, `SIMPLERISK_DB_PORT`, `SIMPLERISK_DB_USERNAME`, `SIMPLERISK_DB_PASSWORD`, `SIMPLERISK_DB_DATABASE`, `SIMPLERISK_CSRF_SECRET`, `MAIL_USERNAME`, `MAIL_PASSWORD`, `ADMIN_USERNAME`, `ADMIN_PASSWORD`

Setting both `VAR` and `VAR_FILE` is an error, as is a `_FILE` path that is not a readable file; the container exits with a message.

```yaml
services:
  simplerisk:
    image: simplerisk/simplerisk-minimal
    environment:
      - DB_SETUP=automatic
      - DB_SETUP_PASS_FILE=/run/secrets/dbms_root_pass
      - SIMPLERISK_DB_PASSWORD_FILE=/run/secrets/db_pass
    secrets:
      - dbms_root_pass
      - db_pass

secrets:
  dbms_root_pass:
    file: ./dbms_root_pass.txt
  db_pass:
    file: ./db_pass.txt
```

## Mail settings

The following environment variables configure the outbound mail settings stored in the SimpleRisk database (`settings` table). They are applied on every container start, so changing a value and restarting the container is all that is needed to update the configuration. Invalid values are silently skipped with a warning in the container logs.

| Variable Name | Default Value | Purpose |
|:-------------:|:-------------:|:--------|
| `MAIL_TRANSPORT` | — | Transport to use: `smtp` or `sendmail` |
| `MAIL_FROM_EMAIL` | — | Sender email address (must be a valid email) |
| `MAIL_FROM_NAME` | — | Sender display name |
| `MAIL_REPLYTO_EMAIL` | — | Reply-to email address (must be a valid email) |
| `MAIL_REPLYTO_NAME` | — | Reply-to display name |
| `MAIL_HOST` | — | SMTP server hostname |
| `MAIL_PORT` | — | SMTP server port (must be numeric) |
| `MAIL_ENCRYPTION` | — | Encryption method: `none`, `tls`, or `ssl` |
| `MAIL_SMTPAUTH` | — | Whether SMTP authentication is required: `true` or `false` |
| `MAIL_SMTPAUTOTLS` | — | Whether to automatically use TLS: `true` or `false` |
| `MAIL_USERNAME` | — | SMTP authentication username |
| `MAIL_PASSWORD` | — | SMTP authentication password (not applied if empty) |
| `MAIL_PREPEND` | — | Prefix string prepended to all outbound email subjects |
