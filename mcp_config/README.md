# MATLAB/Simulink MCP 配置与使用记录

本目录保存本项目中用于连接 MATLAB Agentic Toolkit MCP Server 的启动脚本和客户端辅助脚本。目标是下次在 Docker sandbox for AI 中启动 Codex 时，可以快速恢复 MATLAB/Simulink MCP 连接。

> 重要提醒：
> - `simulink_mcp_operation_skill.md` 是 Simulink MCP 操作规范文档，不是可执行文件；下次使用 Codex 前应让 Codex 先阅读并遵循该 skill。
> - 真正需要以管理员身份运行的是本目录下的 `StartMatlabMcp.bat`，因为它会添加临时 Windows 防火墙规则并启动本机 8000 端口网关。
> - 在 sandbox 侧记得放开本地端口访问：
>
>   ```bash
>   sbx policy allow network my_sandbox localhost:8000
>   ```

## 文件清单

### `StartMatlabMcp.bat`

主启动脚本。建议在 Windows 宿主机上右键选择“以管理员身份运行”。

功能：

- 添加临时防火墙规则，允许 TCP `8000` 端口入站。
- 启动 MATLAB R2025b，并执行 `shareMATLABSession` 注册 MCP 可附着会话。
- 用 `choice` 显示 60 秒倒计时，给 MATLAB 和 session registration 足够初始化时间；也可以按 `Y` 提前继续。
- 打开独立窗口运行 `StartMcpGatewayLoop.bat`。
- 主窗口进入命令循环：
  - 输入 `R` 或 `restart`：重启 MCP SSE 网关及其 MCP server 子进程，保留 MATLAB 会话和已打开模型。
  - 输入 `Q` 或 `quit`：自动清理并退出：
    - 删除临时防火墙规则。
    - 关闭标题为 `MATLAB MCP Gateway*` 的网关窗口及其子进程。
    - 杀掉仍监听 8000 端口的进程。
    - 关闭本脚本启动的 MATLAB 进程。

使用方法：

1. 在 Windows 宿主机中进入本目录。
2. 右键 `StartMatlabMcp.bat`，选择“以管理员身份运行”。
3. 等待脚本完成 60 秒等待并打开 `MATLAB MCP Gateway` 窗口。
4. 确认网关窗口出现：

   ```text
   Listening on port 8000
   SSE endpoint: http://localhost:8000/sse
   POST messages: http://localhost:8000/message
   ```

5. 不要关闭主窗口。任务中如果 MCP 连接异常，可在主窗口输入 `R` 重启 MCP 网关层。
6. 任务结束后回到主窗口输入 `Q` 清理并退出。

需要按本机环境修改的变量：

```bat
set "MATLAB_EXE=C:\Program Files\MATLAB\R2025b\bin\matlab.exe"
set "MCP_PORT=8000"
```

如果 MATLAB 版本或安装路径不同，先改 `MATLAB_EXE`。

MCP 网关层重启说明：

- `R/restart` 只处理 MCP 网关层：
  - 关闭 `MATLAB MCP Gateway*` 窗口及其子进程。
  - 关闭卡住的 `supergateway`、相关 `node/npx/cmd` 子进程和 `matlab-mcp-core-server.exe`。
  - 杀掉仍监听 `MCP_PORT` 的残留进程。
  - 重新打开 `StartMcpGatewayLoop.bat`。
- `R/restart` 不关闭 MATLAB，不删除 PID 文件，不移除防火墙规则。
- 适用于 sandbox 侧客户端意外断开、网关卡住、再次连接没有 `{"ready": ...}` 的情况。
- 2026-06-02 实测确认：仅关闭 gateway 窗口和 8000 端口监听进程不够；必须同时清理
  `supergateway` 相关 `node/npx/cmd` 子进程和 `matlab-mcp-core-server.exe`，
  否则可能出现 TCP 已连接但 `/sse` 不返回 HTTP 响应头的卡死状态。

### `StartMcpGatewayLoop.bat`

网关启动循环脚本，由 `StartMatlabMcp.bat` 自动调用，一般不需要手动运行。

功能：

- 使用项目内固定版 `mcp_config/supergateway_fixed` 把 MATLAB MCP Core Server 的 stdio 接口桥接成 SSE 接口。
- 监听 `0.0.0.0:8000`，供 Docker sandbox 通过 `host.docker.internal:8000/sse` 访问。
- 网关进程退出后等待 3 秒自动重启。
- 首次运行如果 `mcp_config/supergateway_fixed/node_modules` 不存在，会自动执行 `npm install --omit=dev --ignore-scripts` 安装生产依赖。

核心命令：

```bat
node "%FIXED_SUPERGATEWAY%\dist\index.js" --stdio "\"%MCP_SERVER%\" --matlab-session-mode=existing --extension-file=\"%MCP_TOOLS%\"" --port %MCP_PORT% --host 0.0.0.0
```

需要按本机环境修改的变量：

```bat
set "MCP_SERVER=C:\Users\Zhaoji\.matlab\agentic-toolkits\bin\matlab-mcp-core-server.exe"
set "MCP_TOOLS=C:\Users\Zhaoji\.matlab\agentic-toolkits\simulink\tools\tools.json"
set "MCP_PORT=8000"
```

如果 Agentic Toolkit 安装位置不同，先改 `MCP_SERVER` 和 `MCP_TOOLS`。

为什么使用本地固定版：

- 上游 `supergateway` 3.4.3 的 `stdioToSse` 在进程启动时创建单个 MCP `Server/Protocol`，每个新的 SSE 客户端都会对同一个 Protocol 再次 `connect`。
- 第一个客户端断开后，第二个客户端连接会触发：

  ```text
  Already connected to a transport. Call close() before connecting to a new transport
  ```

- 本地固定版把 `Server`、`SSEServerTransport` 和 MATLAB MCP stdio 子进程改为每个 SSE session 独立创建，并在 `onclose`、`onerror`、HTTP request close 和 child exit 时清理 transport/protocol/child。

### `mcp_repl.py`

推荐使用的长连接 MCP 客户端。

功能：

- 从 Docker/sandbox 侧连接：

  ```text
  http://host.docker.internal:8000/sse
  ```

- 初始化 MCP session 后保持连接不退出。
- 从 stdin 读取一行 JSON，调用对应 MCP tool，并把结果打印为 JSON。

为什么推荐它：

- 本次开发发现 `supergateway` 的 stdio-to-SSE 桥接在“第一个 SSE 客户端断开后再连接第二个客户端”时可能崩溃。
- `mcp_repl.py` 通过单个长生命周期连接连续执行所有 tool call，可以避免频繁断开重连触发该问题。

启动方法：

```bash
PYTHONPATH=/tmp/mcp_env python3 mcp_config/mcp_repl.py
```

看到 `{"ready": ...}` 后，说明连接成功。

调用示例：

```json
{"id":"detect","tool":"detect_matlab_toolboxes","args":{}}
```

```json
{"id":"pwd","tool":"evaluate_matlab_code","args":{"project_path":"C:\\Users\\Zhaoji\\Desktop\\控制仿真\\直流电动机双闭环控制","code":"fprintf('pwd=%s\\n', pwd);"}}
```

退出：

```text
exit
```

### `mcp_call.py`

一次性 MCP 调用客户端。

功能：

- 每次运行建立一个 SSE 连接。
- 初始化后调用一个 tool，然后退出。

使用示例：

```bash
PYTHONPATH=/tmp/mcp_env python3 mcp_config/mcp_call.py detect_matlab_toolboxes
```

带参数示例：

```bash
PYTHONPATH=/tmp/mcp_env python3 mcp_config/mcp_call.py evaluate_matlab_code --args '{"project_path":"C:\\Users\\Zhaoji\\Desktop\\控制仿真\\直流电动机双闭环控制","code":"v=ver(\"MATLAB\"); fprintf(\"%s\\n\", v.Release);"}'
```

注意：

- 由于 `supergateway` 可能存在二次连接崩溃问题，不建议在同一任务里频繁使用此脚本。
- 更推荐使用 `mcp_repl.py`。

### `mcp_batch.py`

批量 MCP 调用客户端。

功能：

- 读取一个 JSON 文件。
- 在同一个 SSE session 中按顺序调用多个 MCP tool。
- 适合一次性执行“连接测试 + 简单探针”的固定流程。

JSON 文件格式：

```json
[
  {
    "label": "detect",
    "tool": "detect_matlab_toolboxes",
    "args": {}
  },
  {
    "label": "pwd",
    "tool": "evaluate_matlab_code",
    "args": {
      "project_path": "C:\\Users\\Zhaoji\\Desktop\\控制仿真\\直流电动机双闭环控制",
      "code": "fprintf('pwd=%s\\n', pwd);"
    }
  }
]
```

使用方法：

```bash
PYTHONPATH=/tmp/mcp_env python3 mcp_config/mcp_batch.py batch.json
```

注意：

- 批处理结束后 SSE 连接会关闭。
- 如果随后再新建连接，可能触发 `supergateway` 二次连接问题。
- 对交互式建模任务，仍优先使用 `mcp_repl.py`。

## 完整连接流程

### 0. 准备条件

宿主机需要具备：

- MATLAB R2025b 或对应版本。
- MATLAB Agentic Toolkit / MATLAB MCP Core Server Toolbox。
- Node.js 和 `npm`。
- 首次运行时可在 Windows 端安装 `mcp_config/supergateway_fixed` 的生产依赖。
  - 安装命令使用 `--ignore-scripts`，避免 `supergateway` 的 `prepare` 脚本调用未安装的 devDependency `husky`。

sandbox 侧需要具备：

- Python 3。
- 可导入 MCP Python 包。本次环境使用：

  ```bash
  PYTHONPATH=/tmp/mcp_env python3 ...
  ```

如果下次环境不同，需要先确认 MCP Python 包路径。

### 1. 放开 sandbox 到宿主机端口

在 sandbox 管理环境中执行：

```bash
sbx policy allow network my_sandbox localhost:8000
```

目的：允许 sandbox 中的 Codex 访问宿主机 `localhost:8000` 暴露出的 MCP SSE 网关。

### 2. 启动 Windows 宿主机 MCP 环境

在 Windows 宿主机中：

1. 进入 `mcp_config` 目录。
2. 右键 `StartMatlabMcp.bat`，以管理员身份运行。
3. 等待 MATLAB 启动和 60 秒 session 注册。
4. 确认新开的 `MATLAB MCP Gateway` 窗口显示 `Listening on port 8000`。

### 3. 在 sandbox 中启动长连接客户端

在项目根目录执行：

```bash
PYTHONPATH=/tmp/mcp_env python3 mcp_config/mcp_repl.py
```

成功时会输出：

```json
{"ready": {...}}
```

### 4. 执行 MCP 连接测试

在 `mcp_repl.py` 的 stdin 中输入：

```json
{"id":"detect","tool":"detect_matlab_toolboxes","args":{}}
```

通过标准：

- 返回 MATLAB 版本。
- 返回 Simulink、Simscape、Simscape Electrical 等工具箱列表。
- 没有 attach、transport、RemoteDisconnected 错误。

### 5. 执行 MATLAB 工作目录测试

输入：

```json
{"id":"pwd","tool":"evaluate_matlab_code","args":{"project_path":"C:\\Users\\Zhaoji\\Desktop\\控制仿真\\直流电动机双闭环控制","code":"v = ver('MATLAB'); fprintf('MATLAB %s ready. pwd=%s\\n', v.Release, pwd);"}}
```

通过标准：

- 输出 MATLAB release。
- 输出的 `pwd` 是目标工程目录。

注意：Windows MATLAB 侧必须使用 Windows 路径，不能使用 `/c/Users/...`。

### 6. 进入 Simulink MCP 操作

让 Codex 阅读并遵循项目根目录下的：

```text
simulink_mcp_operation_skill.md
```

关键原则：

- 结构性建模使用 `model_read` / `model_edit`。
- `evaluate_matlab_code` 只用于新建/打开/保存、工作区变量、仿真和后处理。
- 不用 `.m` 脚本批量生成拓扑，除非用户明确要求。

## 最佳实践

### 保持一个长连接

本项目已使用 `mcp_config/supergateway_fixed` 修复 `supergateway` 的二次连接崩溃问题。交互式建模仍建议保持一个长连接，减少 MATLAB/MCP attach 开销：

- 用 `mcp_repl.py` 建立一个长连接。
- 一个任务中所有 MCP tool call 都通过该连接完成。
- 可以在需要时重新连接；若仍遇到异常，按 `R/restart` 流程重启 MCP 网关层。
- 不要用 `Ctrl-C` 中断正在执行长仿真或大批量参数扫描的 MCP 调用；这可能让网关或底层 MCP transport 进入半开状态。
- 长仿真和参数扫描应拆成小批次，先用短 StopTime 和少量候选值验证。

### 重启 MCP 网关层而不重启 MATLAB

如果 sandbox 侧客户端断开后，再次启动 `mcp_repl.py` 长时间没有输出：

1. 停止 sandbox 侧半开的 `mcp_repl.py`。
2. 在 Windows 端 `StartMatlabMcp.bat` 主窗口输入：

   ```text
   R
   ```

3. 等新的 `MATLAB MCP Gateway` 窗口显示：

   ```text
   Listening on port 8000
   SSE endpoint: http://localhost:8000/sse
   ```

4. 在 sandbox 中重新运行：

   ```bash
   PYTHONPATH=/tmp/mcp_env python3 mcp_config/mcp_repl.py
   ```

5. 先执行 `detect_matlab_toolboxes` 和 `pwd` 测试，确认恢复后再继续模型操作。

2026-06-02 实测恢复流程：

1. 首次异常状态下，sandbox 到 `host.docker.internal:8000` 可以建立 TCP 连接，
   但 `curl http://host.docker.internal:8000/sse` 8 秒内没有收到 HTTP 响应头。
2. 将 `R/restart` 加强为同时清理 gateway、`supergateway` 相关子进程和
   `matlab-mcp-core-server.exe` 后，再输入 `R` 重启。
3. 重新运行 `mcp_repl.py`，成功收到 `{"ready": ...}`。
4. `detect_matlab_toolboxes` 成功返回 MATLAB R2025b 和工具箱列表。
5. `evaluate_matlab_code` 成功输出：

   ```text
   MATLAB (R2025b) ready. pwd=C:\Users\Zhaoji\Desktop\控制仿真\直流电动机双闭环控制
   ```

6. 用 `exit` 正常断开后，再次输入 `R` 重启并复连，`ready`、`detect`、`pwd`
   均通过。

### 先做低风险探测

推荐顺序：

```text
detect_matlab_toolboxes
→ evaluate_matlab_code: print version/pwd
→ model_read(root)
→ model_edit small batch
→ model_read verify
→ save_system
→ sim
```

### 路径只用 MATLAB 侧路径

在 Windows MATLAB 后端中，`project_path` 应写：

```text
C:\Users\Zhaoji\Desktop\控制仿真\直流电动机双闭环控制
```

不要写：

```text
/c/Users/Zhaoji/Desktop/控制仿真/直流电动机双闭环控制
```

### `model_edit` 后必须 `model_read`

尤其是 Simscape 物理端口：

- 不要猜端口名。
- 先 `model_read` 看 `physical_ports`。
- 连接后再 `model_read` 确认。
- `status: partial` 后立即读取模型状态再补救。

### 参数写入不等于编译通过

`model_edit configure` 返回 `status: ok` 只说明参数字符串写入成功；枚举值、单位、掩膜组合仍可能在 `sim` 编译时报错。配置复杂块后必须：

```text
model_query_params 或 get_param 复核
→ sim/update 编译验证
```

## 已遇到的问题与解决方法

### 问题 1：`supergateway` 第二次连接崩溃

现象：

```text
Error: Already connected to a transport. Call close() before connecting to a new transport,
or use a separate Protocol instance per connection.
```

客户端侧：

```text
RemoteProtocolError: Server disconnected without sending a response
RemoteDisconnected: Remote end closed connection without response
```

原因：

上游 `supergateway` 3.4.3 在 `stdioToSse` 中复用同一个 MCP `Server/Protocol`，第一个 SSE 客户端断开后没有释放底层 transport，第二个客户端连接触发冲突。

解决：

- 使用项目内固定版 `mcp_config/supergateway_fixed`，由 `StartMcpGatewayLoop.bat` 调用。
- 固定版为每个 SSE session 单独创建并释放 `Server/Transport/stdio child`。
- 若旧的 `npx -y supergateway` 进程仍在运行，在 `StartMatlabMcp.bat` 主窗口输入 `R` 清理并重启。

### 问题 2：网关窗口还在，但端口连接无响应

现象：

```text
RemoteDisconnected Remote end closed connection without response
```

原因：

Node/supergateway 进程可能已崩溃或处于坏状态，窗口未必代表网关健康。

解决：

- 看网关窗口是否仍有 `Listening on port 8000`。
- 若出现 Node stack trace，等待 `StartMcpGatewayLoop.bat` 自动重启，或在主窗口输入 `R` 重启 MCP 网关层。
- 必要时再在主窗口输入 `Q` 全量清理，并重新管理员启动。

### 问题 3：长 MCP 调用被中断后重连卡住

现象：

```text
SSE connection closed
Client disconnected
```

随后 sandbox 侧重新运行 `mcp_repl.py`，长时间没有 `{"ready": ...}`。

原因：

长时间仿真、参数扫描或大批量 `evaluate_matlab_code` 调用执行期间，客户端被
`Ctrl-C` 或任务中止打断，网关或 MCP 子进程可能没有释放旧 transport。

解决：

- 停止 sandbox 侧半开客户端。
- 在 `StartMatlabMcp.bat` 主窗口输入 `R` 或 `restart`，重启 gateway 和 MCP server 子进程。
- 等网关重新显示 `Listening on port 8000` 后重新连接。
- 恢复后先做 `detect_matlab_toolboxes` 和简单 `evaluate_matlab_code`。

### 问题 4：`project_path` 路径格式错误

现象：

```text
path validation failed: \c\Users\... is not a valid absolute path
```

解决：

把 `/c/Users/...` 改成 `C:\Users\...`。

### 问题 5：`model_read` 参数类型错误

现象：

```text
depth has type "integer", want "string"
SCOPE_INVALID
```

解决：

使用：

```json
{"model":"ModelName","scope":"root","depth":"0"}
```

根作用域写 `root`，不要写模型名。

### 问题 6：`model_query_params` schema 不直观

现象：

```text
missing properties: ["targets" "compile"]
compile has type "boolean", want "string"
params has type "array", want "string"
```

解决：

使用：

```json
{"model":"ModelName","targets":"blk_24","params":"all","compile":"false"}
```

### 问题 7：Simscape 物理端口误接

现象：

```text
PORT_NOT_FOUND: Physical port 'y1' not found
点输入只能创建符合相应物理建模域的连接规则的信号线连接
```

原因：

把 Simulink 信号端口、physical signal port、Simscape conserving port 混用。

解决：

- `model_read` 查看 `physical_ports`。
- Simulink 信号用 `->` 和 `u1/y1`。
- Simscape conserving/physical signal 端口用 `<->` 和 `p/n/R/C/S/W/LConn1/RConn1`。
- Converter 一侧是 Simulink `u1/y1`，另一侧是物理端口 `LConn1/RConn1` 或语义端口。

### 问题 8：枚举参数写入成功但仿真失败

现象：

```text
类 <enum class> 没有名为 '<value>' 的常量属性或静态方法
```

原因：

`model_edit configure` 可以把非法枚举字符串写进去，但编译时才暴露错误。

解决：

- 查询 `model_query_params(params="all")`。
- 用合法默认值或当前版本枚举值。
- 写完后必须 `sim` 或 update 验证。

### 问题 9：模型级参数不存在

现象：

```text
block_diagram 没有名为 'SimscapeLogType' 的参数
```

解决：

- 不把非必要日志参数作为前置配置。
- 需要设置时先查询当前版本支持的模型参数。

### 问题 10：bat 文件中文/残片导致 CMD 误执行

现象：

```text
'o' is not recognized as an internal or external command
'键，将自动清理痕迹。' is not recognized as an internal or external command
```

原因：

批处理文件编码/行尾混乱或文件尾部残留破损文本。

解决：

- bat 输出尽量使用 ASCII。
- 文件使用 CRLF 行尾。
- 修改后用文本方式检查末尾是否有残片。

## 推荐下次给 Codex 的启动提示

可以直接复制下面这段给 Codex：

```text
请先阅读 mcp_config/README.md 和 simulink_mcp_operation_skill.md。
MCP 网关由宿主机 Windows 运行 mcp_config/StartMatlabMcp.bat 启动，
我会先执行 sbx policy allow network my_sandbox localhost:8000 放开端口。
连接时优先使用 mcp_config/mcp_repl.py 保持单个 SSE 长连接，
当前项目已改用 mcp_config/supergateway_fixed 修复 supergateway 二次连接崩溃。
如果连接断开后再次连接没有 ready，在 StartMatlabMcp.bat 主窗口输入 R/restart，
重启 MCP 网关层但保留 MATLAB 会话；等 gateway 重新显示 Listening 后再连接。
连接成功后先运行 detect_matlab_toolboxes，再用 Windows 风格 project_path
执行 evaluate_matlab_code 打印 MATLAB version 和 pwd。
Simulink 结构修改必须通过 model_read/model_edit，不要用 .m 脚本生成拓扑。
```
