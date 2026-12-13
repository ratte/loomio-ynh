# Loomio for YunoHost

[Deutsch](README_de.md)

Install [Loomio](https://www.loomio.com) on your own [YunoHost](https://yunohost.org) server.
Loomio is a place for groups to discuss topics, vote on proposals and make decisions.

**Version:** Loomio 3.19.1

## What you need

- YunoHost 12.1.17 or newer on a 64-bit PC (amd64). ARM (arm64) is allowed but untested.
- A domain or subdomain only for Loomio, for example `loomio.example.org`
- About 4 GB of free disk space
- 2 GB of free memory (RAM plus swap) during installation and upgrades. Afterwards Loomio uses
  about 500 MB when idle.
- Working email on your YunoHost server, because Loomio sends sign-in codes and notifications

## Install

1. In the YunoHost admin, open **Domains**, add your Loomio domain and install its certificate.
2. Open **Applications > Install** and scroll down to **Install custom app**.
   Enter `https://github.com/ratte/loomio-ynh`.
3. Choose the domain and the admin, and decide whether anyone may create an account.
4. Start the installation. It takes about 10 minutes, longer on small servers.

Or on the command line:

```bash
sudo yunohost app install https://github.com/ratte/loomio-ynh
```

## First sign-in

1. Open your Loomio domain and enter the email address of the YunoHost user you chose as admin.
2. Loomio emails you a code. Enter it. You don't need a password.
3. Create your first group and invite people.

The admin area is at `https://your-loomio-domain/admin`.

## YunoHost login (optional)

Install the [Dex](https://apps.yunohost.org/app/dex) app first and select it when you install
Loomio. The sign-in page then also offers **YunoHost**. Everyone with a YunoHost account can sign in
this way and gets a Loomio account, even if you don't let people create accounts themselves.

To turn it on later, see the [admin notes](doc/ADMIN.md).

## Upgrade

```bash
sudo yunohost app upgrade loomio -u https://github.com/ratte/loomio-ynh
```

Loomio is offline for a few minutes meanwhile. YunoHost makes a backup first and goes back to the
old version if the upgrade fails. Make your own backup from time to time too.

## Back up and restore

```bash
sudo yunohost backup create --apps loomio
sudo yunohost backup list
sudo yunohost backup restore BACKUP_NAME --apps loomio
```

A backup contains the database, all uploaded files and the settings.

## Good to know

- People sign in with Loomio accounts. To let them use their YunoHost account as well, see
  [YunoHost login](#yunohost-login-optional).
- Replying to discussions by email does not work yet. Email notifications do.
- More settings and help with problems: [admin notes](doc/ADMIN.md)
- Working on this package: [test guide](tests/README.md) and [plan](PLAN.md)
- Problems with the package: [open an issue](https://github.com/ratte/loomio-ynh/issues)

## License

This package is licensed under the AGPL-3.0, like Loomio itself.
