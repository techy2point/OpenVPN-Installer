#!/bin/bash

# ============================================
# OpenVPN Installation Script v3.0
# Compatible with Ubuntu 20.04, 22.04, 24.04
# Maintains panel API authentication
# ============================================

set -e  # Exit on error

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Detect Ubuntu version
UBUNTU_VERSION=$(lsb_release -rs)
UBUNTU_MAJOR=${UBUNTU_VERSION%%.*}

echo -e "${GREEN}Detected Ubuntu ${UBUNTU_VERSION}${NC}"

# Server network configuration
SERVER_INTERFACE=$(ip route get 8.8.8.8 | awk '/dev/ {f=NR} f&&NR-1==f' RS=" ")
SERVER_IP=$(curl -s https://api.ipify.org)

# ============================================
# FUNCTIONS
# ============================================

print_status() {
    echo -e "${GREEN}[*]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to check if running as root
check_root() {
    if [[ $EUID -ne 0 ]]; then
        print_error "This script must be run as root"
        exit 1
    fi
}

# Function to detect and set Ubuntu-specific variables
set_ubuntu_specific_vars() {
    case $UBUNTU_MAJOR in
        20)
            SQUID_PACKAGE="squid"
            SQUID_CONF_DIR="/etc/squid"
            SQUID_CONF_FILE="/etc/squid/squid.conf"
            PHP_FPM_SERVICE="php7.4-fpm"
            ;;
        22)
            SQUID_PACKAGE="squid"
            SQUID_CONF_DIR="/etc/squid"
            SQUID_CONF_FILE="/etc/squid/squid.conf"
            PHP_FPM_SERVICE="php8.1-fpm"
            ;;
        24)
            SQUID_PACKAGE="squid"
            SQUID_CONF_DIR="/etc/squid"
            SQUID_CONF_FILE="/etc/squid/squid.conf"
            PHP_FPM_SERVICE="php8.3-fpm"
            ;;
        *)
            print_warning "Unsupported Ubuntu version. Using defaults for Ubuntu 22.04"
            SQUID_PACKAGE="squid"
            SQUID_CONF_DIR="/etc/squid"
            SQUID_CONF_FILE="/etc/squid/squid.conf"
            PHP_FPM_SERVICE="php8.1-fpm"
            ;;
    esac
    
    # Set package names based on Ubuntu version
    if [[ $UBUNTU_MAJOR -ge 22 ]]; then
        PYTHON_PACKAGE="python3"
        MYSQL_CLIENT_PACKAGE="mysql-client"
    else
        PYTHON_PACKAGE="python"
        MYSQL_CLIENT_PACKAGE="mysql-client"
    fi
}

# Function to install system dependencies
install_dependencies() {
    print_status "Updating system packages..."
    apt-get -o Acquire::ForceIPv4=true update
    
    print_status "Installing dependencies for Ubuntu ${UBUNTU_VERSION}..."
    
    # Base dependencies
    apt-get -o Acquire::ForceIPv4=true install -y \
        $MYSQL_CLIENT_PACKAGE \
        mariadb-server \
        stunnel4 \
        openvpn \
        dos2unix \
        nano \
        curl \
        unzip \
        jq \
        virt-what \
        net-tools \
        cron \
        gnutls-bin \
        pwgen \
        $PYTHON_PACKAGE \
        iptables-persistent \
        netfilter-persistent
    
    # PHP dependencies based on Ubuntu version
    if [[ $UBUNTU_MAJOR -eq 20 ]]; then
        apt-get -o Acquire::ForceIPv4=true install -y \
            php7.4-cli \
            php7.4-fpm \
            php7.4-json \
            php7.4-pdo \
            php7.4-mysql \
            php7.4-zip \
            php7.4-gd \
            php7.4-mbstring \
            php7.4-curl \
            php7.4-xml \
            php7.4-bcmath
    elif [[ $UBUNTU_MAJOR -eq 22 ]]; then
        apt-get -o Acquire::ForceIPv4=true install -y \
            php8.1-cli \
            php8.1-fpm \
            php8.1-json \
            php8.1-pdo \
            php8.1-mysql \
            php8.1-zip \
            php8.1-gd \
            php8.1-mbstring \
            php8.1-curl \
            php8.1-xml \
            php8.1-bcmath
    elif [[ $UBUNTU_MAJOR -eq 24 ]]; then
        apt-get -o Acquire::ForceIPv4=true install -y \
            php8.3-cli \
            php8.3-fpm \
            php8.3-json \
            php8.3-pdo \
            php8.3-mysql \
            php8.3-zip \
            php8.3-gd \
            php8.3-mbstring \
            php8.3-curl \
            php8.3-xml \
            php8.3-bcmath
    fi
    
    # Install Easy-RSA for Ubuntu 22.04/24.04
    if [[ $UBUNTU_MAJOR -ge 22 ]]; then
        apt-get -o Acquire::ForceIPv4=true install -y easy-rsa
    else
        apt-get -o Acquire::ForceIPv4=true install -y easy-rsa
    fi
    
    # Install Squid (modern version)
    apt-get -o Acquire::ForceIPv4=true install -y $SQUID_PACKAGE
}

# Function to install and configure Squid proxy
install_squid() {
    print_status "Configuring Squid proxy..."
    
    # Stop squid service if running
    systemctl stop squid 2>/dev/null || true
    systemctl disable squid 2>/dev/null || true
    
    # Backup original config
    if [[ -f "$SQUID_CONF_FILE" ]]; then
        cp "$SQUID_CONF_FILE" "${SQUID_CONF_FILE}.backup"
    fi
    
    # Create modern Squid configuration
    cat > "$SQUID_CONF_FILE" << EOF
# Squid configuration for OpenVPN
# Auto-generated for Ubuntu ${UBUNTU_VERSION}

http_port 3128
http_port 8080

# ACL definitions
acl localnet src 10.0.0.0/8     # RFC 1918 local private network
acl localnet src 172.16.0.0/12  # RFC 1918 local private network
acl localnet src 192.168.0.0/16 # RFC 1918 local private network
acl localnet src fc00::/7       # RFC 4193 local private network
acl localnet src fe80::/10      # RFC 4291 link-local

acl SSL_ports port 443
acl Safe_ports port 80          # http
acl Safe_ports port 21          # ftp
acl Safe_ports port 443         # https
acl Safe_ports port 70          # gopher
acl Safe_ports port 210         # wais
acl Safe_ports port 1025-65535  # unregistered ports
acl Safe_ports port 280         # http-mgmt
acl Safe_ports port 488         # gss-http
acl Safe_ports port 591         # filemaker
acl Safe_ports port 777         # multiling http
acl CONNECT method CONNECT

# Allow local network
http_access allow localnet
http_access allow localhost

# Deny unsafe ports
http_access deny !Safe_ports
http_access deny CONNECT !SSL_ports

# Allow from all (modify for production)
http_access allow all

# Cache settings (disabled for proxy)
cache deny all

# Logging
access_log daemon:$SQUID_CONF_DIR/access.log squid
cache_log $SQUID_CONF_DIR/cache.log

# Visibility
visible_hostname firenet-proxy-${UBUNTU_VERSION}
cache_mgr admin@localhost

# Security
via off
forwarded_for off
request_header_access Via deny all
request_header_access X-Forwarded-For deny all

# Refresh patterns
refresh_pattern ^ftp:           1440    20%     10080
refresh_pattern ^gopher:        1440    0%      1440
refresh_pattern -i (/cgi-bin/|\\?) 0     0%      0
refresh_pattern .               0       20%     4320
EOF
    
    # Create necessary directories
    mkdir -p /var/spool/squid
    mkdir -p /var/log/squid
    chown -R proxy:proxy /var/spool/squid
    chown -R proxy:proxy /var/log/squid
    
    # Initialize squid cache directory
    if [[ ! -d "/var/spool/squid/00" ]]; then
        squid -z 2>/dev/null || true
    fi
    
    # Enable and start squid service
    systemctl enable squid
    systemctl restart squid
    
    print_status "Squid proxy installed on ports 3128 and 8080"
}

# Function to install and configure OpenVPN
install_openvpn() {
    print_status "Installing and configuring OpenVPN..."
    
    # Create necessary directories
    mkdir -p /etc/openvpn/easy-rsa/keys
    mkdir -p /etc/openvpn/login
    mkdir -p /etc/openvpn/server
    mkdir -p /var/www/html/stat
    
    # Configure systemd-resolved for DNS
    if systemctl is-active --quiet systemd-resolved; then
        echo "DNS=1.1.1.1
DNSStubListener=no" >> /etc/systemd/resolved.conf
        ln -sf /run/systemd/resolve/resolv.conf /etc/resolv.conf
        systemctl restart systemd-resolved
    fi
    
    # Create UDP server configuration
    cat > /etc/openvpn/server.conf << 'EOF'
# OpenVPN UDP Configuration
# Port: 443
dev tun
port 443
proto udp
topology subnet
server 10.30.0.0 255.255.252.0

# Certificate files
ca /etc/openvpn/easy-rsa/keys/ca.crt
cert /etc/openvpn/easy-rsa/keys/server.crt
key /etc/openvpn/easy-rsa/keys/server.key
dh none

# Security settings
tls-server
tls-version-min 1.2
tls-cipher TLS-ECDHE-RSA-WITH-AES-128-GCM-SHA256
cipher none
ncp-disable
auth none
sndbuf 0
rcvbuf 0

# Connection settings
keepalive 10 120
persist-key
persist-tun
ping-timer-rem
reneg-sec 0
user nobody
group nogroup

# Client management
client-to-client
username-as-common-name
verify-client-cert none
client-cert-not-required
script-security 3
max-clients 1024
duplicate-cn

# Script hooks
client-connect /etc/openvpn/login/connect.sh
client-disconnect /etc/openvpn/login/disconnect.sh

# Pool management
ifconfig-pool-persist /etc/openvpn/server/ip_udp.txt
auth-user-pass-verify "/etc/openvpn/login/auth_vpn" via-env

# Push options to clients
push "persist-key"
push "persist-tun"
push "dhcp-option DNS 8.8.8.8"
push "redirect-gateway def1 bypass-dhcp"
push "sndbuf 0"
push "rcvbuf 0"

# Logging
log /etc/openvpn/server/udpserver.log
status /etc/openvpn/server/udpclient.log
verb 3
EOF
    
    # Create TCP server configuration
    cat > /etc/openvpn/server2.conf << 'EOF'
# OpenVPN TCP Configuration
# Port: 1194
dev tun
port 1194
proto tcp
topology subnet
server 10.20.0.0 255.255.252.0

# Certificate files
ca /etc/openvpn/easy-rsa/keys/ca.crt
cert /etc/openvpn/easy-rsa/keys/server.crt
key /etc/openvpn/easy-rsa/keys/server.key
dh none

# Security settings
tls-server
tls-version-min 1.2
tls-cipher TLS-ECDHE-RSA-WITH-AES-128-GCM-SHA256
cipher none
ncp-disable
auth none
sndbuf 0
rcvbuf 0

# Connection settings
keepalive 10 120
persist-key
persist-tun
ping-timer-rem
reneg-sec 0
user nobody
group nogroup

# Client management
client-to-client
username-as-common-name
verify-client-cert none
client-cert-not-required
script-security 3
max-clients 1024
duplicate-cn

# Script hooks
client-connect /etc/openvpn/login/connect.sh
client-disconnect /etc/openvpn/login/disconnect.sh

# Pool management
ifconfig-pool-persist /etc/openvpn/server/ip_tcp.txt
auth-user-pass-verify "/etc/openvpn/login/auth_vpn" via-env

# Push options to clients
push "persist-key"
push "persist-tun"
push "dhcp-option DNS 8.8.8.8"
push "redirect-gateway def1 bypass-dhcp"
push "sndbuf 0"
push "rcvbuf 0"

# Logging
log /etc/openvpn/server/tcpserver.log
status /var/www/html/tcpclient.log
verb 3
EOF
    
    # Create authentication configuration files
    # IMPORTANT: Preserving your original panel API authentication logic
    
    # config.sh - Server configuration
    cat > /etc/openvpn/login/config.sh << 'EOF'
#!/bin/bash
# OpenVPN Authentication Configuration
# DO NOT MODIFY - Panel API integration

AUTH_URL="https://panel.onebesthost.com/database/api/auth.php"
CONNECT_URL="https://panel.onebesthost.com/database/api/connect.php"
DISCONNECT_URL="https://panel.onebesthost.com/database/api/disconnect.php"

# Database configuration (if needed)
DBHOST="localhost"
DBUSER="openvpn_user"
DBPASS="$(cat /etc/openvpn/.dbpass 2>/dev/null || echo 'default_password')"
DBNAME="openvpn_db"
EOF
    
    # auth_vpn - Authentication script
    cat > /etc/openvpn/login/auth_vpn << 'EOF'
#!/bin/bash
. /etc/openvpn/login/config.sh

# Authentication via Panel API
# Preserving original authentication logic

RESPONSE=$(curl -s -d "username=$username" "$AUTH_URL")

if [ "$RESPONSE" = "ok" ]; then
    exit 0
else
    exit 1
fi
EOF
    
    # connect.sh - Client connection script
    cat > /etc/openvpn/login/connect.sh << 'EOF'
#!/bin/bash
. /etc/openvpn/login/config.sh

USERNAME="$common_name"
SERVER_IP=$(curl -s https://api.ipify.org)
DATENOW=$(date +"%Y-%m-%d %T")

# Send connection event to panel
curl -s -d "username=$USERNAME&server_ip=$SERVER_IP&active_date=$DATENOW" "$CONNECT_URL"
EOF
    
    # disconnect.sh - Client disconnection script
    cat > /etc/openvpn/login/disconnect.sh << 'EOF'
#!/bin/bash
. /etc/openvpn/login/config.sh

USERNAME="$common_name"

# Send disconnection event to panel
curl -s -d "username=$USERNAME" "$DISCONNECT_URL"
EOF
    
    # Copy certificate files (from original script)
    # CA Certificate
    cat > /etc/openvpn/easy-rsa/keys/ca.crt << 'EOF'
-----BEGIN CERTIFICATE-----
MIICMTCCAZqgAwIBAgIUAaQBApMS2dYBqYPcA3Pa7cjjw7cwDQYJKoZIhvcNAQEL
BQAwDzENMAsGA1UEAwwES29iWjAeFw0yMDA3MjIyMjIzMzNaFw0zMDA3MjAyMjIz
MzNaMA8xDTALBgNVBAMMBEtvYlowgZ8wDQYJKoZIhvcNAQEBBQADgY0AMIGJAoGB
AMF46UVi2O5pZpddOPyzU2EyIrr8NrpXqs8BlYhUjxOcCrkMjFu2G9hk7QIZ4qO0
GWVZpPhYk5qWk+LxCsryrSoe0a5HaqIye8BFJmXV0k+O/3e6k06UGNii3gxBWQpF
7r/2CyQLus9OSpQPYszByBvtkwiBAo/V98jdpm+EVu6tAgMBAAGjgYkwgYYwHQYD
VR0OBBYEFGRJMm/+ZmLxV027kahdvSY+UaTSMEoGA1UdIwRDMEGAFGRJMm/+ZmLx
V027kahdvSY+UaTSoROkETAPMQ0wCwYDVQQDDARLb2JaghQBpAECkxLZ1gGpg9wD
c9rtyOPDtzAMBgNVHRMEBTADAQH/MAsGA1UdDwQEAwIBBjANBgkqhkiG9w0BAQsF
AAOBgQC0f8wb5hyEOEEX64l8QCNpyd/WLjoeE5bE+xnIcKE+XpEoDRZwugLoyQdc
HKa3aRHNqKpR7H696XJReo4+pocDeyj7rATbO5dZmSMNmMzbsjQeXux0XjwmZIHu
eDKMefDi0ZfiZmnU2njmTncyZKxv18Ikjws0Myc8PtAxy2qdcA==
-----END CERTIFICATE-----
EOF
    
    # Server Certificate
    cat > /etc/openvpn/easy-rsa/keys/server.crt << 'EOF'
-----BEGIN CERTIFICATE-----
MIICVDCCAb2gAwIBAgIQQCbakRgrd5yFagy7ypBT/jANBgkqhkiG9w0BAQsFADAP
MQ0wCwYDVQQDDARLb2JaMB4XDTIwMDcyMjIyMjM1NVoXDTMwMDcyMDIyMjM1NVow
ETEPMA0GA1UEAwwGc2VydmVyMIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDO
NSPYXZ+2m8tqieGQr0LfX/i9rad4msog8D1b1snvTEqZlsM4/Vm012Xt1Kf6qwPi
vogvyvyQ3bC3vCPLg6w24gFXaWS44Z5R8KadE9mSa00EphBkoz9r//4yrJFjwnEk
vp52T4fMOgOhnkg/EZIzOxkWnNBdFu7BQmeZR2ZnZwIDAQABo4GuMIGrMAkGA1Ud
EwQCMAAwHQYDVR0OBBYEFGsIwGQQcagyfwv+HpgfvXJ0D8hmMEoGA1UdIwRDMEGA
FGRJMm/+ZmLxV027kahdvSY+UaTSoROkETAPMQ0wCwYDVQQDDARLb2JaghQBpAEC
kxLZ1gGpg9wDc9rtyOPDtzATBgNVHSUEDDAKBggrBgEFBQcDATALBgNVHQ8EBAMC
BaAwEQYDVR0RBAowCIIGc2VydmVyMA0GCSqGSIb3DQEBCwUAA4GBAKE+rIML5V3K
NrfQq9DZc2bRYojOPUeeCAugW1ET/H7XbhcOvfXZqdkGeFKIWuXf0zIiSksIb7Ei
gE8Z0V+dtloX961wqQQA//6EquHLDnTAGnULPpiQHSK6pHomZX3RO1xFoXci7bZr
GKPE7j4GuwvsEqwWpVCz7UZDh3L9dYw4
-----END CERTIFICATE-----
EOF
    
    # Server Key
    cat > /etc/openvpn/easy-rsa/keys/server.key << 'EOF'
-----BEGIN PRIVATE KEY-----
MIICdQIBADANBgkqhkiG9w0BAQEFAASCAl8wggJbAgEAAoGBAM41I9hdn7aby2qJ
4ZCvQt9f+L2tp3iayiDwPVvWye9MSpmWwzj9WbTXZe3Up/qrA+K+iC/K/KDdsLe8
I8uDrDbiAVdpZLjhnlHwpp0T2ZJrTQSmEGSjP2v//jKskWPCcSS+nnZPh8w6A6Ge
SD8RkjM7GRac0F0W7sFCZ5lHZmdnAgMBAAECgYAFNrC+UresDUpaWjwaxWOidDG8
0fwu/3Lm3Ewg21BlvX8RXQ94jGdNPDj2h27r1pEVlY2p767tFr3WF2qsRZsACJpI
qO1BaSbmhek6H++Fw3M4Y/YY+JD+t1eEBjJMa+DR5i8Vx3AE8XOdTXmkl/xK4jaB
EmLYA7POyK+xaDCeEQJBAPJadiYd3k9OeOaOMIX+StCs9OIMniRz+090AJZK4CMd
jiOJv0mbRy945D/TkcqoFhhScrke9qhgZbgFj11VbDkCQQDZ0aKBPiZdvDMjx8WE
y7jaltEDINTCxzmjEBZSeqNr14/2PG0X4GkBL6AAOLjEYgXiIvwfpoYE6IIWl3re
ebCfAkAHxPimrixzVGux0HsjwIw7dl//YzIqrwEugeSG7O2Ukpz87KySOoUks3Z1
yV2SJqNWskX1Q1Xa/gQkyyDWeCeZAkAbyDBI+ctc8082hhl8WZunTcs08fARM+X3
FWszc+76J1F2X7iubfIWs6Ndw95VNgd4E2xDATNg1uMYzJNgYvcTAkBoE8o3rKkp
em2n0WtGh6uXI9IC29tTQGr3jtxLckN/l9KsJ4gabbeKNoes74zdena1tRdfGqUG
JQbf7qSE3mg2
-----END PRIVATE KEY-----
EOF
    
    # DH Parameters
    cat > /etc/openvpn/easy-rsa/keys/dh2048.pem << 'EOF'
-----BEGIN DH PARAMETERS-----
MIGHAoGBAKqeBUWMYdj6+Z6kPVyQjm5Pc/nhSeczplV0AX/zJ5lL9TXRGNg+q/nK
tQyaBpmBWAHxHP8j7NmRQaN6rpBkqHOtXJB9FT35xDvnAAaMxYW5RetBRUW7UnJ3
s1qQZ6kAUwIgDHzS9ykP9IzKPTbCrMIA/8kHfJ1qMfSDY8slKSVjAgEC
-----END DH PARAMETERS-----
EOF
    
    # Set permissions
    chmod 755 /etc/openvpn/server.conf
    chmod 755 /etc/openvpn/server2.conf
    chmod 755 /etc/openvpn/login/connect.sh
    chmod 755 /etc/openvpn/login/disconnect.sh
    chmod 755 /etc/openvpn/login/config.sh
    chmod 755 /etc/openvpn/login/auth_vpn
    
    print_status "OpenVPN configuration completed"
}

# Function to install and configure Stunnel
install_stunnel() {
    print_status "Configuring Stunnel..."
    
    # Create stunnel directory if it doesn't exist
    mkdir -p /etc/stunnel/
    
    # Create stunnel certificate
    cat > /etc/stunnel/stunnel.pem << 'EOF'
-----BEGIN PRIVATE KEY-----
MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQClmgCdm7RB2VWK
wfH8HO/T9bxEddWDsB3fJKpM/tiVMt4s/WMdGJtFdRlxzUb03u+HT6t00sLlZ78g
ngjxLpJGFpHAGdVf9vACBtrxv5qcrG5gd8k7MJ+FtMTcjeQm8kVRyIW7cOWxlpGY
6jringYZ6NcRTrh/OlxIHKdsLI9ddcekbYGyZVTm1wd22HVG+07PH/AeyY78O2+Z
tbjxGTFRSYt3jUaFeUmWNtxqWnR4MPmC+6iKvUKisV27P89g8v8CiZynAAWRJ0+A
qp+PWxwHi/iJ501WdLspeo8VkXIb3PivyIKC356m+yuuibD2uqwLZ2//afup84Qu
pRtgW/PbAgMBAAECggEAVo/efIQUQEtrlIF2jRNPJZuQ0rRJbHGV27tdrauU6MBT
NG8q7N2c5DymlT75NSyHRlKVzBYTPDjzxgf1oqR2X16Sxzh5uZTpthWBQtal6fmU
JKbYsDDlYc2xDZy5wsXnCC3qAaWs2xxadPUS3Lw/cjGsoeZlOFP4QtV/imLseaws
7r4KZE7SVO8dF8Xtcy304Bd7UsKClnbCrGsABUF/rqA8g34o7yrpo9XqcwbF5ihQ
TbnB0Ns8Bz30pjgGjJZTdTL3eskP9qMJWo/JM76kSaJWReoXTws4DlQHxO29z3eK
zKdxieXaBGMwFnv23JvXKJ5eAnxzqsL6a+SuNPPN4QKBgQDQhisSDdjUJWy0DLnJ
/HjtsnQyfl0efOqAlUEir8r5IdzDTtAEcW6GwPj1rIOm79ZeyysT1pGN6eulzS1i
6lz6/c5uHA9Z+7LT48ZaQjmKF06ItdfHI9ytoXaaQPMqW7NnyOFxCcTHBabmwQ+E
QZDFkM6vVXL37Sz4JyxuIwCNMQKBgQDLThgKi+L3ps7y1dWayj+Z0tutK2JGDww7
6Ze6lD5gmRAURd0crIF8IEQMpvKlxQwkhqR4vEsdkiFFJQAaD+qZ9XQOkWSGXvKP
A/yzk0Xu3qL29ZqX+3CYVjkDbtVOLQC9TBG60IFZW79K/Zp6PhHkO8w6l+CBR+yR
X4+8x1ReywKBgQCfSg52wSski94pABugh4OdGBgZRlw94PCF/v390En92/c3Hupa
qofi2mCT0w/Sox2f1hV3Fw6jWNDRHBYSnLMgbGeXx0mW1GX75OBtrG8l5L3yQu6t
SeDWpiPim8DlV52Jp3NHlU3DNrcTSOFgh3Fe6kpot56Wc5BJlCsliwlt0QKBgEol
u0LtbePgpI2QS41ewf96FcB8mCTxDAc11K6prm5QpLqgGFqC197LbcYnhUvMJ/eS
W53lHog0aYnsSrM2pttr194QTNds/Y4HaDyeM91AubLUNIPFonUMzVJhM86FP0XK
3pSBwwsyGPxirdpzlNbmsD+WcLz13GPQtH2nPTAtAoGAVloDEEjfj5gnZzEWTK5k
4oYWGlwySfcfbt8EnkY+B77UVeZxWnxpVC9PhsPNI1MTNET+CRqxNZzxWo3jVuz1
HtKSizJpaYQ6iarP4EvUdFxHBzjHX6WLahTgUq90YNaxQbXz51ARpid8sFbz1f37
jgjgxgxbitApzno0E2Pq/Kg=
-----END PRIVATE KEY-----
-----BEGIN CERTIFICATE-----
MIIDRTCCAi2gAwIBAgIUOvs3vdjcBtCLww52CggSlAKafDkwDQYJKoZIhvcNAQEL
BQAwMjEQMA4GA1UEAwwHS29ielZQTjERMA8GA1UECgwIS29iZUtvYnoxCzAJBgNV
BAYTAlBIMB4XDTIxMDcwNzA1MzQwN1oXDTMxMDcwNTA1MzQwN1owMjEQMA4GA1UE
AwwHS29ielZQTjERMA8GA1UECgwIS29iZUtvYnoxCzAJBgNVBAYTAlBIMIIBIjAN
BgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEApZoAnZu0QdlVisHx/Bzv0/W8RHXV
g7Ad3ySqTP7YlTLeLP1jHRibRXUZcc1G9N7vh0+rdNLC5We/IJ4I8S6SRhaRwBnV
X/bwAgba8b+anKxuYHfJKzCfhbTE3I3kJvJFUciFu3DlsZaRmOo64p4GGejXEU64
fzpcSBynbCyPXXXHpG2BsmVU5tcHdth1RvtOzx/wHsmO/DtvmbW48RkxUUmLd41G
hXlJljbcalp0eDD5gvuoir1CorFduz/PYPL/AomcpwAFkSdPgKqfj1scB4v4iedN
VnS7KXqPFZFyG9z4r8iCgt+epvsrromw9rqsC2dv/2n7qfOELqUbYFvz2wIDAQAB
o1MwUTAdBgNVHQ4EFgQUcKFL6tckon2uS3xGrpe1Zpa68VEwHwYDVR0jBBgwFoAU
cKFL6tckon2uS3xGrpe1Zpa68VEwDwYDVR0TAQH/BAUwAwEB/zANBgkqhkiG9w0B
AQsFAAOCAQEAYQP0S67eoJWpAMavayS7NjK+6KMJtlmL8eot/3RKPLleOjEuCdLY
QvrP0Tl3M5gGt+I6WO7r+HKT2PuCN8BshIob8OGAEkuQ/YKEg9QyvmSm2XbPVBaG
RRFjvxFyeL4gtDlqb9hea62tep7+gCkeiccyp8+lmnS32rRtFa7PovmK5pUjkDOr
dpvCQlKoCRjZ/+OfUaanzYQSDrxdTSN8RtJhCZtd45QbxEXzHTEaICXLuXL6cmv7
tMuhgUoefS17gv1jqj/C9+6ogMVa+U7QqOvL5A7hbevHdF/k/TMn+qx4UdhrbL5Q
enL3UGT+BhRAPiA1I5CcG29RqjCzQoaCNg==
-----END CERTIFICATE-----
EOF
    
    # Create stunnel configuration
    cat > /etc/stunnel/stunnel.conf << 'EOF'
cert = /etc/stunnel/stunnel.pem
socket = a:SO_REUSEADDR=1
socket = l:TCP_NODELAY=1
socket = r:TCP_NODELAY=1
client = no

[openvpn]
connect = 127.0.0.1:1194
accept = 443
EOF
    
    # Create systemd service file for stunnel
    cat > /etc/systemd/system/stunnel4.service << 'EOF'
[Unit]
Description=Stunnel SSL tunnel
After=network.target

[Service]
Type=forking
ExecStart=/usr/bin/stunnel /etc/stunnel/stunnel.conf
ExecStop=/usr/bin/pkill stunnel
Restart=on-failure
PrivateTmp=true

[Install]
WantedBy=multi-user.target
EOF
    
    # Enable and start stunnel
    systemctl daemon-reload
    systemctl enable stunnel4
    systemctl start stunnel4
    
    print_status "Stunnel configured on port 443"
}

# Function to configure iptables and firewall
configure_iptables() {
    print_status "Configuring firewall and iptables..."
    
    # Disable ufw if present
    systemctl stop ufw 2>/dev/null || true
    systemctl disable ufw 2>/dev/null || true
    
    # Configure sysctl for better performance
    cat > /etc/sysctl.d/99-openvpn.conf << 'EOF'
# Kernel optimization for OpenVPN
fs.file-max = 51200
net.core.rmem_max = 67108864
net.core.wmem_max = 67108864
net.core.netdev_max_backlog = 250000
net.core.somaxconn = 4096
net.ipv4.tcp_tw_reuse = 1
net.ipv4.tcp_fin_timeout = 30
net.ipv4.tcp_keepalive_time = 1200
net.ipv4.ip_local_port_range = 10000 65000
net.ipv4.tcp_max_syn_backlog = 8192
net.ipv4.tcp_max_tw_buckets = 5000
net.ipv4.tcp_mem = 25600 51200 102400
net.ipv4.tcp_rmem = 4096 87380 67108864
net.ipv4.tcp_wmem = 4096 65536 67108864
net.ipv4.tcp_mtu_probing = 1
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.ipv4.ip_forward = 1
net.ipv4.icmp_echo_ignore_all = 1
EOF
    
    # Apply sysctl settings
    sysctl -p /etc/sysctl.d/99-openvpn.conf
    
    # Configure ulimit
    echo '* soft nofile 512000
* hard nofile 512000' >> /etc/security/limits.conf
    ulimit -n 512000
    
    # Flush existing iptables rules
    iptables -F
    iptables -t nat -F
    ip6tables -F
    ip6tables -t nat -F
    
    # Set default policies
    iptables -P INPUT ACCEPT
    iptables -P FORWARD ACCEPT
    iptables -P OUTPUT ACCEPT
    
    # Enable NAT for OpenVPN clients
    iptables -t nat -A POSTROUTING -s 10.20.0.0/22 -o "$SERVER_INTERFACE" -j MASQUERADE
    iptables -t nat -A POSTROUTING -s 10.30.0.0/22 -o "$SERVER_INTERFACE" -j MASQUERADE
    
    # Allow OpenVPN ports
    iptables -A INPUT -p udp --dport 443 -j ACCEPT
    iptables -A INPUT -p tcp --dport 1194 -j ACCEPT
    iptables -A INPUT -p tcp --dport 443 -j ACCEPT  # Stunnel
    iptables -A INPUT -p tcp --dport 3128 -j ACCEPT  # Squid
    iptables -A INPUT -p tcp --dport 8080 -j ACCEPT  # Squid
    
    # Allow established connections
    iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
    
    # Save iptables rules
    mkdir -p /etc/iptables
    iptables-save > /etc/iptables/rules.v4
    ip6tables-save > /etc/iptables/rules.v6
    
    # Enable netfilter-persistent
    systemctl enable netfilter-persistent
    systemctl start netfilter-persistent
    
    print_status "Firewall configuration completed"
}

# Function to configure system services and auto-start
configure_services() {
    print_status "Configuring system services..."
    
    # Enable and start OpenVPN services
    systemctl enable openvpn@server
    systemctl enable openvpn@server2
    systemctl start openvpn@server
    systemctl start openvpn@server2
    
    # Start PHP-FPM based on Ubuntu version
    systemctl enable $PHP_FPM_SERVICE
    systemctl start $PHP_FPM_SERVICE
    
    # Create systemd service for rc.local functionality
    cat > /etc/systemd/system/vpn-autostart.service << 'EOF'
[Unit]
Description=OpenVPN Auto-start Service
After=network.target
Wants=network.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/bash /etc/vpn-startup.sh
ExecStop=/bin/bash /etc/vpn-shutdown.sh

[Install]
WantedBy=multi-user.target
EOF
    
    # Create startup script
    cat > /etc/vpn-startup.sh << 'EOF'
#!/bin/bash
# OpenVPN startup script

# Restore iptables rules
iptables-restore < /etc/iptables/rules.v4 2>/dev/null
ip6tables-restore < /etc/iptables/rules.v6 2>/dev/null

# Start services
systemctl start squid
systemctl start stunnel4
systemctl start openvpn@server
systemctl start openvpn@server2
systemctl start $PHP_FPM_SERVICE

# Apply sysctl settings
sysctl -p /etc/sysctl.d/99-openvpn.conf

echo "OpenVPN services started at $(date)" >> /var/log/vpn-startup.log
EOF
    
    # Create shutdown script
    cat > /etc/vpn-shutdown.sh << 'EOF'
#!/bin/bash
# OpenVPN shutdown script

# Save iptables rules
iptables-save > /etc/iptables/rules.v4 2>/dev/null
ip6tables-save > /etc/iptables/rules.v6 2>/dev/null

echo "OpenVPN services stopped at $(date)" >> /var/log/vpn-startup.log
EOF
    
    # Make scripts executable
    chmod +x /etc/vpn-startup.sh
    chmod +x /etc/vpn-shutdown.sh
    
    # Enable the autostart service
    systemctl enable vpn-autostart.service
    systemctl start vpn-autostart.service
    
    print_status "System services configured"
}

# Function to install SOCKS5 proxy (optional)
install_socks5() {
    print_status "Installing SOCKS5 proxy (optional)..."
    
    # Create a simple Python SOCKS5 proxy as fallback
    cat > /etc/socks5-server.py << 'EOF'
#!/usr/bin/env python3
"""
Simple SOCKS5 Proxy Server
Fallback implementation
"""
import socket
import socketserver
import struct
import threading

class Socks5Proxy(socketserver.ThreadingMixIn, socketserver.TCPServer):
    allow_reuse_address = True

class Socks5Handler(socketserver.BaseRequestHandler):
    def handle(self):
        try:
            # SOCKS5 handshake
            self.request.recv(262)
            self.request.sendall(b'\x05\x00')
            
            # Get connection request
            data = self.request.recv(4)
            if len(data) < 4:
                return
                
            mode = data[1]
            if mode != 1:  # Only support CONNECT
                self.request.sendall(b'\x05\x07\x00\x01')
                return
                
            # Connect to target
            addr_type = data[3]
            if addr_type == 1:  # IPv4
                addr = socket.inet_ntoa(self.request.recv(4))
            elif addr_type == 3:  # Domain name
                domain_length = ord(self.request.recv(1))
                addr = self.request.recv(domain_length)
            else:
                return
                
            port = struct.unpack('>H', self.request.recv(2))[0]
            
            # Send success response
            self.request.sendall(b'\x05\x00\x00\x01\x00\x00\x00\x00\x00\x00')
            
            # Data forwarding
            remote = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            remote.connect((addr, port))
            
            self.forward(self.request, remote)
            
        except Exception as e:
            print(f"SOCKS5 error: {e}")
    
    def forward(self, client, remote):
        try:
            while True:
                data = client.recv(4096)
                if not data:
                    break
                remote.sendall(data)
                
                data = remote.recv(4096)
                if not data:
                    break
                client.sendall(data)
        except:
            pass
        finally:
            client.close()
            remote.close()

def run_socks5_proxy():
    server = Socks5Proxy(('0.0.0.0', 1080), Socks5Handler)
    print("SOCKS5 proxy running on port 1080")
    server.serve_forever()

if __name__ == '__main__':
    run_socks5_proxy()
EOF
    
    # Create systemd service for SOCKS5
    cat > /etc/systemd/system/socks5-proxy.service << 'EOF'
[Unit]
Description=SOCKS5 Proxy Server
After=network.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /etc/socks5-server.py
Restart=on-failure
User=nobody

[Install]
WantedBy=multi-user.target
EOF
    
    # Make Python script executable
    chmod +x /etc/socks5-server.py
    
    # Install python3-pip if not present
    if ! command -v pip3 &> /dev/null; then
        apt-get install -y python3-pip
    fi
    
    # Enable SOCKS5 service (optional - disabled by default)
    # systemctl enable socks5-proxy
    # systemctl start socks5-proxy
    
    print_status "SOCKS5 proxy available on port 1080 (disabled by default)"
}

# Function to display installation summary
display_summary() {
    clear
    echo "================================================"
    echo "    OPENVPN SERVER INSTALLATION COMPLETE"
    echo "================================================"
    echo ""
    echo "SERVER INFORMATION:"
    echo "-------------------"
    echo "Server IP: $SERVER_IP"
    echo "Ubuntu Version: $UBUNTU_VERSION"
    echo ""
    echo "OPENVPN PORTS:"
    echo "--------------"
    echo "OpenVPN TCP: 1194"
    echo "OpenVPN UDP: 443"
    echo "OpenVPN SSL (Stunnel): 443"
    echo ""
    echo "PROXY PORTS:"
    echo "------------"
    echo "Squid HTTP Proxy: 3128, 8080"
    echo "SOCKS5 Proxy: 1080 (disabled by default)"
    echo ""
    echo "AUTHENTICATION:"
    echo "---------------"
    echo "Panel API: https://panel.onebesthost.com/"
    echo "Auth URL: https://panel.onebesthost.com/database/api/auth.php"
    echo ""
    echo "SERVICE STATUS:"
    echo "---------------"
    systemctl is-active --quiet openvpn@server && echo "OpenVPN UDP: ACTIVE" || echo "OpenVPN UDP: INACTIVE"
    systemctl is-active --quiet openvpn@server2 && echo "OpenVPN TCP: ACTIVE" || echo "OpenVPN TCP: INACTIVE"
    systemctl is-active --quiet squid && echo "Squid Proxy: ACTIVE" || echo "Squid Proxy: INACTIVE"
    systemctl is-active --quiet stunnel4 && echo "Stunnel SSL: ACTIVE" || echo "Stunnel SSL: INACTIVE"
    echo ""
    echo "CONFIGURATION FILES:"
    echo "--------------------"
    echo "OpenVPN Config: /etc/openvpn/server.conf"
    echo "OpenVPN Config 2: /etc/openvpn/server2.conf"
    echo "Squid Config: $SQUID_CONF_FILE"
    echo "Stunnel Config: /etc/stunnel/stunnel.conf"
    echo ""
    echo "AUTHENTICATION FILES:"
    echo "---------------------"
    echo "Config: /etc/openvpn/login/config.sh"
    echo "Auth Script: /etc/openvpn/login/auth_vpn"
    echo "Connect Script: /etc/openvpn/login/connect.sh"
    echo "Disconnect Script: /etc/openvpn/login/disconnect.sh"
    echo ""
    echo "================================================"
    echo "Installation completed successfully!"
    echo "Reboot the server to apply all changes."
    echo "================================================"
    
    # Save installation info
    cat > /root/openvpn-install-info.txt << EOF
OpenVPN Installation Summary
============================
Installation Date: $(date)
Ubuntu Version: $UBUNTU_VERSION
Server IP: $SERVER_IP

OpenVPN Ports:
- TCP: 1194
- UDP: 443
- SSL: 443

Proxy Ports:
- HTTP: 3128, 8080
- SOCKS5: 1080 (disabled)

Authentication API:
- Auth: https://panel.onebesthost.com/database/api/auth.php
- Connect: https://panel.onebesthost.com/database/api/connect.php
- Disconnect: https://panel.onebesthost.com/database/api/disconnect.php

Configuration Files:
- OpenVPN: /etc/openvpn/server.conf, /etc/openvpn/server2.conf
- Squid: $SQUID_CONF_FILE
- Stunnel: /etc/stunnel/stunnel.conf
- Authentication: /etc/openvpn/login/

Services:
- OpenVPN UDP: openvpn@server
- OpenVPN TCP: openvpn@server2
- Squid: squid
- Stunnel: stunnel4
- Autostart: vpn-autostart.service
EOF
    
    echo "Summary saved to: /root/openvpn-install-info.txt"
}

# Function to clean up installation
cleanup() {
    print_status "Cleaning up temporary files..."
    
    # Remove the script itself if it exists in /root
    if [[ -f "/root/maindbv2.sh" ]]; then
        rm -f /root/maindbv2.sh
    fi
    
    # Clear command history
    history -c
    
    print_status "Cleanup completed"
}

# ============================================
# MAIN INSTALLATION FLOW
# ============================================

main() {
    print_status "Starting OpenVPN installation..."
    
    # Check prerequisites
    check_root
    
    # Set Ubuntu-specific variables
    set_ubuntu_specific_vars
    
    # Install dependencies
    install_dependencies
    
    # Install and configure components
    install_squid
    install_openvpn
    install_stunnel
    configure_iptables
    install_socks5
    configure_services
    
    # Display summary and cleanup
    display_summary
    cleanup
    
    print_status "Installation complete! Services will start automatically on boot."
    echo ""
    echo "To check service status, run:"
    echo "  systemctl status openvpn@server"
    echo "  systemctl status openvpn@server2"
    echo "  systemctl status squid"
    echo ""
    echo "To restart all services:"
    echo "  systemctl restart vpn-autostart.service"
}

# ============================================
# EXECUTE MAIN FUNCTION
# ============================================

# Trap errors
trap 'print_error "Installation failed at line $LINENO"; exit 1' ERR

# Run main installation
main
