# Elasticsearch & Kibana - Observabilité CIA

## Description

La stack Elastic est utilisée pour centraliser, indexer et visualiser les logs et métriques de toute l'infrastructure CIA. Filebeat collecte les logs système et Metricbeat remonte les métriques (CPU, RAM, disque, réseau) depuis les 4 VMs vers Elasticsearch.

---

## Architecture

```
                    ┌─────────────────────────────────────┐
                    │         Site 1                      │
                    │                                     │
  vm1-1 (bastion)   │  Filebeat + Metricbeat              │
  10.10.20.10       │         │                           │
                    │         ▼                           │
  vm2-1             │  Elasticsearch (vm2-1)              │
  10.10.10.10  ─────┼─► 10.10.10.10:9200                 │
                    │                                     │
                    └─────────────────────────────────────┘
                              ▲
                              │ VPN inter-sites
                              │
                    ┌─────────────────────────────────────┐
                    │         Site 2                      │
                    │                                     │
  vm1-2 (services)  │  Filebeat + Metricbeat              │
  10.2.0.10         │         │                           │
                    │         │                           │
  vm2-2 (bastion)   │  Filebeat + Metricbeat              │
  10.2.10.10        │         │                           │
                    │         │                           │
                    │  Kibana (vm1-2)                     │
                    │  10.2.0.10:5601                     │
                    │  kibana.cia.local                   │
                    └─────────────────────────────────────┘
```

---

## Composants

| Composant | VM | IP | Port | URL |
|-----------|----|----|------|-----|
| Elasticsearch | vm2-1 | 10.10.10.10 | 9200 | `https://elasticsearch.cia.local:9200` |
| Kibana | vm1-2 | 10.2.0.10 | 5601 | `http://kibana.cia.local` |
| Filebeat | toutes les VMs | - | - | - |
| Metricbeat | toutes les VMs | - | - | - |

---

## Agents déployés

| VM | Site | Filebeat | Metricbeat |
|----|------|----------|------------|
| vm1-1 | Site 1 | Oui | Oui |
| vm2-1 | Site 1 | Oui | Oui |
| vm1-2 | Site 2 | Oui | Oui |
| vm2-2 | Site 2 | Oui | Oui |

---

## Accès Kibana

Kibana est accessible **uniquement depuis le réseau interne** :

```
http://kibana.cia.local
```

Ou directement par IP :

```
http://10.2.0.10:5601
```

### Connexion

- **Utilisateur** : `elastic`
- **Mot de passe** : stocké dans Vault (`vault.cia.local:8200`)

---

## Vérification des services

### Elasticsearch

```bash
# Depuis vm2-1
sudo systemctl status elasticsearch

# Tester l'API
curl -k -u elastic:<MOT_DE_PASSE> https://localhost:9200

# Vérifier l'état du cluster
curl -k -u elastic:<MOT_DE_PASSE> https://localhost:9200/_cluster/health?pretty
```

### Kibana

```bash
# Depuis vm1-2
sudo systemctl status kibana

# Tester l'accès
curl -s http://localhost:5601/api/status | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['status']['overall']['level'])"
```

### Filebeat

```bash
# Sur chaque VM
sudo systemctl status filebeat

# Tester la configuration
sudo filebeat test config
sudo filebeat test output
```

### Metricbeat

```bash
# Sur chaque VM
sudo systemctl status metricbeat

# Tester la configuration
sudo metricbeat test config
sudo metricbeat test output
```

---

## Configuration Filebeat

Fichier de configuration : `/etc/filebeat/filebeat.yml` (logs système). Le template Ansible [`filebeat.yml.j2`](../ansible/templates/filebeat.yml.j2) ajoute la collecte des logs Nginx.

```yaml
filebeat.inputs:
  - type: log
    enabled: true
    paths:
      - /var/log/*.log
      - /var/log/syslog
      - /var/log/auth.log

output.elasticsearch:
  hosts: ["https://10.10.10.10:9200"]
  username: "elastic"
  password: "<mot de passe stocké dans Vault>"
  ssl.verification_mode: none

setup.kibana:
  host: "http://10.2.0.10:5601"
```

---

## Configuration Metricbeat

Fichier de configuration : `/etc/metricbeat/metricbeat.yml`

```yaml
metricbeat.modules:
  - module: system
    metricsets:
      - cpu
      - memory
      - network
      - diskio
      - filesystem
    period: 30s
    enabled: true

output.elasticsearch:
  hosts: ["https://10.10.10.10:9200"]
  username: "elastic"
  password: "<mot de passe stocké dans Vault>"
  ssl.verification_mode: none
```

---

## Data streams dans Kibana

Les données sont visibles dans Kibana sous ces data streams :

| Data stream | Contenu |
|-------------|---------|
| `filebeat-*` | Logs système de toutes les VMs |
| `metricbeat-*` | Métriques CPU, RAM, disque, réseau |

### Accéder aux données

1. Aller sur `http://kibana.cia.local`
2. **Discover** → sélectionner `filebeat-*` ou `metricbeat-*`
3. Filtrer par host, par date, par niveau de log

---

## Dashboards disponibles

Des dashboards préconfigurés sont disponibles dans Kibana :

1. **[Filebeat System] Syslog dashboard** - logs système
2. **[Metricbeat System] Host overview** - métriques par hôte
3. **[Metricbeat System] Overview ECS** - vue globale infrastructure

Pour y accéder : **Kibana → Dashboards → rechercher "System"**

---

## Gestion des index

### Voir les index existants

```bash
curl -k -u elastic:<MOT_DE_PASSE> https://10.10.10.10:9200/_cat/indices?v
```

### Voir l'espace disque utilisé

```bash
curl -k -u elastic:<MOT_DE_PASSE> https://10.10.10.10:9200/_cat/allocation?v
```

### Politique ILM (rétention des données)

Les index sont configurés avec une politique ILM de **7 jours** pour éviter la saturation du disque :

```bash
# Vérifier la politique ILM
curl -k -u elastic:<MOT_DE_PASSE> https://10.10.10.10:9200/_ilm/policy/filebeat?pretty
```

---

## Dépannage


### Filebeat ne se connecte pas à Elasticsearch

```bash
# Vérifier la connectivité réseau
curl -k https://10.10.10.10:9200

# Vérifier les logs Filebeat
sudo journalctl -u filebeat --since "1 hour ago" | tail -30
```

### Kibana ne répond pas

```bash
sudo systemctl restart kibana
sudo journalctl -u kibana --since "10 minutes ago" | tail -20
```

---

## Notes importantes

> **Kibana accessible uniquement en interne** - aucun accès depuis internet, uniquement via VPN ou réseau local.

> **Mot de passe Elastic stocké dans Vault** - ne jamais le mettre en clair dans les fichiers de config versionnés.

> **Surveiller l'espace disque de vm2-1** - Elasticsearch peut saturer rapidement le disque sans politique ILM.