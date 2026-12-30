# Architecture Feasibility Assessment

**Document:** 1 of 3  
**Document ID:** INFRA-ARCH-PVE-ZFS-001  
**Document title:** Architecture Feasibility Assessment  
**Programme:** Proxmox VE + ZFS Production Migration  
**Revision:** 0.6  
**Date:** 30 December 2026  
**Status:** Draft for technical review  
**Assessment status:** GO WITH CHANGES for continued assessment  
**Production migration decision:** NOT ENOUGH EVIDENCE  
**Related document:** INFRA-MIG-PVE-ZFS-001, Proxmox VE and ZFS Migration Plan and UAT Programme, Revision 0.6  
**Scope:** Architecture feasibility, technical requirements, operational impact, risks and validation criteria.

---

## Revision history

| Revision | Date | Changes |
| --- | --- | --- |
| 0.1 | Previous | Initial architecture assessment. |
| 0.2 | Previous | Architecture alternatives, storage comparison, capability mapping, workload assessment, migration analysis and weighted evaluation. |
| 0.3 | 23 Dec 2026 | Consolidated technical fact-check updates. Added explicit hard-requirement gates, expanded HA and QDevice failure analysis, clarified ZFS replication-backed HA, added memory and RAIDZ expansion qualifications, workload-specific availability and backup requirements, monitoring, recovery, rollback and UAT criteria. Corrected Proxmox release terminology and reference handling. |
| 0.4 | 23 Dec 2026 | Corrected Proxmox release terminology; expanded release and security baseline; added watchdog, fencing, quorum, Corosync timing, QDevice lifecycle and HA affinity requirements; clarified replication and migration network behavior; expanded ZFS ARC and RAIDZ expansion qualifications; added PBS encryption, retention and immutability limitations; expanded firewall, iSCSI, application recovery and operational acceptance requirements; aligned decision terminology and added dated source references. |
| 0.5 | 23 Dec 2026 | Incorporated the fact-check review of revision 0.4. Corrected Corosync latency wording to the Proxmox requirement (< 5 ms) and added token/consensus formulas, active verification commands and LACP behavior; added concrete watchdog enablement, verification and self-fencing details; expanded the security and patch baseline (CVE-2026-99362 fixed kernel versions and exposure scope, subsequent advisories, OpenZFS 2.4.5 scrub requirement, Ceph 20.2.6 RGW advisory and Tentacle lifecycle, PBS 4.2.x current releases); added Proxmox VE 9.3 unique guest identity, firewall validation, iSCSI rescan and API token policy specifics; made the PBS S3 Object Lock statement definitive; corrected subscription wording to mandatory cluster-wide consistency and added complete PVE/PBS subscription data; added HA rule defaults and 9.2/9.3 HA features; corrected LXC migration wording and commands; updated reference URLs and per-source access-date policy. Retitled the document to Architecture Feasibility Assessment and added the cross-document scope table. |

| 0.6 | 30 Dec 2026 | P1 fix INC-06 from INFRA-REV-PVE-ZFS-001: pool capacity thresholds changed to 75% warning / 80% review trigger / 85% critical on post-ZFS usable capacity (§6.5 and §15 targets). No other content changed. |

---

## 1. Executive summary

This assessment evaluates whether Proxmox VE with ZFS provides sufficient technical, operational and financial benefits to justify migration from the current infrastructure.

The assessment considers six architecture alternatives:

- **A:** Single-node Proxmox VE with local ZFS.
- **B:** Two-node Proxmox VE cluster with local ZFS and QDevice.
- **C:** Three or more Proxmox VE nodes with local ZFS.
- **D:** Proxmox VE with shared SAN or NAS storage.
- **E:** Proxmox VE with Ceph.
- **F:** Multiple independent Proxmox clusters.

The central architectural distinction is that ZFS, Proxmox HA, storage replication and application-level high availability solve different problems.

ZFS provides local storage integrity, checksumming, scrubbing, snapshots, clones and storage-level replication. It does not independently provide uninterrupted service after a host failure.

Proxmox HA can restart protected virtual machines after a node failure. It does not guarantee zero data loss, uninterrupted application sessions or application-level consistency.

Application-level replication remains the appropriate mechanism for workloads that require application-controlled failover and data consistency, particularly databases.

The provisional technical direction is:

1. Evaluate local ZFS mirrors as the default storage layout for VM workloads.
2. Keep independent backups outside the Proxmox storage failure domain.
3. Use ZFS replication and Proxmox HA only where their recovery characteristics satisfy the workload's agreed RPO and RTO.
4. Retain application-level replication for services that require it.
5. Evaluate shared storage and Ceph only where their availability and data-loss characteristics justify their additional cost and operational complexity.
6. Treat release, security, firmware and package state as controlled architecture inputs.
7. Require tested recovery of encryption keys and backups, not only successful backup jobs.
8. Treat fencing, quorum and surviving-node capacity as explicit HA design requirements.

This is a provisional direction, not an approved target architecture.

### Current decision

- **Assessment:** GO WITH CHANGES for continued feasibility assessment.
- **Production migration:** NOT ENOUGH EVIDENCE.
- No production hardware, storage, network, workload or service-level assumptions are accepted by this document.
- Production migration requires completed requirements, measured UAT evidence, an approved architecture and a separate migration authorization.

The production decision is NOT ENOUGH EVIDENCE because the current production inventory, workload requirements, RPO/RTO targets, cost baseline and UAT results have not been established. This is not a finding that every architecture alternative is unsuitable.

---

## 2. Scope and assessment boundaries

The following table clarifies the scope of this document and of its companion migration plan.

| Document | Scope | What it provides |
| --- | --- | --- |
| Document 1: Architecture Feasibility Assessment | Current-state analysis, target architecture alternatives, technical feasibility, risks and architecture decisions | Determines whether the proposed architecture is suitable and what remains unresolved |
| Document 2: Migration Plan and UAT Programme | Discovery, migration sequence, backup, pilot, migration waves, host rebuild, rollback and UAT | Defines how migration readiness will be demonstrated and how an approved migration would be controlled |

### 2.1 Objectives

The assessment must determine:

- What ZFS provides compared with the current storage implementation.
- Which capabilities are already provided by the guest OS or application.
- Whether ZFS reduces operational effort or introduces additional operational requirements.
- Whether Proxmox HA and storage replication meet workload availability requirements.
- Whether the proposed architecture can meet agreed RPO, RTO, latency and throughput targets.
- What hardware, networking, licensing, backup and operational changes are required.
- Whether migration can be completed with an acceptable outage and rollback path.
- Whether the proposed release and patch-management policy can maintain supported and secure software versions.
- Whether the organization can operate, monitor and recover the selected architecture.

### 2.2 Infrastructure layers

Capabilities must be assessed at the layer that actually provides them.

| Layer | Examples | Primary responsibility |
| --- | --- | --- |
| Physical | Disks, controllers, NICs, UPS, redundant power | Hardware availability and fault tolerance |
| Filesystem | ZFS, checksums, scrubs, snapshots, compression | Storage integrity and local storage management |
| Hypervisor OS | Proxmox VE, QEMU, LXC, HA, migration | VM lifecycle, host recovery and orchestration |
| Guest OS | Linux, Windows, filesystems, services | Guest-level availability and consistency |
| Application | MongoDB, GitLab, web applications | Application consistency, replication and failover |

A feature must not be attributed to ZFS if another layer already provides it.

### 2.3 Included workloads

The assessment considers these workload categories:

- MongoDB.
- GitLab.
- Frontend and backend applications.
- Other stateful and stateless virtual machines.
- Linux containers where applicable.
- Supporting infrastructure services.

The exact production inventory, topology and criticality of each workload remain UNKNOWN until confirmed.

### 2.4 Exclusions

This document does not:

- Authorize production changes.
- Define final production hardware procurement.
- Approve a specific cluster topology.
- Establish final RPO, RTO or performance targets.
- Replace application-specific backup and recovery procedures.
- Authorize an upgrade from an existing Proxmox release.
- Treat UAT results as proof of production readiness.
- Define a complete operational runbook.
- Authorize changes to production firewall, storage, cluster or backup configuration.

Detailed execution commands and operational procedures belong in Document 3. UAT execution evidence, logs, metrics and reviewer sign-off belong in Document 2.

### 2.5 Evidence classification

The assessment uses four evidence categories.

| Category | Meaning |
| --- | --- |
| Vendor-documented behavior | Behavior or requirement documented by the relevant product vendor or project |
| Architecture requirement | A condition that a candidate design must satisfy |
| Project decision | A choice that must be approved by the project owner |
| UAT evidence | A measured result obtained from the defined test environment |

A vendor capability is not proof that the proposed deployment meets a project requirement. A design requirement is not proof that it has been implemented. A successful UAT result is not production authorization.

---

## 3. Current-state architecture

The current production environment must be documented before any architecture can be selected.

The following information remains UNKNOWN and must not be inferred.

| Area | Required information | Current status |
| --- | --- | --- |
| Hypervisor | Product, release and configuration | UNKNOWN |
| Storage | Current backend, layout and usable capacity | UNKNOWN |
| Compute | CPU models, sockets, cores and RAM | UNKNOWN |
| Physical storage | Disk models, count, interface and endurance | UNKNOWN |
| Controllers | HBA, RAID controller or direct-attached disks | UNKNOWN |
| Network | NICs, speeds, VLANs, routing and redundancy | UNKNOWN |
| Cluster | Node count, membership and failure domains | UNKNOWN |
| Backup | Product, location, retention and restore evidence | UNKNOWN |
| MongoDB | Standalone, replica set or sharded topology | UNKNOWN |
| GitLab | Edition, version, topology and storage configuration | UNKNOWN |
| Applications | VM and container inventory, state and dependencies | UNKNOWN |
| Availability | Current downtime and data-loss requirements | UNKNOWN |
| Recovery | Existing RPO, RTO and restore test results | UNKNOWN |
| Licensing | Current support and subscription requirements | UNKNOWN |
| Security | Patch status, firewall policy, identity and access controls | UNKNOWN |
| Operations | Monitoring, alert ownership and recovery ownership | UNKNOWN |

### 3.1 Required discovery evidence

Before architecture selection, collect:

- Hypervisor version and package inventory.
- Complete VM and container inventory.
- Storage configuration and capacity.
- Physical disk identifiers, models and health.
- CPU and memory utilization.
- Network topology and measured latency.
- Backup schedules, retention and restore history.
- Application dependency maps.
- Current service availability and incident history.
- Current maintenance and recovery procedures.
- Firmware versions for relevant controllers, NICs and disks.
- Security advisory and patch status.
- Subscription and support status.
- Current monitoring coverage and alert routing.

For a Proxmox environment, record at minimum:

```bash
pveversion -v
uname -r
pvecm status
pvesm status
lsblk
qm list
pct list
```

For ZFS environments, also record:

```bash
zfs version
zpool status -v
zpool list
zfs list
```

The output must be retained as assessment evidence. These commands are discovery examples, not a complete operational procedure.

### 3.2 Inventory and dependency requirements

The discovery record must identify:

- Which VMs and containers are production-critical.
- Which guests contain persistent application state.
- Which guests depend on external databases, storage or identity services.
- Which workloads can tolerate restart-based recovery.
- Which workloads require application-level redundancy.
- Which workloads can share a physical failure domain.
- Which workloads require independent placement.
- Which services must remain available during host maintenance.
- Which workloads have external licensing or hardware dependencies.

The project must establish an authoritative inventory before calculating node capacity or selecting an architecture.

---

## 4. Proposed technical baseline

### 4.1 Proxmox VE release and release model

The assessment uses Proxmox VE 9.3 as its technical reference baseline.

Proxmox describes Proxmox VE as following a rolling-release model and recommends using the latest stable version. Major releases have their own support lifecycle, while stable point releases and package updates provide fixes and improvements within the supported release line.

PVE 9.3 was released on 25 November 2026. The release-level baseline includes:

- Debian 13.8.
- Linux kernel 7.0 as the default kernel.
- Linux kernel 7.3 as an opt-in kernel.
- QEMU 11.1.
- LXC 7.0.
- OpenZFS 2.4.
- Ceph Tentacle 20.2.5 as the stable Ceph release identified in the PVE 9.3 release baseline.

The 9.3 release is published as ISO 9.3-1. The point release available at the date of this revision is Proxmox VE 9.3.1 (documentation build 9.3.1, dated 25 November 2026). The current point release and package state must be checked at implementation time. The release-level baseline is not a declaration that every package revision is suitable for production.

The assessment review identifies PVE 9.3.1 as the point-release baseline available on 23 December 2026. Each node must record its exact installed package versions. Do not assume that a node running the same major and minor release has an identical kernel or package state.

Before deployment or UAT, record:

- `pveversion -v`.
- `uname -r`.
- `zfs version`.
- Relevant package versions.
- Firmware versions for storage and network hardware.

Production nodes must use a supported package set and receive security updates under a documented maintenance policy.

PVE 8 reached end of support in August 2026. An environment still running PVE 8 requires a separately planned upgrade assessment. Do not combine a hypervisor major-version upgrade and a storage migration into one unvalidated change.

Kernel and driver compatibility must be checked against the actual hardware, particularly NICs, HBAs and storage controllers.

### 4.2 Security and patch baseline

The project must maintain a release and security register for every Proxmox node and every PBS server.

The register must include:

- Installed PVE package versions.
- Running kernel version (`uname -r`).
- Installed OpenZFS version (`zfs version`).
- PBS version (`proxmox-backup-manager versions`).
- Ceph version where applicable.
- Firmware versions.
- Outstanding security advisories.
- Required reboot status.
- Last successful maintenance window.
- Verification evidence after maintenance.

#### Security advisory baseline (verified 23 December 2026)

- **PSA-2026-00103-1 — CVE-2026-99362 (CVSS 9.8), published 26 November 2026.** Pre-authentication heap overflow in the Linux kernel NFS server (`nfsd`) when NFSv4.1 or NFSv4.2 is served. A node that only uses NFS as a client is not exposed. Fixed in `proxmox-kernel-7.0.14-30-pve` (default 7.0 series) and `proxmox-kernel-7.3.3-1-pve` (opt-in 7.3 series), or later. The installed package alone is not sufficient evidence that the fix is active. The node must be rebooted into the fixed kernel and `uname -r` must be verified.
- **Subsequent advisories.** Proxmox published further advisories on 25–27 November 2026 and 21 December 2026, including PSA-2026-00130-1 (qemu-server, root code execution, fixed in 9.2.25). Proxmox publishes its security advisories in the security advisories forum at <https://forum.proxmox.com/forums/security-advisories.26/> and documents the reporting process at <https://pve.proxmox.com/wiki/Security_Reporting>.
- **OpenZFS 2.4.5, released 3 December 2026.** The release notes identify fixes for lost acknowledged synchronous writes after a ZIL/log write failure, RAIDZ expansion repair errors, and `vdev_alloc_factor()` behavior. The allocation-factor fix does not repair pools already affected; pools written by OpenZFS 2.4.0 through 2.4.4 should be scrubbed after upgrading to 2.4.5 or later. 2.4.5 also adds Linux 7.3 kernel support.
- **Ceph Tentacle 20.2.6, released 21 December 2026.** Includes the RGW security fix GHSA-hx7p-2crw-hxhc (RGW Swift TempURLs combined with `X-Copy-From` could allow reading another user's objects). Tentacle's estimated end of life is 1 June 2027. Ceph Umbrella 21.2 is a technology preview in Proxmox VE 9.3.
- **Proxmox Backup Server 4.2.x** is the current release family. PBS 4.2.15 was released on 1 December 2026 (documentation build 4.2.16-3, 21 December 2026). PBS 3 reached end of life on 31 August 2026.

The project must check current Proxmox security advisories before each production maintenance window. This document does not replace that check or certify that a specific package set is free of known vulnerabilities.

**Architecture requirement:** A successful package installation is not sufficient patch evidence. The project must record the active kernel, active service versions and post-maintenance health state.

### 4.3 ZFS baseline

The assessment assumes:

- Direct disk visibility to ZFS.
- No hardware RAID abstraction underneath a ZFS pool.
- Stable disk identifiers.
- Appropriate redundancy for the workload.
- Regular scrubs and monitored pool health.
- Documented pool and dataset properties.
- Independent backups.
- Tested replacement and recovery procedures.
- A supported OpenZFS version.
- A documented feature-flag compatibility policy.

Use an HBA in IT mode or genuine disk pass-through where required by the controller. ZFS on top of hardware RAID is not a supported design.

### 4.4 Hardware recommendations

| Component | Requirement or recommendation |
| --- | --- |
| Disk controller | HBA or direct disk access |
| Memory | ECC strongly recommended for production |
| SSDs | Enterprise SSDs with power-loss protection preferred |
| Disk endurance | Must match write workload and expected lifetime |
| Network | Redundant multi-gigabit connectivity where required |
| Power | UPS and controlled shutdown |
| Management | Independent BMC or out-of-band access |
| Disk identity | Stable `/dev/disk/by-id` identifiers |
| Hardware lifecycle | Documented firmware, spare and replacement availability |

The ZFS minimum memory figure is not a production sizing target. Proxmox documents 8 GB as a minimum starting point for ZFS, not a sufficient allocation for a production hypervisor running multiple VMs.

Memory must be sized for the host, guest workload, ZFS ARC and operational headroom.

### 4.5 Firmware and hardware compatibility

The hardware baseline must identify:

- CPU model and microcode.
- BIOS/UEFI version.
- HBA firmware and mode.
- NIC firmware and driver.
- Disk firmware where applicable.
- BMC firmware.
- UPS communication and shutdown integration.

Firmware updates must be treated as controlled maintenance. The project must not assume that the newest firmware is automatically the correct production version. Compatibility and vendor advisories must be checked.

---

## 5. Architecture alternatives

### 5.1 Alternative A: Single-node Proxmox VE with local ZFS

#### Description

One Proxmox node with local ZFS storage. VM disks reside on local ZFS datasets or zvols.

#### Benefits

- Simple architecture.
- ZFS checksumming and scrubbing.
- Local snapshots and clones.
- Compression.
- Mirror-based disk redundancy.
- No cluster quorum dependency.
- Lower network and operational complexity.
- No shared-storage infrastructure requirement.

#### Limitations

- No host-level HA.
- Host failure stops all workloads.
- Recovery requires hardware repair, replacement or restore.
- No automatic VM restart on another host.
- Local snapshots do not protect against host or pool loss.

#### Suitable when

- A single host is acceptable.
- Workloads can tolerate host recovery downtime.
- Independent backups provide the required recovery capability.
- The operational cost of clustering is not justified.

#### Assessment

A reasonable baseline where host-level availability is not a hard requirement.

### 5.2 Alternative B: Two-node Proxmox VE cluster with local ZFS and QDevice

#### Description

Two Proxmox nodes, each with local ZFS storage, plus an independent QDevice providing an additional vote.

VM storage can be replicated between the two nodes using Proxmox storage replication.

#### Benefits

- Cluster management.
- Quorum support for an even-sized cluster.
- Local ZFS on each node.
- Replication-assisted VM recovery.
- Potential Proxmox HA for eligible replicated guests.
- Lower node count than a three-node design.

#### Limitations

- QDevice adds a vote, not compute capacity or storage redundancy.
- QDevice does not replace a third Proxmox node.
- Two physical nodes still represent a limited failure domain.
- Local ZFS replication is asynchronous.
- Writes since the last successful replication can be lost.
- The surviving node must have sufficient resources to run protected workloads.
- Simultaneous loss of a cluster node and QDevice connectivity can remove quorum from the surviving node.

A QDevice must run on independent infrastructure with independent power and network failure characteristics. It must not be hosted on either cluster node.

The QDevice service uses TCP port 5403. Firewall and routing rules must permit the required communication between the cluster nodes and the independent QDevice host.

QDevice configuration changes must follow the documented Proxmox procedure. Remove the QDevice with `pvecm qdevice remove` before adding or removing cluster nodes where required by the documented process. QDevice status and vote counts must be verified through `pvecm status`.

The Corosync `two_node: 1` option is not a recommended substitute for a QDevice and introduces split-brain risk. The emergency quorum override `pvecm expected 1` is a recovery action, not a normal operating mode. It requires a documented procedure and strict prevention of split-brain operation.

#### HA qualification

Proxmox documentation describes three cluster nodes as the standard basis for reliable quorum and shared storage as the standard HA storage prerequisite. Proxmox also documents HA configurations using local ZFS replication.

These are different designs:

- Shared-storage HA can restart a guest on another node using storage accessible to that node.
- Replication-backed HA depends on a valid replica at the target node and accepts the asynchronous replication loss window.

The latter must be designed and tested against the workload's RPO. It must not be represented as synchronous or zero-loss failover.

#### Assessment

Potentially viable for selected workloads when the replication loss window is explicitly accepted and the failure scenarios are proven. It is not equivalent to a three-node shared-storage design.

### 5.3 Alternative C: Three or more Proxmox VE nodes with local ZFS

#### Description

Three or more cluster nodes. Each node has local ZFS storage. VM storage can be replicated between nodes, or shared storage can be introduced separately.

#### Benefits

- More cluster voting members.
- Better node failure tolerance than a two-node topology.
- More placement options.
- More capacity for maintenance and recovery.
- Local ZFS benefits on each node.
- More options for separating application replicas.

#### Limitations

- Higher hardware cost.
- More storage capacity required for replicas.
- More network and operational complexity.
- Replication remains asynchronous.
- Replication and HA do not automatically provide zero data loss.
- Capacity must be sufficient after losing a node.
- Application anti-affinity can make placement impossible if the number of required independent replicas exceeds the available hosts.

A QDevice is generally not recommended for an odd-sized cluster.

#### Assessment

A stronger local-storage cluster architecture when node-level redundancy and operational flexibility justify the cost. It still requires workload-specific recovery and data-loss decisions.

### 5.4 Alternative D: Proxmox VE with shared SAN or NAS storage

#### Description

Proxmox nodes access shared storage through a supported storage protocol and architecture.

#### Benefits

- Shared access to VM storage.
- Storage is not tied to one compute node.
- Supports conventional shared-storage HA designs.
- Can simplify VM recovery and migration.
- Storage redundancy can be managed independently of compute nodes.

#### Limitations

- Shared storage becomes a critical infrastructure dependency.
- Storage controllers, network paths and array availability require their own redundancy.
- Network latency and throughput affect VM performance.
- Vendor support and maintenance costs may be significant.
- A shared array is not automatically a backup.
- Storage snapshots do not automatically provide application consistency.

#### Assessment

Appropriate when shared-storage HA, centralized storage management or existing SAN/NAS infrastructure provides a clear benefit.

### 5.5 Alternative E: Proxmox VE with Ceph

#### Description

A distributed storage architecture using Ceph across Proxmox nodes.

#### Benefits

- Distributed storage.
- Replicated data across storage nodes.
- No single external SAN dependency.
- Supports shared storage for VM workloads.
- Can provide storage-level availability across node failures when correctly sized.

#### Limitations

- Higher operational complexity.
- Requires appropriate node and disk counts.
- Requires dedicated, high-throughput networking.
- Consumes CPU, RAM and disk capacity.
- Recovery and rebalancing can affect performance.
- Requires Ceph-specific monitoring and operational knowledge.

A production Ceph design should use at least three nodes. It also requires careful sizing of OSDs, monitors, network capacity and failure domains.

A 10 GbE or faster dedicated storage network is a practical baseline for serious evaluation, subject to workload and topology testing.

Ceph must be evaluated as a separate storage architecture, not as a minor extension of local ZFS.

The Ceph release baseline must be checked independently from the Proxmox release baseline. PVE 9.3's release notes identify Tentacle 20.2.5 as the stable Ceph release at the time of that PVE release. Ceph subsequently published Tentacle 20.2.6 on 21 December 2026. The exact supported package combination must be verified before deployment.

#### Assessment

Potentially suitable when distributed shared storage is a requirement and the infrastructure can support Ceph's operational and hardware requirements.

### 5.6 Alternative F: Multiple independent Proxmox clusters

#### Description

Several Proxmox clusters operate as separate failure domains.

#### Benefits

- Failure isolation.
- Separate maintenance windows.
- Workload and environment separation.
- Independent capacity and storage decisions.
- Reduced blast radius for some cluster-level incidents.

#### Limitations

- More administration.
- No cluster-wide quorum.
- No native cross-cluster HA.
- Storage replication does not automatically span clusters.
- Cross-cluster migration has compatibility and network requirements.
- Site recovery requires a separate backup and restore design.

Proxmox Datacenter Manager can provide multi-cluster management capabilities. Its cross-cluster migration capabilities must be checked against the exact release and treated separately from HA.

#### Assessment

Useful where operational isolation, security boundaries or separate sites justify multiple clusters.

---

## 6. Storage technology comparison

| Capability | ZFS local | Shared SAN/NAS | Ceph |
| --- | --- | --- | --- |
| Checksumming | Yes | Depends on platform | Yes, at the relevant storage layer |
| Scrubbing | Yes | Depends on platform | Yes |
| Local snapshots | Yes | Depends on platform | Supported through its integration |
| Clones | Yes | Depends on platform | Supported through its integration |
| Compression | Yes | Depends on platform | Supported |
| Local disk redundancy | Mirrors or RAIDZ | Array-dependent | Distributed redundancy |
| Shared VM storage | No, not by itself | Yes | Yes |
| Node failure recovery | Replication or restore | Shared storage plus HA | Distributed storage plus HA |
| Synchronous distributed writes | N/A (local synchronous writes via the ZIL; not distributed) | Depends on array | Depends on Ceph configuration (`size` / `min_size`) |
| Operational complexity | Low to medium | Medium | High |
| Network dependency | Replication and cluster traffic | High | High |

### 6.1 ZFS layout selection

For VM workloads, mirrors are the preferred starting point where IOPS and latency matter.

A mirror provides:

- Read access from multiple devices.
- Better random I/O characteristics than a typical RAIDZ layout.
- Straightforward disk replacement.
- Predictable expansion by adding mirror vdevs.

RAIDZ can provide better usable capacity for bulk data, but its performance characteristics differ. The common rule that RAIDZ behaves like a single disk for IOPS is a workload-dependent approximation, not a universal performance guarantee.

RAIDZ1 should be assessed carefully for large disks and long resilver periods. The impact of another disk failure during recovery must be considered.

### 6.2 RAIDZ expansion

RAIDZ expansion was introduced in OpenZFS 2.3.0 (first shipped in Proxmox VE 9.0 with OpenZFS 2.3.3). It is available in the OpenZFS 2.4 baseline, subject to pool feature support and compatibility.

Important qualifications:

- The `raidz_expansion` feature flag is required. A pool upgrade (`zpool upgrade`) may be necessary, and a pool feature upgrade can prevent import by older ZFS implementations.
- Enabling a feature can affect compatibility with older ZFS implementations.
- Expansion reads and rewrites allocated data across the wider RAIDZ group.
- Existing blocks retain their original data and parity layout.
- New blocks use the expanded width.
- Fault tolerance does not increase simply because a RAIDZ vdev was expanded.
- Expansion can take a long time and consume significant I/O.
- Expansion cannot be cancelled, and the added disk cannot be removed to reverse the operation.
- Parity level (`raidz1`/`raidz2`/`raidz3`) and `ashift` do not change.
- One disk can be added per operation.
- A scrub starts automatically when expansion completes.
- The operation and its completion scrub must be monitored.

Relevant commands:

```bash
zpool get feature@raidz_expansion <pool>
zpool attach <pool> raidzN-M /dev/disk/by-id/<device>
zpool status
zpool list -v
```

Adding a new top-level vdev is not equivalent to expanding an existing RAIDZ vdev. A top-level vdev failure can result in loss of the entire pool.

RAIDZ expansion is therefore a capacity-management option, not a substitute for initial layout planning.

The project must record the pool's feature state and compatibility requirements before enabling RAIDZ expansion.

### 6.3 ZFS properties

The following properties are candidates for testing and documentation, not universal settings for every workload.

| Property | Initial position | Qualification |
| --- | --- | --- |
| ashift | 12 for common 4K-sector devices | Confirm physical device characteristics |
| compression | lz4 as a baseline | Benchmark CPU and storage impact |
| atime | off where appropriate | Confirm application requirements |
| recordsize | Workload-dependent | Relevant to filesystem datasets |
| volblocksize | Workload-dependent | Set at zvol creation; test guest I/O pattern |
| sync | Keep safe default | Do not disable to hide latency |
| dedup | Do not enable by default | Requires substantial memory and careful testing |
| SLOG | Only when synchronous-write workload benefits | Requires appropriate latency and power-loss protection |
| L2ARC | Only after ARC analysis | Uses memory and device resources |
| Special vdev | Avoid unless specifically designed | Loss can cause pool loss if not redundant |

For Proxmox VM storage, the selected `volblocksize` must be tested with actual guest I/O patterns. Do not copy an old example value without benchmarking and checking the current Proxmox implementation.

OpenZFS 2.4.0 added the ability to use special vdevs for the ZIL when no dedicated SLOG is configured (openzfs/zfs #17505) and `special_small_blocks` support for zvols (openzfs/zfs #14876). These affect the SLOG and special-vdev decisions above and must be reviewed in the pool design against the OpenZFS 2.4.0 release notes.

### 6.4 SLOG sizing

A separate log device can improve synchronous-write latency where the workload and device characteristics justify it.

SLOG sizing must be based on:

- Synchronous-write throughput.
- Expected transaction-group and log behavior.
- Workload latency requirements.
- Device endurance.
- Power-loss protection.
- Actual measurement.

A fixed SLOG size or a universal RAM-based sizing rule should not be treated as a production requirement. Larger devices do not automatically improve performance.

The design must also consider SLOG failure behavior. A SLOG device must not be treated as disposable cache. Device selection, redundancy (mirroring the SLOG where appropriate), power-loss behavior and OpenZFS 2.4.5's ZIL write-acknowledgement fixes must be validated against the workload's synchronous-write requirements.

### 6.5 Capacity planning

Pool capacity must include:

- VM disk allocation.
- Snapshot growth.
- Replication snapshots and retention.
- Expected write amplification.
- Resilver and maintenance headroom.
- Growth during the planning period.

Pool capacity thresholds are **75% warning, 80% capacity-review trigger and 85% critical**, applied to post-ZFS usable capacity (after pool slop, metadata and snapshot/replication growth), not to raw reported capacity. Capacity review must begin before a pool approaches the 80% trigger, and a pool at or above 85% is a critical condition requiring immediate action: a storage that runs full returns I/O errors to every guest using it and may corrupt guest filesystems. These are planning policies, not universal ZFS failure thresholds.

Do not size capacity using current average utilization alone.

---

## 7. ZFS memory and host resource planning

ZFS ARC consumes host memory. That memory is not available to guest workloads while retained by the ARC.

Proxmox documentation provides approximately 1 GB of additional memory per TB of used storage as a planning reference. The ZFS wiki provides a separate planning rule of approximately 2 GiB base memory plus 1 GiB per TiB of storage.

These are planning guidelines, not guaranteed sizing formulas. They must not be combined into a single mandatory rule.

PVE 8.1 and later installations configure an ARC limit by default, commonly 10% of physical RAM with a maximum of 16 GiB. The actual setting must be checked on the installed system.

ARC configuration requires care:

- ZFS enforces a minimum ARC size of 64 MiB.
- `zfs_arc_min` defaults to 1/32 of system RAM.
- The configured maximum must be greater than the minimum.
- If `zfs_arc_max` is less than or equal to `zfs_arc_min`, the maximum is ignored unless `zfs_arc_min` is lowered.
- Before PVE 8.1, the OpenZFS default (50% of RAM, or 62.5% from OpenZFS 2.3.0) may still be in effect.
- Changes to `/etc/modprobe.d/zfs.conf` require `update-initramfs -u -k all` on ZFS-root hosts and a reboot.
- Configuration must be verified after reboot, not only inspected in the configuration file.

Relevant inspection commands:

```bash
cat /etc/modprobe.d/zfs.conf
cat /sys/module/zfs/parameters/zfs_arc_max
cat /sys/module/zfs/parameters/zfs_arc_min
cat /proc/spl/kstat/zfs/arcstats
```

OpenZFS 2.4 uses the `zarcsummary` and `zarcstat` command names for the relevant ARC tools. The operational documentation must use names supported by the installed version.

The project must record the effective ARC maximum and minimum, not only the intended configuration file values.

ARC reclaim is not instantaneous. The design must reserve memory for:

- Proxmox host services.
- QEMU and LXC overhead.
- Guest operating systems.
- ZFS ARC.
- Backup and replication activity.
- Kernel and filesystem overhead.
- Temporary recovery and failover load.

The surviving node in an HA topology must be able to run all protected guests while retaining sufficient host and storage memory.

---

## 8. Capability allocation across infrastructure layers

| Capability | Physical layer | ZFS | Hypervisor | Guest OS | Application |
| --- | --- | --- | --- | --- | --- |
| Disk failure protection | Redundant devices | Mirror/RAIDZ | Storage handling | Filesystem recovery | Application recovery |
| Data integrity | Device error reporting | Checksums and scrubs | Virtual disk presentation | Filesystem checks | Application consistency |
| Snapshots | Optional array snapshots | Native snapshots | VM snapshot integration | Guest quiescing | Application-aware backup |
| Replication | Storage-specific | Asynchronous pool/dataset replication | VM replication and HA orchestration | Guest replication | Database or application replication |
| HA | Redundant hardware | Not provided by ZFS alone | HA restart and fencing | Service startup | Application failover |
| Backup | Independent destination | Snapshot source | Backup integration | Guest-aware backup | Application backup |
| Encryption | Self-encrypting devices | Dataset or pool encryption | Storage integration | Guest encryption | Application encryption |
| Performance caching | Device cache | ARC and optional L2ARC | Hypervisor memory | Guest cache | Application cache |

The architecture must avoid treating multiple layers of caching, replication or snapshots as interchangeable.

---

## 9. Availability, replication and recovery

### 9.1 ZFS replication

Proxmox storage replication transfers changes between local ZFS storage on different nodes.

Important characteristics:

- Replication is asynchronous.
- The default schedule is commonly 15 minutes.
- The minimum supported interval is one minute.
- The maximum schedule interval is one week.
- Failed jobs enter an error state.
- Failed jobs are retried at intervals documented by the installed Proxmox release. The reviewed Proxmox VE 9.3 documentation describes a 30-minute retry interval while a job is in error.
- The target storage must be configured and have sufficient free space.
- The target storage ID and pool configuration must be compatible.

The actual schedule must be selected from the workload's acceptable data-loss window and measured replication duration.

A five-minute replication schedule does not guarantee a five-minute RPO. Job duration, failures, queueing and the age of the last successful synchronization matter.

Monitoring must report at least:

- Last successful replication time.
- Age of the latest successful replica.
- Job duration.
- Replication errors.
- Pending or delayed jobs.
- Target capacity.
- Whether the replica is eligible for the intended recovery operation.

Replication does not replace backups.

### 9.2 Replication and migration network configuration

Replication and migration network selection must be explicit.

Proxmox supports separate migration and replication network configuration in the datacenter configuration (`/etc/pve/datacenter.cfg`):

- `migration: secure,network=<CIDR>` for migration traffic.
- `replication: secure,network=<CIDR>` for replication traffic.

Migration uses `secure` mode (SSH tunnel) by default. `insecure` transmits guest memory unencrypted and must not be used across untrusted networks.

Where a replication network is not configured, replication uses the migration network. Where neither is configured, the management network is used.

The architecture must specify:

- Management network.
- Corosync network or links.
- Migration network.
- Replication network.
- Storage network where applicable.
- QDevice network path.
- Guest traffic networks.

The project must not assume that replication automatically uses a dedicated network.

The selected network must be tested under concurrent backup, migration and guest load. Network saturation must not destabilize Corosync or cause application latency to exceed agreed limits.

### 9.3 Proxmox HA

HA provides VM or container recovery through the Proxmox cluster manager.

HA is not uninterrupted application service. A node failure can involve:

- Failure detection.
- Fencing or self-fencing.
- Cluster state updates.
- Resource placement.
- Guest restart.
- Guest OS startup.
- Application recovery.

The application may remain unavailable during this period. The actual recovery time must be measured.

Proxmox HA uses watchdog-based fencing. The default software watchdog behavior and any hardware watchdog configuration must be documented.

The reviewed Proxmox HA documentation describes a watchdog timeout of approximately 60 seconds for the relevant self-fencing behavior after quorum loss. Typical failure detection and recovery can take around two minutes, and Proxmox states this yields a documented maximum of 99.999% availability. These are vendor-documented behavior and typical timing references, not an application SLA or guaranteed maximum.

The HA design must verify that the watchdog is operational before protected resources are enabled. If a hardware watchdog is selected, its driver, configuration, firmware and reboot behavior must be validated. Proxmox documentation describes the software watchdog as the default and requires explicit configuration for supported hardware watchdogs.

An active CRM with an idle LRM must not be assumed to have identical self-fencing behavior to a node actively managing HA resources. Proxmox documents that an active CRM with an idle LRM does not perform the same self-fence reset on quorum loss. After 15 minutes without active HA services, the CRM closes the watchdog completely.

Do not kill `pve-ha-crm`, `pve-ha-lrm` or `watchdog-mux`; doing so can trigger an immediate node reboot.

### 9.4 Watchdog and fencing requirements

The architecture must document:

- Watchdog device and driver.
- Whether the default software watchdog (`softdog`) or a hardware watchdog is used.
- How watchdog availability is verified.
- Whether the watchdog is enabled before HA resources are activated.
- Expected self-fencing behavior after quorum loss.
- Reboot and recovery behavior.
- How duplicate guest execution is prevented.
- How the node is admitted back into the cluster.

The Proxmox HA Manager documentation describes the following behavior:

- The Linux kernel `softdog` is the default watchdog.
- Hardware watchdog modules are blocked by default.
- A hardware watchdog is enabled by setting `WATCHDOG_MODULE=<module>` (for example, `WATCHDOG_MODULE=iTCO_wdt`) in `/etc/default/pve-ha-manager`. `watchdog-mux` loads it at startup and the node must be rebooted.
- A node with active HA services that loses quorum cannot refresh the watchdog and reboots after the watchdog timeout (60 seconds).
- An active CRM with an idle LRM does not perform the same self-fence on quorum loss.
- After 15 minutes without active HA services, the CRM closes the watchdog completely.
- Writing to `/dev/watchdog` triggers a reboot after the timeout and must only be used in a controlled outage test.

Verification commands:

```bash
systemctl status watchdog-mux pve-ha-lrm pve-ha-crm
ha-manager status
lsmod | grep -E 'softdog|wdt'
ls -l /dev/watchdog*
cat /etc/default/pve-ha-manager
```

A hardware watchdog may improve fencing independence from the host software stack, but it introduces driver and platform dependencies. Its use must be based on hardware support and test evidence.

A node must not be considered HA-ready merely because `ha-manager status` reports resources.

### 9.5 Two-node and QDevice failure cases

The UAT plan must test all of the following:

1. One Proxmox node fails while QDevice remains reachable.
2. QDevice fails while both Proxmox nodes remain healthy.
3. One Proxmox node fails while QDevice is also unreachable.
4. Corosync connectivity is interrupted.
5. The failed node returns after the surviving node has recovered workloads.
6. The failed node is prevented from starting duplicate guests.
7. Recovery after a power interruption is completed safely.
8. QDevice is removed and reintroduced according to the documented lifecycle procedure.
9. QDevice network and power failures are tested independently from cluster-node failures.

A QDevice failure alone does not necessarily stop a healthy two-node cluster. However, if one node fails while the surviving node also loses QDevice connectivity, the surviving node may lose quorum.

QDevice must be external to both cluster nodes and independent in power and network failure domains. It must not be treated as a third compute or storage node.

The QDevice lifecycle must follow the documented procedure:

- `pvecm qdevice remove` before adding or removing cluster nodes where required.
- `pvecm status` must show the expected votes, including QDevice votes.
- QDevice communication uses TCP port 5403.
- `two_node: 1` in Corosync is not a recommended substitute for a QDevice.
- `pvecm expected 1` is emergency quorum override only and must not be left active.

### 9.6 Corosync timing and network requirements

Corosync configuration must be treated as a cluster-wide reliability control.

The architecture must define:

- Token timeout.
- Consensus timeout.
- Token coefficient.
- Number of cluster nodes.
- Link count and physical path separation.
- Network latency and packet-loss limits.
- Switch and bonding configuration.
- Time synchronization.
- Maintenance and congestion behavior.

Proxmox documents the following timing relationships:

- `token = 3000 + (number of nodes − 2) × token_coefficient` milliseconds.
- `consensus = 1.2 × token`.
- New clusters created since Proxmox VE 9.2 are configured with `token_coefficient: 125` in `/etc/pve/corosync.conf`.
- If `token_coefficient` is not set, the default is 650 ms.
- Upgraded or older clusters may therefore retain 650 ms.
- With HA enabled, Proxmox states it is especially important that token + consensus stays below 45 seconds, because the watchdog timeout is 60 seconds. Proxmox warns at 30 seconds (suggested), 40 seconds (recommended) and 45 seconds (strongly recommended).

Verify live values:

```bash
corosync-cmapctl | grep -Ew 'runtime.config.totem.token|runtime.config.totem.consensus'
```

To change timing, edit `/etc/pve/corosync.conf`, increment `config_version`, and restart Corosync if required by the installed Corosync version (older than `3.1.10-pve1`). Disarm HA before changes where documented. Do not copy timing values from another cluster without checking the actual configuration and installed release.

Proxmox requires a reliable cluster network with latencies under 5 milliseconds (LAN performance) between all nodes to operate stably. With more than three nodes and latency above around 10 milliseconds, stable operation becomes unlikely. The network must be tested under backup, replication and migration load.

Where LACP is used for a Corosync link, configure a fast LACP rate on both the node and the switch (`bond-lacp-rate fast` in `/etc/network/interfaces`); the default 30-second LACPDUs can delay failover beyond the 60-second watchdog.

A second Corosync link should use a different physical network path where practical. Proxmox supports up to 8 link addresses. A dedicated 1 Gbit NIC is generally sufficient.

### 9.7 HA placement and affinity

Proxmox VE 9 uses node and resource affinity rules. Older HA groups are deprecated.

Documented defaults and behavior:

- Node affinity rules are non-strict by default (`strict 0`).
- Resource affinity rules (positive and negative) are strict by default.
- A rule that fails feasibility checks is disabled until the conflict is resolved. A negative resource affinity rule that references more resources than there are cluster nodes cannot be satisfied.
- Proxmox VE 9.2 added the CRS (Controlled Rebalance of Services) automatic rebalancer, disabled by default (threshold 30%, hold 3 rounds, margin 10%).
- Proxmox VE 9.3 added negative node affinity rules, HA maintenance mode in the GUI, and memory-aware HA load balancing.
- `ha-manager crm-command node-maintenance enable <node>` puts a node into HA maintenance mode.
- `ha-manager crm-command disarm-ha freeze|ignore` supports cluster-network maintenance and must be re-armed afterward.

The architecture must verify:

- Whether node affinity is strict or non-strict.
- Whether resource affinity is strict.
- Whether negative affinity is supported by the installed release.
- Whether the requested placement is feasible with the available nodes.
- Whether placement remains feasible after a node failure.
- Whether maintenance mode changes placement behavior.
- Whether memory-aware HA balancing affects the expected recovery placement.

Strict resource anti-affinity can make placement impossible if too few eligible nodes remain.

For example, three MongoDB resources with strict anti-affinity cannot all be placed on only two available nodes while preserving one resource per node.

The architecture must decide whether:

- The application layer handles database election and placement.
- A third physical host is available.
- Hypervisor anti-affinity is relaxed for a documented failure mode.
- Some database resources are not managed by Proxmox HA.

Do not configure strict anti-affinity without testing the resulting failure placement.

### 9.8 Capacity after failure

For each HA alternative, calculate whether the remaining nodes can run:

- All protected VMs.
- Host services.
- ZFS ARC.
- Guest startup bursts.
- Backup and replication activity.
- Monitoring and management services.

CPU and memory planning must use peak and recovery conditions, not average utilization.

The capacity calculation must include storage performance under degraded operation. A surviving node that has enough CPU and RAM but cannot sustain the storage workload does not satisfy the HA requirement.

---

## 10. Workload-specific assessment

### 10.1 MongoDB

MongoDB availability should be designed at the database layer.

A three-member replica set with three data-bearing members is the preferred baseline when the workload requires database-level failover.

An arbiter does not store data and cannot become primary. It contributes a vote only. An arbiter should not be treated as a substitute for a data-bearing member.

A two-data-bearing-member plus arbiter topology has different write concern behavior and availability trade-offs. The implicit default write concern depends on the number of voting members and arbiters: if `#arbiters > 0` and `#non-arbiters <= majority(#voting nodes)`, the implicit default is `{ w: 1 }`; otherwise it is `{ w: "majority" }`. The project must inspect the actual replica-set configuration and write concern behavior rather than assume that `w: "majority"` is always the effective default. MongoDB warns that using `w: "majority"` with a primary-secondary-arbiter (PSA) topology can cause writes to stall or time out when a data-bearing member is unavailable.

The database topology must be confirmed before selecting a hypervisor HA strategy.

#### Standalone MongoDB

- VM restart is the primary host-failure recovery mechanism.
- VM-level replication can restore the VM to the latest successful replication point.
- Snapshot consistency must include the database data and journal.
- Use application-aware backup or a properly coordinated filesystem snapshot.
- Benchmark synchronous writes and storage latency.

#### MongoDB replica set

- Place data-bearing members on separate physical failure domains.
- Do not use hypervisor anti-affinity rules that prevent valid database recovery.
- Prefer database member reinitialization and initial sync when recovering a member from stale data.
- Do not silently roll a replica-set member back to an old VM snapshot.
- Measure election and write interruption behavior.
- Record `rs.status()` and the effective write-majority count as part of the evidence.

MongoDB elections interrupt writes. The default `electionTimeoutMillis` is 10 seconds, and MongoDB states the median election time "should not typically exceed 12 seconds" under default settings. Actual election and recovery timing depends on network and deployment conditions; the 12-second figure is a planning reference, not a guaranteed recovery target.

#### MongoDB sharded cluster

- Each shard has its own replica-set considerations.
- Config servers require their own availability and backup strategy.
- Backups must be coordinated across the cluster.
- Independent VM snapshots do not automatically provide a consistent cluster-wide recovery point.

#### Snapshot and backup

For filesystem snapshots, follow MongoDB's documented procedure (`db.fsyncLock()`, capture all data files plus the journal, `db.fsyncUnlock()`). This includes coordinating database writes and ensuring the data and journal are captured consistently.

Logical backups such as `mongodump` are an alternative, subject to workload size and recovery requirements.

Do not restore an old snapshot over an active replica-set member without a documented recovery plan. The project must distinguish VM rollback from supported database member recovery.

### 10.2 GitLab

GitLab backup and restore must follow the official GitLab procedures.

Requirements:

- Use `gitlab-backup create` where applicable.
- Protect `/etc/gitlab/gitlab.rb`.
- Protect `/etc/gitlab/gitlab-secrets.json`.
- Back up object storage separately where used.
- Restore against the exact same GitLab version and edition.
- Test restore of repositories, database, uploads, artifacts, packages and configuration.
- Record backup and restore duration.
- Validate authentication, integrations and external dependencies.

GitLab's standard backup command does not include all configuration and secret material. Configuration and secrets must be protected separately.

GitLab Gitaly Cluster and Praefect have specific backup limitations. Snapshot-based backups must not be assumed to provide a valid Gitaly Cluster backup. Gitaly Cluster (Praefect) is available in GitLab Premium and Ultimate.

GitLab notes that `pg_dump`-based database backups can be impractical for databases over approximately 100 GB, and repository backups of large instances can take hours.

For a single-node GitLab deployment, Proxmox VM backup and storage replication may provide useful infrastructure recovery, but they do not replace GitLab's own backup procedure.

GitLab backup duration and restore duration must be measured with production-representative data.

### 10.3 Frontend and backend applications

For stateless services:

- Use multiple application instances where availability requires it.
- Use a load balancer or service discovery.
- Keep sessions and shared state outside individual instances.
- Externalize uploaded files and encryption keys where appropriate.
- Test long-lived connections during live migration.

A VM restart can interrupt active connections and lose in-memory state.

For stateful applications, define application-aware backup and recovery requirements separately.

### 10.4 LXC containers

Running LXC containers cannot be live-migrated. Proxmox states: "Running containers cannot live-migrated due to technical limitations. You can do a restart migration, which shuts down, moves and then starts a container again on the target node."

The supported command is:

```bash
pct migrate <ctid> <target> --restart --timeout 180
```

The default shutdown timeout is 180 seconds. This involves stopping or restarting the container and therefore causes service interruption.

Bind mounts, device passthrough and host-specific dependencies require separate handling.

If planned maintenance must not interrupt a service, use an application-level redundancy design rather than assuming LXC live migration.

---

## 11. Networking, compute and security

### 11.1 Cluster network

Corosync requires a stable, low-latency network.

Proxmox requires a reliable cluster network with latencies under 5 milliseconds (LAN performance) between all nodes to operate stably. Proxmox further notes that with more than three nodes and latency above around 10 milliseconds, stable operation becomes unlikely. Higher latency, packet loss and congestion can affect cluster stability.

The network design must include:

- Dedicated or isolated Corosync traffic where appropriate.
- Redundant physical paths, with a second Corosync link on a different physical network path where practical (Proxmox describes this as essential for redundancy).
- Consistent MTU.
- Correct VLAN configuration.
- Low packet loss.
- Measured latency under load.
- Independent QDevice connectivity.
- Management and storage network separation where justified.
- Time synchronization.
- Documented switch and bonding configuration.
- Fast LACP rate where LACP is used.

Corosync uses UDP ports 5405 through 5412. SSH on TCP port 22 between nodes is also required for cluster management and migration-related operations. The QDevice service uses TCP port 5403. Proxmox supports up to 8 Corosync links, and a dedicated 1 Gbit NIC is generally sufficient.

When the Proxmox firewall is enabled, Corosync rules are generated automatically.

### 11.2 Replication and migration networks

Replication and live migration can consume significant bandwidth.

They should not be allowed to interfere with Corosync or guest application traffic.

Configure the networks explicitly in `/etc/pve/datacenter.cfg`:

- `migration: secure,network=<CIDR>`
- `replication: secure,network=<CIDR>`

Migration uses `secure` mode (SSH tunnel) by default. If the replication network is not configured, the installed Proxmox version may use the migration network or management network as a fallback.

Measure:

- Replication throughput.
- Replication completion time.
- Live migration duration.
- Network packet loss.
- Network congestion.
- Application latency during replication and migration.

### 11.3 CPU compatibility

Live migration requires compatible CPU architecture and feature exposure.

Proxmox documents same-vendor CPU migration as the supported baseline. Cross-vendor migration should not be assumed to work.

A common virtual CPU model (for example `x86-64-v2-AES`) can help when physical nodes use different generations of the same vendor's processors. This must be tested with the actual guest operating systems and application requirements.

### 11.4 iSCSI and multipath considerations

If Alternative D uses iSCSI, the design must include:

- Target and initiator configuration.
- Multipath policy.
- Path failure behavior.
- LUN discovery and rescan.
- LUN expansion procedure.
- Storage fencing and access coordination.
- Consistent storage visibility across nodes.
- Verification of multipath tooling and package versions.

The specific procedure for growing an existing iSCSI LUN in Proxmox VE 9.3 includes:

```bash
iscsiadm -m session --rescan
multipathd resize map <map-name>
pvresize /dev/mapper/<device>
```

The rescan must be executed on every node that accesses the LUN. Rescanning the session alone does not prove that the multipath map, partition, physical volume or filesystem has expanded correctly. Verify the final size from every node.

Managed multipath was expanded cluster-wide in Proxmox VE 9.3 and requires the relevant `pve-manager` version on all nodes. Do not assume that mixed-version nodes behave identically. Proxmox VE 9.3 adds `multipath-tools`, `nvme-cli` and `sg3-utils` as dependencies.

### 11.5 Security

The design must include:

- Management-plane isolation.
- Least-privilege administration.
- MFA where available.
- Restricted API tokens.
- Firewall policy review.
- Secure BMC access.
- Backup credential separation.
- Encryption key protection.
- Patch and security advisory monitoring.
- Audit logging.
- Recovery access when the primary cluster is unavailable.

### 11.6 PVE 9.3 firewall compatibility

PVE 9.3 includes stricter firewall validation behavior. Existing firewall configurations must be tested before migration.

The verified changes include:

- ICMP rules that use a destination-port list, range, service name, or a numeric type with leading zeros are rejected by the API.
- References to security groups with names longer than 18 characters are rejected.
- Existing invalid rules are skipped individually and logged.
- Rules that were previously ignored now take effect, including rules for protocol `ipv6-icmp` with an ICMP type, and rules of guests previously left unfiltered because of a referenced security-group error. These can block traffic that previously passed.

The project must:

- Export and review existing firewall rules.
- Validate security-group references.
- Check ICMP rule syntax.
- Check destination port syntax.
- Review firewall logs after migration.
- Test both IPv4 and IPv6 policies where used.
- Confirm guest isolation and required service connectivity.

Verification commands:

```bash
pve-firewall status
journalctl -u pve-firewall --since "1 hour ago"
iptables-save
# If the nftables backend is selected:
systemctl status proxmox-firewall && nft list ruleset
```

The nftables firewall backend (`proxmox-firewall`) graduated from technology preview in Proxmox VE 9.3 but remains opt-in (`nftables: 1` in the node's `host.fw`). The iptables-based `pve-firewall` remains the default.

Switching firewall backends requires restarting all running VMs and containers; guests not restarted may be blocked until restarted. This change must be handled separately.

### 11.7 API tokens and cluster version consistency

PVE 9.3 introduces API token policy behavior under Datacenter → Options → API Token Policy. The policy can require an expiry date, set a maximum lifetime, disallow extending the expiry date, and require privilege separation. Existing tokens remain valid.

The project must not configure version-specific token policy until all cluster nodes support the relevant behavior. Older nodes ignore the setting, and a datacenter-options change made from an older node removes it. Verify the mixed-version behavior before configuring the policy.

### 11.8 Guest compatibility considerations

The project must inventory guest-specific dependencies before migration.

This includes:

- Windows VBS and virtual machine hardware version requirements.
- Guest agent versions.
- VirtIO driver versions.
- Host CPU feature exposure.
- UDP tunnel offload behavior.
- PCI and USB passthrough.
- GPU passthrough.
- Time synchronization.
- Licensing bound to hardware or VM identity.

#### Unique guest identity (Proxmox VE 9.3)

Every VM and container has a persistent unique identity stored in its `meta` property (`uid` and `rtime`). This changes restore behavior:

- Restoring a backup over a guest with a different uid is refused unless `allow-identity-mismatch` is set. `--force` alone is not sufficient. Example error: `backup belongs to another guest: its uid '<uid>' differs from uid '<uid>' of the existing VM 100 - use 'allow-identity-mismatch' to overwrite the VM anyway`.
- CLI: `qmrestore <archive> <vmid> --force 1 --allow-identity-mismatch 1` or `pct restore <vmid> <archive> --force 1 --allow-identity-mismatch 1`.
- GUI: "Allow restoring a backup of another guest".
- `--unique 1` assigns new MAC addresses and does not adopt the backup's uid.
- Backups made on Proxmox VE 9.3+ should only be restored on 9.3+ nodes, because older versions ignore the `meta` property.
- Cross-cluster migration to a cluster where the uid already exists requires `allow-new-uid` for `qm remote-migrate` / `pct remote-migrate`.
- `Datacenter → Options → Next Free Guest ID` supports Unique and Enforce modes.

Guest hardware version changes and compatibility changes must be separately tested.

### 11.9 Cluster certificates

The architecture must include certificate lifecycle management.

This includes:

- Cluster CA renewal.
- Certificate rotation.
- External TLS clients.
- API integrations.
- Monitoring and backup clients.
- Recovery when the cluster CA or management plane is unavailable.

Certificate rotation must be tested with connected services before production use.

---

## 12. Backup and disaster recovery

### 12.1 Backup architecture

Proxmox snapshots, ZFS replication and backups serve different purposes.

| Mechanism | Purpose | Main limitation |
| --- | --- | --- |
| ZFS snapshot | Local point-in-time recovery | Depends on the pool and host |
| ZFS replication | Copy VM storage to another node | Asynchronous and not a backup |
| Proxmox HA | Restart protected guests | Does not guarantee zero data loss |
| Proxmox Backup Server | Independent VM and container backup | Requires separate storage and restore testing |
| Application backup | Application-consistent recovery | Requires workload-specific procedures |
| Offsite backup | Site recovery | Requires separate network, credentials and restore planning |

### 12.2 Proxmox Backup Server

PBS should be evaluated as the primary Proxmox backup platform where appropriate.

The design must specify:

- PBS release and support status.
- Datastore location.
- Storage redundancy.
- Backup schedules.
- Retention policies.
- Verification schedules.
- Prune and garbage collection.
- Offsite synchronization.
- Encryption.
- Credential protection.
- Restore test frequency.
- Monitoring and alert ownership.

PBS 4.2.x is the current release family in this assessment, not an assertion that it is the only supported release. PBS 4.2.15 was released on 1 December 2026. Verify the current supported PBS release and compatibility before implementation.

Since PBS 4.2, S3-compatible object storage is an officially supported backend, subject to the limitations in §12.4.

PBS supports client-side encryption. Encryption is not enabled by default and requires deliberate key management.

### 12.3 Encryption and key recovery

PBS client-side encryption uses authenticated encryption (AES-256-GCM).

The encryption key must be protected independently of the Proxmox cluster.

For PVE storage encryption, the relevant key material is:

```text
/etc/pve/priv/storage/<STORAGE_ID>.enc
```

Key management facts:

- The PVE key file is root-only and replicated within the cluster, but is not protected against loss of the cluster. Removing the storage deletes the key file.
- The key fingerprint is recorded in backup/snapshot metadata.
- A paperkey can be generated with `proxmox-backup-client key paperkey <file> --output-format text`.
- Where a master key is used, it is stored as `/etc/pve/priv/storage/<STORAGE_ID>.master.pem`; the encrypted key is appended to each backup so it can be recovered from the backup itself.
- Different encryption keys prevent deduplication between backups.

The key must be copied to an independently protected recovery location.

The recovery design must include:

- Password manager or secure vault storage.
- Offline recovery copy.
- Restricted access.
- Documented key ownership.
- Periodic key recovery tests.
- A procedure for restoring backups when the original cluster is unavailable.
- A documented process for recovering PBS client-side encryption keys.
- Master key recovery where the project elects to configure one.

Losing the encryption key can make otherwise valid backups unusable.

A backup verification result does not prove that the project can decrypt and restore the backup without the original cluster.

### 12.4 Retention and immutability

Retention must be defined by business and recovery requirements.

A possible retention structure includes:

- Last backups.
- Daily backups.
- Weekly backups.
- Monthly backups.
- Yearly backups.

The exact retention periods remain UNKNOWN.

PBS is not automatically immutable or air-gapped.

The protected snapshot flag is not a security boundary. An account with Datastore.Modify privileges, or the group owner with Datastore.Backup, may be able to change protection state. Sync jobs do not necessarily preserve the protected flag.

PBS does not support S3 Object Lock or S3 versioning for datastores (Proxmox Bugzilla #6780). Do not enable S3 Object Lock or versioning on a bucket used by PBS; it is not supported and can interfere with PBS garbage collection.

The architecture must not describe PBS protected snapshots or S3-backed datastores as immutable backups.

Ransomware protection must instead be designed using independent controls, such as:

- Offline or air-gapped copies.
- Separate backup infrastructure.
- Separate credentials and identity boundaries.
- Restricted API tokens.
- Backup credentials without unnecessary delete or modification rights.
- Server-side prune and garbage-collection ownership.
- Independent offsite copies.
- Recovery testing.

The exact permission model must be validated against the installed PBS version.

### 12.5 Restore testing

A backup is not considered proven until a restore succeeds.

Restore tests must include:

- VM restore.
- Container restore where applicable.
- Application service validation.
- Database consistency checks.
- GitLab configuration and secret recovery.
- DNS and authentication dependencies.
- Encryption key recovery.
- Offsite recovery.
- Measured restore time.
- Recovery without access to the original Proxmox cluster.
- Validation of Proxmox VE 9.3 guest identity behavior when restoring backups created on 9.3+ nodes.

The restore test must use a clean target and must not overwrite production data.

### 12.6 Backup credentials and access control

Backup credentials must be separated from routine Proxmox administration.

The project must define:

- Which accounts can create backups.
- Which accounts can read backups.
- Which accounts can delete or prune backups.
- Which accounts can change datastore configuration.
- Which accounts can change retention.
- Which accounts can modify offsite synchronization.
- Which credentials are stored outside the production cluster.
- How credentials are recovered during a disaster.

A compromised production administrator account must not automatically provide unrestricted access to every backup copy.

---

## 13. Migration feasibility

### 13.1 Migration paths

The migration approach depends on the existing storage and hardware.

#### Path A: Existing Proxmox host with free disk bays

- Validate disk and controller compatibility.
- Create the ZFS pool on unused disks.
- Validate the pool.
- Move VM disks.
- Verify guest and application behavior.
- Retain the old storage until acceptance.

#### Path B: Existing Proxmox host without free disk bays

- Back up all guests.
- Verify backups.
- Reinstall or reconfigure the host as required.
- Create the ZFS pool.
- Restore guests.
- Validate workloads.

This path requires a planned outage.

#### Path C: Migration to new hardware

- Build the target infrastructure.
- Validate network, storage and cluster behavior.
- Restore or migrate representative workloads.
- Run UAT.
- Migrate production workloads only after approval.

### 13.2 Live migration

Proxmox supports online migration of QEMU VMs with local disks under supported conditions.

The relevant command is:

```bash
qm migrate <vmid> <target> --online --with-local-disks
```

The command and migration method must be selected for the exact storage and version combination.

Replication-assisted migration can reduce the amount of data copied during migration when a suitable replication target exists; the replication direction switches automatically.

A non-replicated local disk may require a full disk copy. Snapshot and device restrictions can affect the operation.

Live migration does not guarantee zero application interruption. Long-lived connections and application timeouts must be tested.

The design must also account for CPU compatibility. Same-vendor CPU migration is the supported baseline. Cross-vendor migration must not be assumed to work.

### 13.3 Container migration

LXC containers cannot be live-migrated.

Restart migration requires service interruption. Bind mounts and host-specific devices require additional planning.

```bash
pct migrate <ctid> <target> --restart --timeout 180
```

### 13.4 iSCSI expansion and migration

For shared iSCSI storage, LUN expansion is a multi-layer operation.

The migration plan must account for:

- Rescanning the iSCSI session on every relevant node (`iscsiadm -m session --rescan`).
- Updating the multipath map (`multipathd resize map <map-name>`).
- Updating the partition or physical volume where applicable (`pvresize`).
- Updating the filesystem or logical volume.
- Verifying the final capacity from every node.
- Confirming that no node retains a stale device size.

The procedure belongs in Document 3 and must be tested before production use.

### 13.5 Rollback requirements

Every migration step must have:

- A known source state.
- A verified backup.
- A rollback procedure.
- A clear decision point.
- A defined data-loss consequence.
- A tested recovery target.
- An owner authorized to approve rollback.

Do not reattach a stale disk copy after the source has continued receiving writes. That can discard data.

Rollback must restore a consistent and authoritative copy of the workload.

The migration plan must identify the point at which the source becomes read-only or is no longer authoritative. It must also define how writes are handled if rollback occurs after production traffic has moved.

---

## 14. Production hard requirements

Hard requirements are pass/fail gates. A design that fails a hard requirement cannot proceed to weighted scoring as a production candidate.

Targets in square brackets must be agreed before UAT.

### 14.1 Requirements for every architecture

| ID | Requirement | Acceptance evidence |
| --- | --- | --- |
| H1 | Supported hypervisor release | Exact supported package inventory |
| H2 | Supported disk access for ZFS | Controller and disk configuration evidence |
| H3 | Required disk failure tolerance | Disk failure and resilver test |
| H4 | Independent backups | Successful restore evidence |
| H5 | Workload downtime within limit | Measured downtime at or below [target] |
| H6 | Workload data loss within limit | Measured RPO at or below [target] |
| H7 | Performance within limit | p99 latency at or below [target], throughput at or above [target] |
| H8 | Sufficient capacity | Peak and failure-state capacity calculation |
| H9 | Rollback procedure | Rehearsed rollback evidence |
| H10 | Monitoring and alerting | Controlled fault generates an alert |
| H11 | Power-loss recovery | UPS and cold-start recovery test |
| H12 | Security controls | Access, firewall, credential and key review |

### 14.2 Additional requirements for HA

| ID | Requirement | Acceptance evidence |
| --- | --- | --- |
| HA1 | Valid quorum design | Node and QDevice failure tests |
| HA2 | Supported storage design | Shared storage or documented replication-backed HA design |
| HA3 | Surviving capacity | Peak failover capacity calculation |
| HA4 | Fencing | Controlled node failure and fencing test; watchdog device and module recorded |
| HA5 | Network reliability | Corosync latency, loss and partition tests; token + consensus verified below 45 seconds where HA is enabled |
| HA6 | Recovery behavior | Measured VM restart and application recovery |
| HA7 | Placement rules | Failure-state placement test |
| HA8 | Split-brain prevention | Recovery and rejoin test |

### 14.3 Recommended, non-blocking requirements

- ECC memory.
- SSDs with power-loss protection.
- Dedicated replication network.
- Redundant network paths.
- Independent BMC access.
- Proxmox Backup Server with offsite synchronization.
- Infrastructure automation.
- Central monitoring.
- Proxmox Datacenter Manager where multiple clusters justify it.
- Documented spare disk and controller inventory.
- Operational training.
- Independent backup credentials.
- Tested encryption-key recovery.
- Documented package and firmware maintenance policy.

A recommendation becomes a hard requirement if the workload or organizational policy depends on it.

---

## 15. UAT validation programme

UAT must use representative hardware, storage and workloads.

UAT evidence must include configuration, test procedure, expected result, actual result, logs, metrics, pass/fail outcome and reviewer.

UAT does not automatically authorize production migration.

The UAT identifiers from revision 0.3 are retained.

| ID | Test | Expected result |
| --- | --- | --- |
| UAT-01 | Baseline storage performance | Recorded latency, IOPS and throughput |
| UAT-02 | Single disk failure | Pool remains available within design tolerance |
| UAT-03 | Disk replacement and resilver | Successful replacement and verified pool health |
| UAT-04 | ZFS scrub under workload | No unexpected application impact beyond agreed limits |
| UAT-05 | Degraded pool under database workload | Measured latency and recovery behavior |
| UAT-06 | Snapshot and rollback | Consistent recovery to selected point |
| UAT-07 | ZFS replication | Measured completion time and actual RPO |
| UAT-08 | Replication interruption | Recovery and retry behavior understood |
| UAT-09 | HA node failure | Correct fencing and guest recovery |
| UAT-10 | QDevice loss | Expected quorum behavior |
| UAT-11 | QDevice loss plus node failure | No unsafe duplicate guest execution |
| UAT-12 | Corosync partition | Correct quorum and fencing behavior |
| UAT-13 | Corosync under backup and replication load | Latency remains within agreed limits |
| UAT-14 | Survivor node at peak load | Protected workloads fit within capacity |
| UAT-15 | HA affinity and anti-affinity | Placement succeeds in normal and failure states |
| UAT-16 | Live migration with local disks | Migration completes within agreed limits |
| UAT-17 | Replication-assisted migration | Migration and data consistency validated |
| UAT-18 | LXC restart migration | Interruption measured and accepted |
| UAT-19 | PBS restore | VM and application restore succeeds |
| UAT-20 | Offsite restore and key recovery | Backup can be decrypted and restored |
| UAT-21 | MongoDB failover | Election, write interruption and consistency validated |
| UAT-22 | MongoDB backup and restore | Database recovery passes application checks |
| UAT-23 | GitLab backup and restore | Repositories, database, secrets and configuration validated |
| UAT-24 | Monitoring fault injection | Alerts reach the intended operators |
| UAT-25 | UPS power-loss simulation | Controlled shutdown and safe restart |
| UAT-26 | Cold start after power interruption | Cluster and workloads recover correctly |
| UAT-27 | PVE guest identity restore behavior | Expected identity and restore protections confirmed |
| UAT-28 | Firewall validation | Existing policies work after migration |
| UAT-29 | Backup during maintenance and recovery | Backup integrity and operational impact validated |
| UAT-30 | Rollback rehearsal | Workload returns to the authoritative source state |

### 15.1 Additional test coverage within retained UAT IDs

The following test details expand the existing tests without introducing new UAT identifiers.

#### UAT-02 and UAT-03: Disk failure and replacement

- Verify pool availability during disk failure.
- Record checksum, read and write errors.
- Record resilver duration.
- Verify pool health after resilver.
- Confirm that monitoring detects the failed device.
- Confirm that replacement does not introduce an unintended pool topology change.

#### UAT-04 and UAT-05: Scrub and degraded performance

- Run representative database and application workloads.
- Record p99 latency, throughput and I/O wait.
- Compare normal and degraded pool behavior.
- Record scrub duration and error count.
- Verify alerting for checksum and device errors.

#### UAT-07 and UAT-08: Replication

- Record the configured schedule.
- Record actual job start and completion times.
- Interrupt replication networking.
- Verify error state and retry behavior.
- Measure the age of the last successful replica.
- Confirm that the resulting RPO is within the workload's agreed target.

#### UAT-09 through UAT-12: HA, QDevice and Corosync

- Record watchdog device and module (`/etc/default/pve-ha-manager`, `systemctl status watchdog-mux`, `lsmod`, `ha-manager status`) before and after each test.
- Verify self-fencing behavior.
- Verify the surviving node's quorum state.
- Verify that a failed node cannot run duplicate guests.
- Test the combined QDevice and node failure.
- Test Corosync partition and rejoin.
- Verify the QDevice host is independent of both cluster nodes.
- Record live Corosync values with `corosync-cmapctl | grep -Ew 'runtime.config.totem.token|runtime.config.totem.consensus'` and confirm token + consensus < 45 seconds with HA enabled.

#### UAT-13: Corosync under load

- Run backup and replication traffic.
- Run migration traffic where applicable.
- Measure Corosync latency and packet loss.
- Verify that cluster membership remains stable.
- Confirm that application latency remains within agreed limits.

#### UAT-14 and UAT-15: Capacity and placement

- Run peak representative workload on the surviving node.
- Include guest startup bursts.
- Include ARC and backup memory requirements.
- Verify strict and non-strict affinity behavior.
- Verify that every protected resource has a valid failure-state placement.

#### UAT-16 and UAT-17: Migration

- Test replicated and non-replicated local disks.
- Record migration duration and application interruption.
- Verify guest consistency.
- Verify CPU compatibility.
- Verify that the selected migration network is used.
- Confirm that migration does not destabilize Corosync.

#### UAT-19 and UAT-20: PBS restore

- Restore to a clean target.
- Restore without relying on the original Proxmox cluster.
- Recover encryption keys from the independent escrow location.
- Validate the restored VM and application.
- Record restore duration.
- Verify offsite copy recovery.
- Confirm that backup credentials cannot perform unauthorized deletion.

#### UAT-21 and UAT-22: MongoDB

- Measure election duration.
- Measure write interruption.
- Validate effective write concern and record `rs.status()` / `writeMajorityCount`.
- Verify data-bearing member recovery.
- Validate backup consistency.
- Confirm that VM rollback does not create an unsupported replica-set state.

#### UAT-23: GitLab

- Restore configuration and secret files.
- Restore repositories and database.
- Restore object storage where applicable.
- Verify authentication and integrations.
- Confirm that the restored GitLab version and edition are compatible.

#### UAT-27: PVE guest identity restore behavior

- Restore a backup over the same guest: succeeds and preserves identity.
- Restore a backup over a different guest without `allow-identity-mismatch`: refused with the documented message.
- Restore with `--allow-identity-mismatch 1`: succeeds; the target keeps its existing identity.
- Restore to a free VMID: adopts the backup's uid.
- Restore with `--unique 1`: assigns a new uid and new MAC addresses.
- Restore a backup created on a 9.3+ node on an older node (laboratory only): confirm the older node ignores the `meta` property and record this as unsupported cross-version behavior.
- Record the exact restore operation and resulting `meta` property (`qm config <vmid>` / `pct config <ctid>`).

#### UAT-28: Firewall

- Validate existing IPv4 and IPv6 rules.
- Check security-group references (including names over 18 characters) and rule syntax.
- Review firewall logs for rejected or skipped rules (`journalctl -u pve-firewall --since "1 hour ago"`).
- Confirm that required guest traffic works and prohibited traffic remains blocked.
- Test the selected firewall backend.

#### UAT-29: Backup during maintenance and recovery

- Run backups during representative storage and network activity.
- Measure impact on guest latency.
- Verify backup completion and integrity.
- Confirm that maintenance does not silently skip required backup jobs.

#### UAT-30: Rollback

- Rehearse the full rollback path.
- Verify the authoritative data source at each decision point.
- Measure downtime and data loss.
- Confirm that the source and target cannot both accept conflicting writes.
- Record owner approval at the rollback decision point.

### 15.2 Numeric acceptance targets

The following targets must be agreed before UAT.

| Metric | Target |
| --- | --- |
| VM disk read latency | UNKNOWN |
| VM disk write latency | UNKNOWN |
| p99 application latency | UNKNOWN |
| Required IOPS | UNKNOWN |
| Required throughput | UNKNOWN |
| Maximum planned maintenance downtime | UNKNOWN |
| Maximum unplanned downtime | UNKNOWN |
| Maximum data loss | UNKNOWN |
| Backup RPO | UNKNOWN |
| Restore RTO | UNKNOWN |
| HA recovery time | UNKNOWN |
| Replication completion time | UNKNOWN |
| Corosync latency | Required: below 5 ms (Proxmox requirement); final target requires approval |
| Maximum pool utilization policy | 75% warning / 80% review trigger / 85% critical, on post-ZFS usable capacity |

Do not replace these values with assumptions or generic vendor claims.

---

## 16. Monitoring and operational requirements

The selected architecture must provide monitoring for the following areas.

| Area | Required observations |
| --- | --- |
| Cluster quorum | `pvecm status`, Corosync link status and logs |
| HA | `ha-manager status`, CRM and LRM service state |
| Watchdog | `watchdog-mux` and watchdog health |
| Replication | `pvesr status`, job failures and last successful sync age |
| ZFS pool | `zpool status -x`, pool capacity and health |
| ZFS errors | Checksum, read and write errors |
| Scrubs | Schedule, duration and error count |
| ARC | ARC size, hit rate and memory pressure |
| Disks | SMART health, temperatures, reallocated sectors and command timeouts |
| PBS | Backup job state, verification, prune, GC and datastore capacity |
| Network | Latency, packet loss, link state and bond state |
| Power | UPS, battery, input power and shutdown events |
| Applications | Database health, GitLab health and application availability |
| Security | Package versions, advisory state and firewall logs |
| Certificates | Expiry, renewal and dependent-client status |

Example verification commands for Document 3:

```bash
pvecm status
corosync-cfgtool -s
corosync-cmapctl | grep -Ew 'runtime.config.totem.token|runtime.config.totem.consensus'
ha-manager status
systemctl status watchdog-mux pve-ha-crm pve-ha-lrm
pvesr status
pvesr list
zpool status -x
zpool list -o name,size,alloc,free,cap,health
zpool status -v
zarcsummary
zarcstat
cat /proc/spl/kstat/zfs/arcstats
pveversion -v
uname -r
zfs version
journalctl -u pve-firewall --since "1 hour ago"
```

The monitoring design should provide:

- Centralized metrics.
- Alert routing.
- Alert ownership.
- Escalation.
- Retention of operational evidence.
- Test alerts.
- Recovery procedures for monitoring outages.
- A process for monitoring alert delivery failures.

Prometheus and Grafana are possible monitoring components. Their inclusion is a design choice, not a mandatory product decision.

Proxmox notifications and matchers should be configured and tested for the relevant failure events.

### 16.1 Operational command ownership

Document 1 identifies the required monitoring observations. Document 3 must define:

- Exact commands and their supported versions.
- Collection frequency.
- Alert thresholds.
- Alert routing.
- Escalation.
- Evidence retention.
- Recovery actions.
- Maintenance and suppression rules.

A command being available does not establish that it is monitored or that an alert is actionable.

---

## 17. Operational and financial assessment

### 17.1 Cost categories

The comparison must include:

- Proxmox node hardware.
- Disks and storage controllers.
- RAM.
- Network adapters and switches.
- UPS and power.
- Spare hardware.
- PBS hardware and storage.
- Offsite backup storage.
- Support subscriptions.
- Monitoring infrastructure.
- Migration engineering.
- UAT and performance testing.
- Staff training.
- Ongoing administration.
- Hardware replacement and lifecycle costs.
- Security maintenance.
- Backup key management.
- Disaster recovery exercises.

### 17.2 Proxmox subscriptions

Proxmox VE is available under the AGPLv3 license. Subscription levels provide access to the Enterprise Repository and support services.

Features are not generally gated by subscription level.

Subscription cost must be calculated using the current official price list, physical CPU socket count and required support level.

The reviewed December 2026 price snapshot identifies the following annual net prices per occupied CPU socket for Proxmox VE:

| Subscription | Annual price per occupied CPU socket | Reviewed support notes |
| --- | ---: | --- |
| Community | €120 | Enterprise repository access; no ticket support; positioned by Proxmox for non-production use |
| Basic | €370 | 3 tickets/year; 1 business day response target |
| Standard | €550 | 10 tickets/year; 4-hour response target; 24/7 support by end of 2026 |
| Premium | €1,100 | Unlimited tickets; 2-hour response target; 24/7 support since 19 October 2026 |

These values are a dated planning reference, not a binding quotation. Confirm the current official price list and terms before financial approval.

For Proxmox Backup Server, the reviewed December 2026 price snapshot is:

| Subscription | Annual price per server |
| --- | ---: |
| Community | €560 |
| Basic | €1,120 |
| Standard | €2,240 |
| Premium | €4,480 |

Confirm the current PBS price list before procurement.

All nodes in a cluster must use the same subscription level, in accordance with Proxmox's subscription guidance.

The support response times and included services differ by subscription level. The project must record the exact support terms applicable on the purchase date. Do not treat response targets as guaranteed incident resolution times.

The subscription cost formula for a cluster is:

`Annual PVE subscription cost = occupied physical CPU sockets × selected annual price per socket`

Do not calculate a total until the number of occupied sockets and selected support level are confirmed.

### 17.3 Operational complexity

| Alternative | Relative complexity | Main operational burden |
| --- | --- | --- |
| A: Single-node ZFS | Low | Host and pool maintenance, backup and restore |
| B: Two-node plus QDevice | Medium | Quorum, QDevice, replication and HA |
| C: Three or more local ZFS nodes | Medium to high | Cluster, placement, replication and capacity |
| D: Shared SAN/NAS | Medium to high | Array, multipath, network and vendor support |
| E: Ceph | High | OSDs, monitors, recovery, network and capacity |
| F: Multiple clusters | High | Separate operations, monitoring and recovery |

### 17.4 Operational ownership

The project must identify owners for:

- Proxmox platform administration.
- ZFS pool and disk maintenance.
- Cluster and Corosync administration.
- QDevice service.
- HA and watchdog configuration.
- Network and switch configuration.
- PBS administration.
- Backup and restore operations.
- Encryption key custody.
- Application recovery.
- Security patching.
- Firmware maintenance.
- Incident escalation.

A design must not be approved if the required operational responsibilities have no assigned owner.

---

## 18. Risk assessment

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Incorrect disk controller mode | Pool corruption or data loss | Validate direct disk access and controller mode |
| Disk failure during resilver | Data loss risk | Appropriate redundancy, spares and tested replacement |
| Pool capacity exhaustion | Service degradation or failure | Capacity alerts and growth planning |
| ARC memory pressure | Guest performance degradation | Measure and configure memory limits |
| SLOG device failure | Potential loss of acknowledged synchronous writes if not protected correctly | Appropriate device selection, redundancy and power-loss protection; OpenZFS 2.4.5+ |
| QDevice combined failure | Loss of quorum | Independent placement and combined failure testing |
| Replication lag | Data loss on failover | Monitor last successful sync and define RPO |
| HA restart delay | Application outage | Measure recovery and retain application redundancy |
| Watchdog misconfiguration | Failure to fence a node safely | Verify watchdog behavior before enabling HA resources |
| Corosync timing or network instability | Cluster instability | Dedicated reliable network, timing review and monitoring |
| Anti-affinity conflict | Failed placement | Validate failure-state placement |
| Backup key loss | Unrecoverable encrypted backups | Independent key escrow and recovery tests |
| Backup deletion or compromise | Loss of recovery capability | Separate credentials and offline/offsite copies |
| PBS protection misunderstood as immutability | Backup deletion or modification | Use independent security controls and test permissions |
| PBS S3 Object Lock assumed | Backup protection not actually provided; GC conflict | Do not enable Object Lock/versioning on PBS buckets; use offline/offsite copies |
| Backup failure | Data loss | Restore testing and offsite copies |
| Application-inconsistent snapshots | Database or application corruption | Application-aware backup procedures |
| Guest identity conflict on restore | Refused restore or wrong guest overwritten | Validate identity behavior; use `allow-identity-mismatch` only deliberately |
| Migration rollback failure | Extended outage or data loss | Rehearsed rollback and authoritative source tracking |
| Unsupported hardware or drivers | Operational instability | Validate exact PVE release and hardware |
| Security advisory not applied | Exposure to known vulnerabilities | Patch register and running-kernel verification |
| Firewall rule behavior changes | Service outage or exposure | Validate firewall configuration before and after migration |
| Insufficient support capability | Extended incident recovery | Training and support plan |
| Certificate expiry or CA rotation failure | API and service connectivity failure | Certificate inventory and rotation tests |
| Insufficient operational ownership | Delayed incident response | Assign named service and platform owners |

---

## 19. Architecture evaluation and scoring

### 19.1 Decision method

Architecture selection uses two stages.

#### Stage 1: Hard requirements

Every candidate must pass the applicable hard requirements.

A candidate that fails a hard requirement is rejected or returned for redesign. It must not receive a compensating weighted score.

#### Stage 2: Weighted scoring

Only candidates that pass the hard-requirement gate are scored.

Each criterion receives a score from 1 to 5:

| Score | Meaning |
| --- | --- |
| 1 | Poor |
| 2 | Below requirements |
| 3 | Acceptable with known limitations |
| 4 | Good |
| 5 | Very good |

Each score must include supporting evidence and a confidence level. Confidence should be recorded as High, Medium or Low. An untested assumption must not receive High confidence.

### 19.2 Scoring weights

The revision 0.2 weighting model is retained.

| Criterion | Weight |
| --- | ---: |
| IOPS and latency | 20% |
| Downtime and live migration | 15% |
| Availability and fault tolerance | 15% |
| Data integrity and durability | 15% |
| Backup and disaster recovery | 10% |
| Operational complexity | 10% |
| Security | 5% |
| Cost | 5% |
| Migration effort and automation | 5% |
| **Total** | **100%** |

The weighted score is calculated as:

`Weighted score = sum((criterion score / 5) × criterion weight)`

For calculation, percentage weights must be represented as fractions. For example, 20% is entered as 0.20.

The result is a percentage. With all criteria scored from 1 to 5 and weights totaling 1.00, the possible range is 20% to 100%.

The score must not conceal a failed hard requirement or a low-confidence assumption.

### 19.3 Candidate comparison

| Alternative | Main benefit | Main limitation | Current status |
| --- | --- | --- | --- |
| A: Single-node ZFS | Simplicity and local storage integrity | No host HA | Requires workload RTO validation |
| B: Two-node ZFS + QDevice | Lower node count with quorum and replication | Combined failure risk and asynchronous replication | Requires detailed failure testing |
| C: Three or more local ZFS nodes | More placement and recovery options | Higher cost and replication complexity | Requires capacity and workload validation |
| D: Shared SAN/NAS | Shared storage and conventional HA | Shared storage dependency and cost | Requires array and network assessment |
| E: Ceph | Distributed storage | High operational complexity | Requires separate technical and cost assessment |
| F: Multiple clusters | Failure and operational isolation | More administration and no cross-cluster HA | Requires site and workload justification |

No final numeric architecture scores are assigned in revision 0.5. The current infrastructure inventory, workload requirements and UAT results are insufficient to support defensible scores.

---

## 20. Open questions and required decisions

The following questions must be answered before architecture approval.

### Current environment

1. What hypervisor and storage backend currently run production?
2. How many physical nodes and clusters exist?
3. What CPU, RAM, disk and network hardware is available?
4. Which controllers expose disks directly?
5. What are the current storage capacity and utilization figures?
6. What firmware versions are installed on the relevant controllers, NICs and disks?
7. What Proxmox package and kernel versions are installed?
8. What security advisories remain outstanding?

### Workloads

9. Is MongoDB standalone, a replica set or sharded?
10. How many MongoDB data-bearing members exist?
11. What GitLab edition and topology are deployed?
12. Are GitLab repositories stored locally or in Gitaly Cluster?
13. Which applications are stateful?
14. Which workloads require planned live migration?
15. Which workloads have strict placement or licensing requirements?

### Availability

16. What downtime is acceptable for each critical workload?
17. What data loss is acceptable for each workload?
18. Which workloads require automatic failover?
19. Is a two-node architecture acceptable?
20. Is a third independent Proxmox node available?
21. Is shared storage already available?
22. What watchdog hardware is available?
23. What Corosync network paths are available?
24. Can QDevice run on independent infrastructure?

### Backup and recovery

25. What backup platform is currently used?
26. Where are backups stored?
27. What are the retention requirements?
28. Are offsite or offline copies required?
29. When was the last successful full restore?
30. Are encryption keys independently recoverable?
31. Are backup credentials separated from production administration?
32. Can the organization recover without access to the original cluster?

### Cost and operations

33. What is the available hardware budget?
34. How many occupied CPU sockets require subscriptions?
35. What support level is required?
36. Who will operate and maintain the platform?
37. What monitoring and alerting infrastructure is available?
38. What is the expected hardware lifecycle?
39. Who owns backup key custody and disaster recovery?
40. Who approves production migration and rollback?

---

## 21. Decision criteria

### 21.1 Assessment status

The assessment status and production migration decision are separate.

| Status | Meaning |
| --- | --- |
| GO WITH CHANGES | Continue assessment subject to the specified technical corrections, discovery and validation work |
| HOLD | Assessment cannot progress until a named dependency or decision is resolved |

Revision 0.6 is **GO WITH CHANGES** for continued assessment.

### 21.2 Production decision

| Outcome | Meaning |
| --- | --- |
| GO | All hard requirements pass and evidence supports the selected architecture |
| CONDITIONAL GO | Only explicitly named, fundable and time-bounded gaps remain, with approved mitigations |
| NO-GO | A hard requirement cannot be met or the benefits do not justify the cost and complexity |
| NOT ENOUGH EVIDENCE | Required discovery, testing or validation remains incomplete |

A conditional decision must identify the remaining gaps, owners, due dates and restrictions.

A production migration decision requires:

1. Confirmed current-state inventory.
2. Approved workload RPO and RTO.
3. Approved target architecture.
4. Completed hardware and network validation.
5. Completed UAT with retained evidence.
6. Verified backup and restore.
7. Tested encryption-key recovery.
8. Tested rollback.
9. Operational monitoring and ownership.
10. Financial approval.
11. Security and support baseline approval.
12. Separate production migration authorization.

### 21.3 Current production decision

#### NOT ENOUGH EVIDENCE

The following inputs remain unknown or incomplete:

- Current production inventory.
- Workload criticality and dependencies.
- Workload-specific RPO and RTO.
- Performance requirements.
- Target hardware and network capacity.
- Backup and restore evidence.
- Operational ownership.
- Financial baseline.
- UAT results.

No architecture alternative can receive a defensible final score until the required evidence is available.

This decision is not a rejection of Proxmox VE, ZFS or any specific architecture alternative. It means the production decision cannot yet be supported by evidence.

---

## 22. References and source register

The following official documentation should be used as the primary source for implementation decisions. Version-specific behavior must be checked against the exact installed release.

The access date for every source in this revision is **23 December 2026**. Moving documentation pages must be rechecked at the time of implementation and approval.

### Proxmox

- [Proxmox VE Administration Guide](https://pve.proxmox.com/pve-docs/)
- [Proxmox VE 9.3 release information](https://www.proxmox.com/en/about/company-details/press-releases/proxmox-virtual-environment-9-3)
- [Proxmox VE FAQ and support lifecycle](https://pve.proxmox.com/pve-docs/chapter-pve-faq.html#faq-support-table)
- [Proxmox Cluster Manager](https://pve.proxmox.com/pve-docs/chapter-pvecm.html)
- [Proxmox High Availability](https://pve.proxmox.com/pve-docs/chapter-ha-manager.html)
- [Proxmox Storage Replication](https://pve.proxmox.com/pve-docs/chapter-pvesr.html)
- [Proxmox Storage](https://pve.proxmox.com/pve-docs/chapter-pvesm.html)
- [Proxmox VE security advisories (forum)](https://forum.proxmox.com/forums/security-advisories.26/)
- [Proxmox Security Reporting](https://pve.proxmox.com/wiki/Security_Reporting)
- [Proxmox VE subscription information](https://www.proxmox.com/en/products/proxmox-virtual-environment/pricing)
- [Proxmox Backup Server documentation](https://pbs.proxmox.com/docs/)
- [Proxmox Backup Server subscription information](https://www.proxmox.com/en/products/proxmox-backup-server/pricing)
- [Proxmox VE ZFS on Linux](https://pve.proxmox.com/wiki/ZFS_on_Linux)
- [Proxmox VE Backup and Restore](https://pve.proxmox.com/wiki/Backup_and_Restore)
- [Proxmox VE Linux Container](https://pve.proxmox.com/wiki/Linux_Container)
- [Proxmox VE High Availability wiki](https://pve.proxmox.com/wiki/High_Availability)

### OpenZFS

- [OpenZFS documentation](https://openzfs.github.io/openzfs-docs/)
- [OpenZFS releases](https://github.com/openzfs/zfs/releases)
- [OpenZFS 2.4.5 release](https://github.com/openzfs/zfs/releases/tag/zfs-2.4.5)
- [OpenZFS zpool attach](https://openzfs.github.io/openzfs-docs/man/master/8/zpool-attach.8.html)
- [OpenZFS feature flags](https://openzfs.github.io/openzfs-docs/man/master/7/zpool-features.7.html)
- [OpenZFS pool concepts](https://openzfs.github.io/openzfs-docs/Basic%20Concepts/)

For version-dependent ZFS behavior, use the documentation corresponding to the installed OpenZFS release. Do not treat the moving `master` man pages as proof of behavior in an older installed version.

### Ceph

- [Ceph release schedule](https://ceph.io/en/users/releases/)
- [Ceph Tentacle release information](https://ceph.io/en/news/blog/)
- [Ceph documentation](https://docs.ceph.com/)

### MongoDB

- [MongoDB replication](https://www.mongodb.com/docs/manual/replication/)
- [MongoDB replica set architecture](https://www.mongodb.com/docs/manual/core/replica-set-architecture-three-members/)
- [MongoDB filesystem snapshot backups](https://www.mongodb.com/docs/manual/tutorial/backup-with-filesystem-snapshots/)
- [MongoDB backup and restore](https://www.mongodb.com/docs/manual/core/backups/)
- [MongoDB write concern](https://www.mongodb.com/docs/manual/reference/write-concern/)

### GitLab

- [GitLab backup and restore](https://docs.gitlab.com/administration/backup_restore/backup_gitlab/)
- [GitLab Gitaly Cluster](https://docs.gitlab.com/administration/gitaly/)
- [GitLab Praefect](https://docs.gitlab.com/administration/gitaly/praefect/)

### Reference management

For the final approved document:

- Record the access date for each source (all sources in this revision were accessed on 23 December 2026).
- Prefer official vendor documentation.
- Remove third-party mirrors where an official source exists.
- Record exact release versions for version-dependent claims.
- Recheck support lifecycle and subscription information before approval.
- Retain relevant security advisory identifiers.
- Pin release-specific documentation where possible.
- Do not use moving documentation as the sole evidence for a version-specific operational claim.
- Use canonical vendor URLs and verify links before approval.

---

## 23. Final status

Revision 0.5 incorporated the fact-check review of revision 0.4 while retaining the architecture alternatives and weighted scoring criteria from revision 0.2 and the hard requirements and UAT identifiers from revision 0.3.

The revision:

- Corrects the Corosync latency statement to the Proxmox requirement (< 5 ms) and adds the token/consensus formulas, the 45-second HA timing guideline, the 125 ms / 650 ms token coefficient behavior and active verification commands.
- Adds concrete watchdog enablement, verification and self-fencing behavior, including `softdog` default, `WATCHDOG_MODULE` in `/etc/default/pve-ha-manager`, and the 15-minute idle behavior.
- Expands the security and patch baseline with CVE-2026-99362 details, fixed kernel versions, exposure scope, subsequent Proxmox advisories, OpenZFS 2.4.5's scrub requirement, Ceph 20.2.6's RGW advisory and Tentacle lifecycle, and PBS 4.2.x current point releases.
- Adds Proxmox VE 9.3 unique guest identity restore behavior, firewall validation specifics, iSCSI rescan commands and API token policy details.
- Makes the PBS S3 Object Lock statement definitive, adds PBS key management details, and corrects the subscription wording to mandatory cluster-wide consistency with complete PVE and PBS tier data.
- Adds HA rule defaults, CRS rebalancing, HA maintenance mode and negative node affinity details.
- Corrects the LXC migration wording and commands.
- Updates reference URLs and applies a per-source access-date policy.

The document continues to separate:

- Architecture requirements.
- Vendor-documented behavior.
- Project decisions.
- Operational procedures.
- UAT evidence.

Detailed commands and execution procedures remain assigned to Document 3. UAT evidence remains assigned to Document 2.

**Assessment status:** GO WITH CHANGES for continued assessment.

**Production migration decision:** NOT ENOUGH EVIDENCE.

No production architecture is approved by this document. The next decision depends on completing current-state discovery, agreeing workload-specific targets, validating the security and support baseline, and collecting UAT evidence.

Production migration requires separate authorization after the architecture, operational, financial and recovery requirements have been accepted.
