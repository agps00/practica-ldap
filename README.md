# Práctica: Despliegue de un directorio ligero LDAP

**Alumno:** Alfonso Pizarro
**Dominio:** `daw2.com`
**Sistema:** Ubuntu Server 26.04 en VirtualBox

## Índice

1. [Qué vamos a montar](#1-qué-vamos-a-montar)
2. [Preparar las máquinas virtuales](#2-preparar-las-máquinas-virtuales)
3. [Servidor LDAP](#3-servidor-ldap)
4. [Cliente LDAP](#4-cliente-ldap)
5. [XAMPP y página web de login](#5-xampp-y-página-web-de-login)
6. [Scripts](#6-scripts)
7. [Contraseñas y datos privados](#7-contraseñas-y-datos-privados)
8. [Estructura del repositorio](#8-estructura-del-repositorio)

---

## 1. Qué vamos a montar

LDAP es un servicio que guarda los usuarios y grupos en un único servidor. Así, en lugar de crear los usuarios en cada ordenador, se crean una sola vez y todos los equipos los consultan allí.

Usamos dos máquinas virtuales:

| Máquina | IP | Para qué sirve |
|---|---|---|
| `ldap` | 192.168.56.10 | Es el servidor: guarda los usuarios, los grupos y las contraseñas |
| `xampp` | 192.168.56.20 | Es el cliente: los usuarios inician sesión en ella con su cuenta del servidor. También tiene la página web |

```
   Mi PC con Windows  ──navegador──►  http://192.168.56.20/ldap/
          │
   ┌──────────────┐                  ┌──────────────┐
   │  VM ldap     │ ◄── consulta ──  │  VM xampp    │
   │  (servidor)  │                  │  (cliente)   │
   └──────────────┘                  └──────────────┘
```

**Ventajas:** los usuarios se gestionan en un solo sitio y con una sola cuenta se entra en todos los equipos.
**Inconvenientes:** si el servidor se cae nadie puede entrar, y si no se cifra la conexión las contraseñas viajan sin protección por la red.

---

## 2. Preparar las máquinas virtuales

Como hago la práctica solo, las dos máquinas están en mi ordenador.

### 2.1 Red

Cada máquina tiene dos tarjetas de red en VirtualBox:

- **NAT:** para tener Internet e instalar programas.
- **Sólo-anfitrión:** una red privada para que las dos máquinas y mi Windows se vean entre sí.

![Red sólo-anfitrión en VirtualBox](images/01-virtualbox-red.png)

### 2.2 IP fija

A cada máquina le pongo una IP fija editando `/etc/netplan/00-installer-config.yaml` (en `xampp` la IP termina en `.20`):

```yaml
network:
  version: 2
  ethernets:
    enp0s3:
      dhcp4: true
    enp0s8:
      dhcp4: false
      addresses: [192.168.56.10/24]
```

```bash
sudo netplan apply
ip addr show enp0s8
```

![IP fija del servidor](images/02-ldap-ip.png)

### 2.3 Nombre de cada máquina

```bash
sudo hostnamectl set-hostname ldap     # en la otra máquina: xampp
```

Y en el archivo `/etc/hosts` de las dos máquinas añado sus nombres, para poder usar `ldap` y `xampp` en lugar de las IPs:

```
192.168.56.10   ldap
192.168.56.20   xampp
```

### 2.4 Comprobación

El servidor tiene su nombre y conexión a Internet:

![hostname e Internet](images/03-ldap-hostname-internet.png)

Y el cliente llega al servidor:

![Ping de xampp a ldap](images/04-xampp-ping-ldap.png)

---

## 3. Servidor LDAP

> Todo este apartado se hace en la máquina **ldap**.

### 3.1 Instalación

```bash
sudo apt update
sudo apt install slapd ldap-utils -y
sudo dpkg-reconfigure slapd
```

`slapd` es el servidor LDAP y `ldap-utils` son los comandos para trabajar con él. Con `dpkg-reconfigure` indico el dominio y la contraseña del administrador:

| Pregunta | Respuesta |
|---|---|
| ¿Omitir la configuración? | No |
| Nombre de dominio | `daw2.com` |
| Nombre de la organización | `sampedro` |
| Contraseña del administrador | *(la mía, no se muestra)* |
| ¿Borrar la base de datos al desinstalar? | No |
| ¿Mover la base de datos antigua? | Sí |

![Dominio](images/05-slapd-dominio.png)

![Organización](images/06-slapd-organizacion.png)

![Mover la base de datos antigua](images/07-slapd-base-datos.png)

### 3.2 Comprobar que funciona

```bash
sudo systemctl status slapd
sudo slapcat
```

El servicio está en marcha (`active (running)`):

![slapd en marcha](images/08-slapd-status.png)

`slapcat` muestra lo que hay guardado. De momento solo está el dominio `dc=daw2,dc=com`:

![Contenido inicial](images/09-slapcat-inicial.png)

### 3.3 Cómo organizo los datos

LDAP guarda la información en forma de árbol, como carpetas:

```
daw2.com
├── profesores ── profesor
├── alumnos ───── alumno1, alumno2
└── grupos ────── profesores, alumnos
```

| Usuario | Carpeta (OU) | Número de usuario | Grupo |
|---|---|---|---|
| profesor | profesores | 20000 | profesores (10000) |
| alumno1 (Alfonso Pizarro) | alumnos | 20001 | alumnos (10001) |
| alumno2 (Pepito Perez) | alumnos | 20002 | alumnos (10001) |

Los datos se añaden con archivos de texto con extensión **LDIF**. Hay que cargarlos en orden: primero las carpetas, después los grupos y por último los usuarios, porque no se puede meter nada en una carpeta que aún no existe.

| Archivo | Qué crea |
|---|---|
| [`01-uo.ldif`](ldif/01-uo.ldif) | Las tres unidades organizativas (OU): profesores, alumnos y grupos |
| [`02-grupos.ldif`](ldif/02-grupos.ldif) | Los grupos profesores y alumnos |
| [`03-usuarios.ldif`](ldif/03-usuarios.ldif) | Los tres usuarios |

Los archivos los guardo en una carpeta del servidor:

```bash
mkdir ~/ldap
cd ~/ldap
```

Y cada uno se carga con `ldapadd`, que pide la contraseña del administrador:

```bash
ldapadd -x -D "cn=admin,dc=daw2,dc=com" -W -f 01-uo.ldif
ldapadd -x -D "cn=admin,dc=daw2,dc=com" -W -f 02-grupos.ldif
ldapadd -x -D "cn=admin,dc=daw2,dc=com" -W -f 03-usuarios.ldif
```

### 3.4 Unidades organizativas

![Archivo de las OU](images/10-ldif-ou.png)

![Carga de las OU](images/11-ldapadd-ou.png)

### 3.5 Grupos

Los grupos son de tipo `posixGroup`, que es el tipo de grupo que entiende Linux. Cada uno tiene un número (`gidNumber`) y la lista de sus miembros (`memberUid`).

![Archivo de los grupos](images/12-ldif-grupos.png)

![Carga de los grupos](images/13-ldapadd-grupos.png)

### 3.6 Usuarios

Los usuarios son de tipo `posixAccount`, el tipo de cuenta que entiende Linux. Cada uno tiene:

| Dato | Para qué sirve |
|---|---|
| `uid` | Nombre para iniciar sesión |
| `uidNumber` | Número del usuario |
| `gidNumber` | Número de su grupo |
| `homeDirectory` | Su carpeta personal |
| `loginShell` | La terminal que usa |

Las contraseñas no se guardan tal cual, sino cifradas. Para cada usuario genero la contraseña cifrada con:

```bash
slappasswd
```

Y el resultado (empieza por `{SSHA}`) lo pongo en el campo `userPassword` del usuario. En el repositorio el archivo de usuarios lleva `HASH_...` en lugar de las contraseñas cifradas reales, y por eso tampoco incluyo capturas de ese paso.

![Carga de los usuarios](images/14-ldapadd-usuarios.png)

### 3.7 Comprobación

Con `ldapsearch` consulto el servidor para ver los usuarios y los grupos:

```bash
ldapsearch -x -LLL -b dc=daw2,dc=com "(objectClass=posixAccount)" uid cn uidNumber gidNumber
ldapsearch -x -LLL -b dc=daw2,dc=com "(objectClass=posixGroup)" cn gidNumber memberUid
sudo slapcat
```

![Usuarios](images/15-ldapsearch-usuarios.png)

![Grupos](images/16-ldapsearch-grupos.png)

![Todo el directorio](images/17-slapcat-completo.png)

---

## 4. Cliente LDAP

> Todo este apartado se hace en la máquina **xampp**.

En esta máquina no creo ningún usuario. Cuando alguien inicia sesión, la máquina le pregunta al servidor LDAP si ese usuario existe y si la contraseña es correcta. De eso se encarga un programa llamado **SSSD**.

### 4.1 Instalación

```bash
sudo apt update
sudo apt install sssd-ldap libnss-sss libpam-sss ldap-utils -y
```

![Instalación de SSSD](images/18-sssd-instalacion.png)

### 4.2 Configuración

Creo el archivo `/etc/sssd/sssd.conf` (copia en [`config/sssd.conf`](config/sssd.conf)):

```ini
[sssd]
services = nss, pam
domains = daw2.com

[domain/daw2.com]
id_provider = ldap
auth_provider = ldap
ldap_uri = ldap://192.168.56.10
ldap_search_base = dc=daw2,dc=com
ldap_auth_disable_tls_never_use_in_production = true
cache_credentials = true
```

- `id_provider` y `auth_provider`: los usuarios y las contraseñas se comprueban en LDAP.
- `ldap_uri`: la dirección del servidor.
- `ldap_search_base`: el dominio donde buscar.
- `ldap_auth_disable_tls_never_use_in_production`: permite trabajar sin cifrar la conexión. Lo uso porque es una práctica en una red privada; en un caso real habría que cifrarla.
- `cache_credentials`: recuerda los usuarios por si el servidor deja de responder un rato.

El archivo tiene que tener permisos 600 o SSSD no arranca:

```bash
sudo chmod 600 /etc/sssd/sssd.conf
sudo systemctl restart sssd
```

![sssd.conf](images/19-sssd-conf.png)

### 4.3 Que Linux use SSSD

Compruebo que el sistema busca los usuarios también en SSSD (aparece `sss`):

```bash
grep -E '^(passwd|group)' /etc/nsswitch.conf
```

![nsswitch.conf](images/20-nsswitch.png)

Y activo que se cree automáticamente la carpeta personal del usuario la primera vez que entra:

```bash
sudo pam-auth-update --enable sss --enable mkhomedir
```

### 4.4 Comprobar que se ven los usuarios

```bash
getent passwd alumno1
id alumno1
getent group alumnos
```

`alumno1` no existe en esta máquina, pero aparece porque viene del servidor:

![getent e id](images/21-getent-id.png)

### 4.5 Iniciar sesión

```bash
su - alumno1
pwd
```

La primera vez aparece `Creating directory '/home/...'`: se crea su carpeta personal automáticamente.

![Login de alumno1](images/22-login-alumno1.png)

![Login de alumno2](images/23-login-alumno2.png)

![Login de profesor](images/24-login-profesor.png)

También funciona por SSH desde Windows:

```powershell
ssh alumno1@192.168.56.20
```

![Login por SSH](images/25-ssh-alumno1.png)

---

## 5. XAMPP y página web de login

> Todo este apartado se hace en la máquina **xampp**.

### 5.1 Instalar XAMPP

XAMPP necesita el paquete `net-tools`:

```bash
sudo apt install net-tools -y
```

![net-tools](images/26-xampp-dependencias.png)

Descargo el instalador para Linux:

```bash
cd /tmp
wget -O xampp-installer.run "https://sourceforge.net/projects/xampp/files/XAMPP%20Linux/8.2.12/xampp-linux-x64-8.2.12-0-installer.run/download"
```

![Descarga](images/27-xampp-descarga.png)

Lo instalo (se instala en `/opt/lampp`):

```bash
chmod +x xampp-installer.run
sudo ./xampp-installer.run
```

![Instalador](images/28-xampp-instalador.png)

Lo arranco y compruebo que PHP puede trabajar con LDAP:

```bash
sudo /opt/lampp/lampp start
/opt/lampp/bin/php -m | grep -i ldap
```

![XAMPP arrancado](images/29-xampp-arranque.png)

![PHP con LDAP](images/30-php-ldap.png)

### 5.2 Página web

La página [`web/index.php`](web/index.php) va en `/opt/lampp/htdocs/ldap/index.php`, y se abre desde Windows en `http://192.168.56.20/ldap/`.

```bash
sudo mkdir -p /opt/lampp/htdocs/ldap
sudo nano /opt/lampp/htdocs/ldap/index.php
```

![Código de la página](images/31-app-codigo.png)

Cómo funciona:

1. El usuario escribe su nombre y contraseña.
2. El nombre se limpia con `ldap_escape()`, para que nadie pueda escribir símbolos como `*` y engañar a la búsqueda.
3. Se busca al usuario en el servidor LDAP.
4. Con `ldap_bind()` se comprueba la contraseña: si el servidor la acepta, el usuario entra.
5. Se muestran sus datos y los grupos a los que pertenece.

Para no mostrar datos privados:

- Nunca se pide ni se muestra la contraseña.
- No se deja entrar con la contraseña vacía.
- Si algo falla, solo dice "Usuario o contraseña incorrectos", sin dar pistas de qué está mal.

### 5.3 Pruebas desde el navegador

![alumno1](images/32-web-alumno1.png)

![alumno2](images/33-web-alumno2.png)

![profesor](images/34-web-profesor.png)

![Contraseña incorrecta](images/35-web-error.png)

---

## 6. Scripts

En la carpeta [`scripts/`](scripts/) están los pasos anteriores en scripts de Bash, para poder repetir la instalación de forma automática. Los datos que cambian (dominio, IPs, contraseñas) se leen del archivo `scripts/.env`.

| Script | Dónde se ejecuta | Qué hace |
|---|---|---|
| [`ldap-server-install.sh`](scripts/ldap-server-install.sh) | ldap | Instala el servidor y carga los usuarios y grupos |
| [`ldap-client-install.sh`](scripts/ldap-client-install.sh) | xampp | Instala y configura SSSD |
| [`xampp-install.sh`](scripts/xampp-install.sh) | xampp | Instala XAMPP y copia la página web |

Para usarlos:

```bash
cd scripts
cp .env.example .env
nano .env                       # poner las contraseñas
sudo bash ldap-server-install.sh
```

---

## 7. Contraseñas y datos privados

- El archivo `scripts/.env` tiene las contraseñas y **no se sube** al repositorio (está en [`.gitignore`](.gitignore)). En su lugar está [`.env.example`](scripts/.env.example) con valores de ejemplo.
- En el servidor las contraseñas se guardan cifradas.
- El archivo de usuarios del repositorio no lleva las contraseñas cifradas reales.
- En las capturas no aparece ninguna contraseña.

---

## 8. Estructura del repositorio

```
.
├── README.md
├── .gitignore
├── .gitattributes
├── config
│   └── sssd.conf
├── images
├── ldif
│   ├── 01-uo.ldif
│   ├── 02-grupos.ldif
│   └── 03-usuarios.ldif
├── scripts
│   ├── .env.example
│   ├── ldap-server-install.sh
│   ├── ldap-client-install.sh
│   └── xampp-install.sh
└── web
    └── index.php
```
