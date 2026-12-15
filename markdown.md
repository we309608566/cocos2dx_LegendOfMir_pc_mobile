# MIR2 客户端研究记录（阶段审计）

> 更新时间：2026-12-15（第四轮审计）  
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


## 12. 第三轮审计：服务端连接队列和消息分发发现明确逻辑缺陷

### S-001 / P-009：Server:start() 会额外弹出并丢弃一个连接

文件：`server/Mir2Server/MirServerAPP/MirServer/code/Server.lua`

- `Server:start()` 调用 `self.server:listen(true)` 后，紧接着无条件调用 `self.server:popBackClient()`。
- 正常情况下监听线程可能已经把新连接放入队列；此处弹出的 client 没有加入 `clientGroups`，也没有启动 `client:listen()`，连接对象会被丢弃。
- 该语句应被重点核对并移除或改为正确的连接队列处理，不能在启动函数里消费连接队列。

状态：源码已定位，未修改。

### S-002 / P-010：Server:readMsg() 没有消费消息，可能无限循环

文件：`server/Mir2Server/MirServerAPP/MirServer/code/Server.lua`

- `Server:readMsg(client)` 在 `while client:hasNewMessage() do` 循环中调用 `getNewMessage()` 并分发。
- 当前函数体没有调用 `client:popMessage()`。
- 服务端 C++ `ODClient::getNewMessage()` 返回当前 vector 首元素指针，但没有推进索引；`popMessage()` 才会删除首元素。
- 因此当队列非空时，Lua 层成功处理消息后仍会看到同一条消息，while 条件持续为真，存在重复处理/无限循环风险。
- 若 `onDataFunc` 返回 false，当前实现还递归调用 `readMsg(client)`，进一步放大栈增长风险。

修复要求：明确消息所有权和消费语义；每条消息只解析、分发、消费一次；非法消息也必须有确定的丢弃/错误策略；避免递归读取队列。

状态：源码已定位，未修改。

### S-003 / P-011：ODServer 监听线程和清理生命周期不安全

文件：`server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODServer.cpp`

- `listen(true)` 创建 detached 监听线程。
- `clean()` 关闭监听 socket、设置 `m_isListening=false`，随后立即 delete client storage 并清空队列。
- 没有 join 监听线程，也没有等待 accept/队列访问退出；线程可能仍在访问对象成员。
- `listenBackFunc()` 在 accept 返回空指针时直接 return，没有统一重置监听状态。
- `popBackClient()` 读取/弹出 vector 时没有加锁，而监听线程写入时使用 mutex；存在并发访问风险。
- `m_isListening` 跨线程读写也需要原子或锁保护。

修复要求：改为可停止、可 join 的线程；关闭 socket 唤醒 accept；统一状态同步；队列的 push/pop/clear 均受同一把锁保护；先停止并 join，再释放 client 对象。

状态：源码已定位，未修改。

## 13. 第三轮审计：数据库风险与部署文件核查

### P-012：Lua DBServer 动态拼接 SQL

文件：`server/Mir2Server/MirServerAPP/MirServer/code/DB/DBServer.lua`

- `select/update/insert` 通过字符串拼接生成 SQL。
- `tableToSqlFormatEx()` 将字符串直接放入单引号，没有完整转义规则。
- `tablename`、字段名、条件和值均来自 Lua 参数，需确认调用端是否完全可信。
- 这存在 SQL 注入、引号破坏语句和数据格式错误风险。
- 缓存 SQL 通过分号拼接批量执行；失败时缓存被清空，可能丢失未成功执行的语句。

修复要求：使用 SQLite prepared statements 和参数绑定；表名/列名使用 schema 白名单；事务失败 rollback；明确缓存批次失败后的重试/保留策略。

状态：源码已定位，未修改。

### P-013：SQLiter 事务和错误处理不完整

文件：`server/Mir2Server/Mir2ServerProject/CocosCom/Classes/SQLiter.cpp`

- `exec()` 开始事务后执行 SQL，无论执行成功与否都尝试 COMMIT，没有失败 rollback。
- `getTable()` 没有在失败路径上完整处理 sqlite3_get_table 返回值和结果内存。
- `insert()` 对 SQL 字符串做简单拆分生成参数，逗号/引号/嵌套表达式可能破坏解析；prepare/bind 的返回值也没有完整检查。
- `initSql()` 在打开失败路径记录错误后没有明确关闭可能已创建的 sqlite handle。
- `close()` 关闭连接但没有看到将成员指针置空或完整析构/重复关闭保护。

修复要求：统一 RAII 管理 sqlite3/sqlite3_stmt；所有 sqlite API 检查返回码；事务失败 rollback；插入接口改为结构化参数，不解析拼接后的 SQL 字符串。

状态：源码已定位，未修改。

### 数据库文件核查边界

递归仓库树只显示 `server/Mir2Server/MirServerAPP/MirServer/SQLite/Mir2` 和 `CocosCom/SQLite/Mir2` 目录项，没有看到目录内受 Git 跟踪的数据库文件。需要进一步核对是否通过安装包/外部资源/首次启动脚本提供数据库；目前不能认定 SQLite 初始库已随仓库完整提供。

## 14. 服务端阶段结论

本轮已经从“架构目录清点”进入服务端核心源码审计，确认至少存在连接队列误弹出、消息不消费、监听线程停止不同步和 SQL 构造风险。以上均为静态源码结论，不是运行复现结果。

下一步应优先修复消息消费语义与连接队列，再修复 ODServer 可停止线程和网络收发；数据库接口随后改为参数化 SQL。任何修复都要同时回归 PC 管理端和未来 Android 本机服务端。


## 15. 第四轮复核：更正消息消费结论，并发现服务端收包缓冲区缺陷

### 重要更正：Server:readMsg() 并非完全没有消费消息

复核文件：
- `server/Mir2Server/MirServerAPP/MirServer/code/Server.lua`
- `server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODClient.cpp`
- `server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODClient.h`

上一轮将 `Server:readMsg()` 没有调用 `popMessage()` 判断为消息不消费，这个结论不准确，现予以更正：

- 该版本的 `ODClient` 没有 `popMessage()` 方法。
- `getNewMessage()` 会在返回当前消息后递增 `m_currMsgIndex`。
- 因此 Lua 层每次读取后，C++ 游标会前进；不能据此断言同一消息会无限重复处理。
- 但 `m_msgVec` 从未按已消费游标清理，消息字符串会持续留在 vector 中，形成长期运行的内存增长风险。
- `readMsg()` 对无效消息采用递归调用，而不是继续当前循环；连续无效消息可能造成不必要的递归栈增长。应改为迭代消费并明确错误消息策略。

### P-014：ODClient 收包缓冲区未保证 NUL 终止，且存在越界读取风险

文件：`server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODClient.cpp`

- `recvMsgContent()` 分配 `new char[m_recvMsgHeadLength]`，只按长度接收字节，没有额外分配终止符空间，也没有显式写入 `'\\0'`。
- 随后 `m_msgVec.push_back(msgBuf)` 将 `char*` 隐式转换为 `std::string`，该构造方式依赖 NUL 终止。
- 若网络消息长度内没有 NUL，字符串构造可能继续扫描分配区间之外的内存。
- `recvMsgContent()` 只调用一次 `Recv()`，即使返回正数但小于 `m_recvMsgHeadLength`，也会把不完整消息放入队列并重置状态。
- 消息长度来自网络头部，没有在分配前验证正数、最大长度和整数范围。
- `recvMsgHead()` 对 `AsynRecv()` 返回 -2（超时/无数据）没有推进状态，这是可接受的重试意图；但必须和半包头的状态设计一起审计，不能把一次异步读取等同于完整头部。

修复要求：使用带长度的缓冲区或 `std::string`，按精确长度循环读取；若协议约定 NUL 结尾，额外预留并写入终止符；校验长度上限；短读、EOF、超时、错误分别处理；已消费消息应定期压缩/清理 vector，并维护线程安全。

状态：源码已定位，未修改。

### P-015：服务端发送端没有检查消息头发送结果

文件：`server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODClient.cpp`

- `send()` 先发送 4 字节长度头，再发送消息体。
- 两次 `ODSocket::Send()` 的返回值没有分别与预期长度比较；即使头部发送失败，仍继续发送 body。
- `ODSocket::Send()` 遇到 send 返回 -1 或 0 会退出，但没有区分 EINTR、EAGAIN/非阻塞重试等情况。
- 协议长度以本机 int 的内存字节直接复制，未明确固定宽度与字节序；客户端和服务端必须保持一致。

修复要求：封装单一完整帧发送函数，头部/body 任一失败即停止并处理连接；固定 uint32 长度和明确网络字节序；为阻塞/非阻塞 socket 分别定义重试策略。

状态：源码已定位，未修改。

### P-016：ODClient 消息队列的锁保护不完整

文件：`server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODClient.cpp/.h`

- `recvMsgContent()` 向 `m_msgVec` push_back 时没有持有 `m_mutex`。
- `hasNewMessage()` 读取 `m_msgVec.size()`、`getNewMessage()` 读取元素和递增游标时也没有持有锁。
- 当前头文件虽定义 mutex，但异步接收路径的队列读写并未统一受保护。
- 若网络接收线程与 Lua/主线程并行，vector 读写可能发生数据竞争和迭代器/引用失效。

修复要求：明确队列由单线程拥有，或对 push/read/consume/compact 使用同一锁；避免把 vector 内部指针跨锁返回；推荐消息出队时返回拥有数据的 string/value。

状态：源码已定位，未修改。

## 16. 更新后的服务端网络优先级

1. 先修复 ODClient 帧接收：固定长度头、最大长度、循环收满、消息体长度安全。
2. 修复消息队列所有权、锁和已消费数据回收。
3. 修复完整帧发送和失败处理。
4. 修复 ODServer 监听线程可停止、可 join 和 client 队列同步。
5. 修正 Server:start() 的额外 pop 行为，并通过并发时序测试确认不会丢弃新连接。
6. 将 Lua readMsg 改为迭代处理，避免递归错误路径。
7. 再回归 DBServer/SQLiter 与 PC 管理端调用路径。

说明：本轮结论来自源码复核；没有执行服务端编译、网络压力测试或真机运行。上一轮关于“Lua readMsg 未 pop 导致同一消息无限循环”的结论已明确撤回，实际风险改为消息缓存不回收、递归处理和底层收包内存/并发问题。


## 17. 第五轮审计：客户端/服务端协议链路与网络解析安全

### P-017：网络消息解析使用 loadstring 执行输入内容（高危安全问题）

文件：`server/Mir2Server/MirServerAPP/MirServer/code/tools/tools.lua`、`Server.lua`、`GCCenter/network/Client.lua`。

- 服务端 `StringToTable(str)` 将字符串拼接为 `return .. str`，调用 `loadstring` 并执行返回函数。
- `Server:readMsg()` 对收到的网络消息直接调用 `StringToTable(message)`。
- 客户端 `Client.lua` 的 `stringToTable(data)` 也使用 `loadstring("return "..data)` 并执行。
- 这不是安全的数据反序列化；若网络输入可被攻击者控制，可能造成服务端或客户端 Lua 环境中的代码执行。实际影响范围仍需结合沙箱、进程权限和部署方式验证。

修复要求：网络协议改用 JSON 或严格定义的二进制格式；禁止网络数据进入 `loadstring/load/dofile`；对字段类型、长度、嵌套层数和值域做 schema 校验；解析失败安全断开连接。历史配置中的 Lua 表文本必须与网络消息解析分离。

状态：源码已定位，未修改；未进行攻击验证。

### P-018：服务端 Lua 网络封装每秒只处理一条消息，收包状态还分步轮询（范围更正）

文件：`server/Mir2Server/MirServerAPP/MirServer/code/GCCenter/network/Client.lua`、`server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODClient.cpp`。注意：这是服务端工程的 Lua 网络客户端封装，不是 Android 客户端 `client/src/network/Client.lua`。Android 客户端连接成功后使用间隔为 0 的数据更新调度，并在 `updateData()` 中循环处理消息。

- `Client:startConnect()` 以 `scheduleScriptFunc(ClientUpdateData, 1, false)` 注册更新，周期为 1 秒。
- 每次 `Client:updateData()` 只调用一次 `hasNewMessage()`，若有消息只取一条。
- C++ `hasNewMessage()` 每次调用只推进一个状态：读取消息头或读取消息体。
- 因此当前设计下，一条消息可能跨多个 1 秒轮询周期才能完成组装；处理队列也被限制为每次更新至多一条消息。

修复要求：网络泵独立于 UI 秒级定时器；采用非阻塞增量收包状态机；每帧循环处理已完整消息并设置处理预算；覆盖短读、EINTR、EAGAIN、EOF、粘包和拆包测试。

状态：源码已定位，未修改；尚未进行吞吐量实测。

### P-019：未认证连接断开时关闭回调可能访问空账号状态

文件：`GCCenter/GCCenter.lua`、`GCCenter/Login.lua`。

- `GCCenter.closeClient(client)` 直接访问 `Login.accounts[aid].currActor`，未判断账号表是否存在。
- `Login.accounts[aid]` 在成功登录并调用 `Login.getActors(aid)` 后才创建。
- `Server:update()` 检测离线时会调用注册的 `closeFunc`，该回调指向 `GCCenter.closeClient`。
- 因此在登录前断线存在 nil 索引风险。主动拒绝登录时的清理时序需要与被动断线分别测试。

修复要求：先判断账号状态；区分未认证、已认证未选角、已进入世界三种状态；关闭回调必须幂等并逐层检查 actor/map。

状态：源码已定位，未修改；未通过断线测试复现。

### 协议注册关系初步核对

- Login 注册 `LOGIN_CHECK`、`CREATE_ACTOR`。
- GCCenter 注册 `ENTER_WORLD`。
- Game 注册移动、对象更新、攻击、施法、物品、装备、角色数据、NPC 等事件。
- Game 事件通过 `GCCenter.registActorEventFunc` 按账号查找当前角色后分发。
- 地图加载完成后依次执行 `initServer()`、`initDB()`、注册 GCCenter 回调、加载 Login/Game 模块，最后设置初始化完成标志。
- 客户端消息回调由不同 UI/场景模块注册；完整的客户端消息 ID 与服务端响应映射尚未全部核完。

### 当前优先级调整

1. 替换 loadstring 网络解析，先消除网络输入执行代码的风险。
2. 修复客户端收包状态机与秒级单条消息处理限制。
3. 修复未认证连接断开时的空账号访问。
4. 完成 LOGIN_CHECK → CREATE_ACTOR → ENTER_WORLD → ACTOR_MOVE 的双向消息映射。
5. 再进行登录、选角、进图、移动的端到端验证。

说明：本轮只做源码审计，没有修改业务代码、没有运行服务端、没有进行攻击验证，也没有构建 APK。


## 18. 第六轮审计：连接生命周期与认证边界复核

### P-020：客户端离线清理后仍继续读取该连接的消息

文件：`server/Mir2Server/MirServerAPP/MirServer/code/Server.lua`

源码路径：
- `Server:update()` 遍历 `self.clientGroups`。
- 检测到 `v:getOffLine()` 为 true 后，调用 `self.closeFunc(v)`、从 `clientGroups` 移除该连接，并调用 `v:clean()`。
- 该分支结束后没有 `else` 或 `return`，仍然执行 `self:readMsg(v)`。

风险：`readMsg()` 可能在 client 已 clean 后调用 `hasNewMessage()/getNewMessage()`。实际是否崩溃取决于 `ODClient::clean()` 是否清空/关闭相关资源及这些方法的防护，必须继续核对；但清理后继续处理连接属于明确的生命周期顺序错误。

修复要求：离线分支完成回调和清理后立即跳过本轮消息读取；将连接从容器移除与迭代策略一起设计，避免遍历期间删除元素造成遗漏。

状态：控制流已确认，尚未做运行复现。

### P-021：未认证连接断开时 closeClient 直接索引空账号

文件：`server/Mir2Server/MirServerAPP/MirServer/code/GCCenter/GCCenter.lua`、`GCCenter/Login.lua`。

复核证据：
- `Login.accounts = {}` 初始为空。
- 账号状态只在 `Login.getActors(aid)` 中创建；该函数由成功通过账号检查的登录路径调用。
- `GCCenter.closeClient(client)` 直接读取 `Login.accounts[aid].currActor`，没有检查 `Login.accounts[aid]`。
- GCCenter 将该函数注册为 `SERVER_EVENT_CLIENT_CLOSE` 回调。

因此，在完成认证、创建账号状态前发生的被动断线，关闭回调可能因 nil 索引而异常。主动登录失败时调用的 `server:closeClient(id)` 是另一条路径；当前 Server.closeClient 只清理 clientGroups，并不直接调用 closeFunc，不能将两者混为一谈。

修复要求：先判空账号状态；关闭流程区分未认证、已认证未选角、已进入世界；清理逻辑必须幂等。

状态：静态控制流已确认，尚未做断线运行复现。

### P-022：角色事件分发器未检查账号认证状态

文件：`server/Mir2Server/MirServerAPP/MirServer/code/GCCenter/GCCenter.lua`。

源码证据：
- `GCCenter.registActorEventFunc(name, func)` 注册每类角色事件的包装函数。
- 包装函数第一步直接执行 `Login.accounts[id].currActor`。
- 未检查 `Login.accounts[id]` 是否存在，也未验证 `isLogin`。
- 角色事件包括 `ACTOR_MOVE`、`ACTOR_ATTACK`、物品、装备、NPC 等。
- 服务端通用 `Server:onDataFunc()` 只按消息 id 查找回调并调用，没有在通用分发层统一要求连接先认证。

风险：未认证连接若发送任一已注册角色事件，可能触发 nil 索引；若账号状态存在但认证/角色阶段不完整，也缺少显式阶段校验。该问题与 loadstring 网络解析风险叠加，扩大了不可信输入的攻击面。

修复要求：在连接对象上维护明确认证状态和绑定账号/角色；通用分发层先做认证白名单；角色事件包装器再次检查账号、currActor、actor、存活状态；禁止客户端自行指定可信身份。

状态：源码已定位，未修改；未进行未认证消息攻击测试。

### 生命周期修复顺序

1. Server:update 离线分支清理后立即跳过 readMsg。
2. GCCenter.closeClient 对未认证账号安全、幂等。
3. 所有角色事件统一认证门禁，未认证消息拒绝并计数。
4. 为连接状态建立状态机：CONNECTED → AUTHENTICATED → CHARACTER_SELECTED → IN_WORLD → CLOSING/CLOSED。
5. 覆盖登录前断线、登录成功后断线、选角前断线、进图后断线，以及未认证发送移动/攻击/物品事件的回归测试。

说明：本轮只完成静态源码复核与研究记录更新，没有修改业务源码、没有运行服务端、没有做网络攻击测试或 APK 构建。


## 19. 第七轮审计：客户端网络实现与服务端分离核对

### P-018 范围更正：秒级轮询属于服务端 Lua 网络封装，不属于 Android 客户端

重新核对文件路径后确认：
- `server/Mir2Server/MirServerAPP/MirServer/code/GCCenter/network/Client.lua` 在连接阶段使用 1 秒调度；该模块位于服务端工程。
- Android 客户端实际入口是 `client/src/network/Client.lua`。它在连接阶段使用 1 秒调度；连接成功后 `connectSuccess()` 使用间隔为 0 的调度器运行 `updateData()`。
- Android 客户端 `updateData()` 使用 while 循环处理消息，调用 `getNewMessage()`、解析消息并在成功处理后调用 `popMessage()`。
- 因此上一节 P-018 中“客户端网络更新每秒只处理一条消息”的表述不适用于 Android 客户端，已明确修正适用范围。服务端工程中的 1 秒更新周期和每次单条消息处理仍需单独修复。

### P-023：Android 客户端接收线程释放消息缓冲区时使用错误的 delete 形式

文件：`client/runtime-src/Classes/ODClient.cpp`。

源码证据：
- `listenBackFunc()` 使用 `new char[msgLen]` 分配消息缓冲区。
- 接收后将缓冲区内容加入 `m_msgVec`。
- 随后使用 `delete msgBuf` 释放数组。
- 数组分配必须对应 `delete[]`；当前释放方式属于未定义行为，可能导致堆损坏或运行不稳定。

修复要求：改用 `std::vector<char>` 或 `std::string` 管理接收缓冲区；如保留数组分配，必须使用 `delete[]`；同时在分配前校验消息长度并正确处理接收失败。

状态：源码已定位，未修改；未通过 ASan/运行测试确认实际触发后果。

### P-024：Android 客户端消息队列生产/消费锁不一致

文件：`client/runtime-src/Classes/ODClient.cpp`。

源码证据：
- 接收线程向 `m_msgVec` push_back 时使用 `m_mutex`。
- `hasNewMessage()` 读取 vector size 时没有持锁。
- `getNewMessage()` 读取 vector 元素时没有持锁。
- Lua 消费成功后调用 `popMessage()`，该函数 erase vector 首元素时也没有持锁。
- 因此接收线程 push 与主线程 size/read/erase 可能并发访问同一个 vector，存在数据竞争和容器状态损坏风险。

修复要求：统一消息队列同步策略；建议在锁内完成消息出队并返回独立拥有的 std::string，不要把 vector 内部 c_str 指针跨越锁生命周期传递。定义清晰的队列上限和背压策略。

状态：源码已定位，未修改；未通过线程检测器或压力测试复现。

### P-025：Android 客户端接收线程 detached，关闭连接时没有 join

文件：`client/runtime-src/Classes/ODClient.cpp`。

源码证据：
- `ODClient::listen()` 创建 std::thread 后调用 `detach()`。
- `ODClient::clean()` 关闭 socket 后将 `m_clientSocket` 置空，但不等待接收线程退出。
- `ODClient::close()` 关闭并删除 socket，也没有 join 接收线程。
- Lua `Client:close()` 在清理后调用 native client 的 release；对象可能在接收线程仍运行时析构。
- 接收线程函数持有 this 并访问成员变量和消息队列。

风险：关闭和释放与接收线程并发时可能访问已关闭/释放的 socket 或已经析构的 ODClient 对象，形成 use-after-free / data race 风险。

修复要求：改为可停止、可 join 的接收线程；先设置停止标志并 shutdown socket 唤醒阻塞 recv，再 join，最后清理 socket、队列和对象。禁止 detached worker 持有裸 this 跨越对象生命周期。

状态：源码已定位，未修改；尚未做反复连接/断线压力测试。

### Android 客户端网络层当前确认的实际链路

1. `LoginScene` 点击进入后创建连接请求，连接成功回调发送 `LOGIN_CHECK`。
2. `client/src/network/Client.lua` 连接成功后启动消息更新循环。
3. `updateData()` 循环调用 native `hasNewMessage()`，取消息、解析、调用注册回调，成功后 `popMessage()`。
4. 登录成功后 `LoginScene:enterActorScene()` 初始化 Account 并切换到 `ChrSelScene`。
5. 角色创建由 `CREATE_ACTOR` 发起；进入游戏由 `ENTER_WORLD` 发起；成功后创建 MainScene 并调用 `enterMap()`。
6. 移动由 `MessageStorage.lua` 发送 `ACTOR_MOVE`，服务端 Game 注册对应事件并调用 `Game.netMove()`。

注意：当前登录界面中 IP 被写为 `127.0.0.1`；端口来自全局变量 `port`，其来源和 Android 部署配置还需要进一步追踪。不能据此认定手机可以直接连接远程服务器。

### 下一步优先级

1. 先修复 Android 客户端 ODClient 的 detached thread 生命周期。
2. 修复消息缓冲区 delete[] 和收发短读/长度校验。
3. 统一消息队列锁和出队 API。
4. 修复服务端 ODClient 对应问题，但严格区分两端不同源码路径。
5. 追踪 `port` 配置、服务器监听地址和 Android 网络部署参数。
6. 最后进行真实登录、选角、进图、移动的端到端验证。

说明：本轮完成客户端/服务端网络源码的分离复核与研究记录更新；没有修改业务代码、没有运行客户端或服务端、没有执行压力测试，也没有构建 APK。


## 20. 第八轮审计：TCP 拆包处理与 Android 服务器地址配置

### P-026：Android 客户端 TCP 接收未处理短读，消息头和消息体都可能不完整

文件：`client/runtime-src/Classes/ODClient.cpp`、`client/runtime-src/Classes/ODSocket.cpp`。

源码证据：
- `ODSocket::Recv()` 只直接返回一次系统 `recv()` 的结果，不保证收满指定长度。
- `ODClient::listenBackFunc()` 用一次 `Recv(recvBuff, 4, 0)` 读取 4 字节消息头，只检查 SOCKET_ERROR 和 0，没有检查返回值是否恰好为 4。
- 即使只收到 1–3 字节，仍然对 4 字节缓冲区执行 `memcpy(&msgLen, recvBuff, 4)`，剩余字节未初始化。
- 消息体同样只调用一次 `Recv(msgBuf, msgLen, 0)`，没有检查是否收到完整 msgLen 字节，随后直接把缓冲区当 C 字符串加入消息队列。
- TCP 是字节流协议，单次 recv 可以返回少于请求长度的数据；一次 recv 不等于一个完整协议帧。

风险：半包可能被错误解析为长度或消息正文，导致未初始化数据读取、消息损坏、越界读取或连接状态失步。

修复要求：
1. 实现 readExact / 增量接收状态机，持续累计 header/body 字节。
2. 对消息长度做正数、最大值和整数溢出校验，再分配缓冲区。
3. 区分 EOF、可重试中断、连接错误；不能把短读当完整消息。
4. 用固定协议头宽度与明确字节序，不能直接依赖本机 int 内存布局。
5. 对拆包、粘包、连续帧、截断头、截断体、超长长度做自动化测试。

状态：源码控制流已确认；未修改、未运行网络模拟测试。

### P-027：Android 登录客户端把服务器地址硬编码为本机回环地址

文件：`client/src/scene/LoginScene.lua`、`server/Mir2Server/MirServerAPP/MirServer/code/Server.lua`。

源码证据：
- Android 客户端 `LoginScene.lua` 顶部定义 `local port = 7991`。
- 登录按钮处理内定义 `local ip = "127.0.0.1"`，随后调用 `client:connect(ip, port)`。
- 服务端 `Server.lua` 的监听端口 `SERVER_CONNECT_PORT` 同样为 7991。
- 端口数值匹配，但客户端目标地址固定为回环地址。

风险：Android 手机上 127.0.0.1 指向手机自身，不是开发电脑或局域网服务器。除非服务器进程就在同一手机，否则手机端无法通过此配置连接电脑上的服务端。当前代码没有在登录界面提供可见的服务器地址配置，也没有看到该 IP 从配置文件注入。

修复要求：
- 将服务器地址和端口放入明确的运行配置，支持开发机局域网地址、正式服务器域名/IP、模拟/本机模式。
- 默认值不能在移动端静默指向 127.0.0.1。
- 增加连接前配置检查与可读错误提示。
- 文档说明服务端监听地址、防火墙/端口开放和 Android 网络权限要求。

状态：静态配置已确认；尚未进行手机与服务端的真实连接验证。

### 本轮对既有问题的进一步确认

- P-020 的 Server:update() 离线分支确实在 `v:clean()` 后继续调用 `self:readMsg(v)`；本轮完整读取了 Server.lua 函数，确认不是孤立片段。
- 服务端 Lua Client:updateData() 确实每次只调用一次 hasNewMessage()，取一条消息；其数据更新调度为 1 秒。此问题归属服务端工程，不应与 Android 客户端 0 秒更新调度混淆。
- `Server:start()` 在启动监听并注册更新后，额外调用一次 `self.server:popBackClient()`，将取出的 client 存在局部变量但没有加入 clientGroups，也没有启动该连接的 listen。这是早先记录的连接队列丢弃风险，后续应与 accept 队列生命周期一起修复。

### 下一阶段工作排序（更新）

1. Android ODClient：修复接收线程生命周期、短读/拆包、长度校验、消息队列同步和数组释放。
2. Android 连接配置：将 127.0.0.1/7991 改为可配置的部署参数，确认手机可连接服务器。
3. 服务端 Server.lua：修复 start() 丢弃 accept 队列首连接，以及离线清理后仍 readMsg。
4. 服务端 GCCenter：认证状态、角色事件门禁和未认证断线安全。
5. 协议解析：替换网络输入上的 loadstring，定义双方一致的序列化协议。
6. 端到端验证：连接、登录、创建角色、选角、进入地图、移动。

说明：本轮完成第八轮静态审计和研究文档更新；没有修改业务源码、没有运行客户端/服务端、没有做网络模拟或真机连接测试，也没有构建 APK。


## 21. 第九轮补充审计：Android CI 的 LuaJIT 头文件检查条件错误（2026-12-15）

### P-008 补充核实：工作流把不存在于 pinned 依赖包中的 luajit.h 当作构建前置条件

本轮检查 GitHub Actions 运行记录、失败 job 日志、工作流 YAML、Cocos2d-x 3.10 固定提交和第三方依赖 tag，得到以下证据：

- 最近一次 Android debug workflow run：49287943374，运行时间 2026-12-14，提交 SHA 为 620bdc4282b90487544191bb3d6202c6e3d0327f。
- job 在“Restore pinned Cocos2d-x 3.10 third-party dependencies”步骤失败；检查 `libluajit.a` 成功，随后检查 `client/cocos2d-x/external/lua/luajit/include/luajit.h` 失败。Java、Android SDK、NDK、Gradle、APK 步骤均被跳过。
- 工作流使用 Cocos2d-x 固定提交 `67f4be538b96f9506c30e56e7e5266c0b34e9d26`，第三方依赖 tag 为 `v3-deps-79`。
- 对依赖 tag 的 Git tree/目录核查显示，`lua/luajit/include` 只有 `lua.h`、`lauxlib.h`、`luaconf.h`、`lualib.h`，没有 `luajit.h`；Android armeabi-v7a 的 `libluajit.a` 确实存在。
- 对固定 Cocos2d-x 3.10 提交的 `templates/cocos2dx_files.json` 核对，LuaJIT include 文件列表也没有 `luajit.h`；固定引擎的 `CCLuaEngine.h` 仅包含 `lua.h`。
- 因此当前 workflow 的 `test -f .../luajit.h` 是不匹配该固定版本依赖布局的额外检查，当前 CI 失败首先是检查条件错误，不能据此认定 LuaJIT 库或头文件缺失导致真实编译失败。
- 仍需进一步检查项目自身和所有实际编译源文件是否显式 include `luajit.h`；但当前固定引擎模板与依赖包证据不支持把它作为必需头文件。

修复方向：移除或改写错误的 `luajit.h` 存在性断言；保留对 `libluajit.a` 及真正被 include 的 Lua 公共头文件的检查。之后再运行 workflow，观察是否进入 NDK 编译阶段。不得伪造空头文件绕过检查。

状态：CI 失败直接原因已通过日志和固定依赖目录核实；workflow 尚未修改；尚未进入 NDK/Gradle 编译，不能声称 APK 构建通过。

### 本轮 CI 状态补充

- 当前 master 最新提交仍为 `158343980e291ba1ab4ab1e6f56bc6c483e79d1d`。
- 最新提交为文档类提交，且 workflow 的 push paths 仅监听 `.github/workflows/android-debug.yml`、`client/runtime-src/**`、`client/src/**`、`client/config.json`、`.gitmodules`；仅更新 markdown/docs 不会触发 APK workflow。
- GitHub Actions 最新列出的 Android workflow 运行仍是旧提交 `620bdc4...` 的失败运行；没有针对当前最新 master SHA 的 APK workflow 结果。
- 本轮未修改业务源码、未修改 workflow、未运行本地构建、未生成 APK、未做真机验证。

### 下一步优先级调整

1. 先修正 Android workflow 中不符合 pinned Cocos2d-x 3.10 依赖布局的 `luajit.h` 检查。
2. 再执行一次受控 CI，确认是否进入 NDK 编译；这只是构建链验证，不等于游戏功能完成。
3. 同时开始修复服务端连接队列/断线处理与客户端 ODClient 生命周期；不要在网络层尚未修复时频繁构建 APK。
4. 每个修复批次更新问题修复手册；只有运行验证通过的做法才进入成功经验手册。


## 22. 第十轮：修正 Android CI 的 LuaJIT 头文件检查（2026-12-15）

### 已实施的配置修正

- 文件：`.github/workflows/android-debug.yml`
- 删除错误断言：`test -f client/cocos2d-x/external/lua/luajit/include/luajit.h`。
- 保留真实依赖检查：`libluajit.a`。
- 原因：固定 Cocos2d-x 3.10 模板和 `v3-deps-79` 依赖布局均未包含 `luajit.h`；前轮已通过 workflow 日志、依赖树和固定引擎模板交叉核实。
- 提交：`a1304a31fec33be635547759c405cead23ca4244`（`ci: remove invalid LuaJIT header assertion`）。

### 当前验证边界

- 本次只修正 workflow 检查条件，尚未观察到新 workflow 的依赖恢复、NDK 编译、Gradle 或 APK 结果。
- 该变更会因 workflow 文件路径匹配 push 触发 Android debug workflow；必须以实际 Actions 结果确认是否越过原阻塞点。
- 不能把删除错误断言称为 APK 构建成功，也不能称为 LuaJIT 全链路已验证。

### ODServer 并发与生命周期复核

重新读取 `server/Mir2Server/Mir2ServerProject/CocosCom/Classes/ODServer.cpp`，进一步确认：

1. `listenBackFunc()` 在 `accept()` 返回空时直接 return，未统一设置 `m_isListening=false`。
2. `m_clientGroups.push_back()` 在锁内，但 `hasClient()`、`popBackClient()`、`clearClientGroups()` 无锁访问同一容器，存在并发读写风险。
3. `clean()` 关闭监听 socket 后立即删除 `m_clientStorage` 中的客户端对象，没有 join 等待 detached 监听线程退出。
4. `getFreeClient()` 对 `m_clientStorage` 和 `m_isUsed` 的读写缺少与清理/接管路径一致的同步策略。
5. `accept()` 先占用 free client，再执行 Accept；失败时没有显式回收该 client 的占用状态，需要检查 ODSocket::Accept 的失败路径及后续连接复用。

修复原则：先明确 ODServer、ODClient、ODSocket 的所有权；再采用可停止并可 join 的监听线程；统一保护连接池与连接队列；对 accept 失败做状态回滚。不得只给单个 vector 操作加锁而忽略 clean 与线程退出顺序。

### 本轮状态

- CI 错误断言：已修改并提交，等待 Actions 验证。
- 服务端连接池/线程问题：进一步确认，尚未修改。
- 客户端网络、业务登录和地图移动：尚未修改/联调。
- 本轮没有手动启动额外构建；由 workflow 文件变更触发的 GitHub Actions 结果需要后续核查。


## 23. 第十一轮：NDK 编译失败原因与 sparse-checkout 修正（2026-12-15）

### CI run 49442961858 的最终结果

- 该运行已结束，结论 failure。LuaJIT 错误断言删除后，第三方依赖恢复、Android SDK、Android 5.1 build components、NDK r10c 安装、Java 8 配置及版本读取均通过。
- 首次原生 NDK 编译失败：`client/cocos2d-x/cocos/ui/Android.mk` 执行 `$(call import-module,extensions)` 时，NDK 找不到 tag `extensions`。
- 失败日志明确显示 NDK_MODULE_PATH 包含 Cocos 引擎根目录，但该目录通过 sparse-checkout 只取了 `cocos external tools/simulator/libsimulator`，没有取 `extensions`，因此 import module 目标目录实际未检出。
- 进一步核对固定 Cocos2d-x 3.10 提交：`cocos/ui/Android.mk` 确实声明 `LOCAL_STATIC_LIBRARIES := cocos_extension_static`；`extensions/Android.mk` 定义模块 `cocos_extension_static`；仓库中真实存在 `extensions/Android.mk`。

### 已实施修正

- 文件：`.github/workflows/android-debug.yml`
- 将 sparse checkout 从 `cocos external tools/simulator/libsimulator` 扩展为 `cocos external extensions tools/simulator/libsimulator`。
- 目的：将引擎 UI 模块 import 所需的 extensions 源码纳入工作区；不更改上游引擎、不伪造模块、不修改第三方仓库。
- 提交：`28d129e8228467053cd654a1b6798f0c8ee5a716`（`ci: include Cocos2d-x extensions in sparse checkout`）。

### 当前验证边界

- 本次 sparse-checkout 修正已经提交，等待新 Actions run 验证。
- 预期先通过 `extensions` 模块导入；后续仍可能暴露其它 sparse checkout 缺失、NDK 兼容或 C++ 编译错误，必须逐项按日志处理。
- 本轮 run 49442961858 未进入 Gradle/APK；未生成 APK。
- 不得把修正配置和预期结果写成已验证成功。

### 本轮未触碰的业务代码

- 服务端 ODServer/ODClient、客户端 Socket、登录、角色选择、地图和移动逻辑均未修改。
- 服务端问题仍需在独立修复批次处理；本轮只利用 CI 真实失败日志推进构建链。


## 24. 第十二轮：NDK r10c 选错 GCC 工具链导致 C++11 语法失败（2026-12-15）

### CI run 49443708807 的最终结果

- NDK r10c 安装成功，Android SDK、API 22 build-tools、Java 8 均通过。
- GLES2 头文件错误已不再出现，原生编译进入 AppDelegate.cpp。
- 编译命令实际调用 `arm-linux-androideabi-4.6/bin/arm-linux-androideabi-g++`，同时带有 `-std=c++11`。
- GCC 4.6 不支持项目/固定 Cocos2d-x 3.10 头文件所使用的 C++11 `override` 语法，导致 CCSprite3D.h、CCTerrain.h、CCLuaEngine.h 等大量连锁语法错误。
- 复核 `Application.mk` 已有 `APP_CPPFLAGS ... -std=c++11`，因此不能把问题简单归因于遗漏 C++11 编译标志；实际问题是 ndk-build 选中了 GCC 4.6 工具链。

### 已实施修正

- 修改 `.github/workflows/android-debug.yml` 的 ndk-build 调用，显式传入 `NDK_TOOLCHAIN_VERSION=4.8`，避免默认选择 GCC 4.6。
- 提交：`c9ca82c8a19cd70f8f30b0bd008b91dc573663fd`（`fix(android): use GCC 4.8 for C++11 override support`）。

### 验证边界

- 目前仅确认 CI 编译命令使用 GCC 4.6，尚未验证 GCC 4.8 修正后的新构建。
- 下一轮必须确认新日志实际调用 `arm-linux-androideabi-4.8`，并继续处理其后的首个真实编译错误。
- 当前没有 APK，未执行 Gradle，也未进行真机验证。
- 本轮未修改 Cocos2d-x 上游子模块或游戏业务源码。


## 25. 第十三轮：NDK GCC 版本选择修正（2026-12-15）

- run 49443708807 已完成且失败；NDK r10c、Java 8 和版本读取通过，原生编译启动。
- 编译命令实际使用 toolchains/arm-linux-androideabi-4.6，尽管已传入 -std=c++11，仍因引擎头文件中的 override 关键字报错。
- 进一步定位为默认编译器版本过旧，而不是 C++11 编译开关缺失。
- 已在 Application.mk 增加 APP_TOOLCHAIN_VERSION := 4.8，选择 NDK r10c 自带 GCC 4.8。代码提交：731468af14c36d01b73eae14804ad0cab6c8fe73。
- 本次配置修改尚未由后续 CI 验证；必须确认下一次日志确实使用 4.8 编译器。无 APK、无真机验证。


## 25. Android 原生编译：Common.cpp 使用 Windows 专属 errno_t（2026-12-15）

- 复现证据：NDK r10c / armeabi-v7a 原生编译进入 `client/runtime-src/Classes/mir/Common.cpp` 后，在 `errno_t err = uncompress(...)` 处报 `errno_t was not declared in this scope`。
- 原因：`errno_t` 是特定 Windows CRT 环境中的类型，不是 Android/Linux C++ 标准类型；zlib `uncompress` 返回的是整数状态码。
- 修复：将局部状态变量类型改为 `int`，保留对 `Z_OK` 的判断，不改变 zlib API 或解压逻辑。
- 提交：`57ca6e3bc2f17463728738f66f7f0bd82f9ff725`。
- 验收：后续 Android 原生编译必须确认该文件通过，并继续收集下一个首错；尚未验证完整构建。
