#!/usr/bin/env python3
from __future__ import annotations

import subprocess
import time
from urllib.parse import quote, urlencode


def open_notchflow(action: str, **params: object) -> None:
    query = urlencode({key: str(value) for key, value in params.items() if value is not None}, quote_via=quote)
    subprocess.run(["open", "-g", f"notchflow://workflow/{action}?{query}"], check=False)


def main() -> None:
    base = {
        "workflow_id": "example_workflow",
        "task_name": "示例 workflow",
    }
    open_notchflow("start", **base, message="开始执行", status="running")
    time.sleep(1.0)
    open_notchflow("update", **base, message="正在处理数据", progress=0.35, status="running")
    time.sleep(1.0)
    open_notchflow("update", **base, message="正在生成结果", progress=0.7, status="running")
    time.sleep(1.0)
    open_notchflow("success", **base, message="执行完成", progress=1, status="success")
    time.sleep(2.5)
    open_notchflow("failed", **base, message="示例失败状态", status="failed")
    time.sleep(2.0)
    open_notchflow("waiting", **base, message="等待人工处理", status="waiting")


if __name__ == "__main__":
    main()
