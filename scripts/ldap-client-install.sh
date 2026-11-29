#!/bin/bash
# Configura la máquina "xampp" como cliente LDAP mediante SSSD.
# Se ejecuta en la máquina "xampp":  sudo bash ldap-client-install.sh

set -ex

cd "$(dirname "$0")"
source .env

# 1. Instalar SSSD y los módulos de NSS y PAM
apt update
DEBIAN_FRONTEND=noninteractive apt install -y sssd-ldap libnss-sss libpam-sss ldap-utils

# 2. Escribir la configuración de SSSD
cat > /etc/sssd/sssd.conf <<EOF
[sssd]
services = nss, pam
domains = $LDAP_DOMAIN

[domain/$LDAP_DOMAIN]
id_provider = ldap
auth_provider = ldap
ldap_uri = ldap://$LDAP_SERVER_IP
ldap_search_base = $LDAP_BASE_DN
ldap_auth_disable_tls_never_use_in_production = true
cache_credentials = true
EOF

# SSSD no arranca si el archivo no tiene permisos 600
chmod 600 /etc/sssd/sssd.conf

# 3. Activar SSSD en PAM y la creación automática del directorio personal
pam-auth-update --enable sss --enable mkhomedir

# 4. Reiniciar el servicio
systemctl enable sssd
systemctl restart sssd

# 5. Comprobación: estos usuarios no existen en /etc/passwd, vienen de LDAP
getent passwd alumno1
id alumno1
getent group alumnos
