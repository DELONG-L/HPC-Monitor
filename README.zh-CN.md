<p align="center">
  <img src="Docs/icon.png" width="100" alt="HPC Monitor 应用图标">
</p>
<h1 align="center">HPC Monitor</h1>
<p align="center">在 Mac 桌面查看 HPC 和 CETUS 哪些节点有空闲 GPU、自己的任务在哪里运行。</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

![浅色和深色面板中，HPC 没有空闲 GPU，CETUS 有三张空闲 GPU，其中两张在第一个节点](Docs/preview-zh.png)

<p align="center"><sub>浅色与深色模式 · 示例数据</sub></p>

> [!IMPORTANT]
> **HPC Monitor 强依赖 [HPC Access](https://github.com/DELONG-L/HPC-Access)。** 请先在这台 Mac 上[配置个人 SSH 连接](Docs/Connections.zh-CN.md)。组内共用跳板机和中继，每位成员都需要使用自己的账号和密钥。

## 在 Mac 上运行

需要 **Apple 芯片 Mac 和 macOS 14 或更新版本**，以及 Apple 命令行工具、Swift 编译器和位于 `/usr/bin/python3` 的 Python 3.9 或更新版本。配置好 HPC Access 后，在本仓库根目录运行以下命令。

```sh
./Scripts/build.zsh
open ".build/HPC Monitor.app"
```

面板会出现在桌面上，普通应用窗口可以盖住它。Monitor 自动读取 `~/.ssh/hpc-access/` 下的配置，默认每两分钟查询一次调度器。无需让 HPC Access 在后台运行。

## 读懂面板

**要在同一个节点上申请两张 GPU？** 找一组全灰的色块。上图中 CETUS 有三张卡空闲，但只有第一个节点能提供两张空闲卡。

| 标记 | 含义 |
| --- | --- |
| 灰色 | GPU 未分配 |
| 蓝色带白点 | 分配给了你的账号 |
| 绿色 | 分配给了其他用户 |
| 虚线 | 节点不可用、数据缺失或已过期 |

悬停查看节点概况，点击查看明细。单卡占用默认显示在左侧，只有调度器明确报告占用 **GPU 1** 时才显示在右侧。CETUS 当前只提供分配数量，无法凭左侧色块判断是否占用了 GPU 0。

**空闲**按调度器的分配记录统计，作业何时启动还取决于队列规则和资源要求。**排队**统计当前账号能看到的 HPC `gpu` 分区或 CETUS `cyber` 队列中的等待作业，含等待前置任务的作业。排队数为零时省略。**我的任务**汇总两个集群中本人正在运行和等待的作业。

## 桌面操作

**界面语言默认跟随系统。** 点击 Mac 菜单栏的 H 图标或面板上的「菜单」，在「语言 / Language」中选择「简体中文」或「English」。切换立即生效，重新打开后保留选择。选回「跟随系统」时，应用按 macOS 偏好顺序选用中文或英文，两者都没有时使用英文。

同一菜单也可以立即刷新、调整间隔、暂停查询或切换外观。需要自启时，先把应用移到准备长期使用的位置，再勾选「登录时启动」。

某个集群停止更新时，请对照[连接指南](Docs/Connections.zh-CN.md)检查菜单提示。[反馈问题](https://github.com/DELONG-L/HPC-Monitor/issues/new/choose)时只需提供版本、线路类别和状态提示。请勿附上 SSH 配置、作业详情或终端日志。

<details>
<summary>开发与离线测试</summary>

运行 `./Scripts/test.zsh`，使用模拟数据测试调度器解析、线路选择和面板状态。测试不会连接集群。构建和分发方法见[维护指南](Docs/Release.zh-CN.md)。

</details>
