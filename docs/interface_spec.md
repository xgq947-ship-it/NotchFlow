# NotchFlow 接口规范

## 结论

NotchFlow 当前推荐的 workflow 状态上报接口是文件 inbox。

`notchflow://` URL Scheme 仍可用，但只建议用于手动调试，不建议作为后台 workflow 主链路。原因是 URL Scheme 需要经过 macOS `open`，有激活 App 或抢焦点风险；文件 inbox 是纯文件投递，不启动 App、不激活 App、不影响 workflow 主流程。

## 主接口：文件 inbox

App 监听目录：

```text
~/Library/Application Support/NotchFlow/inbox/
```

投递规则：

- 每个事件写一个 `.json` 文件。
- 文件名建议使用时间戳 + pid + 序号，保证字典序接近事件顺序。
- workflow 侧先写 `.tmp`，再用原子 rename / replace 改成 `.json`。
- App 只消费 `.json`，跳过半成品 `.tmp`。
- App 读取后会删除文件。
- 坏 JSON 也会被删除，避免反复重试。

App 侧消费机制：以 kqueue（文件系统事件）监听 inbox 目录，原子 rename 投递后近乎即时消费；另有低频兜底轮询覆盖偶发漏报。因此 workflow 侧无需关心投递延迟，按上面的原子写入规则投递即可。

## App 活性判断

App 运行时持有 flock 锁：

```text
~/Library/Application Support/NotchFlow/runtime.lock
```

workflow 侧应使用非阻塞 flock 试锁：

- 锁不上：NotchFlow App 正在运行，可以写入 inbox。
- 锁得上：App 没运行，释放锁后直接 no-op。
- 锁文件不存在：App 没运行或未初始化，直接 no-op。

约束：

- 不要为了上报去启动 NotchFlow。
- 不要调用 `open notchflow://...` 作为后台主链路。
- NotchFlow 不能成为 workflow 硬依赖；任何上报异常必须吞掉。
- dry-run 下不应发送真实 NotchFlow 事件。

## 事件 JSON

字段使用 camelCase。

示例：

```json
{
  "workflowId": "tmcs_xp_workorder_watch",
  "taskName": "猫超工单预警",
  "message": "正在拉取 XP 工单数量",
  "progress": 0.35,
  "status": "running",
  "updatedAt": "2026-06-18T10:00:00Z"
}
```

必填字段：

| 字段 | 类型 | 说明 |
|---|---|---|
| `workflowId` | string | 稳定 workflow 标识。同一个 `workflowId` 的后续事件会覆盖更新同一行。 |
| `taskName` | string | 展示名称。 |
| `message` | string | 展示消息。 |
| `status` | string | 状态枚举。 |
| `updatedAt` | string | ISO8601 时间。 |

可选字段：

| 字段 | 类型 | 说明 |
|---|---|---|
| `progress` | number | 进度，建议范围 `0.0` 到 `1.0`。 |

`status` 允许值：

| 值 | 说明 |
|---|---|
| `idle` | 移除对应 workflow。 |
| `running` | 正在执行。 |
| `success` | 执行成功。 |
| `failed` | 执行失败。 |
| `waiting` | 等待人工处理。 |

`updatedAt` 使用 ISO8601。App 同时兼容带毫秒和不带毫秒：

```text
2026-06-18T10:00:00Z
2026-06-18T10:00:00.123Z
```

Python 推荐写法：

```python
from datetime import datetime, timezone

updated_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
```

## 展示生命周期

- `running`：显示；10 分钟没有收到同一 `workflowId` 的新事件会自动移除。
- `success`：显示完成；约 3.5 秒后移除。
- `failed`：保持显示。
- `waiting`：保持显示。
- `idle`：立即移除对应 workflow。

多个 workflow 可同时显示。同一个 `workflowId` 会更新已有行，不会新建重复行。

## Python 最小投递示例

```python
from __future__ import annotations

import fcntl
import json
import os
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

BASE_DIR = Path.home() / "Library" / "Application Support" / "NotchFlow"
INBOX_DIR = BASE_DIR / "inbox"
LOCK_FILE = BASE_DIR / "runtime.lock"


def notchflow_app_running() -> bool:
    try:
        fd = os.open(str(LOCK_FILE), os.O_RDWR)
    except OSError:
        return False
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return True
    else:
        fcntl.flock(fd, fcntl.LOCK_UN)
        return False
    finally:
        os.close(fd)


def emit_notchflow_event(event: dict, *, dry_run: bool = False) -> None:
    if dry_run:
        return
    try:
        if not notchflow_app_running():
            return
        INBOX_DIR.mkdir(parents=True, exist_ok=True)
        name = f"{int(time.time() * 1000):013d}-{os.getpid()}.json"
        target = INBOX_DIR / name
        fd, tmp_path = tempfile.mkstemp(dir=str(INBOX_DIR), suffix=".tmp")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump(event, handle, ensure_ascii=False)
            os.replace(tmp_path, target)
        except Exception:
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
            raise
    except Exception:
        return


emit_notchflow_event(
    {
        "workflowId": "example_workflow",
        "taskName": "示例 workflow",
        "message": "开始执行",
        "status": "running",
        "updatedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
)
```

## 调试接口：URL Scheme

URL Scheme 格式：

```text
notchflow://workflow/<action>?workflow_id=...&task_name=...&message=...&progress=...&status=...
```

`action` 支持：

| action | 默认 status |
|---|---|
| `start` | `running` |
| `update` | `running` |
| `success` | `success` |
| `failed` | `failed` |
| `waiting` | `waiting` |

URL 参数使用 snake_case：

- `workflow_id`
- `task_name`
- `message`
- `progress`
- `status`

示例：

```bash
open -g "notchflow://workflow/start?workflow_id=test&task_name=猫超工单预警&message=开始执行&status=running"
```

注意：URL Scheme 只适合手动调试。后台 workflow 主链路应使用文件 inbox。

## 缓存文件

NotchFlow 会写以下缓存文件，供调试和状态恢复查看：

```text
~/Library/Application Support/NotchFlow/status.json
~/Library/Application Support/NotchFlow/history.json
```

这些文件不是触发入口。外部 workflow 不应通过修改它们来上报事件。
