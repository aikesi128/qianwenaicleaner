# iOS 原生清理 App 可行方案（HelloWorld）

> 基于竞品大纲，面向 [HelloWorld](../HelloWorld/) 空工程的落地实施方案。  
> 目标：最快速度实现、功能观感接近 AI Cleaner。  
> 约束：纯代码（SwiftUI），不使用 XIB/Storyboard。

## 技术选型

- UI：SwiftUI（`@main` 入口）
- 最低系统：与工程一致（当前工程为 iOS 26 SDK 模板）
- 算法：本地轻量（MD5/aHash/拉普拉斯），不上 Core ML / 云端
- 依赖：仅系统框架（Photos、Contacts、EventKit、LocalAuthentication、CryptoKit、AVFoundation）
- 首版不做：邮箱清理、假加速、广告 SDK

## iOS 边界

| 竞品能力 | 本方案 |
|---|---|
| 清系统/其它 App 缓存 | 不做；首页「可释放」= 可删媒体/联系人/日程估算 |
| 相册智能清理 | 截图/大视频/重复/相似/模糊 + 滑动 + 压缩 |
| 联系人 / 过期日历 | 做 |
| 保险箱 | PIN + Face ID + 沙盒加密 |
| 充电动画 | 应用内全屏（无法接管系统充电页） |
| Widget | 主 App 内深链 + 扩展代码（需在 Xcode 加 Widget Target） |

## 信息架构（4 Tab）

1. 首页 — 空间环 + 一键扫描 + 分类入口  
2. 清理 — 相册子模块  
3. 整理 — 联系人、过期日程  
4. 我的 — 保险箱、充电动画、权限与关于  

## 分期

- **P0** 骨架：入口、Tab、权限、首页  
- **P1** 截图 / 大视频 / 重复图 + 删除闭环  
- **P2** 相似 / 模糊 / 滑动 / 照片压缩  
- **P3** 联系人 / 日历 / 保险箱  
- **P4** 视频压缩、充电动画、Widget 说明与深链  

详见 Cursor 计划文件与本仓库代码目录 `HelloWorld/HelloWorld/`。
