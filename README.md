# 📦 Minecraft Backup

*A robust, automated Minecraft backup system powered by Docker and GitHub.*

This repository — **[danieltorquatof/minecraft-backup](https://github.com/danieltorquatof/minecraft-backup)** — provides a fully automated backup workflow for Minecraft Java Edition servers running inside Docker — either the official Java server or [Horizon](https://gitlab.com/horizon-rust/horizon), the community rewrite of Minecraft 26.3 in Rust.
It integrates Git versioning, GitHub remote storage, periodic world saves, structured logging, and graceful shutdown procedures.

The Java image is built on top of the official [`itzg/minecraft-server`](https://docker-minecraft-server.readthedocs.io/en/latest/) image (Java 25 by default); the Horizon image runs the latest Horizon release (see [🦀 Horizon](#-horizon-minecraft-263-in-rust)). Both share the same custom entrypoint, which restores the world at startup, backs it up periodically, and takes a final backup on shutdown.

---

## ✨ Key Features

* **Automated World Backups**
  Saves your Minecraft world at regular intervals using Git commits.

* **GitHub Integrated Storage**
  Pushes backups to a private or public GitHub repository (or any Git remote).

* **Consistent Snapshots**
  Automatic saving is paused (`save-off` / `save-all flush`) while files are staged, so a backup never captures a half-written region file.

* **Graceful Shutdown Protection**
  On `docker compose stop` / `down`, the server is stopped cleanly first, then a final backup is committed and pushed.

* **Safe Credentials**
  The GitHub token is only kept in memory: it is never written to the repository config, remote URL or logs.

* **Fully Compatible with Official Image Environment Variables**
  You can configure the server using any variables supported by the original Docker image.

* **Java or Horizon (Rust)**
  The same backups work with the Java server and with Horizon. Both use the vanilla world format, so one backup repository can move from one server to the other.

---

## 📋 Requirements

* Linux, macOS or Windows (WSL 2) with **Docker Engine 23+** (BuildKit) and the **Docker Compose v2** plugin (`docker compose`).
* A GitHub account and an empty repository for the backups.
* About 4 GB of free RAM for the server (configurable with `MEMORY`).

---

## 📁 Project Structure

```bash
.
├── .github/workflows/ci.yml   # ShellCheck, Hadolint, compose validation, image builds and a Horizon smoke test
├── docker-compose.yml         # Java server (itzg/minecraft-server)
├── docker-compose.horizon.yml # Horizon server (Rust)
├── Dockerfile                 # Java image
├── Dockerfile.horizon         # Horizon image
├── entrypoint.sh              # Startup → periodic loop → graceful shutdown
├── .env.example               # Java settings
├── .env.horizon.example       # Horizon settings
├── build
│   └── fetch-horizon.sh       # Downloads and verifies a Horizon release (Horizon image build only)
├── scripts
│   ├── autosave.sh            # Periodic backup (can also be run by hand)
│   ├── healthcheck.sh         # Docker health check of the Horizon image
│   ├── init.sh                # Restores/clones the world before the server starts
│   └── shutdown.sh            # Final backup after the server stops
└── utils
    ├── common.sh              # Shared configuration and git helpers
    ├── horizon.sh             # Horizon setup: server.toml, world name, game files
    ├── log.sh                 # Logging to stdout and ./logs
    ├── saveWorld.sh           # Flush → commit → push
    └── server.sh              # Server backend: start, console commands, online check (Java or Horizon)
```

Inside the image, everything is installed under `/opt/minecraft-backup/`.

---

## 🚀 How to Run the Project

### 1. Clone the repository

```bash
git clone https://github.com/danieltorquatof/minecraft-backup.git
cd minecraft-backup
```

### 2. Create your `.env` file

```bash
cp .env.example .env
```

Then edit `.env` and fill in the required variables (see next section).

### 3. Build and start the container

```bash
docker compose up -d --build
```

The Minecraft server will start, periodic backups will be scheduled, and logs will be written to `./logs`. Follow them with:

```bash
docker compose logs -f
```

> By starting the server you accept the [Minecraft EULA](https://www.minecraft.net/eula) (`EULA=TRUE` in `docker-compose.yml`).

---

## 📝 Required Pre-Execution Steps

### ✅ 1. Create a new (empty) GitHub repository

This repository will store your automatic world backups. A **private** repository is recommended.

Official guide:
🔗 [Creating a new repository](https://docs.github.com/en/repositories/creating-and-managing-repositories/creating-a-new-repository)

Put the repository **name only** (not the full URL) in your `.env`. It is also used as the world folder name (`LEVEL`):

```Dotenv
REPO_NAME=MyMinecraftWorld
```

### ✅ 2. Create a GitHub *Personal Access Token*

This token is used for pushing commits from inside the container to your GitHub repository.

Official guide:
🔗 [Managing your personal access tokens](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens)

Recommended: a **fine-grained token** restricted to the backup repository, with the **Contents: Read and write** permission. A classic token with the `repo` scope also works.

```Dotenv
GITHUB_USER=your_github_username
GITHUB_TOKEN=your_token_here
```

### ✅ 3. Review the remaining variables

| Variable              | Default                | Description                                                                                          |
| --------------------- | ---------------------- | ---------------------------------------------------------------------------------------------------- |
| `GITHUB_USER`         | —                      | **Required.** Owner of the backup repository.                                                        |
| `GITHUB_TOKEN`        | —                      | **Required.** Token with write access to the backup repository.                                      |
| `REPO_NAME`           | —                      | **Required.** Backup repository name and world folder name.                                          |
| `PERIODIC_INTERVAL`   | `15`                   | Minutes between automatic backups.                                                                   |
| `GIT_AUTHOR_NAME`     | `Minecraft Autosave`   | Name used in backup commits.                                                                         |
| `GIT_AUTHOR_EMAIL`    | `minecraft-autosave@localhost` | E-mail used in backup commits.                                                               |
| `GIT_REMOTE_URL`      | `https://github.com/$GITHUB_USER/$REPO_NAME.git` | Use any other Git remote (GitLab, Gitea, a local bare repo…).              |
| `GIT_BRANCH`          | `main`                 | Branch used when the backup repository is created from scratch.                                      |
| `MC_IMAGE_TAG`        | `java25`               | Base image tag. Use `java21`, `java17` or `java8` for older Minecraft/modded versions.                |
| `MC_HOST_PORT`        | `25565`                | Host port players connect to.                                                                        |
| `MEMORY`              | `4G`                   | Java heap size.                                                                                      |
| `TYPE` / `VERSION`    | `VANILLA` / `LATEST`   | Server type and Minecraft version.                                                                   |
| `SEED`                | random                 | World seed (only used when the world is first created).                                              |
| `RCON_PASSWORD`       | random on each start   | RCON password. Leave it unset unless you need to connect with an external RCON client.               |

Any other [variable of the official image](https://docker-minecraft-server.readthedocs.io/en/latest/variables/) (`MOTD`, `MAX_PLAYERS`, `OPS`, `WHITELIST`, …) can be added to `.env` as usual.

---

## ▶️ How the System Works

### 🔹 On Startup (`init.sh`)

* Ownership of `/data` and the world folder is handed to the server user (UID/GID `1000` by default).
* If the remote repository has backups, it is cloned — or, if it was already cloned, updated with `git pull --ff-only`.
* If the remote repository is empty, a new local repository is prepared and the server generates a new world inside it.
* If a local world exists **without** backup history but the remote has one, the local folder is kept as `data/<REPO_NAME>.local-<timestamp>` and the remote world is restored.

### 🔹 During Gameplay (`autosave.sh`)

Every `PERIODIC_INTERVAL` minutes, while the server is online:

1. Players are notified (`📂 Backup started!`).
2. `save-off` + `save-all flush` write everything to disk and pause automatic saving.
3. Changes are staged with `git add`, then `save-on` is restored.
4. A commit is created (only when something changed) and pushed to GitHub.
5. Players are notified (`📁 Backup completed!`, or a warning if the upload failed).

### 🔹 On Shutdown (`shutdown.sh`)

1. The container receives `SIGTERM` (`docker compose stop`/`down`/`restart`).
2. The Minecraft server is stopped gracefully and saves the world.
3. A final commit is created and pushed.

`docker-compose.yml` sets `stop_grace_period: 3m` so Docker does not kill the container in the middle of this process. The same final backup runs if the server stops on its own (e.g. `/stop` in game).

---

## 🦀 Horizon (Minecraft 26.3 in Rust)

[Horizon](https://gitlab.com/horizon-rust/horizon) is a community rewrite of Minecraft: Java Edition 26.3 in Rust. Vanilla Java clients can join it, and it reads and writes vanilla worlds. `Dockerfile.horizon` downloads a Horizon release from `dl.playhorizon.dev`, as Horizon's own install script does — the signed releases list is checked against Horizon's release key and the archive against the SHA-256 it pins — and runs it with the same Git backups.

> Horizon is young and changes every day. By default the image is built with the newest Nightly, picked again on every `--build`; the build log and `/opt/horizon/HORIZON_RELEASE` say which one. Set `HORIZON_VERSION` to a listed tag to stay on one, but Horizon only keeps its latest few Nightlies, so a pinned tag stops building after a few weeks (an image already built keeps working). Keep a copy of your world before rebuilding. Only **Linux x86_64** builds are published, so the image doesn't run on ARM (Raspberry Pi, Apple Silicon without emulation).

### 1. Prepare the game files

Horizon needs files derived from **your own copy of Minecraft 26.3**; they are never downloaded for you nor included in the image. Prepare them once with the Horizon launcher (**Prepare** button) or with `horizon-prepare --prepare --server-jar server.jar` ([Horizon's hosting guide](https://gitlab.com/horizon-rust/horizon/-/blob/main/docs/hosting.md)). The result is a `26.3` folder holding `horizon-resources.json`. The files are tied to the Horizon release that prepared them: prepare them with the same release the image is built with (see [Updating Horizon](#updating-horizon)). The sounds are not needed by the server.

Then either:

* set `HORIZON_RESOURCES_DIR` to that folder — it is mounted read-only — or
* put a `.zip`/`.tar.gz` of it somewhere only you can reach and set `HORIZON_RESOURCES_URL`. It is downloaded once into `data/resources/`; delete that folder to download it again.

### 2. Configure and start

```bash
cp .env.horizon.example .env
docker compose -f docker-compose.horizon.yml up -d --build
```

Fill in the same backup variables as for Java (`GITHUB_USER`, `GITHUB_TOKEN`, `REPO_NAME`, …), plus:

| Variable                  | Default               | Description                                                                                 |
| ------------------------- | --------------------- | ------------------------------------------------------------------------------------------- |
| `HORIZON_EULA`            | —                     | **Required.** `true` accepts the [Minecraft EULA](https://aka.ms/MinecraftEULA).            |
| `HORIZON_RESOURCES_DIR`   | —                     | Prepared 26.3 folder on the host (this or `HORIZON_RESOURCES_URL` is required).             |
| `HORIZON_RESOURCES_URL`   | —                     | Archive of the prepared folder, downloaded on the first start.                              |
| `HORIZON_VERSION`         | `latest`              | Horizon release the image is built with: `latest` or a tag from the [releases list](https://dl.playhorizon.dev/dist/releases.json) (e.g. `nightly-2026-12-06-11cd443`). |
| `HORIZON_ONLINE`          | `true`                | Check accounts with Mojang (first start only).                                              |
| `HORIZON_WHITELIST`       | `false`               | Turn the whitelist on (first start only).                                                   |
| `HORIZON_PLAYERS` / `HORIZON_OP` | —              | Whitelisted players (comma-separated) and the operator (first start only).                  |
| `HORIZON_SEED`            | random                | World seed (first start only).                                                              |
| `HORIZON_BUILTIN_BACKUPS` | `false`               | Keep Horizon's own zip backups (`data/backups/`) besides the Git ones.                      |
| `MC_HOST_PORT`            | `25565`               | Host port players connect to.                                                               |

The `HORIZON_*` server settings are only read on the first start, to write `data/server.toml`; edit that file afterwards (or run `docker compose -f docker-compose.horizon.yml exec horizon horizon-server --dir /data config set KEY=VALUE`). Two settings are enforced on every start: `world.name` is always `REPO_NAME`, and Horizon's own backups are turned off unless `HORIZON_BUILTIN_BACKUPS=true`, since they also pause saving.

### How it differs from the Java image

* Console commands (`save-off`, `save-all flush`, `tellraw`…) go through `horizon-server cmd`, Horizon's local control API, so RCON is not needed.
* `docker compose stop` makes Horizon save and stop on its own; `stop_grace_period` is 4 minutes because Horizon may take up to 3.
* Horizon keeps running, idle, after `/stop` in game (or through RCON or `horizon-server cmd stop`), waiting for a `start`. The container ends it instead, takes the final backup and exits, as with the Java server; `restart: unless-stopped` then starts it again. `horizon-server restart` is not affected.
* Useful commands: `horizon-server --dir /data status`, `logs -f`, `console`, `players` (run them with `docker compose -f docker-compose.horizon.yml exec horizon …`).

### Moving a Java world to Horizon

Both servers use the same vanilla world format, so an existing 26.3 backup repository works as is: use the same `REPO_NAME` and the world is cloned into Horizon on the first start, and its backups continue the same Git history. Run only one of the two servers on a given world at a time, and keep a copy of the world while you try Horizon. Worlds from older versions are upgraded by Horizon when they load, as vanilla does.

### Updating Horizon

`docker compose -f docker-compose.horizon.yml up -d --build` builds the newest Nightly (unless `HORIZON_VERSION` pins one). A newer release may refuse game files prepared by an older one. On every start the container checks them with `horizon-prepare --check` and, if they don't fit, stops before the game starts, with a message such as:

```text
[HORIZON] ERROR: the game files in /opt/horizon/.local/horizon-client/26.3 don't fit Horizon nightly-2026-12-06-11cd443:
[HORIZON]   made by output version 4, this preparer makes 5: horizon-prepare --prepare
```

Prepare them again with the release that message names (also in `/opt/horizon/HORIZON_RELEASE` and the build log):

* **Horizon launcher:** update it to that release and press **Prepare**. On Linux its files are in `~/.local/share/horizon-launcher/versions/<release>/.local/horizon-client/26.3`; point `HORIZON_RESOURCES_DIR` at that folder.
* **`horizon-prepare` from the image** (needs Java 25 on the host and the 26.3 server jar):

  ```bash
  docker create --name horizon-files minecraft-backup:horizon
  docker cp horizon-files:/opt/horizon ./horizon && docker rm horizon-files
  ./horizon/horizon-prepare --prepare --root ./horizon --server-jar server.jar --output ./horizon-26.3
  ```

  Then set `HORIZON_RESOURCES_DIR=./horizon-26.3`. If it says your `26.3.json` "is not a 26.3 version file Horizon knows" (launchers rewrite it), save the Mojang file it links to where it says and run it again.

With `HORIZON_RESOURCES_URL`, upload an archive of the new folder and delete `data/resources/`. Keep a copy of the world before switching releases; to stay on one, set `HORIZON_VERSION` to its tag while Horizon still lists it.

---

## 🧰 Useful Commands and Directories

| Directory | Purpose                                                             |
| --------- | ------------------------------------------------------------------- |
| `data/`   | Minecraft server data. `data/<REPO_NAME>/` is the world and the Git repository. |
| `logs/`   | `entrypoint.log`, `init.log`, `autosave.log` and `shutdown.log`.    |

Run a backup right now:

```bash
docker compose exec minecraft /opt/minecraft-backup/scripts/autosave.sh
```

Open the server console (RCON):

```bash
docker compose exec minecraft rcon-cli
```

Restore an older backup: stop the server, check out the desired commit inside `data/<REPO_NAME>` and start it again — or simply delete `data/` and the latest backup will be cloned on the next start.

> RCON (port `25575`) is **not** published to the host, since backups only use it from inside the container. If you need external access, add `"127.0.0.1:25575:25575"` to `ports` and set `RCON_PASSWORD`.

---

## 🩺 Troubleshooting

* **`could not reach the backup repository`** — check `GITHUB_USER`, `REPO_NAME` and that the token has write access to that repository.
* **`local and remote histories diverged`** — the remote received commits from somewhere else. Resolve it manually inside `data/<REPO_NAME>` (e.g. `git pull --rebase` or force-push the copy you want to keep).
* **Push rejected because of file size** — GitHub rejects files over 100 MB. Region files are usually far smaller, but huge modded worlds may need [Git LFS](https://git-lfs.com/) or another remote (`GIT_REMOTE_URL`).
* **Container exits immediately** — run `docker compose logs`; configuration errors (missing variables, invalid interval) are reported there.

---

## ⬆️ Upgrading from the previous version

* The base image moved from `java21` to `java25`, required by the latest Minecraft releases. Set `MC_IMAGE_TAG=java21` to keep the old one.
* Scripts moved from `/usr/local/bin` to `/opt/minecraft-backup`.
* Remote URLs containing the token are rewritten automatically on the next start, and root-owned files left in the world folder are given back to the server user.
* RCON is no longer published on the host, and `SERVER_PORT`/`SERVER_IP` were replaced by `MC_HOST_PORT`. Compare your `.env` with `.env.example`.
* Old `logs/*.log` files may contain the token in clear text (`Adding remote origin: https://<token>@…`). Delete them and consider rotating the token.

---

## 🤝 Contributing

Contributions, issues, and pull requests are welcome.
CI runs [ShellCheck](https://www.shellcheck.net/), [Hadolint](https://github.com/hadolint/hadolint), `docker compose config` and an image build on every pull request — please make sure they pass and that changes stay compatible with the official server image and with Horizon. CI can't start Horizon itself (it has no game files), so test Horizon changes locally with your own prepared files.

---

## 📄 Licence

This project is available under the MIT licence.
