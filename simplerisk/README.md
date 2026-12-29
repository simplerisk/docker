# SimpleRisk

Over the past several years, SimpleRisk has become the gold standard for the simplest, most effective, and affordable risk management tool on the market. Our award winning enterprise risk management solution was designed specifically for security professionals burdened by the cumbersome, time consuming, manual process of using spreadsheets and documents to perform risk management.

With a wealth of risk management functionality already in place, SimpleRisk has turned its attention to governance and compliance, as there were some major pieces of the "GRC"​ toolset that were missing - until now.

By adding governance and compliance to the risk management component, SimpleRisk has instantly become the industry’s first GRC solution to combine simplicity and effectiveness, with affordability. In addition to its wealth of risk management capabilities, with SimpleRisk GRC, you now have the ability to define:

· All of your control frameworks such as NIST, HIPAA, PCI, and others

· Controls for risk mitigation

· Tests for all controls and initiate audit at framework, control, or individual test levels

Combining simplicity, visibility, and clarity into SimpleRisk GRC enables organizations to focus on the end game – tracking and monitoring the elements of governance, risk, and compliance to effectively carry out mitigation efforts.

We invite you to visit our website - www.simplerisk.com - and register for a free trial to see firsthand how SimpleRisk delivers clarity and simplicity to risk management.

SimpleRisk – Transforming Risk Management. Simple. Effective. Affordable.

## Build

To build this image, run the following commands:

```
# From the root directory of the repository
cd simplerisk
VERSION=ubuntu-version # Can be jammy
docker build -t simplerisk/simplerisk -f $VERSION/Dockerfile . 
```

## Run

To run the container in standalone mode, execute the command:

```
docker run --name simplerisk -d -p 80:80 -p 443:443 simplerisk/simplerisk
```

### Encryption key

Releases that manage their own encryption key keep it in `/var/www/simplerisk/includes/Components/Encryption/key`. It is not in a database dump, and encrypted data cannot be read without it. Back it up whenever you back up the database, and store the two apart:

```
docker cp simplerisk:/var/www/simplerisk/includes/Components/Encryption/key ./simplerisk-key-backup
```

Up to release `20261105-001`, the Encryption Extra keeps its key in `extras/encryption/includes/init.php` instead. If the Extra is enabled, copy that file out **before** you replace the container, and check the copy:

```
docker cp simplerisk:/var/www/simplerisk/extras/encryption/includes/init.php ./init.php
grep -c "ENCODED_KEY', '." ./init.php
```

It must print `1`. In the new container, restore the database and the Extras, then put the file back **before** you run the SimpleRisk database upgrade. The upgrade copies this key to `l1.php` in the key directory, which is what reads your existing encrypted data; without it, the upgrade refuses to run:

```
docker cp ./init.php simplerisk:/var/www/simplerisk/extras/encryption/includes/init.php
docker exec simplerisk chown www-data:www-data /var/www/simplerisk/extras/encryption/includes/init.php
```

This image keeps the application, its configuration and the database in one container. If you plan to upgrade by replacing the container, use [`simplerisk-minimal`](../simplerisk-minimal) and its `stack.yml`, which keep the database and the key on their own volumes.
