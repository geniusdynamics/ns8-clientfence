# Operations

## Install

```bash
add-module ghcr.io/geniusdynamics/clientfence:latest 1
```

## Configure

```bash
api-cli run configure-module --agent module/clientfence1 --data - <<EOF
{
  "host": "clientfence.example.org",
  "http2https": true,
  "lets_encrypt": true,
  "admin_name": "Administrator",
  "admin_email": "admin@example.org",
  "admin_password": "..."
}
EOF
```

The administrator fields are used once, by ClientFence's installer, to create
the first user. The installer then stops accepting requests.

## Update

Updates come through the Software Center. ClientFence is bundled in the
module image, so a module update carries the new ClientFence release
(`CLIENTFENCE_VERSION`). Take a backup before updating.

## Backup and restore

Enable the instance in the cluster backup. The backup holds the environment
files, the database volume and the uploads. Restore from the cluster backup
page; after a restore, sign in once and check the client area.

## Troubleshooting

```bash
runagent -m clientfence1 systemctl --user status clientfence
runagent -m clientfence1 podman ps -a
runagent -m clientfence1 podman logs clientfence-app --tail 100
journalctl --user -M clientfence1@ -u clientfence-app -n 100
```
