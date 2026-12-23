# Bilingual UI with Simplified Chinese as the default

界面需要中英文切换，默认简体中文。由于 v1 采用原生 SwiftUI + AppKit，界面文案集中管理：中文为默认语言，English 作为可切换语言，切换即时生效并持久化用户选择。系统通知文案同样遵循当前界面语言与对应提醒项的自定义文案。不引入第三方本地化框架，避免为一个菜单栏小工具增加不必要的依赖。
