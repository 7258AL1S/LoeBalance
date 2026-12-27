# LoeBalance 协作指南

本指南适用于整个仓库。默认使用中文沟通，以 `main` 为集成分支。

## 平台分工

- **macOS** 由本项目维护者和 Codex 负责开发、测试、打包与发布。主程序在 `Sources/LoeBalance/`，系统小组件在 `Widget/`，测试在 `Tests/`，构建脚本在 `script/`。
- **Windows** 由其他开发者维护。请从最新的 `main` 创建分支，通过 Pull Request 向 `main` 提交改动。Windows 源码、测试和安装程序位于 `windows/`。
- **Codex 在 Windows 侧默认负责审核和合并 PR**。除非维护者明确要求，日常 macOS 开发不修改 Windows 实现，也不主动将 macOS 新功能移植到 Windows。
- 两个平台可以独立迭代。涉及共享文档、API 行为或 GitHub Actions 的变更，应说明对两个平台的影响。

## macOS 开发与验证

1. 开始前检查当前分支和工作区，保留已有改动。新建开发分支时使用 `codex/` 前缀。维护者明确要求直推 `main` 时，只提交本次任务涉及的文件。
2. 修改应用逻辑后运行 `swift test`。需要启动验证时运行 `./script/build_and_run.sh --verify`，该脚本会重启正在运行的 LoeBalance。
3. 修改小组件后，在 macOS 14 或更高版本的系统小组件库中确认能找到并添加 LoeBalance，检查桌面实际显示、余额同步和焦点切换效果。分别报告自动化测试和实机验证结果。
4. 账户认证与网络刷新由主程序处理。小组件只读取展示数据，退出登录时清除展示缓存。不要把密码、令牌、真实账户数据或含敏感信息的截图提交到仓库。

## Windows PR 审核与合并

1. 阅读 PR 说明和相对最新 `main` 的完整差异。检查功能正确性、回归风险、测试覆盖，以及是否意外修改 macOS 代码或共享发布流程。
2. 涉及登录、余额或刷新时，重点检查凭据存储、金额精度、重复扣费展示和失败重试。涉及桌面界面或安装程序时，核对相应的 Windows 实机验证记录。
3. 核对最新提交的 `Windows Port` 工作流（`.github/workflows/windows.yml`），确认适用的构建、测试及 `win-x64`、`win-x86` 发布检查通过。CI 未触发时，核实原因并参考 `windows/README.md` 中的验证命令。
4. 发现阻塞问题时，在 PR 中指出具体文件、影响和复现方式，交由提交者修正后复审。没有阻塞问题、相关检查通过且无冲突时，将 PR 合并到 `main`，核对远端结果并报告 PR 编号和合并提交。不要自动合并未经审核的 PR。

## 版本发布

- 合并代码和发布版本分开处理。仅在维护者要求发布时创建版本标签。先更新 `CHANGELOG.md` 和 `docs/releases/<版本号>.md`，注明各平台实际版本及复用的安装包。
- `script/package_release.sh <版本号>` 构建 Intel 和 Apple Silicon 两套 macOS 压缩包及 SHA-256 校验文件。推送 `v*` 标签会触发 `.github/workflows/release.yml` 发布，手动运行该工作流只构建产物。
- 发布前核对工作流中的 Windows 安装包来源。Windows PR 合并后，如需发布新版安装包，应同步更新工作流和发行说明，避免把复用的旧包标为新版。
- 发布后核对 GitHub Release 的标签、下载文件和校验值，说明签名、公证及未完成的实机验证情况。
