# Contributing

[English](#english) | [简体中文](#简体中文)

## English

### Scope

This repository maintains the OpenWrt packaging, install scripts, feed, and build/release pipeline for Tailscale — not Tailscale, OpenWrt, or the LuCI interface themselves. Bugs and missing features in those projects belong upstream; LuCI UI issues go to [luci-app-tailscale-community](https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community/issues).

### Branches

`main` is the stable, user-facing branch: the README install commands fetch `install.sh` directly from `main`, so an unverified script change reaches users immediately. `develop` is the staging branch for install scripts and install/update/uninstall behavior; it may contain work in progress.

Merge `develop` into `main` only after the script has been validated on a test device. At minimum test fresh install, upgrade, uninstall, the affected install modes (temporary/persistent/binary), and one supported OpenWrt release.

### What We Accept

We prefer a few well-tested changes over many trivial ones. Valuable contributions include reproducible bug reports, fixes verified on real hardware or CI, measurable build/packaging/CI improvements, and documentation fixes that correct a real error.

**Low-signal PRs** may be closed without merge, for example: isolated typo/whitespace/format-only changes, splitting one logical change into micro-PRs, untested or unmotivated dependency/action bumps, duplicate fixes, and mechanical translations. If unsure, open an Issue first.

### Improvements and Personal Needs

- If a need comes from Tailscale, OpenWrt, LuCI, or another external tool, fix or request it upstream first. This repository only packages and integrates them.
- A personal-need improvement may be accepted if it is **opt-in**, leaves default behavior and existing users unchanged, avoids third-party-specific hardcoding, is documented and tested, and does not add unreasonable maintenance.
- We will not change defaults for one user's environment or carry features that belong upstream. If a change to broadly used default behavior is genuinely required, open an Issue first describing the use case, affected audience, and rationale.

### Pull Requests

Target `develop` for changes to `install.sh`, `install_en.sh`, or install/update/uninstall behavior. Small docs/CI-only changes may target `main`; if you are unsure, target `main` and a maintainer can retarget the PR. **Never open a PR against `feed`** — CI force-pushes that branch. Do not edit `PKG_VERSION`/`PKG_HASH` unless the PR is an upstream version update.

Each PR should be one focused concern and explain:

1. the problem and how to reproduce it
2. the change and why it is the right fix
3. how you verified it (commands, logs, device or CI result)
4. compatibility impact (OpenWrt 22.03+, 24.10 IPK, 25.12 APK)

Keep the diff focused, keep `install.sh` and `install_en.sh` in sync, keep Chinese/English docs consistent, and never commit secrets or signing keys.

**AI-assisted contributions:** AI tools are welcome if you fully understand every line, have personally verified the behavior, and can answer review questions. Unreviewed AI-generated patches or boilerplate descriptions will be closed. Briefly note AI use and what you verified manually.

### Allow Edits by Maintainers

**Please enable “Allow edits by maintainers”.** It lets maintainers rebase, resolve conflicts, or make small fixes on your branch instead of closing the PR and recreating it. Authorship is preserved, with `Co-authored-by` where appropriate.

### Review and CI

`CI required` must be green before merge; it covers workflow/lint checks, installer script tests, package metadata, docs, the `x86_64` smoke build, and artifact verification. Local checks:

```sh
for f in install.sh install_en.sh package/tailscale/files/tailscale.init; do sh -n "$f"; done
for f in build_scripts/*.sh .github/scripts/*.sh; do bash -n "$f"; done
shellcheck -S error install.sh install_en.sh build_scripts/*.sh .github/scripts/*.sh package/tailscale/files/tailscale.init
```

Maintainers may rebase, force-push, or adjust the implementation. Review is best-effort; low-signal PRs may be closed without detailed review.

### License

The repository (scripts, CI, docs) is MIT-licensed. `package/tailscale/` follows the BSD 3-Clause license declared in its files and upstream Tailscale. Contributions are provided under the applicable license.

## 简体中文

### 项目边界

本仓库维护 Tailscale 的 OpenWrt 打包、安装脚本、软件源和构建/发布流程，而不维护 Tailscale、OpenWrt 或 LuCI 本身。这些项目里的 bug 和缺失功能应提交到上游；LuCI 界面问题请提交到 [luci-app-tailscale-community](https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community/issues)。

### 分支模型

`main` 是面向用户的稳定分支：README 的一键命令直接从 `main` 拉取 `install.sh`，未经充分验证的脚本改动会立刻影响新用户。`develop` 是安装脚本及安装/更新/卸载行为的暂存分支，可以包含未完成的工作。

只有脚本在测试设备上验证通过后，才把 `develop` 合入 `main`。至少验证：全新安装、升级、卸载、受影响的安装模式（临时/持久/二进制），以及一个受支持的 OpenWrt 版本。

### 我们接收什么

我们更看重少量经过验证的改动，而不是大量琐碎提交。有价值的贡献包括：可复现的 bug 报告、在真实设备或 CI 上验证过的修复、可量化的构建/打包/CI 改进，以及纠正真实错误的文档修改。

**低信号 PR** 可能被直接关闭，例如：孤立的拼写/空白/纯格式化调整、把一个逻辑改动拆成多个微 PR、未测试或无明确原因的依赖/Action 升级、重复修复、机械翻译。不确定时请先开 Issue。

### 改进与个人需求

- 如果需求来自 Tailscale、OpenWrt、LuCI 或其他外部工具，应优先在上游修复或提出。本仓库只负责打包和集成。
- 因个人需求产生的改进，在不改变默认行为、不影响现有用户的前提下**可以选择性接收**：必须是可选项、不硬编码第三方专用逻辑、有文档和测试，且维护成本合理。
- 我们不会为单个用户的环境修改默认行为，也不会承接本应属于上游的功能。如确需改动面向多数用户的默认行为，请先开 Issue 说明使用场景、影响人群和理由。

### Pull Request

修改 `install.sh`、`install_en.sh` 或安装/更新/卸载行为时，PR 提向 `develop`；小型文档/CI 改动可以提向 `main`，不确定时先提向 `main`，维护者可在 review 时调整 base 分支。**不要向 `feed` 分支提 PR**，该分支由 CI 强制覆盖。除非是上游版本更新，不要手动修改 `PKG_VERSION`/`PKG_HASH`。

每个 PR 只解决一件事，并说明：

1. 问题与复现方式
2. 改动内容与为什么这样修
3. 如何验证（命令、日志、设备或 CI 结果）
4. 兼容性影响（OpenWrt 22.03+、24.10 IPK、25.12 APK）

保持 diff 聚焦；修改 `install.sh` 时同步 `install_en.sh`；行为变化时同步中英文文档；不要提交 secrets 或签名私钥。

**AI 辅助贡献：** 允许使用 AI 工具，但你必须完全理解每一行改动、亲自验证，并能回应审阅问题。未经核验的 AI 补丁或模板化描述会被关闭。请在 PR 中简要说明是否使用 AI 以及你人工验证了什么。

### 允许维护者编辑

**提交 PR 时请开启 “Allow edits by maintainers”。** 这样维护者可以直接在你的分支上 rebase、解决冲突或做小修，而不必关闭 PR 再重建。作者署名会保留，必要时使用 `Co-authored-by`。

### Review 与 CI

合并前 `CI required` 必须全绿，它覆盖 workflow/lint、安装脚本测试、包元数据、docs、`x86_64` smoke 构建和产物质检。本地自检：

```sh
for f in install.sh install_en.sh package/tailscale/files/tailscale.init; do sh -n "$f"; done
for f in build_scripts/*.sh .github/scripts/*.sh; do bash -n "$f"; done
shellcheck -S error install.sh install_en.sh build_scripts/*.sh .github/scripts/*.sh package/tailscale/files/tailscale.init
```

维护者可能在合并前 rebase、force-push 或调整实现。Review 为尽力而为；低信号 PR 可能被直接关闭。

### 许可

仓库主体（脚本、CI、文档）采用 MIT 协议；`package/tailscale/` 遵循文件头声明的 BSD 3-Clause 协议，与上游 Tailscale 一致。贡献按对应协议授权。
