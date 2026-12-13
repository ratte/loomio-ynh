# Test guide

The tests run in a local virtual machine and never touch a real server.

## Requirements

VirtualBox 7, Vagrant 2.4 or newer, rsync, 4 GB of free memory and about 15 GB of disk space per VM.

## Run the tests

```bash
tests/vagrant/vm.sh up       # once: create the VM with YunoHost 13
tests/vagrant/vm.sh reset    # back to a clean YunoHost, before each test
tests/vagrant/vm.sh run /vagrant/tests/vagrant/install_test.sh
```

| Test | Checks | Time |
| --- | --- | --- |
| `install_test.sh` | Install, sign-in by mail, WebSockets, jobs, upload, removal | 10 min |
| `lifecycle_test.sh` | Upgrade from an older Loomio, failed upgrade, backup, restore, domain change | 35 min |
| `dex_test.sh` | Sign-in with a YunoHost account through Dex, and without Dex | 20 min |
| `multi_test.sh` | Two instances side by side | 15 min |

Put `YNH_VERSION=12` in front of a command to use a second VM with YunoHost 12.

Each command prints `OK` or `FAIL` and the path of its full log in `logs/`.

The VM's YunoHost admin is at <https://192.168.56.30/yunohost/admin> (YunoHost 12: `.31`), with
user `ynhadmin` and password `Yunohost-Test-1234`. To open Loomio in your browser, add this line to `/etc/hosts`:

```
192.168.56.30 loomio-ynh.test loomio.loomio-ynh.test
```

## Package a new Loomio release

A daily GitHub workflow opens a pull request for each new stable release. By hand:

```bash
tools/bump_version.sh            # newest stable release
tools/bump_version.sh 3.19.1     # a specific release
```

Read Loomio's [upgrade notes](https://github.com/loomio/loomio/blob/master/deploy/UPGRADING.md), run
the install and lifecycle tests, then merge. In `lifecycle_test.sh`, set `OLD_VERSION` and
`OLD_SHA256` to the previously packaged release.
