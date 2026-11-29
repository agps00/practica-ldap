#!/bin/bash
# Instala y configura el servidor OpenLDAP y carga la estructura LDIF.
# Se ejecuta en la máquina "ldap":  sudo bash ldap-server-install.sh

# Muestra cada comando y se detiene si alguno falla
set -ex

# Nos situamos en la carpeta del script y cargamos las variables
cd "$(dirname "$0")"
source .env

# 1. Actualizar el sistema
apt update
apt upgrade -y

# 2. Dejar preparadas las respuestas del asistente de slapd
#    (las mismas que se contestan a mano con dpkg-reconfigure slapd)
debconf-set-selections <<EOF
slapd slapd/no_configuration boolean false
slapd slapd/domain string $LDAP_DOMAIN
slapd shared/organization string $LDAP_ORG
slapd slapd/password1 password $LDAP_ADMIN_PASSWORD
slapd slapd/password2 password $LDAP_ADMIN_PASSWORD
slapd slapd/purge_database boolean false
slapd slapd/move_old_database boolean true
EOF

# 3. Instalar OpenLDAP y sus herramientas sin preguntas
DEBIAN_FRONTEND=noninteractive apt install -y slapd ldap-utils
dpkg-reconfigure -f noninteractive slapd

systemctl enable --now slapd

# 4. Cargar las unidades organizativas y los grupos
ADMIN_DN="cn=admin,$LDAP_BASE_DN"
ldapadd -x -D "$ADMIN_DN" -w "$LDAP_ADMIN_PASSWORD" -f ../ldif/01-uo.ldif
ldapadd -x -D "$ADMIN_DN" -w "$LDAP_ADMIN_PASSWORD" -f ../ldif/02-grupos.ldif

# 5. Generar los hashes SSHA y crear una copia temporal del LDIF de usuarios
HASH_PROFESOR=$(slappasswd -s "$PASS_PROFESOR")
HASH_ALUMNO1=$(slappasswd -s "$PASS_ALUMNO1")
HASH_ALUMNO2=$(slappasswd -s "$PASS_ALUMNO2")

sed -e "s|HASH_PROFESOR|$HASH_PROFESOR|" \
    -e "s|HASH_ALUMNO1|$HASH_ALUMNO1|" \
    -e "s|HASH_ALUMNO2|$HASH_ALUMNO2|" \
    ../ldif/03-usuarios.ldif > /tmp/usuarios.ldif

ldapadd -x -D "$ADMIN_DN" -w "$LDAP_ADMIN_PASSWORD" -f /tmp/usuarios.ldif
rm /tmp/usuarios.ldif

# 6. Comprobación
ldapsearch -x -LLL -b "$LDAP_BASE_DN" "(objectClass=posixAccount)" uid cn uidNumber gidNumber
ldapsearch -x -LLL -b "$LDAP_BASE_DN" "(objectClass=posixGroup)" cn gidNumber memberUid
