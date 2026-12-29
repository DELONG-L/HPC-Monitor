[HPC Monitor](../README.zh-CN.md) · [English](Connections.md)

# 组内连接

## 安装前检查

**HPC Monitor 强依赖 HPC Access 提供的 SSH 配置。** 组内共用跳板机和中继，每位成员仍需用本人的账号和密钥完成配置。仓库访问权和集群访问权分开管理。

1. 按 [HPC Access 接入指南](https://github.com/DELONG-L/HPC-Access/blob/main/hpc-access/references/connection.md) 配置个人身份和主机信任。请使用默认目录 `~/.ssh/hpc-access/`。已使用 HPC Access v2.3 生成配置的成员可直接检查连接。仅在 `~/.ssh/config` 中定义过别名的成员需要先运行 HPC Access 的 `configure`。
2. 在 HPC Access 仓库的 `hpc-access/` 目录中按需检查有权限使用的集群。每次检查成功后会输出 `selected_alias=` 和选中的别名。

   ```sh
   python3 scripts/cluster.py check hpc
   python3 scripts/cluster.py check cetus
   ```

3. [构建并打开 Monitor](../README.zh-CN.md#在-mac-上运行)，应用会自动读取配置。若应用已打开，在菜单中选择「重新检测」。看到「HPC Access 未配置」时可点「查看配置指南」。

Monitor 使用 HPC Access 生成的非交互配置 `probe.conf`，核对它与 `ssh.conf` 的一致性，并根据 `profile.json` 验证账号和地址。它会核验组内 `known_hosts`，在查询和跳板连接中都显式指定同一份配置。遇到错误时不会回退到 `~/.ssh/config` 中的同名别名。目前仅自动发现默认目录，其他位置的自定义配置不会自动加载。

只配置一个集群时，已配置的一侧仍会更新。如果任一集群的数据缺失或过期，面板会隐藏个人作业总数。仅配置 CETUS 时会跳过需要 HPC 账号的 Linux 跳板。配置完成后无需让 HPC Access 在后台运行。

## 共用线路

HPC 通过独立配置中的 SSH 别名 `hpc` 读取 Slurm。CETUS 使用 PBS。下表从上到下是 CETUS 首次连接和手动刷新的默认顺序，每行先试 Login01。

| 路径 | Login01 | Login02 |
| --- | --- | --- |
| 校园网或已连接的 VPN | `cetus-direct` | `cetus-backup-direct` |
| Linux 跳板机 | `cetus` | `cetus-backup` |
| Raspberry Pi TCP 中继 | `cetus-pi3` | `cetus-pi3-backup` |
| Windows TCP 中继 | `cetus-tcp` | `cetus-tcp-backup` |

自动刷新优先复用最近成功的别名。选择「菜单 → CETUS 登录节点 → Login02」后，新查询只尝试表中右列。选「自动」恢复默认顺序。查询进行中暂时不能更换节点。选择保存在本人 Mac 上，其他组员不受影响。

[共用线路配置](../Resources/group.json) 定义登录主机、SSH 别名、跳转方式、中继默认地址和端口。成员在 HPC Access 中设置的设备地址覆盖值会自动生效。Linux 路线通过 `ProxyJump hpc`，两条 TCP 路线使用 2221 和 2222 并校验对应登录主机的 HostKeyAlias。旧 Windows SSH 跳转保留为非自动线路。修改共用配置后须重新构建。

## 个人配置

账号、密钥和主机信任记录留在个人设备。应用禁用交互式认证和代理转发。若密钥有口令，需确保本机 SSH 代理能在无需交互的情况下使用密钥。

| 菜单提示 | 如何处理 |
| --- | --- |
| HPC Access 未配置 | 按上方指南在默认目录完成配置，然后点「重新检测」。 |
| 未配置此集群的账号 | 通过 HPC Access 补充对应集群的个人账号。 |
| HPC Access 配置不完整或不匹配 | 核对默认目录、版本与别名。按 HPC Access 指南检查已有设置，重新生成配置后点击「重新检测」。 |
| 主机信任记录不匹配 | 暂停连接并联系维护者核实主机记录和版本。请勿直接覆盖信任文件。 |
| 网络不可达 | 检查所在网络和组内访问权限。应用只在明确的网络故障下改走下一条线路。 |
| 身份或主机校验失败 | 向管理员核对账号、密钥或主机指纹。应用暂停自动重试，解决后手动刷新。 |
| 节点或 GPU 配置已变动 | 联系维护者核对调度器资源和节点清单。更换跳板机无法解决该问题。 |

反馈问题时只需附应用版本、系统版本、集群名、线路类别和菜单提示。请勿粘贴终端原始输出、真实作业内容或密钥。
