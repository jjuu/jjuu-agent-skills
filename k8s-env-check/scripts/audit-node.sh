#!/usr/bin/env bash
set -u

OS_NAME="$(. /etc/os-release 2>/dev/null && printf '%s' "${PRETTY_NAME:-unknown}" || uname -s)"
HOST_NAME="$(hostname 2>/dev/null || echo unknown)"
CPU_CORES="$(nproc 2>/dev/null || echo 0)"
MEM_TOTAL="$(free -h 2>/dev/null | awk '/^Mem:/{print $2}')"
DISK_AVAIL="$(df -h / 2>/dev/null | awk 'NR==2{print $4}')"
PRIMARY_IP="$(ip -4 -br a 2>/dev/null | awk '$1!="lo" && $2=="UP" {print $1":"$3; exit}')"
DHCP_ROUTE="$(ip route 2>/dev/null | awk '/^default/{print ($0 ~ /proto dhcp/ ? "dhcp" : "static"); exit}')"

SWAP_ACTIVE="$(swapon --show --noheadings 2>/dev/null | wc -l | tr -d ' ')"
FSTAB_SWAP="$(grep -E '^[^#].*\bswap\b' /etc/fstab 2>/dev/null | wc -l | tr -d ' ')"

if command -v ufw >/dev/null 2>&1; then
  FW_STATUS="ufw:$(sudo -n ufw status 2>/dev/null | head -n1 | awk '{print $2}' || echo unknown)"
elif command -v firewall-cmd >/dev/null 2>&1; then
  FW_STATUS="firewalld:$(systemctl is-active firewalld 2>/dev/null || echo unknown)"
else
  FW_STATUS="none"
fi

if command -v getenforce >/dev/null 2>&1; then
  SELINUX_MODE="$(getenforce 2>/dev/null || echo unknown)"
else
  SELINUX_MODE="n/a"
fi

UTC_TIME="$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
NTP_SYNC="$(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo unknown)"

MOD_OVERLAY="$(lsmod 2>/dev/null | grep -c '^overlay' || true)"
MOD_BR_NF="$(lsmod 2>/dev/null | grep -c '^br_netfilter' || true)"
MOD_PERSIST="$(grep -h -E '^(overlay|br_netfilter)$' /etc/modules-load.d/*.conf 2>/dev/null | sort -u | tr '\n' ',' | sed 's/,$//')"

SYS_IPT="$(sysctl -n net.bridge.bridge-nf-call-iptables 2>/dev/null || echo missing)"
SYS_IP6T="$(sysctl -n net.bridge.bridge-nf-call-ip6tables 2>/dev/null || echo missing)"
SYS_FWD="$(sysctl -n net.ipv4.ip_forward 2>/dev/null || echo missing)"
SYS_PERSIST="$(grep -h -E 'bridge-nf-call-iptables|ip_forward' /etc/sysctl.d/*.conf /etc/sysctl.conf 2>/dev/null | grep -v '^#' | wc -l | tr -d ' ')"

CONTAINERD_STATE="$(systemctl is-active containerd 2>/dev/null | head -n1 || true)"
SYSTEMD_CGROUP="$(grep -E '^\s*SystemdCgroup\s*=' /etc/containerd/config.toml 2>/dev/null | tail -n1 | tr -d ' ' || true)"
DOCKER_STATE="$(systemctl is-active docker 2>/dev/null | head -n1 || true)"

KUBEADM_VER="$(kubeadm version -o short 2>/dev/null || true)"
KUBELET_VER="$(kubelet --version 2>/dev/null | awk '{print $2}' || true)"
KUBECTL_VER="$(kubectl version --client -o yaml 2>/dev/null | awk '/gitVersion:/{print $2; exit}' || true)"
KUBELET_STATE="$(systemctl is-active kubelet 2>/dev/null | head -n1 || true)"

SUDO_NOPASS="$(sudo -n true 2>/dev/null && echo yes || echo no)"
HOSTS_ENTRIES="$(grep -v -E '^(#|$|127\.|::1|fe00|ff00|ff02)' /etc/hosts 2>/dev/null | tr '\n' ';' | sed 's/;$//')"

cat <<EOF
OS=$OS_NAME
HOSTNAME=$HOST_NAME
CPU=$CPU_CORES
MEM=$MEM_TOTAL
DISK_AVAIL=$DISK_AVAIL
PRIMARY_IP=${PRIMARY_IP:-none}
IP_MODE=${DHCP_ROUTE:-unknown}
SWAP_ACTIVE=$SWAP_ACTIVE
FSTAB_SWAP=$FSTAB_SWAP
FIREWALL=$FW_STATUS
SELINUX=$SELINUX_MODE
UTC_TIME=$UTC_TIME
NTP_SYNC=$NTP_SYNC
MOD_OVERLAY=$MOD_OVERLAY
MOD_BR_NF=$MOD_BR_NF
MOD_PERSIST=${MOD_PERSIST:-none}
SYSCTL_IPTABLES=$SYS_IPT
SYSCTL_IP6TABLES=$SYS_IP6T
SYSCTL_IP_FORWARD=$SYS_FWD
SYSCTL_PERSIST_LINES=$SYS_PERSIST
CONTAINERD=${CONTAINERD_STATE:-inactive}
SYSTEMD_CGROUP=${SYSTEMD_CGROUP:-missing}
DOCKER=${DOCKER_STATE:-inactive}
KUBEADM=${KUBEADM_VER:-NONE}
KUBELET=${KUBELET_VER:-NONE}
KUBELET_STATE=${KUBELET_STATE:-inactive}
KUBECTL=${KUBECTL_VER:-NONE}
SUDO_NOPASS=$SUDO_NOPASS
HOSTS_ENTRIES=${HOSTS_ENTRIES:-none}
EOF
