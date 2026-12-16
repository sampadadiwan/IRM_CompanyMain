#!/usr/bin/env bash
# Installs and configures tinyproxy on a CKYC host, so CKYC calls to CERSAI and KRA calls to CVL leave from the
# host's whitelisted IP.
# Safe to run again: it rewrites the config and restarts tinyproxy.
#
#   ssh <ckyc-host> 'sudo bash -s' < config/ckyc/tinyproxy_setup.sh                          # allows the host's VPC
#   ssh <ckyc-host> 'sudo bash -s -- <ip-or-cidr> [<ip-or-cidr> ...]' < config/ckyc/tinyproxy_setup.sh
#
# New hosts run it on first boot with no arguments: anything in the VPC is allowed, and the host's security group
# (port 8888 from web-sg only) decides who can actually connect. The host itself (127.0.0.1) is always allowed,
# which is what an SSH tunnel from a laptop uses.
# Steps and explanations: docs/operations/ckyc_direct_infra_setup.md. IRM-Infra keeps the same script in ckyc/.
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Run with sudo" >&2; exit 1; }
if [ $# -eq 0 ]; then
  imds=http://169.254.169.254/latest
  token=$(curl -sf --max-time 5 -X PUT "$imds/api/token" -H 'X-aws-ec2-metadata-token-ttl-seconds: 60') || token=""
  meta() { curl -sf --max-time 5 -H "X-aws-ec2-metadata-token: $token" "$imds/meta-data/$1"; }
  vpc_cidr=$(meta "network/interfaces/macs/$(meta mac)/vpc-ipv4-cidr-block") || vpc_cidr=""
  [ -n "$vpc_cidr" ] || { echo "Can't read this host's VPC range: give the app servers' private IPs as arguments" >&2; exit 1; }
  set -- "$vpc_cidr"
fi
for ip in "$@"; do
  [[ $ip =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$ ]] || { echo "Not an IP address or CIDR: $ip" >&2; exit 1; }
  [[ $ip != */0 ]] || { echo "Refusing to allow every address: $ip" >&2; exit 1; }
done

port=8888
private_ip=$(ip -4 route get 1.1.1.1 | awk '{ for (i = 1; i < NF; i++) if ($i == "src") { print $(i + 1); exit } }')

if ! command -v tinyproxy >/dev/null; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q tinyproxy
fi

conf=/etc/tinyproxy/tinyproxy.conf
[ -e "$conf.orig" ] || cp "$conf" "$conf.orig"

# The only places this proxy will connect to: CERSAI's two hosts and CVL KRA's two
cat > /etc/tinyproxy/filter <<'FILTER'
^testbed\.ckycindia\.in$
^www\.ckycindia\.in$
^api\.kracvl\.com$
^krapancheck\.cvlindia\.com$
FILTER

{
  cat <<CONF
# Written by config/ckyc/tinyproxy_setup.sh in the IRM repo. Change it there and run the script again.
User tinyproxy
Group tinyproxy
Port $port
Listen 127.0.0.1
Listen $private_ip
Timeout 120
MaxClients 100
DisableViaHeader Yes
DefaultErrorFile "/usr/share/tinyproxy/default.html"
StatFile "/usr/share/tinyproxy/stats.html"
LogFile "/var/log/tinyproxy/tinyproxy.log"
LogLevel Connect
PidFile "/run/tinyproxy/tinyproxy.pid"
ConnectPort 443
Filter "/etc/tinyproxy/filter"
FilterDefaultDeny Yes
Allow 127.0.0.1
CONF
  for ip in "$@"; do echo "Allow $ip"; done
} > "$conf"

# Start on boot once the private IP exists, and come back if it crashes
mkdir -p /etc/systemd/system/tinyproxy.service.d
cat > /etc/systemd/system/tinyproxy.service.d/ckyc.conf <<'UNIT'
[Unit]
Wants=network-online.target
After=network-online.target

[Service]
Restart=always
RestartSec=5
UNIT

systemctl daemon-reload
systemctl enable -q tinyproxy
systemctl restart tinyproxy
sleep 2

failed=0
check() { if [ "$2" = ok ]; then echo "  OK    $1"; else echo "  FAIL  $1"; failed=1; fi; }
connect_code() { curl -s -o /dev/null --max-time 15 -w '%{http_connect}' -x "http://127.0.0.1:$port" "https://$1" || true; }

echo "tinyproxy on $private_ip:$port, allowing: 127.0.0.1 $*"
check "running" "$(systemctl is-active -q tinyproxy && echo ok)"
check "starts on boot" "$(systemctl is-enabled -q tinyproxy && echo ok)"
check "reaches testbed.ckycindia.in" "$([ "$(connect_code testbed.ckycindia.in)" = 200 ] && echo ok)"
check "reaches www.ckycindia.in" "$([ "$(connect_code www.ckycindia.in)" = 200 ] && echo ok)"
check "reaches api.kracvl.com" "$([ "$(connect_code api.kracvl.com)" = 200 ] && echo ok)"
check "reaches krapancheck.cvlindia.com" "$([ "$(connect_code krapancheck.cvlindia.com)" = 200 ] && echo ok)"
check "refuses any other site (example.com)" "$([ "$(connect_code example.com)" = 403 ] && echo ok)"
echo "This host goes out as $(curl -s --max-time 8 https://checkip.amazonaws.com || echo unknown): that is the IP CERSAI and CVL must have whitelisted."
exit $failed
