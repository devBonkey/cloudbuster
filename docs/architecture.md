# Architecture logique v1

> **Document de cadrage (phase 1)**, rédigé avant le déploiement. L'architecture effectivement déployée est décrite dans le [README](../README.md) et dans [reseau-pfsense.md](reseau-pfsense.md).

> Écart principal : NetBox et Kibana ont finalement été placés sur le Site 2 (vm1-2) pour respecter la limite de 3 VMs par site.


## 1. Vue d’ensemble

L’infrastructure est composée de deux sites distincts :

- Site 1 : On-Prem
- Site 2 : Remote

Les deux environnements sont interconnectés via un VPN site-à-site sécurisé (OpenVPN), conformément aux exigences du projet

Chaque site est protégé par un pare-feu pfSense, qui assure :

- Filtrage stateful
- Segmentation réseau
- Terminaison du tunnel VPN
- Capacité de coupure d’urgence (Kill Switch)


## 2. Architecture du Site 1 (On-Prem)

### 2.1 Rôle

Le Site 1 agit comme site central :

- Hébergement des services cœur
- IPAM (NetBox)
- Centralisation des logs (Elasticsearch)
- DNS principal

### 2.2 Segmentation

Deux zones principales :

- DMZ : Bastion
- LAN : Services internes

### 2.3 Composants

- pfSense (S1) : firewall, terminaison VPN
- Bastion Host (DMZ) : point d’administration contrôlé
- VM Core Services (LAN) :
  - NetBox (IPAM)
  - DNS
  - Elasticsearch
  - Automatisation


## 3. Architecture du Site 2 (Remote)

### 3.1 Rôle

Le Site 2 héberge :

- Application interne
- Bastion d’accès externe

Il doit être administrable même en cas de coupure du VPN.

### 3.2 Segmentation

- DMZ : Bastion
- LAN : Application et services internes

### 3.3 Composants

- pfSense (S2) : firewall, terminaison VPN
- Bastion Host (DMZ)
- Application VM (LAN)


## 4. Interconnexion

Le tunnel VPN est :

- Site-to-Site
- Chiffré
- Terminé sur les deux pfSense

Il permet :

- Accès applicatif inter-sites
- DNS forwarding
- Synchronisation des services

Les flux seront strictement contrôlés via des règles firewall basées sur le principe du "least privilege".


## 5. Kill Switch (Emergency Cut-Off)

Chaque pfSense dispose d’un mécanisme de coupure d’urgence.

Objectif :

- Isoler immédiatement un site compromis
- Bloquer le trafic inter-sites
- Maintenir l’accès administrateur local


## 6. Admin Fallback

Un mécanisme d’administration de secours est prévu :

- Accès WAN vers Bastion (Site 2)
- SSH restreint par IP source
- Authentification par clé uniquement

Cela garantit la continuité d’administration même si le VPN est désactivé.


## 7. DNS Forwarding

Le DNS forwarding permet :

- Résolution des noms internes entre sites
- Centralisation des zones sur le Site 1
- Cohérence des services interconnectés

## 8. Conclusion

L’architecture logique v1 répond aux exigences fonctionnelles et sécuritaires.

Elle constitue une base évolutive permettant l’ajout futur d’un troisième site sans modification structurelle majeure.