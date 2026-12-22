# Home lab

One Compose project runs four services by default. Pi-hole is optional.
The examples assume a Linux server with SSH, Docker Engine, the Compose
plugin, Git and OpenSSL. Replace user@server with your SSH destination.

## Deploy with Git

Keep Compose definitions, setup scripts and .env.example templates in Git.
Commit and push changes from your development machine. Run setup and Docker
commands only on the server. Credentials stay in ignored .env files there,
and application data lives in Docker volumes outside the checkout.

On the server, clone once using the repository URL from
`git remote get-url origin` on your development machine. If you already
have a clone, enter that directory and run `git pull --ff-only` instead.

```sh
git clone "REPLACE_WITH_REPOSITORY_URL" ~/homelab
cd ~/homelab
sh setup.sh
```

Review the generated settings before starting services.

```sh
docker compose pull
docker compose up -d --wait
docker compose ps
```

### Apply subsequent changes on the server

After pushing changes, run these commands in the server checkout.
Compare changed templates with your local settings and merge new keys
manually. Setup never replaces existing credentials.

```sh
git pull --ff-only
sh setup.sh
docker compose pull
docker compose up -d --wait
docker compose ps
```

If Pi-hole is enabled, add `--profile dns` after `docker compose` for
pull and up. Git updates the project files. Compose pulls the images
and recreates services whose configuration or image changed.

Setup creates missing .env files, preserves existing ones and validates
all five services. Review the root .env for image tags and DNS settings.
Adjust TZ in homeassistant/.env and pihole/.env for your home.
Run Compose commands on the server in ~/homelab. If a pull fails, check
the tag and CPU architecture for that image before starting it.
Use `docker compose logs --tail 100 SERVICE` to investigate startup issues.
Logs and full Compose configuration can contain credentials.

## Connect from your Mac

Keep this SSH session open while using the services. Omit forwards you
don't need, especially if another local application uses that port.

```sh
ssh -N -o ExitOnForwardFailure=yes \\
  -L 8123:127.0.0.1:8123 -L 3000:127.0.0.1:3000 \\
  -L 2222:127.0.0.1:2222 -L 8888:127.0.0.1:8888 \\
  -L 5432:127.0.0.1:5432 -L 8080:127.0.0.1:8080 user@server
```

| Service | Address on your Mac | First use |
| --- | --- | --- |
| Home Assistant | http://localhost:8123 | Create the owner account. Bridge networking can limit automatic discovery. Add devices by IP if needed. |
| Gitea | http://localhost:3000 | Complete setup with SQLite and create an administrator. Add your SSH public key for Git on port 2222. |
| JupyterLab | http://localhost:8888/lab | Use the token in the server's jupyterlab/.env. Save work under /home/jovyan. |
| PostgreSQL | 127.0.0.1 port 5432 | Use database homelab and the initial administrator credentials in postgres/.env. Create a limited role for notebooks. |
| Pi-hole | http://localhost:8080/admin/ | Start the dns profile first. Use the password in pihole/.env. |

JupyterLab can reach PostgreSQL at `postgres:5432` on their shared network.
Gitea keeps its own SQLite database so experiments can run independently.
The tunnel makes localhost Git URLs work on your Mac. Other clients need
their own tunnel or a separately configured LAN endpoint.

## Test DNS before changing the router

On the server, start Pi-hole and check both transports with dig.

```sh
docker compose --profile dns up -d --wait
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

- Run `docker compose --profile dns stop` to stop everything while keeping
  containers and named volumes. Use the original startup command to resume,
  adding `--profile dns` before `up` if using Pi-hole.
- Before upgrades, back up the server's .env files privately. Run
  `docker compose exec -T postgres pg_dumpall -U postgres > ~/homelab.sql`
  with restrictive file permissions. Stop services before taking filesystem
  snapshots of the named volumes. Keep copies off-host and test restores.
- Record working image digests with `docker compose images` and
  `docker image inspect`. Pin Jupyter to a tested tag after the first pull.
  Review release notes, change tags, validate with `sh setup.sh`, then pull
  and start again. PostgreSQL stays on major version 17 pending a planned migration.
- PostgreSQL reads initialization credentials only on an empty volume.
  Rotate existing passwords inside PostgreSQL and update the matching file.
  Avoid `docker compose down -v` because it deletes project volumes.

## Image references

- [Home Assistant Container](https://www.home-assistant.io/installation/linux/)
- [Gitea Docker installation](https://docs.gitea.com/installation/install-with-docker/)
- [Jupyter Docker Stacks](https://jupyter-docker-stacks.readthedocs.io/en/latest/using/common.html)
- [PostgreSQL image](https://hub.docker.com/_/postgres)
- [Pi-hole Docker configuration](https://docs.pi-hole.net/docker/)
