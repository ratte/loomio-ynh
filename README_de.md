# Loomio für YunoHost

[English](README.md)

Installiere [Loomio](https://www.loomio.com) auf deinem eigenen [YunoHost](https://yunohost.org)-Server.
Mit Loomio können Gruppen diskutieren, über Vorschläge abstimmen und Entscheidungen treffen.

**Version:** Loomio 3.19.1

## Was du brauchst

- YunoHost 12.1.17 oder neuer auf einem 64-Bit-PC (amd64). ARM (arm64) ist erlaubt, aber nicht getestet.
- Eine Domain oder Subdomain nur für Loomio, zum Beispiel `loomio.example.org`
- Etwa 4 GB freien Speicherplatz
- 2 GB freien Arbeitsspeicher (RAM plus Swap) während Installation und Upgrades. Danach braucht
  Loomio im Leerlauf etwa 500 MB.
- Funktionierende E-Mail auf deinem YunoHost-Server, denn Loomio verschickt Anmeldecodes und
  Benachrichtigungen

## Installieren

1. Öffne in der YunoHost-Verwaltung **Domänen**, füge deine Loomio-Domain hinzu und installiere
   ihr Zertifikat.
2. Öffne **Applikationen > Installieren** und gehe ganz nach unten zur Installation einer eigenen App.
   Gib `https://github.com/ratte/loomio-ynh` ein.
3. Wähle Domain und Admin und entscheide, ob jede Person selbst ein Konto anlegen darf.
4. Starte die Installation. Sie dauert etwa 10 Minuten, auf kleinen Servern länger.

Oder auf der Kommandozeile:

```bash
sudo yunohost app install https://github.com/ratte/loomio-ynh
```

## Erste Anmeldung

1. Öffne deine Loomio-Domain und gib die E-Mail-Adresse des YunoHost-Kontos ein, das du als Admin
   gewählt hast.
2. Loomio schickt dir einen Code per E-Mail. Gib ihn ein. Ein Passwort brauchst du nicht.
3. Erstelle deine erste Gruppe und lade Leute ein.

Den Adminbereich findest du unter `https://deine-loomio-domain/admin`.

## YunoHost-Anmeldung (optional)

Installiere zuerst die App [Dex](https://apps.yunohost.org/app/dex) und wähle sie bei der
Installation von Loomio aus. Auf der Anmeldeseite gibt es dann zusätzlich **YunoHost**. Alle mit
einem YunoHost-Konto können sich so anmelden und bekommen ein Loomio-Konto, auch wenn man sich
sonst nicht selbst registrieren darf.

Wie du das später einschaltest, steht in den [Admin-Hinweisen](doc/ADMIN_de.md).

## Upgrade

```bash
sudo yunohost app upgrade loomio -u https://github.com/ratte/loomio-ynh
```

Loomio ist währenddessen einige Minuten nicht erreichbar. YunoHost macht vorher ein Backup und kehrt
zur alten Version zurück, falls das Upgrade fehlschlägt. Mach trotzdem ab und zu ein eigenes Backup.

## Sichern und wiederherstellen

```bash
sudo yunohost backup create --apps loomio
sudo yunohost backup list
sudo yunohost backup restore BACKUP_NAME --apps loomio
```

Ein Backup enthält die Datenbank, alle hochgeladenen Dateien und die Einstellungen.

## Gut zu wissen

- Man meldet sich mit einem Loomio-Konto an. Wie es auch mit dem YunoHost-Konto geht, steht unter
  [YunoHost-Anmeldung](#yunohost-anmeldung-optional).
- Auf Diskussionen per E-Mail zu antworten geht noch nicht. Benachrichtigungen per E-Mail gehen.
- Weitere Einstellungen und Hilfe bei Problemen: [Admin-Hinweise](doc/ADMIN_de.md)
- Am Paket mitarbeiten: [Testanleitung](tests/README.md) und [Plan](PLAN.md) (beide Englisch)
- Probleme mit dem Paket: [Issue eröffnen](https://github.com/ratte/loomio-ynh/issues)

## Lizenz

Dieses Paket steht wie Loomio selbst unter der AGPL-3.0.
