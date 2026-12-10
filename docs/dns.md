# DNS - Infrastructure CIA

## Description

Le DNS interne est géré par **dnsmasq** sur deux niveaux : un serveur DNS principal sur Site 1 (vm2-1) et un forwarder sur le bastion Site 2 (vm2-2). Toutes les VMs et les clients VPN peuvent résoudre les noms `*.cia.local` des deux sites grâce au forwarding inter-sites via le tunnel VPN.

---

## Architecture

```
Internet
    │
    └─► Client VPN (10.99.99.x)
              │ DNS poussé : 10.10.10.10
              │
              ▼
┌─────────────────────────────────────────────────────────┐
│                      Site 1                             │
│                                                         │
│  vm2-1 (10.10.10.10)                                    │
│  ┌─────────────────────────────────────┐                │
│  │  dnsmasq PRINCIPAL                  │                │
│  │  - Zone cia.local (autoritatif)     │                │
│  │  - Records A pour toutes les VMs    │                │
│  │  - pfSense S1 et S2                 │                │
│  │  - Forward Internet → 8.8.8.8       │                │
│  └─────────────────────────────────────┘                │
└──────────────────────────┬──────────────────────────────┘
                           │ Tunnel VPN
┌──────────────────────────▼──────────────────────────────┐
│                      Site 2                             │
│                                                         │
│  vm2-2 (10.2.10.10)                                     │
│  ┌─────────────────────────────────────┐                │
│  │  dnsmasq FORWARDER                  │                │
│  │  - Forward cia.local → 10.10.10.10  │                │
│  │  - Forward Internet → 8.8.8.8       │                │
│  └─────────────────────────────────────┘                │
└─────────────────────────────────────────────────────────┘
```

---

## Enregistrements DNS

Tous définis dans `/etc/dnsmasq.conf` sur **vm2-1** :

| Nom | IP | Description |
|-----|----|-------------|
| `vm1-1.cia.local` | `10.10.20.10` | Bastion Site 1 |
| `vm2-1.cia.local` | `10.10.10.10` | DNS + Elasticsearch Site 1 |
| `vm1-2.cia.local` | `10.2.0.10` | Services Site 2 (Kibana, NetBox, Nginx) |
| `vm2-2.cia.local` | `10.2.10.10` | Bastion S2 + DNS forwarder |
| `pfsense-s1.cia.local` | `10.10.10.1` | pfSense Site 1 (IP LAN) |
| `pfsense-s2.cia.local` | `10.2.0.1` | pfSense Site 2 (IP LAN) |
| `netbox.cia.local` | `10.2.0.10` | Netbox IPAM |
| `kibana.cia.local` | `10.2.0.10` | Kibana |
| `elasticsearch.cia.local` | `10.10.10.10` | Elasticsearch |
| `app.cia.local` | `10.2.0.10` | Application web interne |
| `nginx.cia.local` | `10.2.0.10` | Nginx |
| `vault.cia.local` | `10.10.10.10` | HashiCorp Vault |


---

## Configuration

### Serveur DNS principal - vm2-1 (`/etc/dnsmasq.conf`)

```ini
# DNS Principal Site 1
domain=cia.local
local=/cia.local/

# VMs Site 1
address=/vm1-1.cia.local/10.10.20.10
address=/vm2-1.cia.local/10.10.10.10

# VMs Site 2
address=/vm1-2.cia.local/10.2.0.10
address=/vm2-2.cia.local/10.2.10.10

# pfSense (IP LAN)
address=/pfsense-s1.cia.local/10.10.10.1
address=/pfsense-s2.cia.local/10.2.0.1

# Services
address=/netbox.cia.local/10.2.0.10
address=/kibana.cia.local/10.2.0.10
address=/elasticsearch.cia.local/10.10.10.10
address=/app.cia.local/10.2.0.10
address=/nginx.cia.local/10.2.0.10
address=/vault.cia.local/10.10.10.10

# Forwarders publics
server=8.8.8.8
server=1.1.1.1

# Interface d'écoute
interface=enp6s18
listen-address=127.0.0.1,10.10.10.10
bind-interfaces
```

### Forwarder DNS Site 2 - vm2-2 (`/etc/dnsmasq.conf`)

```ini
# DNS Forwarder Site 2
domain=cia.local

# Forward cia.local vers DNS Site 1 via VPN
server=/cia.local/10.10.10.10

# Forwarders publics
server=8.8.8.8
server=1.1.1.1

interface=enp6s18
listen-address=127.0.0.1,10.2.10.10
bind-interfaces
```

---

## Configuration des clients (systemd-resolved)

### VMs Site 1 (vm1-1, vm2-1)

```ini
[Resolve]
DNS=10.10.10.10
FallbackDNS=8.8.8.8 1.1.1.1
Domains=cia.local
```

### VMs Site 2 (vm1-2, vm2-2)

```ini
[Resolve]
DNS=10.2.10.10
FallbackDNS=8.8.8.8 1.1.1.1
Domains=cia.local
```

```bash
sudo systemctl restart systemd-resolved
```


## Accès depuis un client VPN

Une fois connecté au VPN CIA (`10.99.99.x`), tous les services sont accessibles par nom :

| URL | Service |
|-----|---------|
| `https://pfsense-s1.cia.local` | pfSense Site 1 |
| `https://pfsense-s2.cia.local` | pfSense Site 2 |
| `http://netbox.cia.local` | Netbox IPAM |
| `http://kibana.cia.local` | Kibana |
| `https://vault.cia.local:8200` | HashiCorp Vault |

> **pfSense** : ajouter le nom dans **System → Advanced → Admin Access → Alternate Hostnames** pour éviter l'erreur DNS rebind.

---

## Flux DNS inter-sites

```
VM Site 2 (vm1-2)
  │ ping vm2-1.cia.local
  ↓ systemd-resolved → 10.2.10.10
Bastion S2 - dnsmasq forwarder (vm2-2)
  │ forward cia.local →
  ↓ via tunnel VPN
DNS Principal Site 1 (vm2-1)
  │ répond : vm2-1.cia.local = 10.10.10.10
  ↓
Réponse OK (~1ms)
```

---

## Règles firewall requises

| pfSense | Interface | Source | Destination | Port | Description |
|---------|-----------|--------|-------------|------|-------------|
| S1 | LAN | `10.10.10.10` | `10.2.10.0/24` | 53 TCP/UDP | DNS replies S1 → S2 |
| S2 | OPT1 | `10.2.10.10` | `10.10.10.10` | 53 TCP/UDP | DNS query S2 → S1 |

---

## Ajouter un nouvel enregistrement

```bash
sudo nano /etc/dnsmasq.conf
# Ajouter :
address=/nouveau-service.cia.local/10.X.X.X

sudo systemctl restart dnsmasq
```

---

## Dépannage

### dnsmasq ne démarre pas (port 53 occupé)

```bash
sudo ss -tlnp | grep :53
sudo systemctl stop systemd-resolved
sudo systemctl start dnsmasq
```

### La résolution inter-sites ne fonctionne pas

```bash
# Vérifier VPN actif
ping 10.10.10.10

# Tester DNS directement
dig @10.10.10.10 kibana.cia.local

# Vérifier dnsmasq
sudo systemctl status dnsmasq
sudo journalctl -u dnsmasq -n 20 --no-pager
```

### Tester depuis Windows (client VPN)

```cmd
nslookup pfsense-s1.cia.local 10.10.10.10
ipconfig /flushdns
```

---

## Notes importantes

> **Le forwarding DNS dépend du tunnel VPN** - si le kill switch est activé, la résolution `*.cia.local` depuis Site 2 ne fonctionnera plus.

> **pfSense utilise l'IP LAN** pour le DNS - pas l'IP WAN publique ni l'IP OPT1 bastion.
