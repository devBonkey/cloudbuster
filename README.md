# Cloud Buster - Infrastructure hybride sécurisée sur deux sites

> Projet d'équipe EPITECH MSc Pro (Cloud & Cybersécurité), janvier - juin 2026.
> Conception, déploiement et sécurisation de deux sites Proxmox interconnectés : pare-feu pfSense, VPN site-à-site, bastions, gestion des secrets, logs centralisés, IPAM et procédure d'ajout d'un nouveau site.

![Architecture](docs/diagrams/architecture.png)

> L'infrastructure était hébergée sur le Proxmox mis à disposition par l'école, arrêté depuis la fin du module. Ce dépôt en conserve le code, les procédures et les résultats des tests ([preuves de fonctionnement](docs/validation.md)).

---

## En bref

| | |
|---|---|
| **Périmètre** | 2 sites (On-Prem + Remote), 3 VMs max par site, 9 services |
| **Réseau** | pfSense par site, segmentation LAN / DMZ, tunnel OpenVPN site-à-site, VPN nomade |
| **Accès** | Bastions en DMZ, SSH par clé uniquement, certificats SSH signés par Vault (TTL 30 jours) |
| **Supervision** | Elasticsearch + Kibana, Filebeat et Metricbeat sur toutes les VMs |
| **Automatisation** | 8 playbooks Ansible, templates Jinja2, pack de durcissement SSH |
| **Résilience** | Kill switch par site, accès admin de secours, plan de reprise couvrant 6 scénarios |
| **Validation** | 8/8 services validés, 0 % de perte sur le VPN inter-sites ([preuves](docs/validation.md)) |

---

## Mon rôle

Projet réalisé à quatre. J'étais responsable de deux volets :

**Gestion des accès administrateurs** ([détail](docs/acces-vault-ssh.md))
- Mise en place des bastions en DMZ et de l'accès en rebond (ProxyJump) vers les VMs internes des deux sites
- Durcissement SSH de toutes les VMs avec un pack réutilisable et un script de déploiement ([`ssh-hardening/`](ssh-hardening/))
- HashiCorp Vault comme autorité de certification SSH : certificats nominatifs à durée de vie courte (30 jours), stockage des secrets de l'infrastructure

**Observabilité** ([détail](docs/observabilite-elastic.md))
- Déploiement d'Elasticsearch et Kibana, puis de Filebeat et Metricbeat sur les quatre VMs avec Ansible
- Collecte des journaux d'authentification SSH (`auth.log`), Nginx et système ; métriques CPU, RAM, disque et réseau
- Politique de rétention ILM de 7 jours pour maîtriser l'espace disque

---

## Architecture

```
                         Internet
            ┌───────────────┴───────────────┐
            ▼                               ▼
      pfSense S1  ◄── OpenVPN site-à-site ──►  pfSense S2
       │                (10.99.0.0/30)            │
       ├─ DMZ 10.10.20.0/24                       ├─ DMZ 10.2.10.0/24
       │    └─ vm1-1 : bastion, kill switch        │    └─ vm2-2 : bastion, DNS forwarder, kill switch
       └─ LAN 10.10.10.0/24                       └─ LAN 10.2.0.0/24
            └─ vm2-1 : Elasticsearch, Vault, DNS        └─ vm1-2 : Kibana, NetBox, Nginx, app interne
```

| Service | Emplacement | Rôle |
|---------|-------------|------|
| pfSense | 1 par site | Pare-feu stateful, terminaison VPN, kill switch |
| Bastions | DMZ de chaque site | Seul point d'entrée SSH |
| HashiCorp Vault | Site 1 | Secrets + autorité de certification SSH |
| Elasticsearch / Kibana | Site 1 / Site 2 | Centralisation et visualisation des logs |
| NetBox | Site 2 | IPAM, référentiel des adresses (synchronisation automatique toutes les 5 min) |
| dnsmasq | Site 1 (principal) + Site 2 (forwarder) | Zone interne `cia.local`, résolution inter-sites |

Détail réseau et règles firewall : [docs/reseau-pfsense.md](docs/reseau-pfsense.md)

---

## Principes de sécurité appliqués

- **Filtrage par défaut** : sur le WAN, seuls les flux explicitement autorisés passent
- **Segmentation** LAN / DMZ sur chaque site ; blocage DMZ → LAN distant
- **Moindre privilège** : administration uniquement via les bastions, avec un compte dédié (`cia-admin`) et des certificats nominatifs
- **Chiffrement** des échanges inter-sites (AES-256-GCM)
- **Traçabilité** : connexions SSH et événements système centralisés dans Elasticsearch
- **Isolement d'urgence** : un site compromis peut être coupé en une commande, sans perdre l'accès admin local

---

## Documentation

| Document | Contenu |
|----------|---------|
| [Architecture](docs/architecture.md) | Rôle de chaque site, segmentation, interconnexion |
| [Réseau & pfSense](docs/reseau-pfsense.md) | Interfaces, VPN, règles firewall par interface |
| [Accès, Vault & SSH](docs/acces-vault-ssh.md) | Bastions, certificats SSH, durcissement |
| [Observabilité](docs/observabilite-elastic.md) | Elastic, Kibana, Beats, rétention |
| [DNS](docs/dns.md) | Zone interne, forwarding inter-sites |
| [IPAM NetBox](docs/ipam-netbox.md) | Inventaire automatique des adresses |
| [Kill switch](docs/kill-switch.md) | Isolement d'urgence d'un site |
| [Plan de reprise](docs/plan-de-reprise.md) | 6 scénarios d'incident, sauvegardes, reconstruction |
| [Onboarding d'un nouveau site](docs/onboarding-nouveau-site.md) | Procédure pas à pas pour ajouter un site 3 |
| [Preuves de fonctionnement](docs/validation.md) | Tests et résultats |
| [Choix technologiques](docs/choix-technologiques.md) · [Contraintes & risques](docs/contraintes-et-risques.md) | Phase de cadrage |

---

## Structure du dépôt

```
.
├── ansible/
│   ├── inventory.ini                  # Inventaire des 4 VMs (rebond par bastion)
│   ├── inventory_site_template.ini    # Modèle pour un nouveau site
│   ├── group_vars/all/vault.yml.example
│   ├── playbooks/                     # dns, elasticsearch, kibana, filebeat, metricbeat, netbox, nginx, vault
│   ├── templates/                     # Jinja2 (dnsmasq, beats, kibana, netbox)
│   └── files/
├── ssh-hardening/                     # Pack de durcissement SSH + script d'application
└── docs/
    ├── diagrams/
    ├── netplan/                       # Configuration réseau déclarative des VMs
    └── *.md
```

---

## Déploiement

Prérequis : Ansible, et une clé SSH autorisée sur les bastions. Les commandes s'exécutent depuis le bastion S1 (chemins `/home/cia-admin/...` de l'inventaire) ou depuis un poste connecté au VPN nomade.

```bash
# 1. Renseigner les secrets puis les chiffrer
cp ansible/group_vars/all/vault.yml.example ansible/group_vars/all/vault.yml
ansible-vault encrypt ansible/group_vars/all/vault.yml

# 2. Vérifier l'accès aux hôtes (rebond automatique par le bastion)
ansible -i ansible/inventory.ini all -m ping

# 3. Déployer les services
ansible-playbook -i ansible/inventory.ini ansible/playbooks/install_dns.yml --ask-vault-pass
ansible-playbook -i ansible/inventory.ini ansible/playbooks/install_elasticsearch.yml --ask-vault-pass
ansible-playbook -i ansible/inventory.ini ansible/playbooks/install_filebeat.yml --ask-vault-pass
# ...
```

> pfSense, le tunnel VPN et les VMs elles-mêmes ont été configurés manuellement : seule la couche services est automatisée.

---

## Limites connues et améliorations identifiées

Ce dépôt reflète l'état du projet en fin de module. Les points ci-dessous auraient été traités en priorité avant une mise en production :

| Constat | Amélioration prévue |
|---------|---------------------|
| Vault écoute sans TLS (`tls_disable = true`) | Certificat TLS interne sur Vault |
| Beats configurés avec `ssl.verification_mode: none` | Distribuer la CA d'Elasticsearch et vérifier les certificats |
| Beats authentifiés avec le compte `elastic` | Comptes dédiés à droits limités (rôle `beats_writer`) |
| Règles « allow all » sur les interfaces internes (LAN, OPT1) | Remplacer par des règles par flux, comme sur le WAN |
| Interfaces d'administration pfSense exposées sur le WAN | Les restreindre au VPN nomade ou à une liste d'IP |
| VMs et pfSense provisionnés à la main | Terraform (provider Proxmox) pour les VMs |
| Scripts kill switch et synchronisation NetBox non versionnés (code non inclus ici) | Les intégrer au dépôt et les déployer avec Ansible |
| Groupes Ansible nommés par site | Factoriser en rôles pour accélérer l'ajout de sites |

---

## Contexte

- **Formation** : EPITECH MSc Pro, spécialité Cloud & Cybersécurité, module T-NSA-810
- **Équipe** : 4 étudiants, suivi des tâches dans Jira
- **Socle imposé** : Proxmox VE, pfSense, Ubuntu Server, OpenVPN, 3 VMs max par site

Les adresses IP publiques ont été remplacées par `<WAN_S1>` et `<WAN_S2>`.
