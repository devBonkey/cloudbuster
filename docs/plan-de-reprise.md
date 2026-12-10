# Incident Recovery - CIA Infrastructure

## Vue d'ensemble

Ce document décrit la stratégie de reprise après sinistre (Disaster Recovery) de l'infrastructure CIA. Il couvre les procédures de reconstruction, les sauvegardes, et les étapes de restauration pour chaque service critique.

---

## Niveaux de criticité

| Niveau | Description | Exemples |
|--------|-------------|---------|
| Critique | Service bloquant, arrêt immédiat de l'infra | pfSense, Vault, DNS |
| Majeur | Service important, impact fort | Elasticsearch, Bastion |
| Mineur | Service dégradé, impact limité | Kibana, Metricbeat |

---

## Inventaire des services critiques

| Service | VM | IP | Criticité |
|---------|----|----|-----------|
| pfSense S1 | - | `<WAN_S1>` | Critique |
| pfSense S2 | - | `<WAN_S2>` | Critique |
| Vault (SSH CA + Secrets) | vm2-1 | `10.10.10.10:8200` | Critique |
| DNS (dnsmasq) | vm2-1 | `10.10.10.10:53` | Critique |
| Bastion S1 | vm1-1 | `10.10.20.10` | Majeur |
| Bastion S2 | vm2-2 | `10.2.10.10` | Majeur |
| Elasticsearch | vm2-1 | `10.10.10.10:9200` | Majeur |
| NetBox | vm1-2 | `10.2.0.10:8001` | Majeur |
| Kibana | vm1-2 | `10.2.0.10:5601` | Mineur |

---

## Scénarios d'incident

### Scénario 1 - Perte du tunnel VPN inter-sites

**Symptômes :**
- Les VMs Site 2 ne peuvent plus joindre Vault (`10.10.10.10:8200`)
- DNS inter-site ne répond plus
- Kibana ne peut plus joindre Elasticsearch

**Diagnostic :**
```bash
# Depuis vm1-1 (bastion S1)
ping -c 3 10.2.0.10
ping -c 3 10.2.10.10

# Vérifier le tunnel sur pfSense S1
curl -sk https://10.10.10.1/api/v1/status/openvpn
```

**Résolution :**
```bash
# Option 1 - Via kill switch (restore)
sudo killswitch.sh restore

# Option 2 - Via pfSense S1 (interface web)
# VPN → OpenVPN → Servers → CIA-S1-to-S2 → Restart

# Vérification (attendre 30-60s)
ping -c 3 10.2.10.10   # Doit répondre
ping -c 3 10.2.0.10    # Doit répondre
```

---

### Scénario 2 - Perte de Vault

**Symptômes :**
- Connexions SSH refusées (`Permission denied`) sur toutes les VMs
- Les certificats SSH ne peuvent plus être générés
- Interface Vault inaccessible sur `http://vault.cia.local:8200`

**Diagnostic :**
```bash
# Depuis vm2-1
sudo systemctl status vault
curl -s http://127.0.0.1:8200/v1/sys/health
```

**Résolution - Redémarrage simple :**
```bash
sudo systemctl restart vault

# Vérifier le statut
curl -s http://127.0.0.1:8200/v1/sys/health | python3 -m json.tool
```

**Résolution - Vault scellé (sealed) :**
```bash
# Vault démarre scellé après un crash - il faut le désceller
export VAULT_ADDR='http://127.0.0.1:8200'

# Vérifier s'il est scellé
vault status

# Désceller avec les clés Unseal (3 clés nécessaires sur 5)
vault operator unseal <unseal_key_1>
vault operator unseal <unseal_key_2>
vault operator unseal <unseal_key_3>

# Vérifier
vault status  # Sealed: false
```

> **Les clés Unseal doivent être stockées de manière sécurisée et séparée.** Ne jamais les stocker sur la même VM que Vault.

**Résolution - Reconstruction complète de Vault :**
```bash
# 1. Installer Vault
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install vault -y

# 2. Restaurer la configuration
sudo cp /backup/vault/vault.hcl /etc/vault.d/vault.hcl

# 3. Démarrer et initialiser
sudo systemctl enable --now vault
vault operator init  # Sauvegarder les clés et le root token

# 4. Désceller
vault operator unseal <key1>
vault operator unseal <key2>
vault operator unseal <key3>

# 5. Réactiver le SSH secrets engine
export VAULT_TOKEN='<root_token>'
vault secrets enable -path=ssh-client-signer ssh
vault write ssh-client-signer/config/ca generate_signing_key=true

# 6. Récupérer la nouvelle clé publique CA et la redistribuer sur toutes les VMs
vault read -field=public_key ssh-client-signer/config/ca > /tmp/vault_ca.pub

# Sur chaque VM (vm1-1, vm2-1, vm1-2, vm2-2)
cat /tmp/vault_ca.pub | sudo tee /etc/ssh/trusted-user-ca-keys.pem
sudo systemctl restart ssh

# 7. Recréer les rôles SSH
vault write ssh-client-signer/roles/admin \
    key_type=ca \
    allow_user_certificates=true \
    allowed_users="cia-admin" \
    default_extensions='{"permit-pty":"","permit-port-forwarding":"","permit-agent-forwarding":""}' \
    ttl="30d"
```

---

### Scénario 3 - Perte d'un bastion

#### Bastion S1 (vm1-1) down

**Impact :** Plus d'accès SSH aux VMs internes depuis internet.

**Accès de secours :**
```bash
# Via VPN Remote Access (OpenVPN sur port 1195)
# Se connecter au VPN CIA-VPN-SERVER puis accéder directement aux VMs
ssh -i ~/.ssh/admin cia-admin@10.10.10.10  # vm2-1
ssh -i ~/.ssh/admin cia-admin@10.10.20.10  # vm1-1
```

**Reconstruction vm1-1 :**
```bash
# 1. Recréer la VM sur Proxmox (Ubuntu 24.04)
# 2. Configurer l'IP statique : 10.10.20.10/24, GW 10.10.20.1
# 3. Installer les services de base
sudo apt update && sudo apt install -y curl openssh-server

# 4. Configurer SSH (port 2222 + Vault CA)
sudo sed -i 's/#Port 22/Port 2222/' /etc/ssh/sshd_config
curl -s http://vault.cia.local:8200/v1/ssh-client-signer/public_key | sudo tee /etc/ssh/trusted-user-ca-keys.pem
echo "TrustedUserCAKeys /etc/ssh/trusted-user-ca-keys.pem" | sudo tee -a /etc/ssh/sshd_config
sudo systemctl restart ssh

# 5. Restaurer les scripts kill switch
sudo cp /backup/scripts/killswitch.sh /usr/local/bin/
sudo chmod +x /usr/local/bin/killswitch.sh
```

#### Bastion S2 (vm2-2) down

**Accès de secours :**
```bash
# Via pfSense S2 (port 22 NAT vers vm2-2)
# Ou via VPN Remote Access → accès direct 10.2.10.10
ssh -i ~/.ssh/admin cia-admin@10.2.10.10
```

---

### Scénario 4 - Perte d'Elasticsearch

**Symptômes :**
- Kibana affiche "Kibana server is not ready yet"
- Logs non indexés
- `curl localhost:9200` ne répond pas

**Diagnostic :**
```bash
sudo systemctl status elasticsearch
sudo journalctl -u elasticsearch --since "10 minutes ago"
df -h  # Vérifier l'espace disque
free -h  # Vérifier la RAM
```

**Résolution - Manque de RAM (OutOfMemoryError) :**
```bash
# Vérifier et ajuster le heap JVM
cat /etc/elasticsearch/jvm.options.d/heap.options

# Si nécessaire, réduire à 512Mi
sudo bash -c 'echo "-Xms512m
-Xmx512m" > /etc/elasticsearch/jvm.options.d/heap.options'

# Désactiver les heap dumps automatiques
sudo bash -c 'echo "-XX:-HeapDumpOnOutOfMemoryError" > /etc/elasticsearch/jvm.options.d/no-heapdump.options'

# Supprimer les éventuels fichiers hprof
sudo find / -name "*.hprof" -delete 2>/dev/null

sudo systemctl start elasticsearch
```

**Résolution - Disque plein :**
```bash
# Nettoyer les logs
sudo find /var/log/elasticsearch/ -name "*.gz" -delete
sudo find /var/log/elasticsearch/ -name "*.log.*" -delete
sudo journalctl --vacuum-size=100M
sudo apt clean

# Vérifier
df -h
sudo systemctl start elasticsearch
```

---

### Scénario 5 - Perte de NetBox

**Symptômes :**
- Interface NetBox inaccessible sur `http://netbox.cia.local`
- Sync IPAM ne fonctionne plus

**Diagnostic :**
```bash
# Sur vm1-2
sudo systemctl status netbox
sudo systemctl status nginx
sudo systemctl status postgresql
sudo systemctl status redis-server
```

**Résolution :**
```bash
# Redémarrer dans l'ordre
sudo systemctl restart postgresql
sudo systemctl restart redis-server
sudo systemctl restart netbox
sudo systemctl restart nginx

# Vérification
curl -s http://localhost:8001/api/ | python3 -m json.tool
```

**Restauration base de données NetBox :**
```bash
# Depuis le backup PostgreSQL
sudo -u postgres psql -c "DROP DATABASE netbox;"
sudo -u postgres psql -c "CREATE DATABASE netbox OWNER netbox;"
sudo -u postgres psql netbox < /backup/netbox/netbox_$(date +%Y%m%d).sql

sudo systemctl restart netbox
```

---

### Scénario 6 - Certificats SSH expirés

**Symptômes :**
- `Permission denied (publickey)` sur toutes les VMs
- Les certificats Vault ont expiré (TTL 30 jours)

**Résolution - Regénérer un certificat :**

Depuis l'interface Vault (`http://vault.cia.local:8200`) :
1. **Secrets → ssh-client-signer → Sign SSH Key**
2. Coller la clé publique (`admin.pub`)
3. Valid principals : `cia-admin`
4. Cliquer **Sign** → Copier le certificat
5. Sauvegarder sous `admin-cert.pub`

Ou depuis la CLI :
```bash
vault write ssh-client-signer/sign/admin \
    public_key=@~/.ssh/admin.pub \
    valid_principals="cia-admin"
```

**Accès d'urgence si Vault est inaccessible :**
```bash
# Via VPN Remote Access (port 1195) - accès indépendant de Vault SSH
# Se connecter au VPN CIA puis utiliser les clés statiques de secours
ssh -i ~/.ssh/emergency_key cia-admin@10.10.20.10
```

---

## Snapshots Proxmox

Les VMs sont sauvegardées via des snapshots Proxmox créés manuellement avant toute modification importante. En cas d'incident, la procédure de restauration consiste à revenir au dernier snapshot disponible.

### Quand faire un snapshot

- Avant toute modification de configuration critique (Vault, pfSense, SSH)
- Avant une mise à jour système
- Avant un changement de règles firewall
- Avant l'installation d'un nouveau service

### Procédure de restauration depuis un snapshot

En cas d'incident sur une VM :

1. Accéder à l'interface Proxmox
2. Sélectionner la VM concernée
3. Aller dans **Snapshots**
4. Sélectionner le dernier snapshot disponible
5. Cliquer **Rollback**
6. Confirmer la restauration

> La VM revient à l'état exact du snapshot. Toutes les modifications faites après le snapshot seront perdues.

### Nommage recommandé des snapshots

```
YYYYMMDD_description
Exemple : 20260525_avant_config_vault
```

### VMs avec snapshots

| VM | Description |
|----|-------------|
| vm1-1 | Bastion Site 1 |
| vm2-1 | Core Services (Vault, Elasticsearch, DNS) |
| vm1-2 | Services Site 2 (Kibana, NetBox) |
| vm2-2 | Bastion Site 2 |

> En cas de perte totale d'une VM sans snapshot, suivre la procédure de reconstruction complète ci-dessous.

---

## Procédure de sauvegarde

### Sauvegardes recommandées

| Élément | Fréquence | Emplacement |
|---------|-----------|-------------|
| Config pfSense S1 | Hebdomadaire | `/backup/pfsense/s1/` |
| Config pfSense S2 | Hebdomadaire | `/backup/pfsense/s2/` |
| Vault data | Quotidienne | `/backup/vault/` |
| NetBox DB | Quotidienne | `/backup/netbox/` |
| Scripts kill switch | À chaque modif | `/backup/scripts/` |
| Clés Unseal Vault | Permanente | Stockage hors ligne sécurisé |

### Script de sauvegarde NetBox
```bash
#!/bin/bash
DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="/backup/netbox"
mkdir -p $BACKUP_DIR

# Backup PostgreSQL
sudo -u postgres pg_dump netbox > $BACKUP_DIR/netbox_$DATE.sql
gzip $BACKUP_DIR/netbox_$DATE.sql

# Garder seulement les 7 derniers backups
ls -t $BACKUP_DIR/netbox_*.sql.gz | tail -n +8 | xargs rm -f

echo "Backup NetBox terminé : netbox_$DATE.sql.gz"
```

### Export config pfSense
```bash
# Depuis pfSense S1 (interface web)
# Diagnostics → Backup & Restore → Download configuration as XML
# Sauvegarder sous /backup/pfsense/s1/config_YYYYMMDD.xml
```

---

## Checklist de reconstruction complète

En cas de perte totale de l'infrastructure, reconstruire dans cet ordre :

> **Toujours vérifier d'abord si un snapshot Proxmox est disponible** - c'est la solution la plus rapide. Faire un rollback depuis Proxmox avant de lancer une reconstruction manuelle.

```
[ ] 0. Vérifier les snapshots disponibles sur Proxmox → Rollback si possible
[ ] 1. Recréer les VMs sur Proxmox (Ubuntu 24.04)
[ ] 2. Configurer les IPs statiques sur chaque VM
[ ] 3. Reconfigurer pfSense S1 et S2 (restore config XML)
[ ] 4. Remonter le tunnel OpenVPN inter-sites
[ ] 5. Installer et initialiser Vault sur vm2-1
[ ] 6. Désceller Vault et réactiver le SSH secrets engine
[ ] 7. Distribuer la CA Vault sur toutes les VMs
[ ] 8. Recréer les rôles SSH nominatifs dans Vault (un par administrateur)
[ ] 9. Installer DNS (dnsmasq) sur vm2-1
[ ] 10. Remonter NetBox sur vm1-2 + restore DB PostgreSQL
[ ] 11. Remonter Elasticsearch sur vm2-1
[ ] 12. Remonter Kibana sur vm1-2
[ ] 13. Déployer Filebeat et Metricbeat via Ansible
[ ] 14. Restaurer les scripts kill switch sur vm1-1 et vm2-2
[ ] 15. Tester les connexions SSH avec les certificats Vault
[ ] 16. Tester le kill switch (cut + restore)
[ ] 17. Vérifier la collecte des logs dans Kibana
```

---

## Contacts et accès d'urgence

Chaque administrateur dispose d'un accès **nominatif** (pas de compte partagé) :

| Élément | Convention |
|---------|-----------|
| Accès VPN | `<prenom>-vpn` (certificat OpenVPN individuel) |
| Clé SSH | `<prenom>` + `<prenom>-cert.pub` (certificat signé par Vault, TTL 30 jours) |

> **En cas d'expiration des certificats SSH**, se connecter via VPN Remote Access (port 1195) et régénérer un certificat depuis l'interface Vault (`http://vault.cia.local:8200`).

> **Clés Unseal Vault** - stockées hors ligne, nécessaires pour désceller Vault après tout redémarrage.
