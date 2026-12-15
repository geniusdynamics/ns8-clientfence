# Architecture

`ns8-clientfence` runs [ClientFence](https://clientfence.com/) on NethServer 8.

## Containers

| Container | Image | Role |
| :--- | :--- | :--- |
| `clientfence-app` | `ghcr.io/geniusdynamics/clientfence` | ClientFence (PHP/Apache), shipped inside the module image together with its frontend |
| `mariadb-app` | `docker.io/mariadb` | ClientFence's database |

The two containers share one rootless Podman pod. The pod publishes the
dashboard port on `127.0.0.1` only; NS8 Traefik exposes it on the configured
host with an optional Let's Encrypt certificate.

## State

Everything lives in the module user's home and is listed in
`imageroot/etc/state-include.conf`: the environment files (0600), the
MariaDB data volume and ClientFence's uploads. The first configuration runs
ClientFence's own web installer, so the installer is never reachable from
the network.

## Update

ClientFence is bundled in the module image: an update replaces the image and
the application version with it (`CLIENTFENCE_VERSION` in
`build-images.sh`). The application files in the volume are kept in step with
the image at every start; `config.php` and `data/uploads` survive.

## Security

- Rootless Podman, one Linux user per instance.
- Internal ports bound to loopback; only the dashboard route is public.
- Secrets in 0600 files, never in Redis or on a command line.
