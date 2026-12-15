# MIR2 客户端研究记录（阶段审计）

> 更新时间：2026-12-15  
> 仓库：`we309608566/cocos2dx_LegendOfMir_pc_mobile`  
> 分支：`master`  
> 本记录只记录已从当前仓库源码或 GitHub Actions 日志核实的内容；“发现问题”不代表已经修复。

## 1. 当前仓库状态

- 当前核查到的 master 提交：`620bdc4282b90487544191bb3d6202c6e3d0327f`。
- Android Actions run：`49287943374`，状态 `completed / failure`。
- 本轮没有提交客户端代码，也没有生成或验证 APK。
- 仓库树中尚未发现《问题修复手册》《成功经验手册》或既有 `markdown.md`；本文件用于先保存研究审计记录。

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
