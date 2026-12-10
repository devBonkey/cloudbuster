# Gestion des accès administrateurs - Bastions, SSH & Vault

## Objectif

Aucun accès administrateur direct depuis Internet : tout passe par un **bastion** par site, avec une **authentification par clé uniquement** et des **certificats SSH à durée de vie courte** délivrés par HashiCorp Vault.

---

## Chaîne d'accès

```
Administrateur
   │  clé SSH personnelle + certificat signé par Vault (TTL 30 j)
   ▼
Bastion S1 (DMZ, port 2222)  ──ProxyJump──►  VMs internes Site 1
   │
   └──ProxyJump──► Bastion S2 (DMZ) ──ProxyJump──► VMs internes Site 2
```

- **Bastions en DMZ** (`10.10.20.10`, `10.2.10.10`), seuls points d'entrée SSH.
- **ProxyJump** pour atteindre les VMs du LAN, sans exposer leur port SSH.
- **Admin fallback** : le bastion S2 reste joignable si le tunnel VPN est coupé (kill switch), via un accès WAN restreint et une clé uniquement.
- **VPN nomade** (OpenVPN, port 1195) : accès de secours indépendant de Vault.

---

## Certificats SSH avec Vault (SSH CA)

Plutôt que de copier des clés publiques sur chaque VM, Vault agit comme **autorité de certification SSH** :

```bash
# Activer le moteur SSH et générer la CA
vault secrets enable -path=ssh-client-signer ssh
vault write ssh-client-signer/config/ca generate_signing_key=true

# Faire confiance à la CA sur chaque VM
vault read -field=public_key ssh-client-signer/config/ca | sudo tee /etc/ssh/trusted-user-ca-keys.pem
echo "TrustedUserCAKeys /etc/ssh/trusted-user-ca-keys.pem" | sudo tee -a /etc/ssh/sshd_config

# Rôle nominatif, limité au compte cia-admin, certificat valable 30 jours
vault write ssh-client-signer/roles/<prenom> \
    key_type=ca allow_user_certificates=true \
    allowed_users="cia-admin" ttl="30d"

# Signer la clé d'un administrateur
vault write ssh-client-signer/sign/<prenom> public_key=@~/.ssh/<prenom>.pub valid_principals="cia-admin"
```

**Ce que ça apporte :**

| Besoin | Réponse |
|--------|---------|
| Comptes nominatifs | Un rôle Vault et un certificat par administrateur |
| Révocation simple | Le certificat expire seul après 30 jours : un départ ne laisse pas de clé valide sur les serveurs |
| Moindre privilège | Le certificat n'autorise que le principal `cia-admin` |
| Secrets centralisés | Mots de passe Elastic et tokens stockés dans Vault, jamais en clair dans les fichiers versionnés |

---

## Durcissement SSH

Appliqué sur toutes les VMs avec le pack [`ssh-hardening/`](../ssh-hardening/) :

- `PermitRootLogin no`, `PasswordAuthentication no`, `PubkeyAuthentication yes`
- `MaxAuthTries 3`, `LoginGraceTime 30`, `MaxSessions 3`
- `AllowUsers cia-admin`, `X11Forwarding no`, `AllowAgentForwarding no`
- Script idempotent avec **sauvegarde horodatée** de la configuration et validation `sshd -t` avant redémarrage

---

## Traçabilité

Les journaux `/var/log/auth.log` de toutes les VMs (bastions compris) sont envoyés par Filebeat vers Elasticsearch : chaque connexion SSH est consultable dans Kibana (voir [observabilite-elastic.md](observabilite-elastic.md)).

---

## Procédures de secours

Perte de Vault, certificats expirés, bastion indisponible : voir [plan-de-reprise.md](plan-de-reprise.md), scénarios 2, 3 et 6.
