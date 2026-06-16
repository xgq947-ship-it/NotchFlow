# NotchFlow

NotchFlow 是独立 macOS 菜单栏 App，用 `notchflow://` URL Scheme 接收 workflow 状态事件，并在屏幕顶部显示刘海融合风格状态面板。

## 运行

双击启动：

```text
/Users/dasheng/Desktop/NotchFlow/NotchFlow.app
```

如果还没有这个 App，先构建一次：

```bash
./script/build_and_run.sh
```

脚本会构建 SwiftPM target，生成项目根目录下的 `NotchFlow.app`，注册 `notchflow://` URL Scheme，并以前台 app bundle 方式启动。App 使用 `.accessory`，不会显示在 Dock。

App 启动时会执行：

```bash
launchctl setenv NOTCHFLOW_ENABLED 1
```

App 退出时会执行：

```bash
launchctl unsetenv NOTCHFLOW_ENABLED
```

已经打开的终端窗口可能不会自动继承新变量；新开的终端或由登录会话启动的进程会更稳。

## 手动触发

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

## 开发验证

```bash
swift run NotchFlowTestRunner
swift build --product NotchFlow
./script/build_and_run.sh --verify
```
