# Contraintes et risques identifiés

> **Document de cadrage (phase 1)**, rédigé avant le déploiement. L'architecture effectivement déployée est décrite dans le [README](../README.md) et dans [reseau-pfsense.md](reseau-pfsense.md).


## 1. Contraintes Structurelles

### 1.1 Limitation à 3 VMs par site

Le cahier des charges impose un maximum de 3 machines virtuelles par site Proxmox 

### Impact :
- Mutualisation obligatoire des services
- Arbitrage entre séparation logique et contrainte technique
- Risque de concentration des rôles critiques

### Décision provisoire :
Site 1 : 
- 1 VM pfSense
- 1 VM Ubuntu - Bastion
- 1 VM Ubuntu - Services cœur (NetBox + DNS + Elasticsearch)
Site 2 :
- 1 VM pfSense
- 1 VM Ubuntu - Bastion
- 1 VM Ubuntu - Application interne


### 1.2 Proxmox mutualisé (infrastructure non modifiable)

L’hyperviseur Proxmox est mutualisé et nous ne pouvons pas modifier la couche physique.

### Impact :
- Pas d’accès à la configuration réseau bare-metal
- Dépendance aux bridges existants
- Limitation sur les VLAN avancés


## 2. Blockers Techniques Potentiels

### 2.1 DNS Forwarding inter-sites

Le projet impose un DNS forwarding entre les deux sites

### Risques :
- Boucles de résolution
- Mauvaise gestion des zones internes
- Latence si tunnel instable

### Plan :
- Définir une hiérarchie DNS claire
- Tester la résolution en environnement isolé


### 2.2 Kill Switch et Continuité d’Administration

Le projet impose une capacité de coupure d’urgence

### Problème :
Un kill switch mal conçu peut bloquer l’accès administrateur.

### Solution envisagée :
- Admin fallback via WAN vers Bastion (restreint)
- Règle firewall prioritaire désactivable
- Documentation claire de procédure de crise


### 2.3 Sécurisation du Bastion

Le bastion est un point d’entrée critique.

### Risques :
- Brute force SSH
- Exposition excessive du WAN
- Mauvaise gestion des clés SSH

### Mesures envisagées :
- Authentification par clé uniquement
- Restriction IP source
- Logging vers Elasticsearch
- Fail2Ban ou équivalent


### 2.4 Gestion des Certificats OpenVPN

La gestion PKI peut devenir un point sensible.

### Risques :
- Mauvaise rotation des certificats
- Mauvaise protection des clés privées
- Complexité en cas d’ajout d’un 3e site

### Plan :
- Centraliser la gestion PKI
- Documenter la procédure de génération


## 3. Risques Organisationnels

- Sous-estimation du temps de configuration VPN
- Complexité du debug réseau inter-sites
- Coordination équipe (architecture vs implémentation)


## 4. Conclusion

Aucun blocker bloquant n’a été identifié à ce stade.

Les contraintes sont connues et intégrées dans la conception.

Les validations techniques seront réalisées en Proof of Concept lors du Follow-up 2.