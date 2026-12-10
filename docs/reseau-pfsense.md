# Infrastructure CIA - Configuration Réseau & pfSense

## Vue d'ensemble

L'infrastructure CIA est composée de deux sites Proxmox interconnectés via un tunnel OpenVPN site-to-site, avec un firewall pfSense sur chaque site.

---

## Schéma général

```
Internet
    │
    ├─────────────────────────────────────────────────────────┐
    │                                                         │
    ▼                                                         ▼
pfSense S1 (<WAN_S1>)                    pfSense S2 (<WAN_S2>)
    │                                                         │
    │◄──────────── Tunnel OpenVPN (10.99.0.0/30) ───────────►│
    │                                                         │
    ├─► LAN (10.10.10.0/24)          ├─► LAN (10.2.0.0/24)
    │     └─► vm2-1                  │     └─► vm1-2
    │                                │
    └─► OPT1 (10.10.20.0/24)        └─► OPT1 (10.2.10.0/24)
          └─► vm1-1 (bastion)              └─► vm2-2 (bastion)
```

---

## Site 1 - On-Premise

### pfSense S1

| Interface | Nom | IP | Réseau | Rôle |
|-----------|-----|----|--------|------|
| WAN | vtnet0 | `<WAN_S1>/24` | Internet | Accès public |
| LAN | vtnet1 | `10.10.10.1/24` | `10.10.10.0/24` | Zone services |
| OPT1 | vtnet2 | `10.10.20.1/24` | `10.10.20.0/24` | Zone admin/bastion |

### VMs Site 1

| VM | IP | Services |
|----|----|---------|
| vm1-1 (bastion) | `10.10.20.10` | SSH ProxyJump, Kill switch, IPAM sync |
| vm2-1 | `10.10.10.10` | Elasticsearch, Vault, DNS (dnsmasq), Filebeat, Metricbeat |

### Accès SSH Site 1

```bash
# Accès direct au bastion S1 (port 2222)
ssh -i ~/.ssh/ansible_key -p 2222 cia-admin@<WAN_S1>

# Accès aux VMs internes via bastion
ssh -i ~/.ssh/ansible_key -J cia-admin@<WAN_S1>:2222 cia-admin@10.10.10.10
```

---

## Site 2 - Remote/Cloud

### pfSense S2

| Interface | Nom | IP | Réseau | Rôle |
|-----------|-----|----|--------|------|
| WAN | vtnet0 | `<WAN_S2>/24` | Internet | Accès public |
| LAN | vtnet1 | `10.2.0.1/24` | `10.2.0.0/24` | Zone services |
| OPT1 | vtnet2 | `10.2.10.1/24` | `10.2.10.0/24` | Zone admin/bastion |

### VMs Site 2

| VM | IP | Services |
|----|----|---------|
| vm1-2 | `10.2.0.10` | Kibana, Netbox, Nginx, Filebeat, Metricbeat, IPAM sync |
| vm2-2 (bastion) | `10.2.10.10` | SSH ProxyJump, DNS forwarder, Kill switch S2, Filebeat, Metricbeat |

### Accès SSH Site 2

```bash
# Accès au bastion S2 via bastion S1
ssh -i ~/.ssh/ansible_key \
  -o ProxyJump=cia-admin@<WAN_S1>:2222 \
  cia-admin@10.2.10.10

# Accès aux VMs internes Site 2
ssh -i ~/.ssh/ansible_key \
  -o ProxyJump=cia-admin@<WAN_S1>:2222,cia-admin@10.2.10.10 \
  cia-admin@10.2.0.10
```

---

## VPN

### Tunnel inter-sites (Site-to-Site)

| Paramètre | Valeur |
|-----------|--------|
| Type | OpenVPN Peer-to-Peer (SSL/TLS) |
| Protocole | UDP4 |
| Port | 1194 |
| Réseau tunnel | `10.99.0.0/30` |
| Chiffrement | AES-256-GCM, AES-128-GCM |
| Digest | SHA256 |
| D-H Params | 2048 bits |
| Serveur | pfSense S1 (`<WAN_S1>:1194`) |
| Client | pfSense S2 (se connecte à S1) |

**Réseaux routés dans le tunnel :**

| Site | Réseaux locaux publiés |
|------|----------------------|
| S1 | `10.10.10.0/24`, `10.10.20.0/24` |
| S2 | `10.2.0.0/24`, `10.2.10.0/24` |

### VPN Client (Remote Access)

| Paramètre | Valeur |
|-----------|--------|
| Type | OpenVPN Remote Access (SSL/TLS + User Auth) |
| Protocole | UDP4 |
| Port | 1195 |
| Réseau clients | `10.99.99.0/24` |
| Chiffrement | AES-256-GCM, AES-256-CBC |
| DNS poussé | `10.10.10.10` |
| Domaine poussé | `cia.local` |

---

## Règles Firewall

### pfSense S1 - WAN

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | Any | * | `<WAN_S1>` | 2222 | SSH admin pfSense |
| Pass | UDP | `<WAN_S2>` | * | WAN | 1194 | OpenVPN S2 inbound |
| Pass | TCP | Any | * | `<WAN_S1>` | 443 | HTTPS pfSense |
| Pass | TCP | Any | * | `10.10.20.10` | 22 | NAT SSH Bastion S1 |
| Pass | UDP | Any | * | WAN | 1195 | OpenVPN VPN clients |

### pfSense S1 - LAN

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | `10.10.20.10` | * | `10.2.0.10` | 8001 | vm1-1 → Netbox S2 |
| Pass | TCP/UDP | `10.10.10.10` | 53 | `10.2.10.0/24` | * | DNS S1 → S2 |
| Pass | TCP | `10.10.10.10` | * | `10.2.10.0/24` | * | Elasticsearch → S2 |
| Pass | TCP | `10.10.10.0/24` | * | `10.10.20.10` | 22 | SSH vers bastion S1 |
| Pass | IPv4 | LAN subnets | * | Any | * | Default allow LAN |

### pfSense S1 - OPT1

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | `10.10.20.10` | * | `10.2.10.10` | 22 | SSH Bastion S1 → S2 |
| Pass | TCP | `10.10.20.10` | * | `10.2.0.10` | 8001 | vm1-1 → Netbox |
| Pass | IPv4 | Any | * | Any | * | Default allow OPT1 |

### pfSense S1 - OpenVPN

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | `10.99.99.0/24` | * | `10.10.10.0/24` | * | VPN users → LAN S1 |
| Pass | TCP | `10.99.99.0/24` | * | `10.2.0.0/24` | * | VPN users → LAN S2 |
| Pass | TCP | `10.10.20.0/24` | * | `10.2.10.10` | 22 | SSH Bastion S1 → S2 |
| Pass | IPv4 | Any | * | Any | * | Allow OpenVPN traffic |

### pfSense S2 - WAN

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | Any | * | `<WAN_S2>` | 443/2222 | SSH/HTTPS admin |
| Pass | UDP | `<WAN_S1>` | 1194 | WAN | 1194 | OpenVPN S1 inbound |

### pfSense S2 - LAN

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | `10.2.0.0/24` | * | `10.99.99.0/24` | * | TEST |
| Pass | IPv4 | LAN subnets | * | Any | * | Default allow LAN |

### pfSense S2 - OPT1

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | `10.2.10.10` | * | `10.10.10.10` | 9200 | Bastion S2 → ES S1 |
| Pass | TCP | `10.2.10.10` | * | `10.10.10.10` | 8200 | Bastion S2 → Vault S1 |
| Pass | TCP/UDP | `10.2.10.10` | * | `10.10.10.10` | 53 | DNS query S2 → S1 |
| Block | IPv4 | `10.2.10.0/24` | * | `10.10.10.0/24` | * | Block DMZ → LAN S1 |
| Pass | IPv4 | Any | * | Any | * | Allow OPT1 internet |
| Pass | IPv4 | `10.2.10.0/24` | * | `10.2.0.0/24` | * | DMZ → LAN S2 |

### pfSense S2 - OpenVPN

| Action | Protocol | Source | Port | Destination | Port | Description |
|--------|----------|--------|------|-------------|------|-------------|
| Pass | TCP | `10.2.0.0/24` | * | `10.10.20.0/24` | * | Netbox S2 → S1 |
| Pass | TCP | `10.2.0.0/24` | * | `10.10.10.10` | 8200 | vm2-2 → Vault S1 |
| Pass | TCP | `10.10.10.0/24` | * | `10.2.0.10` | 2222 | SSH S1 → bastion S2 |
| Pass | IPv4 | Any | * | Any | * | Allow OpenVPN traffic |

---

## Services par VM

| Service | VM | IP:Port | Accessible depuis |
|---------|----|---------|--------------------|
| Elasticsearch | vm2-1 | `10.10.10.10:9200` | Réseau interne + VPN |
| Kibana | vm1-2 | `10.2.0.10:5601` | Réseau interne + VPN |
| Netbox | vm1-2 | `10.2.0.10:8001` | Réseau interne + VPN |
| Vault | vm2-1 | `10.10.10.10:8200` | Réseau interne + VPN |
| DNS | vm2-1 | `10.10.10.10:53` | Réseau interne + VPN |
| DNS forwarder | vm2-2 | `10.2.10.10:53` | Site 2 uniquement |
| pfSense S1 | - | `10.10.10.1:443` | Réseau interne + VPN |
| pfSense S2 | - | `10.2.0.1:443` | Réseau interne + VPN |

---

## DNS interne

| Nom | IP |
|-----|----|
| `pfsense-s1.cia.local` | `10.10.10.1` |
| `pfsense-s2.cia.local` | `10.2.0.1` |
| `elasticsearch.cia.local` | `10.10.10.10` |
| `vault.cia.local` | `10.10.10.10` |
| `kibana.cia.local` | `10.2.0.10` |
| `netbox.cia.local` | `10.2.0.10` |
| `vm1-1.cia.local` | `10.10.20.10` |
| `vm2-1.cia.local` | `10.10.10.10` |
| `vm1-2.cia.local` | `10.2.0.10` |
| `vm2-2.cia.local` | `10.2.10.10` |

---

## Inventaire Ansible

Voir [`ansible/inventory.ini`](../ansible/inventory.ini) : les VMs du Site 2 sont atteintes en rebond par le bastion S2 (ProxyJump).

---

## Notes importantes

> **Accès pfSense** - utiliser les IPs LAN (`10.10.10.1` et `10.2.0.1`) depuis le VPN, jamais les IPs WAN publiques depuis l'intérieur.

> **SSH** - toujours passer par le bastion S1 (`<WAN_S1>:2222`) pour accéder aux VMs internes. Jamais d'accès direct depuis internet.

> **Kill switch** - disponible sur vm1-1 (Site 1) et vm2-2 (Site 2) via `killswitch.sh` et `killswitch_s2.sh`.

> **Fuseau horaire** - toutes les VMs configurées en `Europe/Paris` (CEST, UTC+2).