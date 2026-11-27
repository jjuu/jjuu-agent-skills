---
name: k8s-env-check
description: >-
  Audit and optionally remediate Kubernetes (kubeadm) host prerequisites across
  one or more Linux nodes over SSH. Use when the user asks to check whether
  their Linux machines or VMs are ready for Kubernetes, inspect cluster preflight
  requirements, verify containerd/kubeadm/swap/sysctl/hostname readiness, or fix
  missing K8s node prerequisites. Do not use for inspecting already-running
  Kubernetes workloads (Pods, Deployments, Services) via kubectl.
---

# Kubernetes Node Environment Preflight Check

Run a structured, read-only preflight audit against one or more Linux nodes over
SSH to determine whether they are ready for `kubeadm` cluster initialization or
node joining. Only apply remediations when the user explicitly requests or
confirms them.

## 1. Identify Target Nodes

- Use the host aliases, IPs, or SSH targets explicitly provided by the user.
- If the user refers to "these machines" or "my k8s nodes" without listing them,
  inspect `~/.ssh/config` to discover likely cluster hosts (e.g., `k8s-*`,
  `ksm`/`ksn*`, `master`/`node*`). If ambiguous, confirm the target list before
  connecting.
- Never guess passwords or bypass SSH authentication. Use `ssh -o BatchMode=yes
  -o ConnectTimeout=5` for read-only checks. If a node fails key auth or is
  unreachable, report it clearly instead of retrying indefinitely.

## 2. Run Read-Only Preflight Audit

Execute [scripts/audit-node.sh](./scripts/audit-node.sh) remotely on every
target node over stdin (do not copy persistent files onto the remote host).

On Windows PowerShell, pipe through `tr -d '\r' | bash -s` remotely so CRLF
line endings never break execution:

```powershell
$script = Get-Content -Raw "C:\Users\foxriver\.gemini\config\skills\k8s-env-check\scripts\audit-node.sh"
foreach ($h in @("k8s-master", "k8s-node1", "k8s-node2")) {
    Write-Host "=== $h ==="
    $script | ssh -o BatchMode=yes -o ConnectTimeout=5 $h "tr -d '\r' | bash -s"
}
```

## 3. Evaluate Readiness Criteria

Compare results **per node** and **across the cluster**:

1. **Hardware**: Control-plane nodes need at least `2` CPUs and `>= 2 GiB` RAM
   (warn if `< 2 GiB` or `< 2` CPUs); check root disk free space (`>= 10 GiB`
   recommended).
2. **Hostname Uniqueness & `/etc/hosts`**:
   - Every node must have a **unique**, lowercase DNS-compliant hostname.
   - Flag duplicate hostnames across nodes as a **critical blocker** (`kubeadm
     join` will fail or overwrite nodes).
   - Check that `/etc/hosts` resolves peer nodes if no internal DNS is used.
3. **Network**: Confirm a stable IPv4 address on the primary NIC and check
   whether DHCP vs static IP is in use (warn if DHCP on lab VMs where IP drift
   breaks cluster certs).
4. **Swap**:
   - Both active swap (`SWAP_ACTIVE=0`) **and** persistent swap entries in
     `/etc/fstab` (`FSTAB_SWAP=0`) must be disabled.
   - Distinguish between "commented in fstab but still active in memory"
     (needs `sudo swapoff -a`) and fully disabled.
5. **Firewall & SELinux**:
   - Lab clusters: report whether `ufw` / `firewalld` is `inactive` or active
     (if active, required K8s ports must be explicitly allowed).
   - RHEL/Rocky/AlmaLinux: report SELinux mode (`Permissive` or `Disabled`
     expected unless custom SELinux policies are configured).
6. **Time Sync**: Confirm NTP synchronization (`NTP=yes`) and verify clock skew
   across nodes is within a few seconds.
7. **Kernel Modules & Sysctl**:
   - Modules `overlay` and `br_netfilter` must be loaded **and** persisted under
     `/etc/modules-load.d/`.
   - `net.bridge.bridge-nf-call-iptables = 1`,
     `net.bridge.bridge-nf-call-ip6tables = 1`, and `net.ipv4.ip_forward = 1`
     must be active **and** persisted under `/etc/sysctl.d/`.
8. **Container Runtime**:
   - Prefer `containerd` active and enabled with `SystemdCgroup = true` in
     `/etc/containerd/config.toml` (mandatory on modern systemd distros such as
     Ubuntu 22.04/24.04 and Rocky 9).
   - Note if only `docker` is installed without `cri-dockerd`.
9. **Kubernetes Binaries**:
   - Check `kubeadm`, `kubelet`, and `kubectl` presence and version parity
     across all nodes (warn on minor-version skew or missing binaries).

## 4. Present the Audit Report

Always render the audit report using the **exact fixed table schema** below. Do
**not** collapse passing checks into prose or omit any of the 12 rows.

### Required Table Template

Columns must be: `Check Item` | one column per audited node (`<alias> (<ip>)`) | `Status`.
`Status` must be strictly one of: `PASS`, `WARN`, `FAIL`, `PENDING`.

```markdown
| Check Item | <node-1> (<ip>) | <node-2> (<ip>) | <node-n> (<ip>) | Status |
| :--- | :--- | :--- | :--- | :---: |
| **OS** | `<OS>` | ... | ... | `PASS` |
| **Hardware (CPU / RAM)** | `<CPU>C / <MEM>` | ... | ... | `PASS` / `WARN` / `FAIL` |
| **Root Disk Free** | `<DISK_AVAIL>` | ... | ... | `PASS` / `WARN` |
| **Hostname Uniqueness** | `<HOSTNAME>` | ... | ... | `PASS` / `FAIL` |
| **Network & `/etc/hosts`** | `<IP> (<static/dhcp>) + hosts` | ... | ... | `PASS` / `WARN` / `FAIL` |
| **Swap (Live / fstab)** | `<SWAP_ACTIVE> / <FSTAB_SWAP>` | ... | ... | `PASS` / `FAIL` |
| **Firewall / SELinux** | `<FIREWALL> / <SELINUX>` | ... | ... | `PASS` / `WARN` |
| **Time Sync (NTP)** | `<NTP_SYNC> (<UTC_TIME>)` | ... | ... | `PASS` / `WARN` / `FAIL` |
| **Kernel Modules (`overlay`, `br_netfilter`)** | `<loaded + persisted>` | ... | ... | `PASS` / `FAIL` |
| **Sysctl (`iptables`, `ip6tables`, `ip_forward`)** | `<ipt/ip6t/fwd + persisted>` | ... | ... | `PASS` / `FAIL` |
| **Container Runtime (`containerd` / `SystemdCgroup`)** | `<CONTAINERD> / <SYSTEMD_CGROUP>` | ... | ... | `PASS` / `FAIL` / `PENDING` |
| **K8s Binaries (`kubeadm` / `kubelet` / `kubectl`)** | `<KUBEADM> / <KUBELET> / <KUBECTL>` | ... | ... | `PASS` / `WARN` / `PENDING` |
```

Below the table, always include these three concise sections:

1. **Blocking Issues (`FAIL` / `WARN`)**: List every non-`PASS` host-level issue
   (e.g., duplicate hostnames, active swap, low disk space, missing
   `SystemdCgroup = true`, missing `ip_forward = 1`).
2. **Pending Installations (`PENDING`)**: List uninstalled runtime or Kubernetes
   components.
3. **Next Step Offer**: Ask whether the user wants you to apply specific fixes
   (never mutate nodes during a read-only check request).

## 5. Optional Remediation & Re-Verification

Only when the user explicitly confirms remediation:

- Verify `sudo -n true` first; if passwordless sudo is unavailable, ask how the
  user prefers to proceed instead of guessing credentials.
- Apply idempotent fixes only for the approved items (e.g., fix hostname and
  `/etc/hosts`, run `swapoff -a`, configure kernel modules/sysctl, install and
  configure `containerd` with `SystemdCgroup = true`, install matching
  `kubeadm`/`kubelet`/`kubectl` versions).
- Re-run [scripts/audit-node.sh](./scripts/audit-node.sh) after remediation and
  report the verified post-fix state.
