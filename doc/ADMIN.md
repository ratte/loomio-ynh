### Admin area

Open `https://__DOMAIN__/admin` after signing in with an admin account. Background jobs are listed at `https://__DOMAIN__/admin/jobs`.

### Change settings

Put your own settings into `__DATA_DIR__/custom.env`, one per line. Upgrades keep this file. Example:

```bash
SITE_NAME="Our cooperative"
FEATURES_DISABLE_CREATE_GROUP=1
```

Then restart Loomio:

```bash
sudo systemctl restart __APP__ __APP__-worker
```

Loomio lists its settings in [env_template](https://github.com/loomio/loomio/blob/master/deploy/env_template). To switch a setting off, delete its line: `0` also counts as switched on. Don't edit `__INSTALL_DIR__/loomio.env`, it is overwritten by upgrades.

### The sign-in mail doesn't arrive

Request a code on the sign-in page, then show it on the server:

```bash
sudo -u __APP__ __INSTALL_DIR__/loomio-run bundle exec rails runner 'puts LoginToken.last.code'
```

Then check **Diagnosis > Email** in the YunoHost admin.

### Turn on YunoHost login later

Install the Dex app, then run:

```bash
sudo yunohost app setting __APP__ dex -v dex
sudo yunohost app upgrade __APP__ --force
```

If you installed Loomio from a package URL instead of the catalog, add `-u` and that URL to the upgrade command.

Everyone with a YunoHost account can then sign in and gets a Loomio account. To turn it off, use `-v ""` instead of `-v dex`.

### Make someone an admin

```bash
sudo -u __APP__ __INSTALL_DIR__/loomio-run bundle exec rails runner 'User.find_by!(email: "name@example.org").update!(is_admin: true)'
```

### Upgrades and backups

During an upgrade Loomio is offline for a few minutes, because it is rebuilt. YunoHost makes a backup first and goes back to the old version if the upgrade fails. Make your own backups from time to time too:

```bash
sudo yunohost backup create --apps __APP__
```

A backup contains the database, all uploaded files and the settings.

### Media sandbox (Hot Cell)

Loomio converts uploaded images, videos and PDFs in a separate service, `__APP__-hotcell`. It has no network and can't see Loomio's settings or other uploads, so a malicious file can do less harm. It needs about 40 MB of extra memory, a little more while converting large files.

For this, the package sets the kernel setting `kernel.yama.ptrace_scope` to 1 in `/etc/sysctl.d/60-__APP__-hotcell.conf`, if it was 0. Then a process can only inspect its own child processes, for example with a debugger. Removing Loomio deletes the file again.

To switch the sandbox off, so that Loomio converts media itself:

```bash
sudo yunohost app setting __APP__ hotcell -v 0
sudo yunohost app upgrade __APP__ --force
```

Use `-v 1` to switch it on again. If YunoHost runs in a container that can't change the kernel setting, the sandbox stays off and the upgrade shows a warning.

#### In an LXC or Incus container

Loomio's services and the sandbox rely on systemd's protection, for example no network for the sandbox. Many LXC and Incus images switch that protection off for every service, with the file `/run/systemd/system/service.d/zzz-lxc-service.conf`. Loomio then still works, but with less protection. Install, upgrade and restore show a warning when this happens.

The file is created at every start by `/etc/systemd/system-generators/lxc`. If the container may use namespaces (in Incus: `security.nesting=true`), you can remove that generator and restart the container:

```bash
sudo rm /etc/systemd/system-generators/lxc
```

Afterwards, check that all services start again (`sudo yunohost service status`), then upgrade Loomio with `--force`. The warning should be gone.

### Logs

- Web app: `/var/log/__APP__/__APP__.log`
- Background jobs and email: `/var/log/__APP__/__APP__-worker.log`
- Media sandbox: `/var/log/__APP__/__APP__-hotcell.log`

### Limits

- Replying to discussions by email does not work yet.
- Going back to an older Loomio version is only possible by restoring a backup.
