# Plan: Loomio for YunoHost (`loomio_ynh`)

Status: approved on 2026-12-13.

## Goal

A YunoHost package that installs, upgrades, backs up, restores and removes Loomio,
follows new stable Loomio releases, and is tested on a local Vagrant/VirtualBox VM.

## Starting point

- `ratte/loomio_ynh` is public and empty.
- No Loomio package turned up on GitHub. Loomio has been on the YunoHost app wishlist since 2023.
- The newest stable Loomio release is **v3.19.1** (2026-12-10). Five releases came out in the
  last month, so upgrades need to be cheap to prepare and test.
- `newt_ynh` (VM provisioning, lifecycle test) and `stoat_ynh` (mail, secrets) can be reused.

## Architecture

Native install without Docker, as usual for YunoHost packages.

| Part | Solution |
| --- | --- |
| Source | Release tarball from GitHub, pinned by version and sha256 |
| Ruby 4.0.10 | YunoHost `ruby` resource (compiled on the server) |
| Node 26, npm 11.16.0 | YunoHost `nodejs` resource, only needed to build the web client |
| Database | PostgreSQL; extensions citext, hstore, pg_stat_statements, pg_trgm, pgcrypto |
| Cache, realtime | PostgreSQL too (Solid Cache, Solid Cable). No Redis: instances sharing one Redis would share realtime channels |
| `loomio` service | Puma: web app, `/cable` and `/collab_server` |
| `loomio-worker` service | Solid Queue background jobs (`bin/jobs start`) |
| `loomio-hotcell` service | Hot Cell, the media sandbox: own user, no network, sees only its own code. Needs `kernel.yama.ptrace_scope` ≥ 1, which the package sets in `/etc/sysctl.d/` |
| Web server | YunoHost nginx, including WebSockets and large uploads |
| Outgoing mail | YunoHost mail server through the app's system user |
| Uploads | Data directory, kept across upgrades |

Loomio needs its own (sub)domain, for example `loomio.example.org`. I found no support for a subpath.

## How updates work

1. The manifest pins one tested Loomio version. A server never pulls an untested tag by itself.
2. `tools/bump_version.sh` finds the latest stable GitHub release (no pre-releases), and updates
   the version, checksum and Ruby/Node versions.
3. A scheduled GitHub Action runs this script and opens a pull request for each new release.
4. After testing and merging, admins upgrade with `yunohost app upgrade loomio`
   (with `-u https://github.com/ratte/loomio_ynh` while the app is not in the catalog).
5. The upgrade stops both services, replaces the code, rebuilds, migrates the database and restarts.
   YunoHost makes a safety backup first and restores it if the upgrade fails.

## Phases

Each phase gets a GitHub issue.

1. **Test VM**: Vagrantfile, provisioning, clean snapshot. Scripts run on the VM and write full
   logs to files; only short pass/fail summaries are read, which keeps token use low.
2. **Install and remove**: manifest, config templates, services, nginx, secrets, first admin.
3. **Backup and restore**: database, uploads, secrets.
4. **Upgrade**: same version (forced), and v3.18.0 to v3.19.1 with existing data.
5. **Update automation**: bump script and GitHub Action.
6. **Documentation**: simple setup guide (README), admin notes, test guide. English and German.
7. **Optional extras**: see below.

## Tests

Lifecycle script in the VM:

- Install: both services run, the page loads over HTTPS, WebSockets connect, a job is processed.
- Login: the first admin can sign in; a mail reaches a local mailbox.
- Upgrade: a group, a discussion and an uploaded file are still there afterwards.
- Failed upgrade: the old version is restored and works.
- Backup, remove, restore: data is back; remove leaves no services, user or database behind.

Also `bash -n`, shellcheck and the YunoHost package linter.

## Risks to check early

- **Build needs memory and time.** Ruby is compiled, and upstream gives the web client build 2 GB.
  Small servers may need temporary swap. Measured in phase 2. If it is too heavy, the web client
  can be prebuilt by GitHub Actions.
- **PostgreSQL version.** Upstream uses 17; Debian 12 ships 15 and Debian 13 ships 17.
  `pg_stat_statements` and possibly other extensions must be created by the database superuser.
- **Migrations go one way.** Going back to an older version means restoring a backup.

## Not in the first version

- **Reply by email.** Upstream uses its own mail server on port 25, which YunoHost already occupies.
- **Submission to the YunoHost catalog.** The package is written so that this is possible later.

## Submitting to the YunoHost catalog

The package follows the catalog's conventions. These steps remain, in this order:

1. Transfer the repository to the YunoHost-Apps organization and rename it to `loomio_ynh`.
2. Create a `testing` branch. Pull requests go there, and `main` is what the catalog publishes.
   The release workflow then targets `testing` by itself.
3. Let `yunohost-bot` regenerate `README.md` from the manifest and `doc/`, or run
   [the README generator](https://github.com/YunoHost/apps_tools/tree/main/readme_generator).
   It replaces the hand-written `README.md` and deletes `README_de.md`: everything admins need is
   in `doc/` as well, in English and German.
4. Decide on one update mechanism. The catalog's autoupdater (from `autoupdate.strategy` in the
   manifest) only changes the source URL and checksum. `tools/bump_version.sh` also updates the
   Ruby and Node versions. Keep the workflow and remove `autoupdate.strategy`, or the other way round.
5. Open a pull request on [YunoHost/apps](https://github.com/YunoHost/apps) that adds this entry to
   `apps.toml`, adds `logos/loomio.png` (square, from upstream's `public/brand/icon-maskable-512.png`)
   and removes `[loomio]` from `wishlist.toml`:

   ```toml
   [loomio]
   category = "productivity_and_management"
   state = "working"
   subtags = [ "poll" ]
   url = "https://github.com/YunoHost-Apps/loomio_ynh"
   ```

   Don't set `level`: the official CI does.

## Decisions

1. **YunoHost version**: test on 13 (Debian 13) first, then check 12 (Debian 12).
2. **Login**: start with Loomio's own accounts; optional YunoHost login through the Dex app
   follows in phase 7.
