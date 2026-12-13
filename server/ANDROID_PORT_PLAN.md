# Android 服务端完整业务移植方案

目标：将本仓库现有 `server/Mir2Server/MirServerAPP/MirServer` 服务端业务完整运行在 Android 设备上。Android 设备本身提供服务，不依赖外部 Windows/Linux 服务器。

## 1. 源码审计结论

本仓库的 `server` 不是经典 VC6 `LegendOfMir2_Server/GameSvr` 的 M2 工程，而是另一套 Cocos2d-x + Lua 服务端：

- `MirServerAPP/MirServer/code`：Lua 服务端业务。
- `MirServerAPP/MirServer/res`：地图、怪物、角色、装备、技能等配置。
- `MirServerAPP/MirServer/SQLite`：SQLite 数据目录。
- `MirServerProject/Mir2Server`：Windows Forms/.NET Framework 4.5.2 管理宿主。
- `MirServerProject/CocosCom`：Cocos2d-x 3.13 Windows 原生 DLL，提供 Lua VM、Lua/C++ 绑定、socket、SQLite 和地图扩展。

因此，移植对象应以本仓库的 MirServerAPP 为主，不能把它与经典 VC M2 源码混为一套。

## 2. Android 目标架构

APK 内集成 Server Runtime：
- 独立服务端 Lua VM，与客户端 Lua VM 隔离，避免全局变量、模块缓存和定时器污染。
- 复用服务端 Lua 业务脚本和配置表。
- Android NDK 原生桥接：socket、SQLite、地图/碰撞、计时器、日志。
- 服务端使用独立工作线程和固定 tick，不依赖 OpenGL、渲染帧或 Cocos Director。
- 客户端通过 loopback 本机 socket 接入；保留可选 LAN 监听，方便后续局域网设备连接。
- SQLite 数据库放在 Android 私有可写目录；首次运行从 APK 资源初始化。
- Android 前后台切换、进程退出和数据保存必须有明确生命周期管理。

## 3. 完整业务范围

### 登录与角色
账号校验、重复登录、会话管理、角色列表、创建角色、角色数据加载、进入世界、退出、断线回收和状态保存。

### 游戏世界
地图加载、地图碰撞、坐标与方向规则；玩家走路/跑步验证和视野广播；怪物刷新与 AI；NPC、传送点、地图事件；角色属性、等级、经验、金币、HP/MP；技能、伤害、BUFF；掉落、拾取、背包、装备、物品使用和持久化。

### 数据和运维
SQLite 初始化/迁移/备份；账号、角色、物品、装备、技能数据一致性；日志、错误诊断、服务状态和安全关闭。Windows Forms 管理 UI 不必原样搬到 Android，但必要的数据管理能力要提供 Android 调试面板或本地管理接口。

## 4. 可复用与必须适配

优先复用：
- `code/GCCenter` 的登录、角色、地图、物品、技能、怪物和消息业务 Lua。
- `code/DB` 的数据访问层设计（需要修复 SQL 安全问题）。
- `res/conf` 的地图、怪物、NPC、装备、技能等配置数据。
- `SQLite` 数据文件（先检查是否真实存在及完整性）。

必须适配/重写：
- .NET WinForms 宿主：Android 不支持，移除运行时依赖。
- `CocosCom.dll`：Windows DLL 不能装入 Android；从源代码编译 Android NDK 原生库，或拆分为独立 Lua VM + native bridge。
- Cocos2d-x 3.13 Windows 工程：需适配客户端 Android 引擎版本，不能直接照搬 VS 项目。
- `ODSocket`：使用 Android/Linux POSIX socket，修复 TCP 半包/粘包、断线、超时、并发和资源释放。
- `SQLiter`：使用 Android SQLite，数据库放到私有可写目录。
- `API.cpp`：移除 Win32 Console、DLL 导出、Windows 路径和 UI 依赖。
- 日志：改为 Android logcat + 私有目录滚动日志。

## 5. 静态审计发现的高风险问题

1. `Server.lua` 依赖 Cocos scheduler 更新连接，必须改成独立服务端循环。
2. `ODServer.cpp` 使用 detach 监听线程，停止和 join 生命周期不完整。
3. `ODClient.cpp` 收包存在内存管理风险，且 TCP Recv 不保证一次读满指定长度；需采用有长度上限的增量帧解析。
4. `ODClient::send` 分开发送头和消息体，并发时可能帧交错；需发送队列或互斥。
5. `Server.lua` 使用 `StringToTable` 将网络数据当 Lua 代码执行，有远程代码执行风险；应改安全序列化协议，迁移期间仅允许 loopback 并限制输入长度/消息类型。
6. `DBServer.lua` 拼接 SQL，需改参数化语句和事务。
7. `main.lua` 异常处理写死 `D:/mfc_log.txt`，Android 上不可用。
8. `GCCenter.initMap` 地图加载完成后才启动网络/DB，必须保留并测试初始化时序。
9. 地图更新和 TimerManager 依赖 Director 调度，需明确固定 tick、时间步长和线程归属。
10. `SQLiter::initSql` 通过 Cocos FileUtils 找数据库，需先把数据库初始化到 Android 私有可写路径。

## 6. 交付阶段和验收

A. Android Server Runtime：独立 Lua VM 启动/停止；NDK socket、SQLite bridge 构建；脚本、配置可加载；日志可查。

B. 最小闭环：配置/地图/SQLite 初始化；本机客户端连接；登录 → 角色列表 → 创建角色 → 进入地图；重启后角色数据仍存在。

C. 核心玩法：走路/跑步、障碍判定、视野广播、怪物刷新/AI/战斗、技能、物品、装备、拾取、NPC/传送；断线重连和数据一致性。

D. 完整验收：对照服务端 Lua 模块和配置逐项验收；长时间运行、内存/线程/数据库测试；APK 必须包含 Android ABI 原生库、服务端脚本、配置和数据库初始化资源。

## 7. 引擎版本边界

服务端 `CocosCom.vcxproj` 引用开发者本机 Cocos2d-x 3.13 绝对路径；客户端此前审计的引擎版本为 3.10。不能把两套 Cocos 引擎重复链接进一个 APK，否则可能产生重复 Director/Lua/Cocos 单例和符号冲突。应拆出无渲染依赖的服务端运行时，尽量复用客户端基础库，但服务端 Lua VM 仍独立。

## 8. 当前状态

以上是源码静态审计和实施蓝图，不代表 Android 服务端已经编译或运行。后续以原有 Lua 业务和协议为准逐项移植，不以端口监听成功或能进地图代替完整业务验收。
