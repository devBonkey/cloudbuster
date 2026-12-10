# Kill Switch - CIA Infrastructure

> **Le code de ces scripts n'est pas inclus dans ce dépôt.** Ce document décrit leur fonctionnement, leur déploiement et leur exploitation.

## Description

Le kill switch permet d'isoler en urgence un site de l'infrastructure en coupant le tunnel VPN inter-sites. La coupure est immédiate et la reprise est possible à tout moment.

---

## Architecture

```
Site 1 (pfSense S1 - <WAN_S1>)          Site 2 (pfSense S2 - <WAN_S2>)
        |                                            |
   vm1-1 (bastion)                            vm2-2 (bastion)
   killswitch.sh                              killswitch_s2.sh
        |                                            |
        └──────────── Tunnel OpenVPN ────────────────┘
                      10.99.0.0/30
```

| Script | Déployé sur | Agit sur | Protège |
|--------|------------|----------|---------|
| `killswitch.sh` | vm1-1 (Site 1) | pfSense S1 | Site 1 contre Site 2 compromis |
| `killswitch_s2.sh` | vm2-2 (Site 2) | pfSense S2 | Site 2 contre Site 1 compromis |

---

## Prérequis

- Accès SSH au bastion du site concerné
- Script déployé dans `/usr/local/bin/`
- Clé API pfSense configurée dans le script
- `curl` et `python3` installés sur la VM

---

## Installation

### Site 1 (vm1-1)

```bash
# crée le fichier pour le script et copier le code
sudo nano /usr/local/bin/killswitch.sh
sudo chmod +x /usr/local/bin/killswitch.sh

# Configurer la clé API
sudo nano /usr/local/bin/killswitch.sh
# Modifier : API_KEY="CLE API"

# Créer le fichier de log
sudo touch /var/log/killswitch.log
sudo chmod 644 /var/log/killswitch.log
```

### Site 2 (vm2-2)

```bash
#  crée le fichier pour le script et copier le code
sudo nano /usr/local/bin/killswitch_s2.sh
sudo chmod +x /usr/local/bin/killswitch_s2.sh

# Configurer la clé API
sudo nano /usr/local/bin/killswitch_s2.sh
# Modifier : API_KEY="CLE API"

# Créer le fichier de log
sudo touch /var/log/killswitch_s2.log
sudo chmod 644 /var/log/killswitch_s2.log
```

---

## Utilisation

### Commandes disponibles

```bash
sudo killswitch.sh status    # Affiche l'état du tunnel
sudo killswitch.sh cut       # Coupe le tunnel (isolation d'urgence)
sudo killswitch.sh restore   # Rétablit le tunnel
```

### Scénario 1 - Site 2 compromis, isoler depuis Site 1

```bash
# Depuis vm1-1
sudo killswitch.sh cut
```

Le tunnel est coupé, Site 2 ne peut plus joindre Site 1.

Pour rétablir :
```bash
sudo killswitch.sh restore
# Attendre 30-60 secondes pour que le tunnel remonte
ping -c 3 10.2.0.10  # Vérifier la connectivité
```

### Scénario 2 - Site 1 compromis, isoler depuis Site 2

```bash
# Depuis vm2-2
sudo killswitch_s2.sh cut
```

Le tunnel est coupé, Site 1 ne peut plus joindre Site 2.

Pour rétablir :
```bash
sudo killswitch_s2.sh restore
# Attendre 30-60 secondes pour que le tunnel remonte
ping -c 3 10.10.10.10  # Vérifier la connectivité
```

---

## Ce que fait le script

### Lors d'une coupure (`cut`)

1. Désactive la règle firewall OpenVPN via l'API pfSense
2. Applique les règles firewall
3. Vide les états firewall existants (`pfctl -k`)
4. Tue le process OpenVPN du tunnel inter-sites uniquement
5. Supprime les routes vers le site distant
6. Logge l'action dans `/var/log/killswitch.log`

### Lors d'une reprise (`restore`)

1. Réactive la règle firewall OpenVPN
2. Applique les règles firewall
3. Relance le daemon OpenVPN
4. Remet les routes vers le site distant
5. Logge l'action dans `/var/log/killswitch.log`

---

## Vérification

### Vérifier que la coupure est effective

```bash
# Depuis Site 1 après cut
ping -c 3 10.2.0.10     # Doit donner 100% packet loss
ping -c 3 10.2.10.10    # Doit donner 100% packet loss

```

### Vérifier que la reprise est effective

```bash
# Depuis Site 1 après restore (attendre 30-60s)
ping -c 3 10.2.0.10     # Doit répondre
ping -c 3 10.2.10.10    # Doit répondre

```

### Consulter les logs

```bash
cat /var/log/killswitch.log
# Exemple de sortie :
# 2026-05-29 10:15:32 KILL SWITCH ACTIVÉ - Tunnel VPN S1-S2 coupé par cia-admin
# 2026-05-29 10:18:45 REPRISE - Tunnel VPN S1-S2 rétabli par cia-admin
```

---

## Configuration pfSense requise

### API REST

- Package : `pfSense-2.8.1-pkg-RESTAPI`
- Interface autorisée : `OPT1` (réseau bastion)
- Authentication : `Key`

### Règles firewall

| pfSense | Règle | Action |
|---------|-------|--------|
| S1 | OpenVPN S2 inbound (WAN, id:1) | Désactivée lors du cut |
| S2 | OpenVPN S1 inbound (WAN, id:1) | Désactivée lors du cut |

---

## Notes importantes

> **Ne jamais utiliser `killall openvpn`** - cela tue aussi le VPN client utilisateur et déconnecte les administrateurs.

> **Le tunnel peut mettre 30-60 secondes à remonter** après un `restore` - c'est normal, OpenVPN doit renegocier les clés.
