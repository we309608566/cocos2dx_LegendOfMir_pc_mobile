# Android 服务端移植与 PC 管理 UI 保留方案

## 已确认的项目目标

本项目需要同时满足两个目标：

1. **Android 本机服务端**：将服务端业务能力移植到 Android APK 内运行，手机本身承担游戏服务器职责；客户端可通过本机回环地址连接本机服务端，不依赖外部 Windows/Linux 服务器。
2. **PC 服务器管理 UI 保留**：现有 PC 服务器程序、Windows 管理窗口、菜单、配置/状态/日志等功能不得删除或被 Android 版本替换。PC 构建仍应能够使用原有界面。

这不是把 Windows 窗口原样搬进 Android，而是保留 PC 专属 UI，并将其与跨平台服务端核心解耦。

## 当前仓库的服务端结构观察

目标仓库：`we309608566/cocos2dx_LegendOfMir_pc_mobile`

服务端相关路径：

- `server/Mir2Server/MirServerAPP/MirServer/code/`：Lua 服务端逻辑，包含 `Server.lua`、`DB/DBServer.lua`、`GCCenter/` 下角色、怪物、NPC、地图、AI、技能、物品和管理器代码。
- `server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODServer.*`：C++ socket 服务端封装。
- `ODClient.*`、`ODSocket.*`：连接、socket 和客户端会话基础设施。
- `SQLiter.*` 与内置 SQLite 源码：本地数据存储基础。
- `LogSystem.*`：日志基础设施。
- `runtime/Runtime_win32.cpp`、`runtime/SimulatorWindow.*`、`runtime/resource.h`：明显包含 Windows 专属运行时/模拟器窗口代码。
- `CocosCom.vcxproj`、`Mir2Server.sln`：现有 PC Visual Studio 工程；工程中存在 Windows 平台配置和硬编码的开发机 Cocos 路径，需清理构建依赖，但不能因此删掉 PC UI。

重要判断：这个仓库的 server 子项目不是单纯一套旧 M2 Win32 代码；它已经包含 Cocos C++ socket/SQLite 层和 Lua 服务端业务框架。移植必须先审计这套现有实现与客户端协议的实际对应关系，不应不加区分地把另一仓库的 GameSvr/DBSvr/LoginGate 全量复制进来，造成两套服务端架构并存。

## 双平台架构约束

### 共享服务端核心

优先复用并跨平台化以下能力：

- Lua 服务端业务与游戏规则；
- 客户端连接、消息收发、协议解析和会话管理；
- SQLite 持久化及数据访问；
- 角色、地图、怪物、NPC、AI、物品、技能等业务模块；
- 统一日志接口、配置读取和服务生命周期管理。

平台相关代码通过独立适配层隔离。不要在 Lua 业务中散布 Android/Windows 条件分支。

### PC 端

- 保留原有 `Mir2Server.sln` / `CocosCom.vcxproj` 入口及 Windows 管理 UI。
- 保留 Windows 窗口、菜单、模拟器窗口、状态显示、日志显示和 PC 管理操作。
- PC UI 调用共享服务端核心的统一管理接口。
- 允许重构 Windows 专属实现，但不得无故删除原有功能或资源。

### Android 端

- 共享核心编译进 Android 原生库（JNI/NDK），或以经验证可行的同进程模块加载方式运行。
- 使用 Android 兼容的 socket、线程、文件路径、SQLite 和日志实现。
- 服务端监听默认绑定本机回环地址，首轮本机客户端使用 loopback 连接；若以后允许局域网设备访问，必须由用户显式开启并有安全提示。
- Android 使用适合触屏的服务管理界面/状态页；它提供与 PC 管理 UI 对应的启动、停止、配置、状态、连接数、日志和错误查看能力，但不要求模拟 Win32 菜单外观。
- 处理 Android 后台运行限制、前台服务通知、进程生命周期、锁屏/省电和数据目录权限。不能假设普通后台线程能无限期存活。

## 实施顺序

1. **服务端现状审计**：逐文件分析 Lua 入口、消息 ID、客户端协议、ODServer/ODClient/ODSocket、SQLite schema、资源/配置加载和生命周期；确认当前服务端到底支持哪些登录/角色/地图功能。
2. **PC 基线保护**：记录 PC UI 的窗口、菜单、操作、配置、日志、资源和启动流程；建立 Windows 构建基线。任何共享层重构都要保证 PC UI 仍可构建和运行。
3. **共享核心抽离**：将业务逻辑与 Win32 窗口、WinSock 特有实现分离，统一服务生命周期、配置、日志、网络和数据库接口。
4. **Android 原生构建**：先构建 Android ABI 原生库并验证 socket/SQLite/Lua 初始化；再把服务端核心接入 Android app。
5. **本机闭环**：Android 内启动服务端 → 本机客户端登录 → 角色列表/创建 → 进入地图 → 移动/战斗 → SQLite 保存和重启恢复。
6. **双端回归**：每次改共享核心都验证 Android 构建和 PC 工程；PC UI 不得因 Android 适配而退化。

## 关键验收标准

- Android APK 中确实包含并加载服务端原生模块及 Lua 业务脚本。
- Android 服务端能在本机启动、监听、接收协议、处理业务、保存数据和正常停止。
- 客户端实际连接 Android 本机服务端，而非 Mock 或外部服务器。
- 登录、角色、地图、移动、怪物/战斗等业务逐项通过协议和数据验证。
- PC 原有服务器 UI、配置、状态、日志和管理操作仍然存在并能构建运行。
- 有明确的服务端版本、数据库迁移/备份方案和可追踪日志。

## 当前尚未完成的审计

- `Server.lua` 中监听端口 7991 的消息协议与当前客户端登录/游戏流程的完整对应关系。
- C++ `ODServer` 的监听线程、客户端存储池、断线清理和停止时线程退出安全性。
- `ODSocket` 的 Android 兼容性和消息分包/粘包处理。
- `DBServer.lua` 动态 SQL 拼接、事务、缓存一致性和输入安全。
- Lua 服务端脚本的完整加载入口、启动顺序、配置与数据表完整性。
- PC UI 的全部菜单命令、窗口消息、日志和状态管理与核心服务的调用关系。
- Android 后台常驻策略及前台服务集成。

本文记录目标和初步源码观察；不能视为已完成移植或已经通过构建/运行测试。
