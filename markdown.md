# MIR2 客户端研究记录（阶段审计）

> 更新时间：2026-12-15（第二轮审计）  
> 仓库：`we309608566/cocos2dx_LegendOfMir_pc_mobile`  
> 分支：`master`  
> 本记录只记录已从当前仓库源码或 GitHub Actions 日志核实的内容；“发现问题”不代表已经修复。

## 1. 当前仓库状态

- 本轮审计开始时最新提交为 `3da32e9cabd4a03a3a05a2cf087773f04a5f8b7`（手册提交；实际 SHA 以 GitHub 为准）。
- 已存在 `docs/问题修复手册.md`、`docs/成功经验手册.md` 和本研究记录。
- 本轮只做源码核查和研究记录更新，没有修改客户端/服务端业务代码，没有生成或验证 APK。
- 最近已知 Android Actions run `49287943374` 对应旧提交 `620bdc4`，失败发生在 LuaJIT 依赖检查阶段；本轮未发现新代码构建结果。

## 2. 启动入口与登录

### 已确认

- `client/src/main.lua` 设置设计分辨率为 1024×768。
- 当前实际启动场景是 `test/ChooseScene.lua`。
- 正式资源加载场景 `scene.LoadResScene.lua` 的 require 仍被注释。
- `client/src/scene/LoginScene.lua` 中 `initMessageWindow()` 和 `showMessage()` 的函数定义位于块注释内。
- 同一文件的 `initUI()` 仍调用 `self:initMessageWindow()`；登录失败、连接超时路径仍调用 `self:showMessage()`。因此登录初始化/错误反馈路径存在明确的不一致。

### 待验证

- 正式启动入口切换前，必须验证配置读取、资源依赖、登录界面布局及登录场景切换。
- 登录消息窗口应恢复或替换为有效实现，并验证所有错误路径。

## 3. 异步资源加载链路

### 已确认

- `client/src/display/AsyncLoadFile.lua` 的主要实现被 `--[[ ... ]]` 块注释包围。
- `client/runtime-src/Classes/server/AsyncLoader.cpp` 和 `.h` 存在。
- Android 原生 Lua 绑定文件 `client/runtime-src/luaExtra/lua_cocos2dx_extratools.cpp` 的 `register_all_cocos2dx_extratools()` 没有注册 `AsyncLoader`。
- `AsyncLoader::launchLoad(const char* callback)` 需要回调名称参数；Lua 侧的历史调用约定需要逐处核对，不能假定接口匹配。
- `AsyncLoader.cpp` 的加载回调使用 Cocos TextureCache；plist 加载线程又访问 TextureCache、SpriteFrameCache 和 EventDispatcher。Cocos 对象操作的线程边界需要重新设计。
- 当前实现使用 detached thread，并以对象成员作为线程状态；析构/释放与线程生命周期需要重点处理。
- `getLoadingPercent()` 读取由异步路径更新的计数，现有同步保护不完整。

### 修复原则

1. 先定义唯一的 Lua/C++ 接口和资源任务状态机。
2. 后台线程只做允许在线程中执行的文件读取/解码工作；Cocos 对象缓存、SpriteFrame 注册和事件派发回到主线程。
3. 明确任务取消、失败、完成、对象销毁和回调失效行为。
4. 完成 Android 编译清单与 Lua 注册后，才恢复 Lua 调用。
5. 用真实资源任务验证进度、失败回调和场景切换，不能用硬编码百分比代替。

## 4. Android 构建阻塞

### 已确认

- 工作流文件：`.github/workflows/android-debug.yml`。
- 失败步骤：`Restore pinned Cocos2d-x 3.10 third-party dependencies`。
- 日志显示依赖仓库拉取和复制成功。
- `libluajit.a` 文件检查通过，随后 `luajit.h` 检查失败并退出。
- 后续 Java、Android SDK、NDK、Gradle、APK 步骤全部跳过。
- 当前日志只能证明该检查失败；尚未完成对 Cocos2d-x 3.10 全量源码及项目源文件中 LuaJIT 头文件引用的穷尽核验。

### 修复原则

- 不伪造 `luajit.h`。
- 先搜索引擎与项目实际 include/宏依赖，再决定应恢复正确依赖文件还是调整不正确的 CI 检查。
- 依赖检查修复后还需验证 Android.mk、NDK ABI 和原生模块编译。

## 5. 其他已记录的客户端问题（待修复）

- 地图每个格子存放 Actor 数组；范围查询、按层枚举等部分代码曾将格子数组当作单个 Actor 使用。必须保留 array-per-tile 设计并统一访问方式。
- 地图对象删除/移动路径存在 nil 防护及状态一致性待核查点。
- A* 已发现边界判断、开放列表排序依据、对角线穿角等问题；不要把“open_list 空队列访问”误报为缺陷，因为主循环已有空队列退出判断。
- `Actor:runTo()` 的寻路调用被关闭；`AutoFindPath` 路径重规划需要检查旧路径清理。
- `ControlLayer` 触摸处理尚未接通完整地图移动。
- Socket 接收端需要处理 TCP partial read、消息长度上限及缓冲区数组释放方式；协议字节序和调用线程仍需结合完整协议验证。
- 角色删除 UI/请求/数据刷新流程尚未闭环。

## 6. 当前阶段优先级

1. 恢复并修正登录场景初始化与错误反馈，明确正式启动链路。
2. 设计并实现安全的异步资源加载器，统一 Lua/C++ API、绑定、编译清单和线程边界。
3. 依据源码真实引用修正 LuaJIT 依赖恢复步骤。
4. 修复地图对象数组访问、寻路重规划与触摸移动。
5. 修复 Socket 完整收包和消息生命周期。
6. 逐模块做静态检查、自动化/可执行验证；阶段目标全部达标后再进行一次正式 APK 构建和实机验证。

## 7. 审计状态定义

- **已读/定位**：已读取相关源码或日志。
- **已分析**：已形成可由代码依据支持的原因判断。
- **已修改**：仓库中已存在对应修改提交。
- **已验证**：有明确测试结果或构建结果支持。
- **待实机验证**：代码/构建通过，但尚无真实设备运行证据。

本记录中列为“已确认”的问题均尚未因此自动变成“已修改”或“已验证”。


## 8. 第二轮审计补充：客户端网络与异步加载器细节

### ODClient 收包实现（已读取完整函数）

文件：`client/runtime-src/Classes/ODClient.cpp`

- `listenBackFunc()` 对 4 字节消息头仅调用一次 `Recv()`，没有循环补齐剩余字节。
- 解析出 `msgLen` 后未检查负数、零值或最大长度。
- 消息体仅调用一次 `Recv(msgBuf, msgLen, 0)`，没有核对实际接收长度；短读时仍继续入队。
- 分配使用 `new char[msgLen]`，释放使用 `delete msgBuf`，应检查并修正为数组释放语义，或改用 RAII 容器。
- 接收线程使用 detached thread；`clean()` 会关闭 socket 并重置成员，但未展示线程 join/退出同步，析构与断线清理需要进一步审计。
- `getNewMessage()` 返回 vector 内部 string 的 `c_str()`，`popMessage()` 会 erase 首元素；调用方必须保证取指针到消费完成期间不会发生使其失效的容器修改，并核对跨线程锁保护。

结论：目前不能把客户端 TCP 消息链路认定为可靠。需要先确定消息帧格式、字节序、最大帧长和线程模型，再实现完整收包与消息所有权。

## 9. 第二轮审计补充：AsyncLoader 接口与线程生命周期

文件：`client/runtime-src/Classes/server/AsyncLoader.cpp`

- `launchLoad(const char* callback)` 必须接收回调事件名称。
- Lua 异步加载模块当前仍被块注释包围；其中调用形式为 `thread:launchLoad()`，与 C++ 函数签名不一致。
- Android.mk 的当前源文件列表没有 `Classes/server/AsyncLoader.cpp`。
- `register_all_cocos2dx_extratools()` 没有注册 AsyncLoader 类。
- `loadingCallBack()` 在贴图回调完成后启动 detached plist 线程；该线程直接访问 TextureCache、SpriteFrameCache、EventDispatcher。
- `m_isLoading` 在 plist 线程完成前就可能被置为 false，`release()` 因而可能提前清空线程正在读取的资源列表。
- `release()` 在加载中直接 return；析构函数为空，没有 join/cancel 生命周期保护。
- 图片回调计数、plist 计数、加载标记跨线程读写，当前同步策略不完整；空纹理也没有足够的失败路径处理。

结论：此实现不适合直接“解开 Lua 注释 + 加入 Android.mk”。应重构为明确任务状态机，并确保 Cocos 对象相关操作在主线程执行。

## 10. 服务端范围重新核对

仓库已有服务端方案文档，且服务端结构不同于经典 VC6 M2 多进程工程：

- `server/Mir2Server/MirServerAPP/MirServer/code/`：Lua 服务端业务。
- `server/Mir2Server/MirServerAPP/MirServer/res/`：游戏配置和资源。
- `server/Mir2Server/MirServerAPP/MirServer/SQLite/`：SQLite 数据目录（需进一步核实实际数据库文件是否齐全）。
- `server/Mir2Server/Mir2ServerProject/CocosCom/`：Cocos 3.13 原生模块，含网络、SQLite、Lua VM/绑定等基础能力。
- `server/Mir2Server/Mir2ServerProject/Mir2Server/`：Windows Forms 管理 UI。

已有文档：
- `server/ANDROID_PORT_PLAN.md`：Android 服务端完整业务移植方案。
- `server/ANDROID_SERVER_PORT_PLAN.md`：Android 本机服务端与 PC 管理 UI 保留方案。
- `server/UI_PORT_INVENTORY.md`：PC 服务端管理 UI 清点。

本轮只读取这些方案文档和服务端目录说明，尚未逐文件完成 Server.lua、ODServer、DBServer、SQLite schema 与客户端协议对应关系的源码审计。不能声称服务端已能在 Android 启动。

## 11. 更新后的实际状态与优先顺序

### 已完成（文档层面）
- 建立问题修复手册、成功经验手册和阶段研究审计记录。
- 第二轮进一步读取 ODClient 完整收包逻辑、AsyncLoader 实现、Android.mk 与 Lua 绑定注册入口。
- 找到服务端现有移植方案与 UI 清点文档，明确 PC 管理 UI 保留也是目标约束。

### 尚未完成（代码/运行层面）
- 登录入口和消息窗口修复。
- AsyncLoader 安全重构及 Lua/C++ 接口接通。
- LuaJIT 依赖检查核实与 Android 原生构建。
- 地图范围查询、寻路和触摸移动修复。
- TCP 收包和消息内存/线程生命周期修复。
- 服务端 Lua 入口、ODServer、数据库、协议及 PC 管理 UI 的逐项审计。
- Android 服务端集成、PC 工程构建回归、APK 构建和真机验证。

### 当前优先建议
1. 先修复客户端网络帧接收和消息生命周期设计，同时对照服务端实际协议，避免客户端先改出不兼容协议。
2. 再重构 AsyncLoader 的主/后台线程职责、取消/完成状态和 Lua 绑定。
3. 并行深入审计服务端 Server.lua、ODServer、DBServer 与 SQLite 数据库，确定本机服务端最小闭环。
4. 登录、资源、地图、移动、服务端协议闭环完成后，再做一次正式构建；不以频繁构建代替代码审计。
