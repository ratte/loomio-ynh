### Adminbereich

Melde dich mit einem Admin-Konto an und öffne `https://__DOMAIN__/admin`. Hintergrundaufgaben findest du unter `https://__DOMAIN__/admin/jobs`.

### Einstellungen ändern

Schreib eigene Einstellungen in `__DATA_DIR__/custom.env`, eine pro Zeile. Upgrades lassen diese Datei unverändert. Beispiel:

```bash
SITE_NAME="Unsere Genossenschaft"
FEATURES_DISABLE_CREATE_GROUP=1
```

Starte Loomio danach neu:

```bash
sudo systemctl restart __APP__ __APP__-worker
```

Loomio listet seine Einstellungen in [env_template](https://github.com/loomio/loomio/blob/master/deploy/env_template) auf. Um eine Einstellung auszuschalten, lösche ihre Zeile: Auch `0` gilt als eingeschaltet. Bearbeite `__INSTALL_DIR__/loomio.env` nicht, Upgrades überschreiben die Datei.

### Die Anmelde-Mail kommt nicht an

Fordere auf der Anmeldeseite einen Code an und zeige ihn dann auf dem Server an:

```bash
sudo -u __APP__ __INSTALL_DIR__/loomio-run bundle exec rails runner 'puts LoginToken.last.code'
```

Prüfe danach **Diagnose > E-Mail** in der YunoHost-Verwaltung.

### YunoHost-Anmeldung später einschalten

Installiere die App Dex und führe dann aus:

```bash
sudo yunohost app setting __APP__ dex -v dex
sudo yunohost app upgrade __APP__ --force
```

Hast du Loomio über eine Paket-URL statt aus dem Katalog installiert, ergänze beim Upgrade `-u` und diese URL.

Alle mit einem YunoHost-Konto können sich danach anmelden und bekommen ein Loomio-Konto. Zum Ausschalten nimm `-v ""` statt `-v dex`.

### Jemanden zum Admin machen

```bash
sudo -u __APP__ __INSTALL_DIR__/loomio-run bundle exec rails runner 'User.find_by!(email: "name@example.org").update!(is_admin: true)'
```

### Upgrades und Backups

Während eines Upgrades ist Loomio einige Minuten nicht erreichbar, weil es neu gebaut wird. YunoHost macht vorher ein Backup und kehrt zur alten Version zurück, falls das Upgrade fehlschlägt. Mach trotzdem ab und zu ein eigenes Backup:

```bash
sudo yunohost backup create --apps __APP__
```

Ein Backup enthält die Datenbank, alle hochgeladenen Dateien und die Einstellungen.

### Protokolle

- Web-App: `/var/log/__APP__/__APP__.log`
- Hintergrundaufgaben und E-Mail: `/var/log/__APP__/__APP__-worker.log`

### Einschränkungen

- Auf Diskussionen per E-Mail zu antworten geht noch nicht.
- Zurück zu einer älteren Loomio-Version geht es nur über ein Backup.
