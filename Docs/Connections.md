[HPC Monitor](../README.md) · [简体中文](Connections.zh-CN.md)

# Connect to HPC and CETUS

Repository access and cluster access are separate. You need your own account, SSH identity and network permissions for each cluster you use.

## Before the first launch

1. Follow the [HPC Access connection guide](https://github.com/DELONG-L/HPC-Access/blob/main/hpc-access/references/connection.md). Use the default profile directory, `~/.ssh/hpc-access/`. If you only have aliases in `~/.ssh/config`, run the HPC Access `configure` step first.
2. In the **HPC Access** repository, open the `hpc-access/` directory. Run the check for each cluster you intend to use.

   ```sh
   python3 scripts/cluster.py check hpc
   python3 scripts/cluster.py check cetus
   ```

   A successful check prints `selected_alias=` followed by the selected alias.
3. [Build and open HPC Monitor](../README.md#run-on-your-mac). If it is already open, select **重新检测** (check again) in the menu.

The app reads the default HPC Access v2.3 profile. It checks `probe.conf` against `ssh.conf`, validates the accounts and addresses against `profile.json`, and verifies the group’s `known_hosts` file. It uses the same noninteractive profile for the destination and jump host. It never falls back to aliases in your regular SSH config. Custom profile directories are not discovered automatically.

With one account configured, that cluster can still update. A CETUS-only profile skips the Linux jump host. The combined personal job count is hidden while either feed is missing or stale.

## Connection order

HPC uses the `hpc` alias for Slurm. CETUS uses PBS. For CETUS, startup and manual refresh try these routes from top to bottom, Login01 first on each route.

| Route | Login01 | Login02 |
| --- | --- | --- |
| Campus or connected VPN | `cetus-direct` | `cetus-backup-direct` |
| Linux jump host | `cetus` | `cetus-backup` |
| Raspberry Pi TCP relay | `cetus-pi3` | `cetus-pi3-backup` |
| Windows TCP relay | `cetus-tcp` | `cetus-tcp-backup` |

Automatic refresh tries the last working alias first. After a query finishes, use **菜单 → CETUS 登录节点 → Login02** to restrict the next checks to the right column. Choose **自动** to restore automatic selection. Your choice stays on this Mac.

[Group settings](../Resources/group.json) define host identities, routes and default relay addresses. HPC Access overrides for individual device addresses are respected. Linux uses `hpc` as the jump host. TCP ports 2221 and 2222 map to the two login nodes, with the original host identity checked on each. The legacy Windows SSH jump is excluded from automatic selection.

## Troubleshooting

The app disables interactive authentication and SSH agent forwarding. If your key has a passphrase, make sure your local SSH agent can use it without a prompt. Only a confirmed network failure triggers a route change.

| Menu message | Next step |
| --- | --- |
| HPC Access 未配置 | Configure the default profile, then choose **重新检测**. |
| 未配置此集群的账号 | Add the missing account through HPC Access. |
| HPC Access 配置不完整或不匹配 | Check the profile location, version and aliases. Review custom settings before regenerating the profile. |
| 主机信任记录不匹配 | Ask the administrator to verify host keys and package versions. Keep the existing trust records intact. |
| 网络不可达 | Check the network and group access permissions. |
| 身份或主机校验失败 | Verify your identity and the host fingerprint with the administrator. Automatic retries stop until you refresh manually. |
| 节点或 GPU 配置已变动 | Ask the maintainer to check the scheduler inventory. |

Keep credentials, terminal output and job details out of issue reports.
