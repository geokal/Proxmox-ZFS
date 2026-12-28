# Archived skills

Skills from the two upstream repositories that are **out of scope** for the Proxmox VE + ZFS migration project.
They are kept here for reference and are **not** loaded by OpenCode (only `.agents/skills/` is discovered).

Sources:

- `https://github.com/chrishuffman5/domain-expert` (480 skills: 21 plugins)
- `https://github.com/Fusengine/claude-plugins` (19 skills: 18 from `plugins/devops-expert/skills` + `cve-research` from `plugins/security-expert/skills`)

## Layout

- `.agents/skills/` — 44 active, project-relevant skills
- `.agents/skills-archive/` — 455 out-of-scope skills (this directory)

## Active skills

| Area | Skills |
| --- | --- |
| Proxmox / virtualization | `proxmox`, `devops-proxmox`, `kvm`, `devops-virtualization`, `virtualization-overview`, `vmware` |
| Storage / backup / DR | `devops-storage-backup`, `storage-overview`, `ceph`, `minio`, `backup-security` |
| Host OS / guests / scripting | `devops-linux`, `debian`, `ubuntu`, `bash`, `powershell`, `windows-server`, `apparmor` |
| Workload databases | `mongodb`, `postgresql`, `redis`, `devops-databases` |
| Networking / firewall | `devops-networking`, `firewall`, `opnsense`, `pfsense`, `devops-opnsense` |
| Observability / SRE | `devops-observability`, `devops-sre-ops`, `prometheus`, `monitoring-grafana`, `zabbix` |
| IaC / automation | `devops-iac`, `devops-ansible`, `ansible`, `terraform`, `opentofu`, `devops-cicd`, `devops-overview` |
| Secrets / security | `devops-secrets`, `sops`, `vault`, `security-overview`, `cve-research` |

## Restoring a skill

```bash
mv .agents/skills-archive/<skill-dir> .agents/skills/
```

To restore everything:

```bash
mv .agents/skills-archive/*/ .agents/skills/
```

## Duplicate-name renames

In the original `domain-expert` repository, 8 skill names appeared in more than one plugin.
To keep all of them without overwriting, those 32 skills were prefixed with their plugin name and their
`SKILL.md` frontmatter `name:` was updated to match, for example:

- `overview` -> `ai-overview`, `security-overview`, `virtualization-overview`, ...
- `kafka` -> `etl-kafka`, `messaging-kafka`
- `duckdb` -> `database-duckdb`, `etl-duckdb`, `analytics-duckdb`
- `grafana` -> `analytics-grafana`, `monitoring-grafana`
- `splunk` -> `monitoring-splunk`, `security-splunk`
- `jev` -> `ai-jev`, `ai-models-jev`
- `orchestration` -> `containers-orchestration`, `etl-orchestration`
