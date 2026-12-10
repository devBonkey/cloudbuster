# NetBox - IPAM automatisé

> **Le code de ces scripts n'est pas inclus dans ce dépôt.** Ce document décrit leur fonctionnement, leur déploiement et leur exploitation.

## Description

Netbox est utilisé comme source de vérité IPAM (IP Address Management) pour l'infrastructure CIA. Des scripts de synchronisation automatique tournent sur chaque VM et scannent leur réseau local pour mettre à jour Netbox toutes les 5 minutes.

---

## Architecture

```
Site 1                                    Site 2
──────────────────────────────            ──────────────────────────────
vm1-1 (10.10.20.10)                       vm1-2 (10.2.0.10)
  │ scanne 10.10.20.0/24                    │ scanne 10.2.0.0/24
  │ netbox_sync_site1.py                    │ netbox_sync_site2.py
  │                                         │
vm2-1 (10.10.10.10)                       vm2-2 (10.2.10.10)
  │ scanne 10.10.10.0/24                    │ scanne 10.2.10.0/24
  │ netbox_sync_site1.py                    │ netbox_sync_site2.py
  │                                         │
  └─────────────────────────────────────────┤
                                            │
                                      Netbox (vm1-2 : 10.2.0.10:8001)
                                      Source de vérité IPAM
```

---

## Réseaux scannés

| VM | Site | IP | Réseau scanné | Script |
|----|------|----|---------------|--------|
| vm1-1 | Site 1 | 10.10.20.10 | `10.10.20.0/24` | `netbox_sync_site1.py` |
| vm2-1 | Site 1 | 10.10.10.10 | `10.10.10.0/24` | `netbox_sync_site1.py` |
| vm1-2 | Site 2 | 10.2.0.10   | `10.2.0.0/24`   | `netbox_sync_site2.py` |
| vm2-2 | Site 2 | 10.2.10.10  | `10.2.10.0/24`  | `netbox_sync_site2.py` |

Chaque VM scanne **uniquement son propre réseau local** pour éviter les doublons.

---

## Prérequis

### Packages système

```bash
sudo apt install nmap python3-requests -y
```

### Token API Netbox

1. Se connecter sur `http://netbox.cia.local`
2. Cliquer sur son profil (en haut à droite)
3. **API Tokens → Add Token**
4. Copier le token généré

---

## Installation

### Sur chaque VM Site 1 (vm1-1 et vm2-1)

```bash
# crée le fichier et copier le script
sudo nano /usr/local/bin/netbox_sync_site1.py
sudo chmod +x /usr/local/bin/netbox_sync_site1.py

# Configurer le réseau propre à chaque VM
sudo nano /usr/local/bin/netbox_sync_site1.py
# vm1-1 → NETWORKS = ["10.10.20.0/24"]
# vm2-1 → NETWORKS = ["10.10.10.0/24"]

# Créer le fichier de log
sudo touch /var/log/netbox_sync_site1.log
sudo chmod 644 /var/log/netbox_sync_site1.log
```

### Sur chaque VM Site 2 (vm1-2 et vm2-2)

```bash
#  crée le fichier et copier le script
sudo nano /usr/local/bin/netbox_sync_site2.py
sudo chmod +x /usr/local/bin/netbox_sync_site2.py

# Configurer le réseau propre à chaque VM
sudo nano /usr/local/bin/netbox_sync_site2.py
# vm1-2 → NETWORKS = ["10.2.0.0/24"]
# vm2-2 → NETWORKS = ["10.2.10.0/24"]

# Créer le fichier de log
sudo touch /var/log/netbox_sync_site2.log
sudo chmod 644 /var/log/netbox_sync_site2.log
```

---

## Configuration

### Variables à modifier dans chaque script

```python
NETBOX_URL   = "http://10.2.0.10:8001"           # URL de Netbox (Site 2)
NETBOX_TOKEN = "TOKEN NETBOX"                    # Token API Netbox
SITE_NAME    = "site-1"                          # "site-1" ou "site-2"
NETWORKS     = ["10.10.20.0/24"]                 # Réseau local de la VM
```

---

## Automatisation avec Cron

### Sur chaque VM (toutes les 5 minutes)

```bash
sudo crontab -e
```

**Site 1 (vm1-1 et vm2-1) :**
```
*/5 * * * * /usr/bin/python3 /usr/local/bin/netbox_sync_site1.py >> /var/log/netbox_sync_site1.log 2>&1
```

**Site 2 (vm1-2 et vm2-2) :**
```
*/5 * * * * /usr/bin/python3 /usr/local/bin/netbox_sync_site2.py >> /var/log/netbox_sync_site2.log 2>&1
```

### Vérifier que le cron est actif

```bash
# Voir les tâches planifiées
sudo crontab -l

# Voir les logs cron système
sudo grep CRON /var/log/syslog | tail -20
```

---

## Test manuel

```bash
# Site 1
sudo python3 /usr/local/bin/netbox_sync_site1.py

# Site 2
sudo python3 /usr/local/bin/netbox_sync_site2.py
```

### Exemple de sortie

```
2026-05-29 16:06:54 [INFO] ==================================================
2026-05-29 16:06:54 [INFO] Démarrage synchronisation IPAM - Site 1
2026-05-29 16:06:54 [INFO] ==================================================
2026-05-29 16:06:55 [INFO] Scan du réseau 10.10.20.0/24...
2026-05-29 16:06:59 [INFO]   Hôte actif : 10.10.20.1 (_gateway)
2026-05-29 16:06:59 [INFO]   Hôte actif : 10.10.20.10 (vm1-1)
2026-05-29 16:07:02 [INFO]   IP mise à jour : 10.10.20.1 (_gateway)
2026-05-29 16:07:02 [INFO]   IP mise à jour : 10.10.20.10 (vm1-1)
2026-05-29 16:07:02 [INFO] Terminé - Créées: 0 | Mises à jour: 2 | Inchangées: 0
```

---

## Vérification dans Netbox

1. Aller sur `http://netbox.cia.local`
2. **IPAM → IP Addresses**

Les IPs découvertes automatiquement apparaissent avec :
- **Status** : Active
- **Description** : "Découvert automatiquement - Site X - date"

---

## Consulter les logs

```bash
# Site 1
tail -f /var/log/netbox_sync_site1.log

# Site 2
tail -f /var/log/netbox_sync_site2.log
```

---

## Dépannage

### Erreur de connexion à Netbox

```bash
# Vérifier que Netbox est accessible
curl -s http://10.2.0.10:8001/api/ | head -5

# Vérifier le token
curl -s -H "Authorization: Token TON_TOKEN" http://10.2.0.10:8001/api/ipam/ip-addresses/ | head -20
```

### Le cron ne se lance pas

```bash
# Vérifier que le service cron tourne
sudo systemctl status cron

# Redémarrer si nécessaire
sudo systemctl restart cron
```
