# Proxmox VE and ZFS Migration Plan and UAT Programme

**Document ID:** INFRA-MIG-PVE-ZFS-001  
**Document title:** Proxmox VE and ZFS Migration Plan and UAT Programme  
**Revision:** 0.6  
**Status:** Draft for technical review  
**Classification:** Internal  
**Related document:** INFRA-ARCH-PVE-ZFS-001, Architecture Feasibility Assessment, Revision 0.6  
**Companion document:** INFRA-OPS-PVE-ZFS-001, Operational Runbooks, to be produced separately  
**Assessment baseline:** Proxmox VE 9.3.x, OpenZFS 2.4.x and Proxmox Backup Server 4.2.x, subject to final compatibility verification  
**Production migration authorization:** NOT AUTHORIZED

---

## Revision history

| Revision | Date | Changes |
| --- | --- | --- |
| 0.5 | 23 Dec 2026 | Migration plan and UAT programme as assessed by INFRA-REV-PVE-ZFS-001. |
| 0.6 | 30 Dec 2026 | P1 fixes from INFRA-REV-PVE-ZFS-001: concrete Phase 2 pool/property settings, ARC min/max verification and swap-on-ZFS policy (§8.2, GAP-02/GAP-03); 75%/80%/85% capacity thresholds (§8.4, §15.5, INC-06); ZFS-root boot chain in §12.2, §13.4 and §19 items 15–17 (GAP-01); ZED and scrub cadence (§16); UAT-47 to UAT-55 added without renumbering (GAP-06). |

---

## Executive summary

This document defines the proposed migration programme from the existing Proxmox VE environment to a target architecture using Proxmox VE and ZFS.

It translates the architecture findings and outstanding decisions in Document 1 into a controlled sequence of discovery, preparation, testing, migration, validation and handover activities.

The migration programme separates two distinct workstreams:

1. **Guest storage migration:** Move VM and container storage from the existing storage backend to ZFS.
2. **Proxmox host migration:** Where selected and approved, rebuild Proxmox hosts with ZFS-root and return them to the cluster.

These workstreams have different failure modes and rollback requirements. They must not be treated as a single operation.

The programme starts with evidence collection and recovery validation. It then uses a representative pilot before any broader migration. Cluster changes and host rebuilds require additional quorum, workload-placement and recovery checks.

The programme does not assume that the current environment has shared storage, a particular number of nodes, spare boot devices, or a specific HA configuration. Those facts must be established during discovery.

Successful UAT execution is necessary but does not authorize production migration. Production execution requires a separate approval based on the architecture decision, completed evidence, accepted risks and an approved change plan.

## 1. Purpose

The purpose of this document is to define how a potential migration to Proxmox VE with ZFS will be evaluated and, if approved, carried out.

It provides:

- A controlled migration sequence.
- A discovery and inventory programme.
- Backup and recovery prerequisites.
- Storage preparation and guest migration stages.
- A separate host rebuild strategy for ZFS-root.
- Cluster removal and rejoin controls.
- A UAT programme with measurable evidence.
- Rollback requirements and decision points.
- Production execution gates.
- Requirements for operational runbooks and handover.

This document is a migration plan, not an authorization to change production infrastructure.

## 2. Scope and boundaries

### 2.1 In scope

The migration assessment covers:

- Existing Proxmox VE hosts, versions, hardware and firmware.
- Current storage backends, disk layouts and controller configuration.
- VM and container storage inventory.
- ZFS pool design and capacity planning.
- VM disk migration from existing storage to ZFS.
- Container migration and associated downtime.
- VM snapshots, auxiliary volumes and device dependencies.
- Proxmox Backup Server integration and recovery.
- Cluster quorum, Corosync, QDevice and HA dependencies.
- ZFS replication and its actual recovery point.
- Network, firewall and migration traffic.
- MongoDB, GitLab, frontend and backend workload validation.
- Optional Proxmox host rebuild using ZFS-root.
- Monitoring, alerting and operational handover.
- Rollback and recovery rehearsal.

### 2.2 Out of scope

The following activities are not authorized or specified as executable procedures by this document:

- Production migration execution.
- Production cluster reconfiguration.
- Destructive host reinstallations.
- Production ZFS pool creation or destruction.
- Production disk replacement or repartitioning.
- Changes to production HA, Corosync or QDevice configuration.
- Changes to application architecture.
- Application upgrades unrelated to migration compatibility.
- Final procurement or subscription approval.
- Detailed command-by-command execution procedures.

Exact commands, configuration changes and recovery procedures belong in Document 3, the Operational Runbooks.

### 2.3 Assumptions requiring validation

The following are planning assumptions, not confirmed environment facts:

- The existing Proxmox environment can remain operational during discovery and UAT.
- A representative test environment or approved maintenance window can be made available.
- Existing workloads can be inventoried before migration.
- A backup destination independent of the affected host and storage pool can be identified.
- The target storage layout can be tested using representative hardware.
- Production workloads will not be migrated until all required gates are satisfied.

Any assumption found to be false must be recorded as a planning constraint or risk.

## 3. Relationship with Document 1

Document 1, INFRA-ARCH-PVE-ZFS-001 Rev 0.6, remains the architecture authority for this assessment.

Document 2 consumes its findings and decisions. It does not replace its architecture alternatives, weighted evaluation, technical baseline or open questions.

The following items must be resolved through Document 1 or an approved architecture decision before the corresponding migration activity:

| Architecture decision | Migration dependency |
|---|---|
| Selected target architecture | Determines the migration path |
| Existing versus ZFS-root host installation | Determines whether host rebuild is required |
| ZFS pool topology | Determines disk preparation and capacity |
| Local ZFS versus shared storage | Determines placement and migration constraints |
| HA and quorum design | Determines safe cluster maintenance |
| QDevice requirement | Determines node removal and quorum sequence |
| Replication policy | Determines recovery point and migration dependencies |
| PBS design | Determines backup and recovery readiness |
| Network design | Determines migration and replication capacity |
| Workload placement | Determines migration order and failure-state capacity |

No migration phase may resolve an architecture question by making an undocumented operational assumption.

## 4. Migration principles

The migration programme follows these principles:

1. Preserve the existing environment until the target is proven.
2. Validate backups through actual restore tests.
3. Separate guest storage migration from host operating-system migration.
4. Use representative workloads during UAT.
5. Migrate one pilot workload before defining migration waves.
6. Measure application-visible interruption, not only hypervisor task duration.
7. Do not equate replication frequency with guaranteed RPO.
8. Do not assume that snapshots are independent backups.
9. Do not assume that a two-node cluster has sufficient failure capacity merely because it has a QDevice.
10. Do not use emergency quorum overrides as a routine maintenance procedure.
11. Do not remove a cluster node until its workloads, replication jobs and dependencies have been addressed.
12. Keep the source authoritative until the target has passed acceptance.
13. Define rollback ownership and the authoritative data source before each cutover.
14. Preserve logs, configuration snapshots, measurements and approval records.
15. Do not proceed through a failed gate without an approved exception.

## 5. Migration strategy

### 5.1 Strategy overview

The migration is divided into the following phases.

| Phase | Activity | Exit condition |
|---|---|---|
| 0 | Discovery and baseline | Inventory and dependencies reviewed |
| 1 | Backup and recovery readiness | Restore capability demonstrated |
| 2 | Target storage preparation | ZFS design and pool readiness accepted |
| 3 | Pilot guest migration | Pilot passes application and infrastructure tests |
| 4 | Migration waves | Each wave passes its acceptance criteria |
| 5 | Replication and availability validation | Recovery behavior and actual RPO accepted |
| 6 | ZFS-root host rebuild assessment | Rebuild path and rollback strategy approved |
| 7 | Controlled host rebuild and cluster rejoin | Rebuilt node passes infrastructure acceptance |
| 8 | Final performance and operational acceptance | Service owners and infrastructure owners accept results |
| 9 | Handover and closure | Documentation, monitoring and ownership transferred |

Phases 6 and 7 are conditional. They are required only if the approved target architecture includes ZFS-root.

The programme may complete guest storage migration without rebuilding the Proxmox host operating system.

### 5.2 Migration order

The preferred sequence is:

1. Complete discovery.
2. Validate backup and restore.
3. Prepare the target ZFS storage.
4. Run infrastructure UAT.
5. Migrate a representative pilot VM.
6. Validate application behavior and rollback.
7. Approve migration waves.
8. Migrate remaining workloads.
9. Validate replication and HA where applicable.
10. Rebuild hosts only if the architecture decision requires it.
11. Complete operational acceptance.

The actual order may change if Document 1 identifies dependencies that require a different sequence.

## 6. Phase 0: Discovery and baseline

### 6.1 Objective

Establish the current environment as an evidence-backed baseline.

No migration design should depend on assumptions about storage, network topology, host dependencies or workload behavior.

### 6.2 Proxmox inventory

Collect the following for every host:

- Hostname, management address and cluster membership.
- Proxmox VE version and installed package versions.
- Kernel version and boot configuration.
- CPU model, flags and microcode.
- Physical memory and NUMA layout.
- Disk devices, models, firmware and health.
- Storage controllers and operating modes.
- Network interfaces, bridges, bonds and VLANs.
- Corosync interfaces and link configuration.
- BMC and out-of-band management availability.
- PCI and USB passthrough devices.
- Local configuration and custom services.
- Repository and subscription configuration.
- Firmware and maintenance baseline.

### 6.3 Storage inventory

For every storage backend, record:

- Storage identifier and type.
- Physical devices and controllers.
- Filesystem or pool layout.
- Capacity, allocation and free space.
- Current utilization and growth.
- Snapshot and clone usage.
- Storage performance under representative load.
- Backup and replication dependencies.
- Storage availability to each cluster node.
- Any device or filesystem mounted outside Proxmox storage configuration.

### 6.4 VM and container inventory

The inventory must include more than primary VM disks.

For each VM, record:

- VMID and name.
- Current node and desired destination.
- Guest operating system.
- CPU type and memory allocation.
- All primary and secondary disks.
- Disk format, size, allocation and storage location.
- Snapshot inventory and snapshot-chain dependencies.
- EFI disk (`efidisk0`).
- TPM state volume (`tpmstate0`).
- Cloud-init volumes and configuration.
- ISO and recovery media references.
- VM state volumes, if used.
- PCI and USB passthrough.
- Host-dependent devices and configuration.
- Network interfaces, bridges, VLANs and firewall settings.
- HA configuration and affinity constraints.
- Replication jobs and targets.
- Backup jobs and retention.
- Application dependencies and service owner.
- Maintenance window and downtime tolerance.
- Recovery priority and business impact.

For containers, record:

- CTID and name.
- Root filesystem storage and volume.
- Additional mount points.
- Bind mounts and host paths.
- Privileged or unprivileged mode.
- Device dependencies.
- Network configuration.
- Backup and replication dependencies.
- Application-specific shutdown and startup requirements.

### 6.5 Application dependency inventory

The assessment must cover at least:

**MongoDB**

- Replica-set topology.
- Data-bearing members and arbiters.
- Effective write concern.
- Data and journal storage.
- Backup consistency method.
- Election and write interruption tolerance.
- Application connection and retry behavior.

**GitLab**

- GitLab version and edition.
- Repository and Gitaly configuration.
- Database and Redis dependencies.
- Configuration and secrets.
- Object storage dependencies.
- Backup and restore procedure.
- Authentication and external integrations.

**Frontend and backend applications**

- VM and container placement.
- Database and cache dependencies.
- Persistent data locations.
- Network and firewall dependencies.
- Service startup order.
- Health checks and application acceptance tests.

### 6.6 Baseline measurements

Record the current environment before changing it.

Required measurements include:

- Disk read and write latency.
- IOPS and throughput.
- p95 and p99 application latency where available.
- CPU and memory utilization.
- Memory pressure and swap activity.
- Storage utilization and growth.
- Backup duration and throughput.
- Restore duration.
- Replication duration and last successful synchronization age.
- Corosync latency and packet loss.
- Application-visible service interruption during planned maintenance.

Measurements must include workload, collection interval, test duration and source.

### 6.7 Phase 0 exit criteria

Phase 0 is complete when:

- Every host has an inventory record.
- Every VM and container has a storage and dependency record.
- Auxiliary volumes and passthrough dependencies are identified.
- Current backup and replication configuration is documented.
- Baseline performance measurements are available.
- Unknowns and risks have named owners.
- The migration candidate list has been reviewed by service owners.

## 7. Phase 1: Backup and recovery readiness

### 7.1 Objective

Prove that workloads can be recovered independently of the storage or host being migrated.

A successful backup job is not sufficient evidence of recoverability.

### 7.2 PBS and backup requirements

Before migration:

- Confirm PBS version and compatibility.
- Confirm datastore capacity and retention.
- Confirm backup schedules and coverage.
- Confirm backup verification jobs.
- Confirm encryption configuration.
- Confirm independent encryption-key escrow.
- Confirm independent backup credentials.
- Confirm offsite or offline protection where required.
- Confirm that backup deletion permissions are restricted.
- Confirm that the backup destination does not depend on the host being rebuilt.

The recovery process must not depend on the original Proxmox node remaining available.

### 7.3 Restore testing

Perform restore tests for representative workloads.

A restore test must include:

1. Restore to a clean target.
2. Verify guest boot and device configuration.
3. Verify network connectivity.
4. Verify application startup.
5. Verify application data.
6. Verify credentials and secrets.
7. Measure restore duration.
8. Record errors and manual intervention.
9. Confirm the restored workload can be operated independently of the original host.

For encrypted backups, recover the key from the independent escrow location rather than relying on a key available only on the source environment.

### 7.4 Application recovery

MongoDB and GitLab require application-level validation after restore.

A VM booting successfully does not prove that the database or application is consistent.

For MongoDB, validate replica-set state, write concern and application-level data integrity.

For GitLab, validate repositories, database, configuration, secrets, object storage where applicable, authentication and integrations.

### 7.5 Phase 1 exit criteria

- Required backup coverage is confirmed.
- Representative backup verification succeeds.
- Representative restore tests succeed.
- Encryption-key recovery is proven.
- Application owners validate restored workloads.
- Restore durations are recorded.
- Backup and restore evidence is approved.

A failure in this phase blocks migration.

## 8. Phase 2: ZFS storage preparation

### 8.1 Objective

Prepare and validate the selected ZFS storage design before moving production workloads.

### 8.2 Storage design

The final design must follow the approved architecture decision in Document 1.

Validate:

- Disk count and topology.
- Mirror or RAIDZ selection.
- Controller and HBA configuration.
- Direct disk access and device identification.
- Disk endurance and power-loss protection.
- Pool capacity and expected growth.
- ZFS record size and workload characteristics.
- Compression policy.
- SLOG requirements, if any.
- Special vdev requirements, if any.
- ARC memory requirements.
- Scrub and resilver behavior.
- Monitoring and alerting.
- Pool feature compatibility.
- Backup and replication network capacity.

Do not introduce deduplication, special vdevs or SLOG devices without a workload-specific justification and a tested design.

Concrete pool and property settings to validate and record (not universal values; each must be confirmed against the actual devices and workload):

- `ashift=12` for 4K-sector devices, after confirming physical sector size; `ashift` is set at pool creation and cannot be changed afterwards.
- Create pools only from stable `/dev/disk/by-id/...` identifiers, never `/dev/sdX` names.
- Preview every pool creation with `zpool create -n` and record the preview before creating the pool.
- `volblocksize` (default 8 KiB) is creation-only for zvols and must be chosen per workload before guest disks are created; `recordsize` applies to datasets, not zvols.
- `sparse` (ZFS thin provisioning) as the `zfspool` storage option, with the over-provisioning risk explicitly accepted and monitored against the §8.4 thresholds; `mountpoint` default `/<pool>` unless deliberately changed.
- Property baseline candidates: `compression=lz4`, `atime=off` where application requirements allow, `dedup=off`, `sync=standard` unless a workload-specific justification is approved.
- A special vdev cannot be removed once added, and losing it loses the pool; SLOG, L2ARC and special vdevs require the justification above.
- If a test/UAT Proxmox host is itself a VM (nested), do not use virtio disks for it; use IDE or SCSI (virtio SCSI controller is acceptable).

Acceptance: record `zpool get ashift,health,autotrim,autoexpand` (and the full feature list) and `zfs get compression,recordsize,volblocksize,sync` for every pool and dataset before guest migration.

ARC and swap policy (Phase 2 design, verified again in Phase 6 for ZFS-root hosts):

- Record `zfs_arc_max` and `zfs_arc_min` per host. `zfs_arc_min` defaults to 1/32 of RAM (2 GiB on a 64 GB host); if `zfs_arc_max <= zfs_arc_min`, the max is silently ignored, so lower `zfs_arc_min` first when a cap at or below the default minimum is intended. On ZFS-root hosts run `update-initramfs -u -k all` after changing ARC settings and reboot; record the effective `/sys/module/zfs/parameters/zfs_arc_max` and `zfs_arc_min` values after reboot.
- Decide the swap policy explicitly: prefer a swap partition on a physical disk over `rpool/swap` (swap on a zvol can block the server or generate high I/O load, notably during backups to external storage). If zvol swap is retained, record the risk, set `vm.swappiness=10` (persisted in `/etc/sysctl.d/99-swappiness.conf`), and pass the backup-during-swap test (UAT-51).

### 8.3 Pool creation and validation

The operational runbook must define the exact device identification, pool creation and verification procedure.

Before guest migration, validate:

- Pool health.
- Device identity.
- Expected redundancy.
- Available capacity.
- Storage identifier and node visibility.
- Snapshot and clone behavior.
- VM disk provisioning.
- Scrub operation.
- Device failure and replacement behavior in UAT.
- Monitoring and alert delivery.

The production pool must not be created until the relevant change is approved.

### 8.4 Capacity planning

Capacity must account for:

- Current allocated VM disk sizes.
- Actual used data.
- Expected growth.
- Snapshot retention.
- Replication copies.
- Backup staging or restore requirements.
- Resilver and maintenance headroom.
- ZFS metadata and operational overhead.

Pool capacity thresholds are **75% warning, 80% capacity-review trigger and 85% critical**, applied to post-ZFS usable capacity after overhead and snapshot/replication growth — not to raw reported capacity. They are planning policies, not universal technical limits, and must be approved for the selected workload and topology. A storage that runs full returns I/O errors to every guest using it.

### 8.5 Phase 2 exit criteria

- Target storage design is approved.
- Hardware and controller configuration is verified.
- Capacity calculations are reviewed.
- Pool behavior passes relevant UAT.
- Monitoring is operational.
- Storage is ready for pilot use.

## 9. Phase 3: Pilot guest migration

### 9.1 Objective

Validate the complete migration process with a representative, low-risk workload.

The pilot must exercise the same migration mechanism, network path, target storage and validation process intended for production waves.

### 9.2 Pilot selection

Select a workload that:

- Has a known application owner.
- Has a verified backup.
- Has measurable performance.
- Has a documented recovery process.
- Represents relevant disk and network behavior.
- Does not create unacceptable business risk if rolled back.

The pilot should not be selected solely because it is the smallest VM.

### 9.3 Migration method

Evaluate the supported Proxmox migration mechanism for the actual source and target configuration.

Potential methods include:

- Online local disk migration where the Proxmox version, storage configuration and guest devices permit it.
- Offline disk migration where online migration is not supported or does not meet the acceptance criteria.
- Backup and restore where a controlled rebuild or clean recovery is more appropriate.

The selected method must be tested against the actual Proxmox package versions, CPU compatibility, storage types, network and guest configuration.

PCI and USB passthrough devices may prevent live migration. Such dependencies must be identified before selecting the migration method.

The guest filesystem remains under guest OS control. Moving a virtual disk to ZFS does not automatically convert the guest filesystem.

### 9.4 Pilot procedure

The pilot process must include:

1. Record the source configuration.
2. Confirm a successful and recoverable backup.
3. Record source performance and application health.
4. Confirm target storage capacity and health.
5. Confirm the migration network and available bandwidth.
6. Execute the approved migration method.
7. Record migration duration and hypervisor-reported interruption.
8. Measure application-visible interruption independently.
9. Verify all disks and auxiliary volumes.
10. Verify boot, networking and application health.
11. Compare performance with the source baseline.
12. Confirm backup and replication behavior on the target.
13. Rehearse rollback.
14. Obtain application and infrastructure owner acceptance.

### 9.5 Pilot acceptance

The pilot passes only if:

- The guest is operational on the target.
- All expected volumes and devices are present.
- Application data passes integrity checks.
- Application-visible downtime meets the approved target.
- Performance remains within agreed limits.
- Backup and restore remain functional.
- Monitoring and alerting remain functional.
- Rollback has been demonstrated.
- No unresolved critical defect remains.

## 10. Phase 4: Migration waves

### 10.1 Objective

Migrate the remaining workloads in controlled groups after pilot acceptance.

### 10.2 Wave definition

Group workloads by:

- Application dependency.
- Recovery priority.
- Storage size and migration duration.
- Performance sensitivity.
- Network and passthrough dependencies.
- Maintenance window.
- Rollback complexity.
- Required service-owner approval.

Do not group unrelated workloads merely to reduce the number of maintenance windows.

### 10.3 Wave preparation

Before each wave:

- Confirm the source and target inventory.
- Confirm the approved migration method.
- Confirm backup and restore readiness.
- Confirm storage capacity.
- Confirm network capacity.
- Confirm application owner availability.
- Confirm downtime and data-loss targets.
- Confirm rollback owner and decision authority.
- Confirm monitoring coverage.
- Confirm that the cluster can tolerate the planned workload movement.

### 10.4 Wave execution

For each workload:

1. Confirm pre-migration health.
2. Confirm backup readiness.
3. Record the authoritative source state.
4. Execute the approved migration.
5. Verify target storage and guest configuration.
6. Verify application functionality and data.
7. Measure downtime and performance.
8. Confirm monitoring and backup.
9. Obtain owner acceptance.
10. Record the outcome and update the inventory.

### 10.5 Wave exit criteria

A wave is complete when all workloads in the wave pass their acceptance criteria or have an approved exception and recovery plan.

A failed workload must not be treated as complete because the other workloads in the wave succeeded.

## 11. Phase 5: Replication and availability

### 11.1 Objective

Validate the selected availability model after guest storage migration.

The architecture may use shared storage, local ZFS with replication, or another approved design. The migration plan must follow the architecture decision.

### 11.2 ZFS replication

Where local ZFS replication is selected, validate:

- Source and target pool compatibility.
- Storage identifiers.
- Replication schedule.
- Network bandwidth.
- Replication completion time.
- Last successful synchronization age.
- Failure and retry behavior.
- Target capacity.
- Behavior during guest migration.
- Recovery procedure after source-node failure.

A configured replication interval is not a guaranteed RPO. The actual age of the last successfully synchronized data must be measured.

### 11.3 HA validation

Validate:

- Cluster quorum.
- Corosync stability.
- Watchdog and fencing behavior.
- HA manager state.
- Guest placement and affinity.
- Survivor-node capacity.
- Recovery time.
- Data consistency.
- Application behavior after recovery.

A QDevice contributes a quorum vote. It does not provide additional compute capacity or storage redundancy.

For a two-node design, the combined failure scenarios must be tested. Losing the QDevice and one cluster node must not result in unsafe duplicate guest execution.

### 11.4 Phase 5 exit criteria

- Replication behavior is understood and accepted.
- Actual RPO is measured.
- HA recovery passes the relevant UAT.
- Quorum and fencing behavior are validated.
- Survivor-node capacity is sufficient.
- Application owners accept recovery behavior.

## 12. Phase 6: ZFS-root host rebuild assessment

### 12.1 Objective

Determine whether the approved architecture requires the Proxmox host operating system to move to ZFS-root.

This phase is separate from guest storage migration.

A host can use ZFS for VM storage while retaining its existing host root filesystem. A ZFS-root rebuild should be justified by the architecture decision, not treated as an automatic consequence of adopting ZFS.

### 12.2 Rebuild prerequisites

Before authorizing a host rebuild, verify:

- Target Proxmox VE version.
- Supported installation and boot configuration.
- Boot device layout and redundancy.
- Firmware and boot mode.
- Controller compatibility.
- Network configuration.
- Cluster membership and quorum.
- HA and replication dependencies.
- Local services and custom configuration.
- Repository and subscription configuration.
- Host firewall and security settings.
- Monitoring and alerting.
- Independent backup of required configuration.
- Access to BMC or out-of-band console.
- ZFS-root boot chain: bootloader choice (`proxmox-boot-tool` with systemd-boot or GRUB on ESP) and `proxmox-boot-tool status`; a ZFS-root install creates `rpool`, `rpool/ROOT/pve-1`, `rpool/data` and `rpool/swap`.
- `zpool upgrade` prohibition: do not upgrade `rpool` while the system boots with GRUB — this renders the system unbootable. Record the bootloader and pool feature state before any upgrade is considered.
- Failed bootable-disk replacement procedure: partition copy (`sgdisk <healthy> -R <new>`, `sgdisk -G <new>`), `zpool replace -f`, then `proxmox-boot-tool format <new ESP>` and `proxmox-boot-tool init <new ESP> [grub]`, or `grub-install <new disk>` where GRUB is used.
- ARC changes on a ZFS-root host require `update-initramfs -u -k all` and a reboot, with effective values recorded afterwards (see §8.2); swap policy for `rpool/swap` decided per §8.2.
- Kernel pin state (`proxmox-boot-tool kernel list`): no pin to a superseded or vulnerable kernel may remain across the rebuild.

### 12.3 Host configuration preservation

Capture the configuration needed to reconstruct the host.

This includes, where applicable:

- Network configuration.
- Storage configuration.
- Cluster configuration references.
- Firewall configuration.
- Repository configuration.
- Certificate and trust dependencies.
- Host-specific service configuration.
- Scheduled tasks.
- Monitoring configuration.
- Device mappings and passthrough configuration.

A backup of `/etc/pve` is a reference and recovery record. It is not an instruction to overwrite a live cluster filesystem wholesale after reinstallation.

Secrets and private keys must be handled through approved secure storage and recovery procedures.

### 12.4 Boot-device and rebuild strategy

The rebuild plan must select and document one of these approaches:

**Option A: Spare boot devices**

Use replacement boot devices while retaining the original boot environment for a defined rollback period.

**Option B: Replacement host**

Prepare replacement hardware, validate it, and introduce it into the cluster through the approved node lifecycle.

**Option C: Destructive rebuild**

Reinstall the existing host and explicitly accept that the original boot environment will be erased.

The plan must not assume that the original boot disks remain available for rollback unless they are physically preserved and protected.

### 12.5 Phase 6 exit criteria

- ZFS-root is confirmed as required or explicitly excluded.
- Rebuild method is approved.
- Boot and recovery strategy is documented.
- Host configuration inventory is complete.
- Spare-device or replacement-host availability is confirmed, or destructive rebuild is explicitly accepted.
- Cluster maintenance and recovery sequence is reviewed.

## 13. Phase 7: Controlled host rebuild and cluster rejoin

### 13.1 Objective

Rebuild a Proxmox host and return it to the cluster without compromising quorum, guest availability or data integrity.

This phase applies only where the approved architecture requires host rebuilds.

### 13.2 Preconditions

Before removing a node:

- Confirm cluster health and quorum.
- Confirm the remaining nodes can carry the planned workload.
- Evacuate VMs and containers.
- Verify backups.
- Identify all local storage and data that must be preserved.
- Remove or relocate replication jobs involving the node.
- Review HA rules and affinity constraints.
- Review QDevice dependencies.
- Confirm independent management access.
- Confirm the approved maintenance window.
- Confirm that the node cannot unexpectedly rejoin with its old configuration.
- Confirm the rebuilt node holds no guests at join: joining a cluster overwrites all existing configuration in `/etc/pve`, the node inherits the cluster storage configuration, and any node-specific storage entries and node restrictions must be re-applied and verified after join. The `/etc/pve` backup is reference only.

If Ceph is present, its specific removal and data-rebalancing requirements must be handled separately. This plan does not assume Ceph is deployed.

### 13.3 Required node lifecycle sequence

The controlled rebuild sequence is:

1. Verify cluster health and quorum.
2. Verify the target node's workloads and dependencies.
3. Evacuate workloads to approved destinations.
4. Verify backups and recovery readiness.
5. Remove replication jobs and other node-specific dependencies.
6. Review QDevice and quorum requirements before node removal.
7. Remove the node using the supported Proxmox procedure.
8. Verify cluster membership and quorum after removal.
9. Reinstall Proxmox VE using the approved ZFS-root configuration.
10. Apply the approved package, firmware and network baseline.
11. Validate host storage and boot behavior.
12. Rejoin the rebuilt node to the cluster using the supported procedure.
13. Validate Corosync membership and network connectivity.
14. Validate storage visibility and configuration.
15. Validate HA, watchdog and affinity behavior.
16. Validate permissions, certificates, firewall and monitoring.
17. Confirm that the node is eligible to receive workloads.
18. Return workloads only after infrastructure acceptance.

The exact command sequence and version-specific cleanup belong in Document 3.

Do not execute node deletion commands without confirming the actual node state and the current Proxmox cluster procedure.

### 13.4 Rejoin acceptance

The rebuilt node must pass:

- Boot and reboot validation, including `proxmox-boot-tool status` showing all ESPs in sync with kernel/initrd present on every ESP, and `proxmox-boot-tool kernel list` showing no unintended kernel pin.
- ZFS pool health validation.
- Network and bridge validation.
- Corosync membership validation.
- Quorum validation.
- Storage visibility validation.
- Backup and restore validation.
- Replication validation.
- HA and watchdog validation.
- Firewall validation.
- Monitoring and alerting validation.
- Representative guest startup and workload validation.

### 13.5 Rolling rebuild constraints

A rolling rebuild is permitted only if the remaining cluster maintains the approved availability and capacity requirements throughout the operation.

For a two-node cluster, removing one node is a significant quorum and availability event. A QDevice does not replace the compute and storage capacity of the removed node.

The exact maintenance approach must be determined from the approved topology. If the remaining infrastructure cannot safely carry workloads or maintain the required quorum, a rolling rebuild must not proceed without an approved alternative.

## 14. Network, security and platform readiness

Before migration, validate:

- Corosync network latency and packet loss.
- Dedicated or isolated migration and replication traffic where required.
- Available migration bandwidth.
- Storage network capacity.
- MTU consistency.
- VLAN and bridge configuration.
- Firewall rules and security groups.
- SSH and management access.
- DNS and time synchronization.
- Repository and subscription access.
- Certificate and trust configuration.
- Secure handling of credentials and encryption keys.
- BMC access and recovery access.

Migration, backup and replication traffic must not destabilize Corosync or create unacceptable application latency.

Firewall validation must include both permitted and prohibited traffic. A migration is not accepted solely because guest connectivity works.

The target package and kernel versions must be verified against the approved compatibility baseline before migration.

## 15. UAT validation programme

### 15.1 General requirements

UAT must use representative hardware, storage and workloads.

Each test record must include:

- Test identifier.
- Test objective.
- Environment and configuration.
- Preconditions.
- Test procedure.
- Expected result.
- Actual result.
- Logs and supporting evidence.
- Metrics and measurements.
- Pass or fail result.
- Defects and deviations.
- Reviewer and approval.

UAT does not automatically authorize production migration.

The UAT-01 through UAT-30 identifiers and expected results below are retained from Document 1 Rev 0.5.

### 15.2 Retained UAT-01 through UAT-30

| ID | Test | Expected result |
|---|---|---|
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

The detailed test coverage and additional checks defined in Document 1 Rev 0.5 remain applicable. Document 2 adds migration-specific tests below.

### 15.3 Additional migration tests

These tests extend the original programme. They do not replace or renumber UAT-01 through UAT-30.

| ID | Test | Expected result |
|---|---|---|
| UAT-31 | Same-node online VM disk migration from existing storage to ZFS | Migration completes and application interruption is within the approved target |
| UAT-32 | Offline VM disk migration from existing storage to ZFS | VM boots and application data passes validation |
| UAT-33 | Cross-node live migration with local disks to destination ZFS | Migration completes under the tested cluster, CPU and network constraints |
| UAT-34 | VM migration under sustained write workload | Data consistency is maintained and interruption is measured |
| UAT-35 | VM with multiple disks and auxiliary volumes | All required disks, EFI, TPM, cloud-init and other auxiliary volumes are preserved or correctly recreated |
| UAT-36 | VM snapshot and snapshot-chain migration | Snapshot dependencies are handled correctly and the resulting recovery behavior is verified |
| UAT-37 | VM with PCI or USB passthrough dependencies | Migration constraints are identified and the approved offline or alternative procedure succeeds |
| UAT-38 | VM migration failure and recovery | Source and target state are understood and the workload returns to a known authoritative state |
| UAT-39 | ZFS performance comparison | Target latency, IOPS and throughput meet agreed workload-specific limits |
| UAT-40 | ZFS-root installation and boot validation | Host boots correctly and pool health is verified |
| UAT-41 | ZFS-root boot-device failure and recovery | Host recovery follows the approved boot redundancy procedure |
| UAT-42 | Host configuration backup and reconstruction | Required host configuration is recoverable without overwriting live cluster state |
| UAT-43 | Controlled cluster node removal and rejoin | Node is removed, rebuilt and rejoined without unsafe quorum or membership state |
| UAT-44 | Single-node rebuild and workload restore | Host and representative workloads recover using the approved procedure |
| UAT-45 | Existing VM data pool re-import and validation | A separate data pool can be imported and its contents validated using the approved procedure |
| UAT-46 | Full recovery exercise | Infrastructure and application services recover within approved RTO and RPO limits |
| UAT-47 | Pool capacity warning/critical alerting and pool-full behaviour (test pool) | Alerts fire at 75% and 85%; guest I/O error behaviour at 100% is observed and understood |
| UAT-48 | ARC limits effective after reboot, including under HA failover load | `/sys` `zfs_arc_max`/`zfs_arc_min` match the design; no silent ignore of max ≤ min; ARC pressure measured |
| UAT-49 | ZED event notification delivery | ZED email/notification for a test pool event reaches the intended operators |
| UAT-50 | ZFS-root boot safety: `zpool upgrade` vs GRUB (lab only) and `proxmox-boot-tool` ESP rebuild | GRUB/`zpool upgrade` unbootable case reproduced only in lab; ESP rebuild restores synced boot entries |
| UAT-51 | Swap behaviour during backup (if `rpool/swap` retained) | Backup completes without host blocking or unacceptable I/O load at the approved swappiness |
| UAT-52 | Disk serial / by-id mapping reconciliation | Every disk maps uniquely by serial, WWN and `/dev/disk/by-id`; no duplicates or missing entries |
| UAT-53 | Nested Proxmox VE UAT host disk type (if UAT runs nested) | Nested host uses IDE/SCSI disks, not virtio, and ZFS operates correctly |
| UAT-54 | Kernel pin check after patching | `proxmox-boot-tool kernel list` shows no pin to a superseded/vulnerable kernel; `uname -r` after reboot is the fixed kernel |
| UAT-55 | Cluster rejoin overwrite behaviour | Joining node holds no guests; `/etc/pve` overwrite and storage re-registration/node restrictions verified after join |

### 15.4 Additional test coverage

**UAT-31 through UAT-34: VM disk migration**

- Test the actual source and destination storage types.
- Record source and target Proxmox package versions.
- Record CPU compatibility.
- Record disk sizes and actual allocated data.
- Record migration network throughput.
- Record migration task duration.
- Record application-visible interruption independently.
- Run sustained writes where relevant.
- Verify data consistency after migration.
- Confirm that source and target do not accept conflicting writes.

**UAT-35 and UAT-36: Auxiliary volumes and snapshots**

- Verify every disk in the VM configuration.
- Verify EFI and TPM state volumes.
- Verify cloud-init configuration and volume.
- Verify ISO and recovery media dependencies.
- Verify VM state volumes where used.
- Verify snapshot inventory and chain dependencies.
- Record which snapshots are retained, discarded or recreated.
- Verify boot and application behavior after migration.

**UAT-37: Passthrough and host dependencies**

- Verify PCI and USB device mappings.
- Verify host-specific dependencies.
- Verify target hardware availability.
- Confirm whether live migration is supported for the configuration.
- Test the approved offline or alternative migration method.
- Verify device operation after migration.

**UAT-38: Migration failure and recovery**

- Interrupt a controlled test migration.
- Record source and target guest state.
- Verify that the authoritative data copy is identifiable.
- Verify the recovery process.
- Confirm that no conflicting guest instance can accept writes.
- Record data loss and downtime.

**UAT-40 through UAT-45: Host and cluster recovery**

- Record boot mode and boot-device configuration.
- Verify ZFS pool import and health.
- Verify host network configuration.
- Verify Corosync and quorum after rejoin.
- Verify storage definitions and permissions.
- Verify HA and replication state.
- Verify firewall and monitoring.
- Verify that obsolete node references are removed.
- Verify that the rebuilt host cannot accidentally reappear with stale cluster configuration.
- Verify the data pool can be imported without relying on the original host root filesystem.

**UAT-47 through UAT-55: ZFS negative and safety tests**

- Run pool-fill tests only on a disposable test pool, never on production storage.
- Record alert delivery evidence, not only alert generation (UAT-47, UAT-49).
- Record effective ARC values from `/sys` after reboot, not only configured values (UAT-48).
- Reproduce the GRUB/`zpool upgrade` failure only in a lab; on production hosts verify the prohibition procedurally (UAT-50).
- Reconcile serials against physical bay labels where available (UAT-52).

**UAT-46: Full recovery**

- Recover a representative infrastructure component.
- Recover a representative VM.
- Recover a representative application.
- Recover encrypted backup data using escrowed keys.
- Verify application consistency.
- Measure total recovery time.
- Record manual intervention.
- Obtain service-owner approval.

### 15.5 Numeric acceptance targets

The following targets must be agreed before UAT execution.

| Metric | Target |
|---|---|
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
| Corosync latency | Below 5 ms requirement; final target requires approval |
| Maximum pool utilization policy | 75% warning / 80% review trigger / 85% critical, on post-ZFS usable capacity |

Do not replace unknown values with assumptions or generic vendor claims.

Acceptance targets must be agreed by the infrastructure owner and relevant application owners before the corresponding test begins.

### 15.6 UAT exit criteria

The UAT programme is accepted only when:

- All mandatory tests have recorded results.
- Failed tests have documented defects and dispositions.
- Required recovery tests pass.
- Performance results meet approved targets.
- Application owners accept workload behavior.
- Infrastructure owners accept cluster and storage behavior.
- Rollback has been demonstrated.
- Evidence is retained in the agreed location.
- Outstanding risks have owners and explicit acceptance.
- The architecture decision is consistent with the tested configuration.

## 16. Monitoring and operational readiness

The target environment must provide monitoring for:

| Area | Required observations |
|---|---|
| Cluster quorum | Cluster status, Corosync links and logs |
| HA | CRM, LRM and guest recovery state |
| Watchdog | Watchdog device and service health |
| Replication | Job state, failures and last successful sync age |
| ZFS pool | Pool health, capacity and device state |
| ZFS errors | Checksum, read and write errors |
| Scrubs | Schedule, duration and error count |
| Disk health | SMART and device health |
| Memory | ARC use, memory pressure and swap |
| Backup | Job state, verification and retention |
| Restore | Restore test results and duration |
| Network | Latency, packet loss and throughput |
| Applications | Service health and application-level latency |
| Security | Authentication, firewall and relevant system events |

Alert routing must be tested. An alert that is generated but not delivered to an operator is not accepted.

ZFS event notification and scrub cadence must be configured and evidenced: ZED (`zfs-zed`, installed by default) configured in `/etc/zfs/zed.d/zed.rc` with `ZED_EMAIL_ADDR` set to a monitored address (not left as the `root` default), delivery proven by UAT-49; scheduled scrubs on every pool with schedule, duration and error count recorded, and an alert if the last successful scrub is older than the approved cadence. Pool capacity alerting uses the §8.4 thresholds (75% warning / 85% critical).

Operational thresholds must be documented and approved before production migration.

## 17. Rollback strategy

### 17.1 Rollback objective

Return a workload or infrastructure component to a known, consistent and operational state without creating conflicting data sources.

Rollback must be designed and tested before migration.

### 17.2 Guest storage rollback

The rollback plan must define:

- Source storage retention period.
- Target storage state.
- Authoritative data source.
- Backup availability.
- VM configuration recovery.
- Snapshot disposition.
- Network and application cutback.
- Data synchronization requirements.
- Service-owner approval.

A migrated VM must not be started on both source and target with independent writable copies.

### 17.3 Host rebuild rollback

Host rebuild rollback is different from guest storage rollback.

The selected rebuild strategy determines the available recovery path:

- Spare boot devices may preserve the original boot environment.
- Replacement hardware may allow the original host to remain intact.
- A destructive rebuild removes the original host installation and requires a reinstall or restore strategy.

The plan must state which recovery path is available. It must not promise a return to the original host installation if the original boot environment has been erased.

### 17.4 Rollback decision

The rollback decision must have:

- A named decision owner.
- A defined decision point.
- A documented data authority.
- A measured downtime impact.
- A measured or bounded data-loss impact.
- An approved recovery procedure.

### 17.5 Rollback exit criteria

Rollback is complete when:

- The authoritative workload is identified.
- The service is operational.
- Application data passes integrity checks.
- Network and access are restored.
- Monitoring is operational.
- Backup is available.
- The incident and recovery evidence is recorded.

## 18. Risks and controls

| Risk | Impact | Required control |
|---|---|---|
| Incomplete VM inventory | Missing volumes or dependencies | Complete configuration and auxiliary-volume inventory |
| Unverified backups | Data loss during migration | Restore tests before migration |
| Insufficient ZFS capacity | Failed migration or pool pressure | Capacity calculation and headroom |
| Incorrect pool topology | Reduced availability or performance | Approved hardware and ZFS design |
| Migration interruption | Application outage | Pilot and measured acceptance |
| High write activity | Extended migration and cutover | Sustained-write UAT and application validation |
| Snapshot dependencies | Incomplete recovery | Snapshot and chain inventory |
| EFI or TPM state omission | VM boot or security failure | Auxiliary-volume inventory and UAT |
| Passthrough dependency | Migration blocked | Host-dependency assessment |
| Corosync instability | Cluster disruption | Network validation and load testing |
| QDevice failure | Reduced quorum resilience | Combined failure UAT |
| Survivor-node overload | Workload failure during maintenance | Peak-load capacity test |
| Replication lag | Data loss after node failure | Measure actual RPO |
| Host rebuild failure | Node unavailable | Independent configuration and recovery plan |
| Stale cluster membership | Cluster instability | Supported node removal and rejoin procedure |
| Encryption-key loss | Backup unrecoverable | Independent key escrow and recovery test |
| Firewall policy changes | Connectivity or security failure | Rule validation and fault testing |
| Application inconsistency | Service corruption | Application-level backup and restore tests |
| Unmeasured downtime | Business impact | Application-visible interruption measurement |
| Premature source retirement | Loss of rollback option | Retention and closure gate |

## 19. Operational runbook requirements

Document 3 must contain the exact procedures needed to execute the approved migration.

At minimum, it must cover:

1. Pre-migration health checks.
2. Host, VM and container inventory collection.
3. Backup verification and restore.
4. ZFS device identification and pool preparation.
5. ZFS pool health checks.
6. Proxmox storage configuration.
7. VM disk migration.
8. Snapshot and auxiliary-volume handling.
9. Container migration.
10. Application validation.
11. Replication configuration and recovery.
12. HA and watchdog checks.
13. QDevice maintenance considerations.
14. Node removal.
15. Proxmox host installation using ZFS-root, including bootloader selection (`proxmox-boot-tool`, systemd-boot or GRUB on ESP), the `zpool upgrade`/GRUB prohibition, ESP synchronisation checks, failed bootable-disk replacement (`sgdisk` partition copy, `zpool replace`, `proxmox-boot-tool format`/`init` or `grub-install`), ARC change procedure (`update-initramfs -u -k all`, reboot, effective-value verification) and kernel pin checks.
16. Cluster rejoin, including the `/etc/pve` overwrite warning, the no-guests-at-join precondition, and re-application of node-specific storage entries and node restrictions after join.
17. Host configuration reconstruction.
18. Data pool import.
19. Rollback procedures.
20. Post-migration cleanup.

Each runbook must include:

- Purpose and scope.
- Preconditions.
- Required privileges.
- Exact commands and configuration changes.
- Expected output or state.
- Validation steps.
- Failure conditions.
- Recovery procedure.
- Rollback procedure.
- Evidence to retain.
- Approval requirements.

Commands must be verified against the actual target Proxmox VE release and environment before production use.

## 20. Production execution gates

Production migration requires all applicable gates below.

| Gate | Requirement | Approval |
|---|---|---|
| G0 | Architecture decision completed | Architecture owner |
| G1 | Discovery and inventory accepted | Infrastructure owner |
| G2 | Backup and restore readiness proven | Backup and service owners |
| G3 | ZFS design and capacity approved | Infrastructure owner |
| G4 | UAT programme accepted | Infrastructure and application owners |
| G5 | Pilot migration accepted | Change authority and service owner |
| G6 | Migration waves and maintenance windows approved | Change authority |
| G7 | Host rebuild strategy approved, if applicable | Infrastructure owner |
| G8 | Operational runbooks reviewed and rehearsed | Operations owner |
| G9 | Production change authorization granted | Authorized change authority |
| G10 | Post-migration acceptance and handover | Infrastructure and service owners |

A gate cannot be considered passed because a related activity was planned or documented. It requires evidence and approval.

Any material change to the tested hardware, storage topology, Proxmox version, network path or workload profile must trigger a review of the affected UAT results.

## 21. Migration completion and handover

Migration completion requires:

- All approved workloads migrated or formally excluded.
- All migrated workloads accepted by their service owners.
- Storage and pool health verified.
- Backup and restore verified.
- Replication and HA behavior accepted where applicable.
- Monitoring and alerting operational.
- Host rebuilds completed and validated where applicable.
- Rollback options closed only after the approved retention period.
- Inventory and architecture records updated.
- Operational runbooks approved.
- Support and escalation ownership assigned.
- Outstanding risks documented and accepted.
- Final change record approved.

Source storage and original host installations must not be retired until the corresponding recovery and retention requirements have been met.

## 22. Open questions and required decisions

The following items must be resolved before production execution.

| ID | Question or decision | Required owner |
|---|---|---|
| D2-01 | Which architecture alternative from Document 1 is selected? | Architecture owner |
| D2-02 | Will the existing host root filesystem be retained? | Infrastructure owner |
| D2-03 | Is ZFS-root required for every host or only selected hosts? | Architecture owner |
| D2-04 | What is the final ZFS pool topology and disk allocation? | Infrastructure owner |
| D2-05 | Is storage local to each node or shared? | Architecture owner |
| D2-06 | What is the actual cluster topology and quorum design? | Infrastructure owner |
| D2-07 | Is a QDevice deployed, and where does it run? | Infrastructure owner |
| D2-08 | Which workloads require HA? | Service owners |
| D2-09 | Which workloads can tolerate offline migration? | Service owners |
| D2-10 | What are the approved downtime and data-loss limits? | Service owners |
| D2-11 | What are the required IOPS, latency and throughput targets? | Application owners |
| D2-12 | Is PBS available with independent and offsite protection? | Backup owner |
| D2-13 | Where are encryption keys escrowed? | Security owner |
| D2-14 | Are spare boot devices or replacement hosts available? | Infrastructure owner |
| D2-15 | Which workloads have passthrough or host-specific dependencies? | Infrastructure owner |
| D2-16 | What are the approved migration windows? | Change authority |
| D2-17 | Which monitoring and alerting system is authoritative? | Operations owner |
| D2-18 | What is the required rollback retention period? | Service and infrastructure owners |
| D2-19 | Which subscription and support level will apply? | Procurement and infrastructure owners |
| D2-20 | Who grants final production migration authorization? | Change authority |

Unknown values must remain explicitly unknown until the responsible owner supplies and approves them.

## 23. Final status

**Migration planning status:** Draft for technical review.

**Architecture status:** Refer to INFRA-ARCH-PVE-ZFS-001 Rev 0.6.

**UAT status:** Defined. Execution evidence and acceptance targets remain outstanding.

**Production migration status:** NOT AUTHORIZED.

This document provides a controlled migration programme. It does not establish that the current environment is ready for migration, that the target architecture has been approved, or that production changes are permitted.

Production migration may proceed only after the architecture decision, discovery, recovery validation, UAT, pilot, operational runbooks and change authorization gates have been completed.

---

## References

### Internal project documents

- INFRA-ARCH-PVE-ZFS-001 Rev 0.6, Architecture Feasibility Assessment.
- INFRA-OPS-PVE-ZFS-001, Operational Runbooks, to be produced.

### Official technical references

The following official documentation should be checked against the exact release deployed at the time of execution:

- Proxmox VE Administration Guide: https://pve.proxmox.com/pve-docs/pve-admin-guide.html
- Proxmox VE Cluster Manager: https://pve.proxmox.com/pve-docs/chapter-pvecm.html
- Proxmox VE Storage: https://pve.proxmox.com/pve-docs/chapter-pvesm.html
- Proxmox VE Backup and Restore: https://pve.proxmox.com/pve-docs/chapter-vzdump.html
- Proxmox VE Storage Replication: https://pve.proxmox.com/pve-docs/chapter-pvesr.html
- Proxmox Backup Server Documentation: https://pbs.proxmox.com/docs/

**Document control:** Revisions to this document must preserve the UAT-01 through UAT-30 identifiers unless a formally reviewed change is approved. New tests must use new identifiers and must not silently change the original architecture assessment programme.