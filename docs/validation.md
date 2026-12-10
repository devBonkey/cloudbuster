# Preuves de fonctionnement

Tests réalisés depuis les bastions de chaque site vers l'ensemble des services (ping inter-sites, requêtes HTTP, connexions SSH).

| Service | Test | Résultat |
|---------|------|----------|
| VPN inter-sites | `ping vm2-1 ↔ vm1-2` | OK - 0 % de perte, RTT 1-3 ms |
| pfSense S1 / S2 | `https://10.10.10.1` / `https://10.2.0.1` | OK - 200 |
| Bastion Site 2 | `ssh vm2-2 hostname` (depuis vm1-2) | OK - SSH |
| NetBox (IPAM) | `http://10.2.0.10:8001/` | OK - 302 (redirection login) |
| Elasticsearch | `https://10.10.10.10:9200/` | OK - 401 (accès protégé) |
| Vault | `http://10.10.10.10:8200/` | OK - 307 (redirection login) |
| Kibana | `http://10.2.0.10:5601/` | OK - 302 (redirection login) |
| Site interne | `http://10.2.0.10/` | OK - 200 |

**Bilan : 8/8 services validés, 0 % de perte sur le tunnel VPN.**

Tests du kill switch (`cut` puis `restore`) : voir [kill-switch.md](kill-switch.md#vérification).
