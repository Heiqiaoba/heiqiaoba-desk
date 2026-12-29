# HeiQiaoBa Desk

macOS 菜单栏常驻小工具：可自定义的定时提醒（默认喝水、休息眼睛）与随手记。

一个常驻菜单栏的纯图标原生应用，点击弹出面板查看提醒倒计时与随手记；数据只保存在本机，不上传。

## 状态

v1 进行中：已完成工单 [#2](https://github.com/Heiqiaoba/heiqiaoba-desk/issues/2)（菜单栏骨架、预设提醒项与倒计时、本地 JSON 存储）、[#3](https://github.com/Heiqiaoba/heiqiaoba-desk/issues/3)（到点评估、完成一次/喝了一杯与自定义毫升数、稍后提醒、完成事件持久化）、[#4](https://github.com/Heiqiaoba/heiqiaoba-desk/issues/4)（系统通知投递、点击定位与权限降级）与 [#5](https://github.com/Heiqiaoba/heiqiaoba-desk/issues/5)（暂停/恢复与提醒项管理）。其余工单见 GitHub Issues。

## 技术方向

- 原生 SwiftUI + AppKit 菜单栏应用（accessory，无 Dock 图标），SwiftPM 构建，无第三方依赖
- 纯 Swift 核心 `DeskCore`：领域模型、规则判定与读模型快照；时钟、日历与存储通过协议注入
- 本地存储 `DeskStorage.LocalJSONStore`：`~/Library/Application Support/HeiQiaoBa Desk/data.json`，原子替换写入，损坏文件先备份再降级
- 界面文案 `DeskLocalization`：简体中文（默认）与 English

## 开发与测试

本机仅安装 Command Line Tools（无完整 Xcode、无 Rust）。Swift 6.3.3 编译器自带的模块缓存路径不可写，直接 `swift build` 会失败，需要指定可写的 Clang 模块缓存并关闭 SwiftPM 沙盒：

```bash
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
swift build --disable-sandbox
swift test --disable-sandbox
```

`Package.swift` 已为测试目标显式加入 CLT 自带的 Swift Testing 框架搜索路径与运行库路径。

打包为最小 `.app` 并运行（ad-hoc 签名，带 bundle identifier 与 `LSUIElement`）：

```bash
./scripts/build-app-bundle.sh debug
open ".build/HeiQiaoBa Desk.app"
```
