#!/bin/bash
# Instala XAMPP y publica la aplicación web de login LDAP.
# Se ejecuta en la máquina "xampp":  sudo bash xampp-install.sh

set -ex

cd "$(dirname "$0")"
source .env

# 1. Dependencias (el script lampp usa netstat)
apt update
apt install -y net-tools wget

# 2. Descargar e instalar XAMPP para Linux en modo desatendido
wget -O /tmp/xampp-installer.run "$XAMPP_URL"
chmod +x /tmp/xampp-installer.run
/tmp/xampp-installer.run --mode unattended
rm /tmp/xampp-installer.run

# 3. Arrancar XAMPP
/opt/lampp/lampp start

# 4. Comprobar que PHP tiene la extensión LDAP
/opt/lampp/bin/php -m | grep -i ldap

# 5. Publicar la aplicación web
mkdir -p /opt/lampp/htdocs/ldap
cp ../web/index.php /opt/lampp/htdocs/ldap/index.php

echo "Aplicación disponible en http://$(hostname -I | awk '{print $2}')/ldap/"
