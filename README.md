# Chrome 窗口切换器

在 Mac 的 Chrome 工具栏里查看、命名和切换浏览器窗口。连接本机助手后，工作、个人等多个 Chrome 个人资料的窗口会出现在同一个弹窗里。

## 功能

- 显示打开的普通浏览器窗口总数，以及每个窗口的标签页数量。计数排除无痕窗口和由 Chrome 安装的独立网页应用窗口。
- 点击窗口名称切换到对应窗口。最小化的窗口会先恢复。
- 点击铅笔设置名称，例如「工作」「资料」「个人」。清空名称并保存可恢复默认名称。
- 按窗口名称或个人资料标签搜索。支持提供资料名的 Chrome 版本会显示资料名，其他版本显示「当前个人资料」和「其他个人资料」。

## 系统要求

| 项目 | 要求 |
| --- | --- |
| 操作系统 | macOS 12 或更新版本 |
| 浏览器 | Google Chrome 123 或更新版本 |
| 处理器 | Apple 芯片或 Intel |
| 从源码构建 | Xcode Command Line Tools，Swift 5.7 或更新版本 |

## 从源码构建

在 Mac 终端运行以下命令。已下载仓库源码时，可直接在仓库根目录执行最后一行。

```sh
git clone https://github.com/ZHC1017/chrome-window-switcher.git
cd chrome-window-switcher
./scripts/build-package.sh
```

构建脚本会生成 `dist/chrome-window-switcher-mac.zip`，其中包含扩展、支持两种处理器架构的助手，以及安装脚本。助手使用本地临时签名。

## 安装

1. 解压安装包，双击 `Install Helper.command`。终端显示「助手已安装」后即可关闭。
2. 在 Chrome 地址栏打开 `chrome://extensions`，开启「开发者模式」，点击「加载未打包的扩展程序」，选择解压后包含 `manifest.json` 的 **`extension`** 文件夹。
3. 点击 Chrome 工具栏的拼图图标，将「窗口切换器」固定到工具栏。一个 Chrome 个人资料加载新版扩展后，即可从该资料查看其他资料的窗口。需要在另一资料的工具栏也打开弹窗时，在该资料里再加载一次扩展即可。Mac 助手只需安装一次。
4. 第一次打开扩展时，如果 macOS 请求允许助手控制 Google Chrome，选择「允许」，再打开一次弹窗。

如果 Finder 未打开安装脚本，可以在终端键入 `/bin/zsh `，把 `Install Helper.command` 拖进终端窗口，再按回车。

## 日常使用

打开弹窗后，上方显示的数量是全部可用窗口的总数。搜索会筛选列表，总数会继续显示全部可用窗口。窗口名称属于窗口本身，因此关闭或切换标签页时会保留。通过助手改名时，名称写入 Chrome 的原生窗口名称。新建的窗口可以单独命名。

如果只是希望从桌面暂时收起窗口，按 `⌘ + M` 最小化即可，稍后可以从扩展里切换回来。

## 工作方式与隐私

Chrome 扩展的窗口接口只覆盖当前个人资料。要跨资料列出窗口，扩展使用 Chrome Native Messaging 与 Mac 助手通信。助手通过 Apple Events 读取窗口信息、修改名称和切换窗口。Chrome 按需启动助手，响应返回后进程退出。

窗口 ID、自定义名称、资料显示名、标签页数量和窗口状态只在本机处理。扩展使用 `storage` 权限支持当前资料模式下的会话命名，使用 `nativeMessaging` 权限连接本机助手。安装脚本在当前用户的 Chrome `NativeMessagingHosts` 目录注册这个助手，并通过固定的扩展 ID 限定调用来源。

## 遇到问题

| 现象 | 处理方法 |
| --- | --- |
| 只显示当前资料，并提示安装助手 | 从解压后的安装包运行 `Install Helper.command`，然后重新打开扩展弹窗。 |
| 弹窗提示自动化权限 | 在「系统设置 → 隐私与安全性 → 自动化」中允许助手控制 Google Chrome。 |
| 工具栏有两个同名图标 | 在 `chrome://extensions` 查看版本，使用 2.0 跨资料版。 |
| 已安装的其他资料没有出现在列表里 | 先在相应资料里打开一个普通 Chrome 窗口，然后重新打开扩展弹窗。 |

## 项目结构

- `extension/` 存放 Manifest V3 配置、工具栏弹窗和扩展后台脚本。
- `native/` 存放 Swift 助手源码、应用信息和自动化权限声明。
- `scripts/build-package.sh` 负责构建、签名和打包。
- `Install Helper.command` 安装助手并注册 Chrome 本机消息接口。
