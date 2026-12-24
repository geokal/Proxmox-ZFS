# Proxmox VE Environment Baseline

**Supporting documents:** INFRA-ARCH-PVE-ZFS-001, Architecture Feasibility Assessment, Revision 0.5; INFRA-MIG-PVE-ZFS-001, Migration Plan and UAT Programme, Revision 0.5  
**Revision:** 0.2  
**Date:** 23 December 2026  
**Status:** Draft for technical review  
**Evidence status:** Supplied specification only — no live host audit; derived values are labelled  
**Scope:** Evaluation-critical baseline for the four-host Proxmox VE environment: hosts, storage, platform constraints, guest allocations and capacity.

---

## Revision history

| Revision | Date | Changes |
| --- | --- | --- |
| 0.1 | 23 Dec 2026 | Initial baseline compiled from the supplied environment specification. |
| 0.2 | 23 Dec 2026 | Focused on evaluation-critical information; guests retained as VM 1–VM 11; added derived capacity and working assumptions; removed non-critical details. |

---

## 1. Scope and evidence basis

This baseline supports the Architecture Feasibility Assessment (Document 1) and the Migration Plan and UAT Programme (Document 2). It retains only information that affects architecture feasibility, ZFS design, capacity, availability, backup and migration planning for the four-host Proxmox VE environment (pve1–pve4).

All facts are taken from the supplied environment specification. No live host audit was run. Figures marked derived are calculated from that specification and the working assumptions in section 7; they are not measurements.

The supplied service context is a MongoDB replica set / cluster, Command Platform services (primary and standby), media services, a firewall/gateway, a Proxmox Backup Server, and supporting mapping and TURN services.

## 2. Host and storage baseline

| Host | Server | CPU | Memory | Storage layout | Reported usable capacity |
| --- | --- | --- | --- | --- | --- |
| pve1 | Dell PowerEdge R550 | 1× Intel Xeon Silver 4310, 12C/24T, 2.1 GHz | 64 GB | ZFS mirror 2×480 GB SSD + hardware RAID10 4×HDD | 480 GB SSD mirror + approx. 2.2 TB RAID10 |
| pve2 | Dell PowerEdge R550 | 1× Intel Xeon Silver 4310, 12C/24T, 2.1 GHz | 64 GB | ZFS mirror 2×480 GB SSD + hardware RAID10 4×HDD | 480 GB SSD mirror + approx. 2.2 TB RAID10 |
| pve3 | Dell PowerEdge R550 | 1× Intel Xeon Silver 4310, 12C/24T, 2.1 GHz | 64 GB | Hardware RAID10 4×HDD | Approx. 2.2 TB RAID10 |
| pve4 | Dell PowerEdge R550 | 1× Intel Xeon Silver 4310, 12C/24T, 2.1 GHz | 64 GB | Hardware RAID10 4×HDD | Approx. 2.2 TB RAID10 |

Host-level observations:

- pve1 and pve2 have an SSD tier configured as a ZFS mirror. pve3 and pve4 report no SSD tier and no ZFS layout in the supplied specification.
- The HDD RAID10 is hardware RAID. The architecture baseline states that ZFS on hardware RAID is not supported (Document 1 §4.2). The controller operating mode (HBA/IT versus RAID) and whether any ZFS pool is intended on the HDD RAID10 must be confirmed.
- No shared SAN/NAS or Ceph storage is reported; all storage is host-local.
- The supplied disk serial lists include a missing HDD entry on pve1 and two serials duplicated between pve1 and pve2. These asset-level details are omitted here but must be reconciled before migration planning.
- Storage controller model/mode, per-disk model and size, SMART health, pool and dataset layout, and current utilization are not supplied.

## 3. Cluster, network and platform baseline

- **Cluster:** The four hosts are described as one environment, but cluster membership, quorum, QDevice, Corosync links, HA configuration and replication jobs are not supplied. No HA or replication capability is assumed.
- **Network:** A single TP-Link 16-port gigabit core switch is reported. The firewall, gateway and iDRAC/OOBM DHCP service are provided by a virtual machine on pve1 (VM 2). No redundant switch, link aggregation, VLAN plan, 10 GbE path or measured latency is supplied. A pve1 outage removes the firewall, gateway and OOBM DHCP access.
- **Platform and security:** PVE version, kernel, OpenZFS version, PBS version, patch state, firmware baseline and subscription state are not supplied and are not inferred.
- **Monitoring and verification:** Monitoring tooling and critical alerts are undefined. A Proxmox Backup Server verification job was observed as OK in installation evidence; restore capability is not evidenced.

## 4. Guest baseline

| Guest ID | Type | Host | Guest OS | CPU | Memory | Provisioned disk |
| --- | --- | --- | --- | --- | --- | --- |
| VM 1 | VM | pve1 | Ubuntu 22.04 LTS | 6 cores (host) | 8 GB (balloon=0) | 120 GB |
| VM 2 | VM | pve1 | FreeBSD 14.2-RELEASE-p3 | 2 cores (x86-64-v2-AES) | 2 GB (balloon=0) | 12 GB |
| VM 3 | VM | pve1 | Ubuntu 22.04 LTS | 4 cores (host) | 4 GB (balloon=0) | 60 GB EXT4 + 500 GB XFS |
| VM 4 | VM | pve2 | Ubuntu 22.04 LTS | 6 cores | 8 GB | 120 GB |
| VM 5 | LXC | pve3 | Ubuntu 22.04 LTS | 6 cores | 8 GB | 500 GB |
| VM 6 | VM | pve3 | Windows Server 2022 | 6 cores | 12 GB | 400 GB |
| VM 7 | VM | pve3 | Ubuntu 22.04 LTS | 4 cores (host) | 4 GB (balloon=0) | 60 GB EXT4 + 500 GB XFS |
| VM 8 | VM | pve4 | Ubuntu 22.04 LTS | 4 cores (host) | 4 GB (balloon=0) | 500 GB |
| VM 9 | LXC | pve4 | Ubuntu 22.04 LTS | 4 cores | 4 GB | 80 GB |
| VM 10 | VM | pve4 | Ubuntu 22.04 LTS / PBS | 6 cores | 12 GB | 1000 GB |
| VM 11 | LXC | TBD | Ubuntu 22.04 LTS | 2 cores | 4 GB | 10 GB |

Guest notes:

- VM 1–VM 11 are baseline enumeration labels, not PVE VMIDs; guest names are intentionally omitted.
- VM 1, VM 3, VM 7 and VM 8 use `host` CPU; VM 2 uses `x86-64-v2-AES`; the remaining guests are unspecified. The mixed CPU types affect live-migration compatibility (Document 1 §11.3 and §13.2).
- VM 8 is listed with a single 500 GB disk, whereas VM 3 and VM 7 list 60 GB EXT4 plus 500 GB XFS.
- VM 10 (backup server) is described as "Ubuntu 22.04 LTS / PBS"; PBS is normally Debian-based, so the actual release and guest OS must be confirmed.
- VM 11 has no assigned host.
- VMID, NICs, bridges, VLANs, guest firewall settings, disk storage backend, snapshots, HA configuration, replication jobs and backup jobs are not supplied.

## 5. Derived capacity and placement summary

The table below is derived by summing the supplied allocations. Provisioned disk is not used capacity, and guest disk placement on the SSD mirror versus the HDD RAID10 is not supplied.

| Host | Scheduled guests | vCPU allocated | RAM allocated | Provisioned disk | Reported usable storage | Derived provisioned share |
| --- | --- | --- | --- | --- | --- | --- |
| pve1 | VM 1, VM 2, VM 3 | 12 | 14 GB | 692 GB | Approx. 2.68 TB | Approx. 26% |
| pve2 | VM 4 | 6 | 8 GB | 120 GB | Approx. 2.68 TB | Approx. 5% |
| pve3 | VM 5, VM 6, VM 7 | 16 | 24 GB | 1460 GB | Approx. 2.2 TB | Approx. 66% |
| pve4 | VM 8, VM 9, VM 10 | 14 | 20 GB | 1580 GB | Approx. 2.2 TB | Approx. 72% |
| TBD | VM 11 | 2 | 4 GB | 10 GB | — | — |
| Total | 11 guests | 50 | 70 GB | 3862 GB | Approx. 9.76 TB | Approx. 40% |

Derived observations:

- **CPU:** pve3 (16 vCPU) and pve4 (14 vCPU) exceed the 12 physical cores per host, using about 67% and 58% of the 24 hardware threads. pve1 uses all 12 physical cores; pve2 uses 6. No core headroom is reserved for host services or failover.
- **Memory:** 14, 8, 24 and 20 GB are allocated on hosts with 64 GB each (22%, 13%, 38% and 31%). ZFS ARC sizing, host services and recovery headroom are not accounted for in the supplied figures.
- **Storage:** pve4 is the tightest host at approximately 72% provisioned, including VM 10's 1000 GB backup-server disk. pve3 is approximately 66%, pve1 approximately 26% and pve2 approximately 5%.
- **Failover:** no single host has demonstrated CPU or storage capacity to absorb another host's guests, and no HA or replication configuration is evidenced.

## 6. Evaluation findings

- **ZFS readiness gap:** only pve1 and pve2 have a ZFS mirror, on 480 GB SSD; pve3 and pve4 have no SSD tier or ZFS layout. Hardware RAID10 on the HDD sets cannot be treated as a supported ZFS target under Document 1 §4.2. Controller mode and target storage must be confirmed before any ZFS design is claimed.
- **Availability and backup:** the firewall/gateway is only on pve1; the backup server is only on pve4 and shares a host with VM 8 and VM 9; a single core switch is reported; iDRAC/OOBM addressing depends on the firewall guest's DHCP service. Requirement H4 (independent backups) is not met as evidenced.
- **Workload placement:** the three database guests are on pve1 (VM 3), pve3 (VM 7) and pve4 (VM 8), one per host. Application primary and standby are on pve1 (VM 1) and pve2 (VM 4). Replication method, failover mode and recovery targets are not supplied.
- **Storage and CPU heterogeneity:** pve1 and pve2 have an SSD ZFS mirror plus HDD RAID10; pve3 and pve4 have HDD RAID10 only. Mixed guest CPU types and higher vCPU allocation on pve3 and pve4 constrain migration and failover planning.
- **Backup capacity risk:** VM 10's 1000 GB backup-server disk sits on pve4's RAID10 alongside production guests; this shared failure domain and limited headroom conflict with the architecture's backup and recovery requirements.
- **Shared storage:** no SAN/NAS or Ceph storage is reported, and no 10 GbE storage network is reported. Available architecture options are therefore constrained to local storage and replication-backed designs unless shared storage is added.

## 7. Working assumptions

The derived figures in sections 5 and 6 assume the following; each must be corrected if the supplied specification is updated:

- pve1–pve4 are the four production evaluation hosts; cluster topology and membership are not yet confirmed.
- The reported 480 GB SSD mirror and approx. 2.2 TB RAID10 are usable capacities; all guest disks of a host reside on that host's local storage.
- Each host has 12 physical cores / 24 threads and 64 GB RAM; vCPU allocation is compared against physical cores and hardware threads without overcommit tuning.
- Hardware RAID10 volumes are non-ZFS storage and require controller/pool validation before ZFS use.
- No shared storage, HA, replication or offsite backup exists unless later confirmed.

## 8. Critical unknowns

- Cluster membership, quorum, QDevice, Corosync links, HA and replication configuration.
- PVE, kernel, OpenZFS and PBS versions; patch, security and firmware state.
- Storage controller mode (HBA/IT versus RAID), per-disk model, size and health; per-guest storage mapping and actual utilization.
- Backup schedule, retention, restore test, independent/offsite copy and encryption key custody.
- VM 8 disk layout (60 GB EXT4 volume), VM 11 placement, unspecified CPU types and ballooning, firewall/gateway release and HA.
- Workload RPO/RTO, performance targets, monitoring/alerts and maintenance ownership.
