# NotchFlow 1.0.0 发布流程

第一版安装包产物是 `dist/NotchFlow-1.0.0.dmg`。用户打开 DMG 后，把 `NotchFlow.app` 拖到 `/Applications` 即可使用。

## 发布前验证

```bash
swift run NotchFlowTestRunner
swift build --product NotchFlow
```

## 生成 DMG

```bash
script/package_dmg.sh
```

脚本会执行 release 构建，生成 `.app`，写入 `CFBundleShortVersionString=1.0.0` 和 `CFBundleVersion=100`，用本机 ad-hoc 签名，并创建带 `/Applications` 快捷方式的 DMG。

## 安装验收

1. 打开 `dist/NotchFlow-1.0.0.dmg`。
2. 将 `NotchFlow.app` 拖入 `/Applications`。
3. 启动 App，菜单栏应出现 NotchFlow 图标。
4. 菜单里点「关于 NotchFlow」，确认版本、接口版本、inbox 路径和开机启动状态。
5. 如需随系统启动，在菜单里打开「开机自动启动」。

## 后续版本

发新版本时同时更新：

- `NotchFlowCore/ReleaseInfo.swift`
- `script/build_and_run.sh`
- `script/package_dmg.sh`
- 本文档中的 DMG 文件名和版本号

当前脚本是本机 ad-hoc 签名，适合自用和小范围内部分发。正式公开分发前，再接入 Developer ID 签名和 notarization。
