# Choix technologiques

> **Document de cadrage (phase 1)**, rédigé avant le déploiement. L'architecture effectivement déployée est décrite dans le [README](../README.md) et dans [reseau-pfsense.md](reseau-pfsense.md).


## 1. Contexte et Objectifs

Le projet CIA vise à concevoir, déployer et sécuriser une infrastructure hybride composée de deux sites distincts :

- Site 1 : On-Prem
- Site 2 : Remote

L’infrastructure doit intégrer :

- Une interconnexion VPN site-à-site
- Des pare-feux sur chaque site avec capacité de coupure d’urgence
- Un bastion pour l’accès externe sécurisé
- Un IPAM automatisé (NetBox)
- Une centralisation des logs (Elastic / Elasticsearch)
- Un site web accessible uniquement depuis le réseau interne
- Une architecture évolutive permettant l’ajout futur de nouveaux sites

Ces exigences sont définies dans le cahier des charges du projet 


## 2. Contraintes Techniques Imposées

Le cadre pédagogique impose les éléments suivants :

- Hyperviseur : Proxmox VE
- Pare-feu : pfSense
- Systèmes serveurs : Ubuntu Server
- Maximum 3 machines virtuelles par site
- Deux sites distincts (On-Prem + Remote)
- VPN site-à-site sécurisé
- Capacité de coupure d’urgence
- DNS forwarding entre sites
- Documentation claire et reproductible

Ces contraintes structurent directement l’architecture retenue.

L’analyse technologique porte donc principalement sur l’organisation des rôles, la segmentation réseau et la sécurisation des flux sous contrainte.


## 3. Organisation des Machines Virtuelles

Chaque site dispose de 3 VMs :

### Site 1 - On-Prem

- VM 1 : pfSense (Firewall + VPN + Kill Switch)
- VM 2 : Ubuntu Server - Bastion
- VM 3 : Ubuntu Server - Services cœur :
  - NetBox (IPAM)
  - DNS principal
  - Elasticsearch (centralisation des logs)

### Site 2 - Remote

- VM 1 : pfSense (Firewall + VPN + Kill Switch)
- VM 2 : Ubuntu Server - Bastion
- VM 3 : Ubuntu Server - Application interne


## 4. Analyse des Composants

### 4.1 Proxmox VE (Imposé)

Proxmox constitue la plateforme de virtualisation bare-metal.

L’analyse a porté sur :

- La structuration logique des VMs
- La segmentation via pfSense
- La gestion des interfaces réseau
- La compatibilité future avec Infrastructure as Code


### 4.2 pfSense (Imposé)

pfSense assure :

- Le filtrage réseau stateful
- La segmentation LAN / DMZ
- La terminaison du tunnel VPN
- L’implémentation du Kill Switch
- Le contrôle des flux inter-sites

L’étude s’est concentrée sur :

- La logique des règles firewall
- Le principe du "default deny"
- La stratégie d’isolement d’urgence
- La gestion sécurisée du VPN


### 4.3 Ubuntu Server (Imposé)

Ubuntu Server héberge les services applicatifs.

Les choix d’architecture ont porté sur :

- La séparation Bastion / Services
- La centralisation des logs
- L’optimisation sous contrainte de ressources
- La sécurisation des accès SSH


### 4.4 OpenVPN (intégré à pfSense)

Le tunnel VPN est établi et géré par les deux pare-feux pfSense.

Objectifs :

- Chiffrement du trafic inter-sites
- Isolation réseau
- Contrôle des flux autorisés

Alternative étudiée : WireGuard  
OpenVPN a été retenu pour sa maturité et son intégration native.


### 4.5 NetBox (IPAM)

NetBox joue le rôle de Source of Truth réseau.

Il permet :

- La gestion des préfixes
- La documentation des équipements
- Une intégration future avec l’automatisation

**Alternative étudiée :**
- phpIPAM (moins orienté automatisation avancée)


### 4.6 Elastic / Elasticsearch

Elastic est utilisé pour :

- La centralisation des logs pfSense
- La journalisation des connexions Bastion
- L’analyse sécurité
- Recherche rapide

**Alternative possible :**
- Graylog
- Loki + Grafana


## 5. Principes d’Architecture Retenus

- Séparation claire LAN / DMZ
- Bastion dédié au site Remote
- Centralisation des logs sur Site 1
- NetBox unique comme référentiel IP
- Kill Switch implémenté au niveau firewall
- Admin fallback indépendant du VPN


## 6. Points de Vigilance Identifiés

- Limitation stricte à 3 VMs par site
- Mutualisation des rôles sur certaines VMs
- Complexité du DNS forwarding inter-sites
- Sécurisation du Bastion exposé en WAN
- Gestion rigoureuse des certificats VPN

Ces points seront validés en phase de POC.


## 7. Conclusion

L’exploration technologique confirme la faisabilité d’une architecture hybride sécurisée respectant les contraintes imposées.

L’ingénierie porte principalement sur :

- La structuration logique
- La sécurisation des flux
- La segmentation réseau
- La résilience opérationnelle


La phase suivante consistera à formaliser l’architecture logique détaillée et à préparer le déploiement progressif des composants.