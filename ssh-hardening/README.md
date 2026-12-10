# Pack de durcissement SSH

Pack de configuration SSH réutilisable pour appliquer la même politique sur d'autres VM Ubuntu.

## Contenu

- `99-hardening.conf`: profil de durcissement principal
- `50-cloud-init.conf`: override cloud-init pour forcer `PasswordAuthentication no`
- `sshd_config.tail.conf`: bloc de référence utilisé sur la VM source
- `apply-ssh-hardening.sh`: script d'installation/validation

## Utilisation

1. Copier ce dossier sur la nouvelle VM.
2. Vérifier qu'au moins une clé publique valide existe dans `~/.ssh/authorized_keys` pour l'utilisateur cible.
3. Exécuter:

```bash
sudo bash ./apply-ssh-hardening.sh cia-admin
```

Remplacer `cia-admin` par le compte autorisé sur la VM cible.

## Vérification après application

```bash
sudo sshd -T | egrep 'passwordauthentication|permitrootlogin|allowusers|maxauthtries|x11forwarding|pubkeyauthentication'
systemctl is-active ssh
```

Valeurs attendues:

- `passwordauthentication no`
- `permitrootlogin no`
- `allowusers <utilisateur_cible>`

## Note importante

Ne pas désactiver le mot de passe SSH avant d'avoir testé une connexion SSH par clé sur la VM cible.
