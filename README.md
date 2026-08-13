# NotchFlow

NotchFlow 是独立 macOS 菜单栏 App，用文件 inbox 接收 workflow 状态事件，并在屏幕顶部显示刘海融合风格状态面板。App 也提供本机订阅到期记录窗口。`notchflow://` URL Scheme 仅保留为手动调试入口。

## 运行

第一版安装包可用 `script/package_dmg.sh` 生成，产物为 `dist/NotchFlow-1.0.0.dmg`。发布流程见 [docs/release.md](docs/release.md)。

双击启动：

```text
/Users/dasheng/Desktop/NotchFlow/NotchFlow.app
```

如果还没有这个 App，先构建一次：

```bash
./script/build_and_run.sh
```

脚本会构建 SwiftPM target，生成项目根目录下的 `NotchFlow.app`，注册 `notchflow://` URL Scheme，并以前台 app bundle 方式启动。App 使用 `.accessory`，不会显示在 Dock。

App 不接管任何业务项目，也不会写 `launchctl setenv`。后续任何 workflow 系统要接入，优先使用文件 inbox；完整接口规范见 [docs/interface_spec.md](docs/interface_spec.md)。

## 手动触发

以下 URL Scheme 只用于手动调试。后台 workflow 主链路应使用文件 inbox。

```bash
open -g "notchflow://workflow/start?workflow_id=test&task_name=猫超资金表&message=开始执行&status=running"
open -g "notchflow://workflow/update?workflow_id=test&task_name=猫超资金表&message=正在读取推广账户余额&progress=0.35&status=running"
open -g "notchflow://workflow/success?workflow_id=test&task_name=猫超资金表&message=执行完成&progress=1&status=success"
```

也可以运行：

```bash
python3 python/example_trigger.py
```

## 行为

- `start` / `update`：展开，显示 running，绿色流动光效。
- 多个 workflow 同时运行时，按 `workflow_id` 分开显示在同一个顶部面板里。
- 面板最多显示 4 个 workflow，更多任务显示 `+N 个 workflow`。
- 排序优先级：`failed`、`waiting`、`success`、`running`，同状态按最近更新时间靠前。
- `success`：显示完成，2 秒后从面板移除；如果没有其他 workflow，面板收起。
- `failed`：显示失败，保持展开。
- `waiting`：显示等待人工处理，保持展开。
- running 如果 10 分钟没有收到任何新事件，会按单个 workflow 自动移除，避免自动化异常退出后一直挂着。

`~/Library/Application Support/NotchFlow/status.json` 和 `history.json` 只作为缓存和调试文件，不参与触发，不做轮询。

## 自动化列表

菜单栏点「自动化列表」会打开一个独立窗口（不进入顶部刘海面板），按分组只读展示本机自动化任务，可点「刷新」重新读取。**纯只读，不会 load/unload/start/stop/删除任何任务。**

- **定时任务（Hermes Cron）**：读取 `~/.hermes/cron/jobs.json`（若存在 `hermescron` 命令则优先用其 `list`，否则回退到 `hermes cron list`）。显示任务名、`M H D * *` 转成的友好调度（如 `1号 09:00`）、启用/暂停状态。
- **macOS launchd 服务**：合并 `launchctl list`（取实时 PID/状态）与 `~/Library/LaunchAgents`、`/Library/LaunchAgents`、`/Library/LaunchDaemons` 下的 plist，按调度自动分到「基础设施 / 每日定时 / 每周·每月」三组。

截图里的中文说明（如「代理客户端」）在 plist 里并不存在，是 `NotchFlow/CuratedAutomationCatalog.swift` 里维护的内置说明表，叠加到实时解析结果上；未收录的服务按 Label 显示、无说明。

## 订阅记录

菜单栏点「订阅记录」会打开独立窗口，用于登记软件、AI 工具、VPN 和会员服务的到期日期。支持新增、编辑、删除确认、搜索、状态筛选和排序；首页显示全部订阅、7 天内到期和已过期数量。

剩余天数按本机日历日期自动计算。订阅数据只保存在本机 SQLite 数据库：

```text
~/Library/Application Support/NotchFlow/subscriptions.sqlite
```

第一版不包含通知、支出统计或导入导出。

## 关于与启动项

菜单栏点「关于 NotchFlow」可查看版本、接口版本、App 路径、inbox 路径、活性锁路径和当前监听状态。

「开机自动启动」使用 macOS 原生登录项，只控制 NotchFlow App 自身是否随登录启动；不会写 `launchctl setenv`，也不会改变任何 workflow 或 launchd 定时任务的环境变量。

## 开发验证

```bash
swift run NotchFlowTestRunner
swift build --product NotchFlow
./script/build_and_run.sh --verify
```
