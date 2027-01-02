# Home lab

One Compose project runs seven long-running services by default.
The `cpu` and `gpu` profiles each add Ollama and Open WebUI.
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

## Service access points

On first run, `setup.sh` copies the addresses and ports from `.env.example`
into `.env`. All services bind to the server's loopback address by default.
Use the addresses below on the server or through the [Mac SSH tunnel](#connect-from-your-mac).
If you changed the bindings, check `docker compose ps` on the server for
the published addresses and adjust the tunnel destinations accordingly.

| Service | Default address | First use |
| --- | --- | --- |
| Home Assistant | http://localhost:8123 | Create the owner account. Bridge networking can limit automatic discovery. Add devices by IP if needed. |
| Gitea | http://localhost:3000 | Confirm PostgreSQL at `postgres:5432` and create an administrator. |
| Gitea SSH | `ssh://git@localhost:2222/OWNER/REPO.git` | Add your SSH public key in Gitea and substitute the repository owner and name. |
| JupyterLab | http://localhost:8888/lab | Use `JUPYTER_TOKEN` from the server's root `.env`. Save work under /home/jovyan. |
| PostgreSQL | `127.0.0.1:5432` | Use database homelab and the initial administrator credentials in the root `.env`. Create a limited role for notebooks. |
| Pi-hole admin | http://localhost:8080/admin/ | Use `FTLCONF_webserver_api_password` from the root `.env`. |
| Pi-hole DNS | `127.0.0.1:53` (TCP and UDP) | [Test on the server](#test-dns-before-changing-the-router). The SSH command below omits DNS. |
| Minecraft | `localhost:25565` | Enter this address in the Java Edition multiplayer client. |
| Kokoro TTS | [Web player](http://localhost:8880/web) · [API docs](http://localhost:8880/docs) | Use `http://localhost:8880/v1` as the OpenAI-compatible API base URL. |

### Optional AI services

Choose one profile on the server. Both use the same host ports.

```sh
docker compose --profile cpu up -d --wait
# For GPU acceleration, use this command instead
docker compose --profile gpu up -d --wait
```

| Service | Default address | First use |
| --- | --- | --- |
| Open WebUI | http://localhost:3040 | Create an account in the browser. |
| Ollama API | http://localhost:11434 | Run `curl http://localhost:11434/api/tags` to list installed models. |

### Connect from your Mac

Keep this SSH session open while using the services. Omit forwards you
don't need, including the last two if neither AI profile is running.

```sh
ssh -N -o ExitOnForwardFailure=yes \
  -L 8123:127.0.0.1:8123 -L 3000:127.0.0.1:3000 \
  -L 2222:127.0.0.1:2222 -L 8888:127.0.0.1:8888 \
  -L 5432:127.0.0.1:5432 -L 8080:127.0.0.1:8080 \
  -L 25565:127.0.0.1:25565 -L 8880:127.0.0.1:8880 \
  -L 3040:127.0.0.1:3040 -L 11434:127.0.0.1:11434 \
  user@server
```

JupyterLab can reach PostgreSQL at `postgres:5432` on their shared network.
Grant the notebook role CONNECT on `homelab` and the schema privileges it needs.

The tunnel makes localhost Git URLs work on your Mac. Other clients need
their own tunnel or a separately configured LAN endpoint.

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
dig @127.0.0.1 -p 53 example.org
dig +tcp @127.0.0.1 -p 53 example.org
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
  and start again. PostgreSQL stays on major version 17 pending a planned migration.
- PostgreSQL reads initialization credentials only on an empty volume.
  Rotate passwords inside PostgreSQL and update the corresponding keys in `.env`.
  Avoid `docker compose down -v` because it deletes project volumes.

## Image references

- [Home Assistant Container](https://www.home-assistant.io/installation/linux/)
- [Gitea Docker installation](https://docs.gitea.com/installation/install-with-docker/)
- [Jupyter Docker Stacks](https://jupyter-docker-stacks.readthedocs.io/en/latest/using/common.html)
- [PostgreSQL image](https://hub.docker.com/_/postgres)
- [Pi-hole Docker configuration](https://docs.pi-hole.net/docker/)
