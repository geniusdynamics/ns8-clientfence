# ns8-clientfence

[ClientFence](https://clientfence.com/) is an open-source billing and client
management platform for hosting businesses: invoices, payments, orders,
domains, hosting accounts and support tickets in one client area. This module
runs it on [NethServer 8](https://github.com/NethServer/ns8-core), with MariaDB,
behind Traefik.

The ClientFence release is shipped inside the module image (there is no
published ClientFence container image). `clientfence-app` runs the same image
with the application entrypoint: `/var/www/html` is a volume, seeded from the
image and kept in step with it at every start, so `config.php` and
`data/uploads` survive while upgrades come with the module.

## Install

Instantiate the module with:

    add-module ghcr.io/geniusdynamics/clientfence:latest 1

The output of the command returns the instance name. Example:

    {"module_id": "clientfence1", "image_name": "clientfence", "image_url": "ghcr.io/geniusdynamics/clientfence:latest"}

## Configure

Let's assume the instance is named `clientfence1`.

The first configuration also runs ClientFence's own web installer, so the
installer is never left open to the network. Set the administrator account
(used only once, to create the first user) together with the public hostname:

    api-cli run configure-module --agent module/clientfence1 --data - <<EOF
    {
      "host": "clientfence.example.org",
      "http2https": true,
      "lets_encrypt": false,
      "admin_name": "Administrator",
      "admin_email": "admin@example.org",
      "admin_password": "Choose-a-long-password1"
    }
    EOF

The administrator password needs at least 8 characters, with a number, a
lowercase and an uppercase letter.

The above command:

- starts and configures the ClientFence instance
- configures a Traefik virtual host for it
- creates the first ClientFence administrator

Without the administrator fields (or if they are refused) the web installer at
`https://<host>/install/` stays available. Run it before anything else: until
it is finished, anyone who can reach the address could set up ClientFence.

Scheduled tasks (`cron.php`) run every 5 minutes from a systemd timer,
`clientfence-cron.timer`.

Do not use ClientFence's own updater (System -> Update): updates come with the
NS8 module.

## Get the configuration

    api-cli run get-configuration --agent module/clientfence1

`installed` tells whether ClientFence's installer has been completed.

## Uninstall

    remove-module --no-preserve clientfence1

## Update

    api-cli run update-module --data '{"module_url":"ghcr.io/geniusdynamics/clientfence:latest","instances":["clientfence1"],"force":true}'

## Backup and restore

Backed up: the database dump (`state/clientfence.sql`), the generated
passwords (`state/passwords.env`) and the application volume
(`volumes/clientfence-app`), which holds `config.php` (the application secret,
not in the database backups) and the uploads under `data/`.

## Debug

- The module runs under an agent that initiates a lot of environment variables
  (in `/home/clientfence1/.config/state`); verify them on the root terminal:

      runagent -m clientfence1 env

- Become runagent for testing scripts:

      runagent -m clientfence1

- Inspect the containers:

      podman ps
      podman exec clientfence-app env
      podman exec -ti clientfence-app sh

## Testing

Test the module using the `test-module.sh` script:

    ./test-module.sh <NODE_ADDR> ghcr.io/geniusdynamics/clientfence:latest

The tests are made using [Robot Framework](https://robotframework.org/).

## UI translation

Translated with [Weblate](https://hosted.weblate.org/projects/ns8/).

To setup the translation process:

- add [GitHub Weblate app](https://docs.weblate.org/en/latest/admin/continuous.html#github-setup) to your repository
- add your repository to [hosted.weblate.org](https://hosted.weblate.org) or ask a NethServer developer to add it to the ns8 Weblate project
