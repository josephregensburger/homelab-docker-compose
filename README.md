# Home lab

One Compose project runs Home Assistant, Gitea, JupyterLab, Pi-hole,
OpenProject and a shared PostgreSQL server.
The examples assume a Linux server with SSH, Docker Engine, the Compose
plugin, Git and OpenSSL. Replace user@server with your SSH destination.

## Deploy with Git

Keep Compose definitions, setup scripts and the root `.env.example` template in Git.
Commit and push changes from your development machine. Run setup and Docker
commands only on the server. Credentials stay in the ignored root `.env` file there,
and application data lives in Docker volumes outside the checkout.

On the server, clone once using the repository URL from
`git remote get-url origin` on your development machine. If you already
have a clone, enter that directory and run `git pull --ff-only` instead.

```sh
git clone "REPLACE_WITH_REPOSITORY_URL" ~/homelab
cd ~/homelab
sh setup.sh
```

Review the generated settings before starting services. Use fresh volumes
for this installation (see [Shared PostgreSQL setup](#shared-postgresql-setup)).

```sh
docker compose pull
docker compose up -d --wait
docker compose ps
```

### Apply subsequent changes on the server

After pushing changes, run these commands in the server checkout.
After pulling, compare `.env.example` with the server's root `.env` and
merge new keys before running setup. Setup preserves an existing file.

```sh
git pull --ff-only
sh setup.sh
docker compose pull
docker compose up -d --wait
docker compose ps
```

Git updates the project files. Compose pulls the images
and recreates services whose configuration or image changed.

Setup creates the root `.env` if missing, generates separate secrets on
creation and validates the Compose configuration. Review image tags, DNS settings
and the shared `TZ` for Home Assistant and Pi-hole in that file.
Run Compose commands on the server in ~/homelab. If a pull fails, check
the tag and CPU architecture for that image before starting it.
Use `docker compose logs --tail 100 SERVICE` to investigate startup issues.
Logs and full Compose configuration can contain credentials.

## Connect from your Mac

Keep this SSH session open while using the services. Omit forwards you
don't need, especially if another local application uses that port.

```sh
ssh -N -o ExitOnForwardFailure=yes \
  -L 8123:127.0.0.1:8123 -L 3000:127.0.0.1:3000 \
  -L 2222:127.0.0.1:2222 -L 8888:127.0.0.1:8888 \
  -L 5432:127.0.0.1:5432 -L 8080:127.0.0.1:8080 \
  -L 8881:127.0.0.1:8881 user@server
```

| Service | Address on your Mac | First use |
| --- | --- | --- |
| Home Assistant | http://localhost:8123 | Create the owner account. Bridge networking can limit automatic discovery. Add devices by IP if needed. |
| Gitea | http://localhost:3000 | Confirm PostgreSQL at `postgres:5432` and create an administrator. Add your SSH public key for Git on port 2222. |
| JupyterLab | http://localhost:8888/lab | Use `JUPYTER_TOKEN` from the server's root `.env`. Save work under /home/jovyan. |
| PostgreSQL | 127.0.0.1 port 5432 | Use database homelab and the initial administrator credentials in the root `.env`. Create a limited role for notebooks. |
| Pi-hole | http://localhost:8080/admin/ | Use `FTLCONF_webserver_api_password` from the root `.env`. |
| OpenProject | http://localhost:8881 | Wait for the database seeder to finish before signing in. |

JupyterLab can reach PostgreSQL at `postgres:5432` on their shared network.
Grant that role CONNECT on `homelab` and the schema privileges it needs.

The tunnel makes localhost Git URLs work on your Mac. Other clients need
their own tunnel or a separately configured LAN endpoint.

## OpenProject

The proxy listens on `127.0.0.1:8881` with the settings in `.env.example`.
If you change `OPENPROJECT_PORT`, use the same port on both sides of the
SSH forward and in your browser. Pi-hole uses port 8080.

When adding OpenProject to an existing installation, copy the OpenProject
settings from `.env.example` into `.env`. For each missing secret
(`OPENPROJECT_SECRET_KEY`, `OPENPROJECT_POSTGRES_PASSWORD` and
`OPENPROJECT_HOCUSPOCUS_KEY`), run `openssl rand -hex 32` separately and
use the output in place of `GENERATE_SECRET`. Keep existing values.
OpenProject and Hocuspocus share the same `OPENPROJECT_HOCUSPOCUS_KEY`.

OpenProject uses its own PostgreSQL 18 instance (`openproject-db`).
The shared server backup excludes this database. Back up
`openproject_pgdata` and `openproject_assets` together while the stack
is stopped. Changing `OPENPROJECT_POSTGRES_PASSWORD` in `.env` alone
does not update the password in an existing database.

To check first startup, run `docker compose ps -a openproject-seeder`.
An exit code of 0 means seeding succeeded. If it keeps restarting, run
`docker compose logs --tail 100 openproject-seeder openproject-db`.

## Shared PostgreSQL setup

### LAN access

Compose mounts `postgres/pg_hba.conf` for both new and existing volumes.
TCP connections from `192.168.0.0/16` and directly connected container
subnets require SCRAM passwords. Database permissions still apply.

The default `POSTGRES_IP=127.0.0.1` keeps the published port local.
For LAN access, restrict the published port to trusted clients at the host
firewall, then set `POSTGRES_IP` in `.env` to the server's LAN address
and run `docker compose up -d --wait postgres`. Docker can forward traffic
through a gateway, so PostgreSQL may see the gateway as the client.
Use the LAN address instead of 127.0.0.1 in the PostgreSQL SSH forward
above if you change the binding. SCRAM authenticates users but does not
encrypt the session. Use the SSH tunnel for encrypted access.

### First startup

Use fresh volumes for this setup. To keep an experimental stack intact,
stop it to free the ports and use a new Compose project name (for example,
`docker compose -p homelab-fresh up -d --wait`). Use the same project name
for subsequent commands. Existing SQLite data is not migrated.

On an empty PostgreSQL volume, `postgres/init/01-apps.sql` creates separate
login roles and databases for Gitea and Home Assistant Recorder. Both apps
wait for PostgreSQL. Keep database names and role names distinct within
each group. Use URL-safe values for Home Assistant credentials, such as
the generated hex passwords. Changing `.env` alone does not rotate passwords.

The `ha-init` service copies the starter configuration into `ha_config`
only when configuration.yaml is absent. Edit the volume copy after first
startup. Back up this volume and `git_data` alongside PostgreSQL.

After onboarding, check for both applications in the connection list.

```sh
docker compose exec postgres psql -U postgres -d homelab -c 'SELECT DISTINCT datname, usename FROM pg_stat_activity WHERE backend_type = $$client backend$$;'
```

## Test DNS before changing the router

On the server, check both transports with dig.

```sh
dig @127.0.0.1 -p 5354 example.org
dig +tcp @127.0.0.1 -p 5354 example.org
```

Confirm both queries return answers and appear in Pi-hole's query log.
For household use, reserve a LAN IP for the server, check that TCP and UDP
port 53 are available on that address, and restrict DNS access to trusted
LAN clients. Set DNS_BIND_IP to that IP and DNS_PORT to 53 in the server's
root .env. Run `docker compose up -d --wait pihole`. Test with
`dig @SERVER_LAN_IP example.org` from a second device before advertising
that address via DHCP. Record the old DNS settings for rollback.
The admin page remains on the SSH tunnel.

## Maintain the stack

- Run `docker compose stop` to stop everything while keeping
  containers and named volumes. Run `docker compose up -d --wait` to resume.
- Before upgrades, back up the server's root `.env` file privately. Run
  `docker compose exec -T postgres pg_dumpall -U postgres > ~/homelab.sql`
  with restrictive file permissions. Stop services before taking filesystem
  snapshots of the named volumes. Keep copies off-host and test restores.
- Record working image digests with `docker compose images` and
  `docker image inspect`. Pin Jupyter to a tested tag after the first pull.
  Review release notes, change tags, validate with `sh setup.sh`, then pull
  and start again. The shared PostgreSQL server stays on major version 17 pending a planned migration.
- PostgreSQL reads initialization credentials only on an empty volume.
  Rotate passwords inside PostgreSQL and update the corresponding keys in `.env`.
  Avoid `docker compose down -v` because it deletes project volumes.

## Image references

- [Home Assistant Container](https://www.home-assistant.io/installation/linux/)
- [Gitea Docker installation](https://docs.gitea.com/installation/install-with-docker/)
- [Jupyter Docker Stacks](https://jupyter-docker-stacks.readthedocs.io/en/latest/using/common.html)
- [PostgreSQL image](https://hub.docker.com/_/postgres)
- [Pi-hole Docker configuration](https://docs.pi-hole.net/docker/)
