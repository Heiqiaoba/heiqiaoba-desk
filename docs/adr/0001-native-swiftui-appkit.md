# Native SwiftUI + AppKit for the menu bar app

`README.md` 初步建议 Tauri + React，但本机只有 Swift 6.3.3 与 Command Line Tools，没有 Rust 工具链也没有完整 Xcode，Tauri 无法直接构建。v1 决定采用原生 SwiftUI + AppKit 的菜单栏常驻应用，用 SwiftPM 构建：菜单栏、系统通知与权限都是原生一等公民，无额外运行时依赖，且本机立即可编译。代价是放弃 Web 前端生态与跨端复用，但本应用定位就是 macOS 桌面小工具，跨端不是目标。
