[HPC Monitor](../README.zh-CN.md) · [English](Release.md)

# 组内维护与发布

仓库和安装包都含组内共用的连接配置，请仅向获授权的成员分发。HPC Access 仓库需单独授权，每位成员在本机配置个人身份。

## 源码目录

| 路径 | 内容 |
| --- | --- |
| `Sources/` | SwiftUI 面板、AppKit 窗口、菜单和轮询状态 |
| `Resources/` | 组内线路、只读采集器、图标和应用元数据 |
| `Tests/` | 模拟调度器响应、线路选择和界面状态测试 |
| `Tools/` | 图标源稿，与 `Sources/Mark.swift` 共用几何造型 |
| `Scripts/` | 本地构建与离线测试 |

线路变更通过单独的 Pull Request 提交，复核目标主机、端口、跳板和失败处理。主机密钥变动时，先向管理员核实，再同步更新 HPC Access 和 `Resources/group.json` 中的 SHA-256 摘要。修改应用资源后需重新构建。个人配置和凭据不要提交到 Git 或持续集成环境中。

## 分发前检查

1. 在干净的检出目录中运行 `./Scripts/test.zsh` 和 `./Scripts/build.zsh`，查看 `.build/states.png` 中的浅色、深色、过期和断连状态。面板变化后同步更新两种语言的预览，只使用模拟数据。
2. 使用不同成员的账号，分别测试直连和共用跳板机。核对作业归属、队列、睡眠唤醒和登录自启。使用已有作业即可。
3. 记录测试过的系统、芯片和 Python 版本。当前脚本生成适用于 Apple 芯片的本地临时签名应用。分发二进制包前需处理 Python 依赖，采用组内认可的签名方式，并在另一台 Mac 上验证下载和首次启动。
4. 发布私有预览版时，更新 `Resources/Info.plist` 中的版本和构建号，从已审核的提交创建标签。附上安装步骤、更新内容、环境要求、已知问题和二进制包校验值，保留上一可用版本。
5. 每台 Mac 独立轮询。随着使用人数增加，与集群管理员确认合适的刷新间隔。

参考 [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases) 和 [Apple 软件公证](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)。
