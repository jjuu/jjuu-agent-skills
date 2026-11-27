# k8s-env-check

An Antigravity Agent Skill for auditing (and optionally remediating) Kubernetes (`kubeadm`) node prerequisites across one or more Linux machines over SSH.

## Directory Structure

```text
k8s-env-check/
├── SKILL.md              # Agent skill definition & workflow (English)
├── README.md             # Human-readable overview and usage guide
└── scripts/
    └── audit-node.sh     # Read-only cross-distro preflight audit script (Ubuntu/Debian/Rocky/RHEL)
```

## What It Checks

| Category | Checks Performed |
| :--- | :--- |
| **Hardware** | CPU cores, RAM, and root disk availability |
| **Identity & Hosts** | Unique DNS-compliant hostnames across nodes (catches duplicate hostnames), `/etc/hosts` entries |
| **Network** | Primary IPv4 address and DHCP vs. static IP detection |
| **Swap** | Both live swap (`swapon --show`) and persistent `/etc/fstab` entries |
| **Security & Time** | Firewall (`ufw` / `firewalld`), SELinux mode, UTC clock & NTP sync |
| **Kernel & Sysctl** | `overlay` & `br_netfilter` modules (loaded + persisted), `bridge-nf-call-iptables`, `bridge-nf-call-ip6tables`, `net.ipv4.ip_forward` |
| **Container Runtime** | `containerd` status and `SystemdCgroup = true` in `/etc/containerd/config.toml` (plus `docker` check) |
| **Kubernetes Binaries** | `kubeadm`, `kubelet`, `kubectl` installation and version parity across nodes |

## How to Use

Invoke the skill naturally in any conversation or explicitly with the slash command:

- `/k8s-env-check`
- `"Check if k8s-master, k8s-node1, and k8s-node2 are ready for Kubernetes"`
- `"帮我检查这 3 台机器的 k8s 环境是否已经完备"`

## Safety Principles

- **Read-only by default**: Running a check never modifies remote hosts or installs packages.
- **No credential guessing**: Uses key-based SSH (`BatchMode=yes`) and checks `sudo -n` before proposing remote changes.
- **Explicit confirmation for fixes**: Remediations (fixing duplicate hostnames, turning off swap, configuring `containerd`, installing K8s packages) only run after you approve them, followed by an automatic re-audit.
- **Windows-safe SSH execution**: Strips CRLF (`\r\n`) before piping `scripts/audit-node.sh` to remote `bash -s`.
