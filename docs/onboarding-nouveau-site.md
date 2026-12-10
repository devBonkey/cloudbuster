# Onboarding d'un nouveau site (S3)

## Objectif

Cette procédure documente l'ajout rapide d'un nouveau site de même forme que le Site 2 :

- un firewall pfSense pour le site
- un bastion en DMZ
- une VM de services en LAN
- un rattachement au VPN inter-sites
- l'intégration dans l'observabilité existante

L'objectif est d'éviter une reconfiguration complète depuis zéro. Le nouveau site réutilise les mêmes briques que S2, avec changement d'IP, de noms DNS et de règles de filtrage.

## Prérequis

- Un pfSense S3 déployé avec une interface WAN, une LAN et une DMZ.
- Une VM bastion S3 joignable depuis le pfSense S3.
- Une VM services S3 joignable depuis le bastion S3.
- La clé Ansible `/home/cia-admin/.ssh/ansible_key` disponible sur la machine d'administration.
- Le tunnel OpenVPN site-à-site déjà défini ou en cours de définition entre pfSense S1 et pfSense S3.

## Hypothèse de plan d'adressage

Exemple de plan réutilisable pour un Site 3 :

- WAN pfSense S3 : IP publique du nouveau site
- LAN S3 : `10.3.0.0/24`
- DMZ S3 : `10.3.10.0/24`
- Bastion S3 : `10.3.10.10`
- Services S3 : `10.3.0.10`

## Fichiers à réutiliser

- Inventaire modèle : `ansible/inventory_site_template.ini`
- Playbooks existants : `ansible/playbooks/`
- Templates Jinja : `ansible/templates/`

## Procédure d'onboarding

### 1. Créer l'inventaire du site

Dupliquer le modèle d'inventaire :

```bash
cp ansible/inventory_site_template.ini ansible/inventory_site3.ini
```

Remplacer ensuite :

- `S3_BASTION_IP` par l'IP du bastion du nouveau site
- `S3_SERVICE_IP` par l'IP de la VM services du nouveau site

### 2. Ajouter les accès SSH et ProxyJump

Vérifier que le bastion S3 est joignable avec la clé Ansible. L'inventaire modèle est déjà prévu pour forcer le rebond vers le bastion S3.

Test minimal :

```bash
ansible -i ansible/inventory_site3.ini services_s3 -m ping
ansible -i ansible/inventory_site3.ini bastion_s3 -m ping
```

### 3. Intégrer le site au VPN inter-sites

Configurer sur pfSense S3 :

- le tunnel OpenVPN site-à-site vers S1
- les routes vers `10.10.10.0/24`, `10.10.20.0/24`, `10.2.0.0/24`, `10.2.10.0/24`
- les règles firewall autorisant les flux inter-sites nécessaires

Vérification minimale :

```bash
ping -c 3 10.10.10.10
dig +short vm2-1.cia.local @10.10.10.10
```

### 4. Déployer l'observabilité sur le nouveau site

Le plus rapide est d'ajouter d'abord Filebeat et Metricbeat :

```bash
ansible-playbook -i ansible/inventory_site3.ini ansible/playbooks/install_filebeat.yml
ansible-playbook -i ansible/inventory_site3.ini ansible/playbooks/install_metricbeat.yml
```

### 5. Déployer les services du nouveau site

Selon le rôle voulu pour le site, réutiliser les playbooks existants. Exemples :

```bash
ansible-playbook -i ansible/inventory_site3.ini ansible/playbooks/install_dns.yml
ansible-playbook -i ansible/inventory_site3.ini ansible/playbooks/install_nginx.yml
ansible-playbook -i ansible/inventory_site3.ini ansible/playbooks/install_kibana.yml
```

Remarque : certains playbooks actuels sont encore calibrés pour S1/S2. Si S3 héberge un rôle identique, il faut rattacher les nouveaux hosts au groupe Ansible attendu ou dupliquer légèrement le groupe cible.

### 6. Ajouter la résolution DNS et les accès applicatifs

- Déclarer les nouveaux noms `*.cia.local`
- Ajouter le forwarding nécessaire
- vérifier l'accès à l'application ou aux services exposés par S3

Tests minimaux :

```bash
dig +short app-s3.cia.local @10.10.10.10
curl -I http://10.3.0.10
```

## Checklist de validation

- Le bastion S3 répond en SSH.
- La VM services S3 répond en SSH via ProxyJump.
- Le ping inter-sites fonctionne dans les deux sens.
- Le DNS interne connaît les noms S3.
- Les beats remontent dans Elasticsearch/Kibana.
- Les services applicatifs du site S3 répondent.

## Limites actuelles

- Le dépôt contient un modèle d'onboarding et des playbooks réutilisables, mais pas encore un provisionnement Terraform complet de pfSense/VMs.
- Certains groupes Ansible sont encore nommés selon S1/S2 et devront être factorisés davantage si plus de sites sont ajoutés.
- La procédure reste suffisante pour montrer qu'un nouveau site peut être intégré rapidement sans repartir de zéro.