---
name: simulink-mcp-operation
description: >-
  Standardized workflow for building, editing, simulating, and validating
  Simulink/Simscape models through the MATLAB Agentic Toolkit MCP server
  using model_read, model_edit, model_query_params, model_resolve_params,
  and evaluate_matlab_code.
---

# Simulink MCP Operation Skill

> **Scope**: Generic MCP to MATLAB/Simulink interaction methodology only.  
> **Out of scope**: MCP server registration, client implementation details,
> `config.json`, Cursor manifests, OS environment variables, or project-specific
> model designs.

---

## 1. MCP 连接测试与工程上下文

### 1.1 连通性验证

从只读、低风险调用开始，逐步确认 MCP、MATLAB、Simulink 三层都可用。

1. `detect_matlab_toolboxes`
   - 成功标志：返回 MATLAB 版本、许可证与已安装产品列表。
   - 失败标志：attach/session/transport 类错误，先看第 3 节。

2. `evaluate_matlab_code`

   ```matlab
   v = ver('MATLAB');
   fprintf('MATLAB %s ready. pwd=%s\n', v.Release, pwd);
   ```

   - 成功标志：能回传 stdout，且无 attach 类错误。
   - 若传入 `project_path`，必须确认 MATLAB 侧 `pwd` 与工程目录一致。

3. `model_read`
   - 对已存在或刚新建的模型执行 `model_read(model, scope="root", depth="0")`。
   - 成功标志：返回 `status: ok`，并能看到块或空模型状态。

### 1.2 工程路径与工作目录

- `evaluate_matlab_code.project_path` 是 MATLAB 侧路径，不一定等于当前 shell 路径。
- Windows MATLAB 侧应使用 Windows 绝对路径，例如：

  ```text
  C:\Users\<User>\Project
  ```

  在 JSON 参数中，优先使用正斜杠或转义反斜杠，例如：

  ```text
  C:/Users/<User>/Project
  C:\\Users\\<User>\\Project
  ```

  不要把 WSL/Linux 风格路径直接传给 Windows MATLAB，例如 `/c/Users/...`。

- 所有仿真产物、`.slx`、`.mat`、图片导出都应在工程目录内生成，便于复查和提交。

### 1.3 工具职责边界

| 工具 | 职责 | 使用边界 |
|------|------|----------|
| `detect_matlab_toolboxes` | 环境与许可证探测 | 只读握手 |
| `evaluate_matlab_code` | 新建/打开/保存模型、设置工作区变量、仿真、后处理、导出图表 | 不用于批量生成模型拓扑来替代 `model_edit` |
| `model_read` | 读取拓扑、端口、`blk_*` ID、推导表达式 | 每轮结构编辑前后都用 |
| `model_edit` | 增删块、配置参数、连接/断开线、配置模型 | 结构性修改的首选工具 |
| `model_query_params` | 查询块/信号/配置参数名和值 | 设置掩膜参数前使用 |
| `model_resolve_params` | 解析工作区变量引用 | 验证 `Kp`、配置结构体等 |

**结构编辑硬规则**

- 结构性修改必须优先使用 `model_edit`。  
- 不要用 `.m` 脚本批量 `add_block`/`add_line` 生成完整拓扑来绕过 `model_edit`，除非用户明确要求脚本化建模。  
- 连接和配置目标使用 `model_read` 返回的 `blk_<N>`；不要手拼块路径作为连接目标。  
- `model_edit.operations` 必须是单行 JSON 数组。  
- 每次 `model_edit` 必须传 `layout_mode`：`full` 或 `incremental`。  
- `status: partial` 后立即 `model_read`，不要基于旧假设继续连线。

---

## 2. 抽象设计与编辑流程

本节只描述通用流程，不包含任何项目、器件、参数或控制策略的具体设计内容。

### 2.1 需求抽象

先把用户需求转成四类工程信息：

1. **模型边界**
   - 新建模型还是修改已有模型。
   - 需要保留哪些接口、日志、输出文件和可视化。

2. **结构边界**
   - 哪些部分是控制/算法域。
   - 哪些部分是物理/Simscape 域。
   - 哪些部分是测量、记录、后处理域。

3. **参数边界**
   - 哪些参数来自题图、文档或已有模型。
   - 哪些参数未知，需要默认值、查询库默认值或合理估计。
   - 哪些参数需要后续整定而不是一次性定死。

4. **验收边界**
   - 需要比较哪些信号。
   - 需要保存哪些数据。
   - 允许的容差、趋势或定性要求是什么。

### 2.2 建模准备

推荐顺序：

```text
确认 MCP 连通
→ 设置工程目录
→ new_system/load_system/open_system
→ model_read(root)
→ model_edit 配置模型级参数
→ 保存一次空/初始模型
```

`evaluate_matlab_code` 可用于：

- `new_system`
- `load_system`
- `open_system`
- `save_system`
- `assignin` 设置工作区变量
- `sim` 和后处理

`evaluate_matlab_code` 不应承担完整拓扑生成。

### 2.3 分层构建

按域分批构建，避免一次 `model_edit` 同时引入太多不确定性。

```text
For each layer/scope:
  1. model_read(scope)
  2. model_edit add_block
  3. model_read(scope) 获取 blk_* 与 physical_ports
  4. model_query_params 查询待配置参数
  5. model_edit configure
  6. model_edit connect
  7. model_read(scope) 验证连接
```

建议分层：

- **输入与激励层**：源、常量、参考、扰动。
- **控制/算法层**：控制器、滤波器、逻辑、限幅、计算块。
- **物理网络层**：Simscape 元件、参考、solver、物理域连接。
- **测量桥接层**：传感器、PS-Simulink Converter、Simulink-PS Converter。
- **记录与显示层**：Scope、To Workspace、To File、Mux、Bus/Selector。

### 2.4 连接规范

信号域：

```text
blk_A.y1 -> blk_B.u1
```

物理域：

```text
blk_A.port <-> blk_B.port
```

注意事项：

- 物理端口名以 `model_read.physical_ports` 为准。
- 如果 `model_read` 显示 `p`, `n`, `R`, `C`, `S`, `W` 等名字，优先使用这些名字。
- 如果只显示 `LConn1/RConn1`，可用 `LConn1/RConn1`，但应在连线后再次 `model_read` 确认语义。
- 物理信号端口与 conserving port 不能混接；转换器的物理信号端通常也显示为 `LConn1/RConn1`。
- 已连接的 conserving port 再连接通常表示并联支路，不是替换。改线前先 `disconnect`。

### 2.5 参数配置流程

通用顺序：

```text
model_query_params(params="all")
→ 识别字段名、单位字段、枚举字段
→ model_edit configure
→ model_query_params 或 evaluate_matlab_code get_param 复核
→ sim/update 编译验证
```

参数原则：

- 标量优先。
- 单位字段和值字段配套设置。
- 枚举值必须是当前版本合法枚举。
- 对未知或复杂掩膜，先查询再配置，不靠记忆猜字段。
- 配置返回 `status: ok` 不代表编译一定通过；仍需 `sim` 或 update 验证。

### 2.6 参数整定流程

当任务目标是让仿真波形接近参考曲线或满足动态指标时，按“先测量、
再归因、后整定”的顺序推进。

推荐顺序：

```text
确定验收指标和事件时间
→ 读取控制器、限幅、反馈比例、被控对象参数
→ 建立快速仿真配置
→ 每轮只改变一组相关参数
→ 记录数值指标和图像
→ 选择候选后恢复正式仿真配置
→ 最终仿真验证
```

整定原则：

- 先区分控制器问题、限幅问题、反馈比例问题和被控对象物理参数问题。
- 对级联系统，先确认内环能响应外环指令，再整定外环。
- 限幅、抗积分饱和、反馈比例和单位换算与 PI 参数同等重要。
- 如果执行器是单象限或有方向限制，不要假设控制器可以主动制动或反向补偿。
- 每轮保存指标表述，不只看图片；至少记录关键时间点、峰值、稳态值和扰动恢复值。
- 快速整定可临时放宽步长或缩短 StopTime，但最终交付必须恢复需求指定的求解器和步长。

### 2.7 编译与仿真

推荐最小仿真流：

```matlab
save_system(Model);
out = sim(Model, 'ReturnWorkspaceOutputs', 'on');
```

仿真前检查：

- `model_read` 中关键输入不应仍为 `?`。
- Simscape 网络必须有对应 Reference。
- Simscape 网络必须有 Solver Configuration。
- 观测信号应已接到数据出口。

仿真后检查：

- `sim` 无 error 中断。
- 关键数据变量存在。
- 时间范围覆盖预期 StopTime。
- 关键信号非全零、非全 NaN、非明显断线。

### 2.8 产物管理

仿真整定会产生大量中间数据。开始前先约定命名和清理策略。

- 中间轮次使用可识别前缀，例如 `fast_pass<N>`、`candidate_<N>`。
- 最终结果使用稳定名称，例如 `final_validation.mat/png`。
- 保留模型、最终数据、最终图像和用户提供的参考素材。
- 删除临时缓存、旧候选图、旧候选数据和已废弃备份。
- 若直接修改模型文件，先建立可识别备份；确认最终模型可用后再按交付要求决定是否保留。

---

## 3. 错误恢复与避坑指南

本节可包含具体错误现象，但解法应保持可迁移。

### 3.1 MCP / transport 层

#### 条目 1：SSE 网关二次连接崩溃

- **现象**

  第二次连接 SSE 时，网关窗口报：

  ```text
  Error: Already connected to a transport. Call close() before connecting to a new transport,
  or use a separate Protocol instance per connection.
  ```

  客户端侧可能报：

  ```text
  RemoteProtocolError: Server disconnected without sending a response
  RemoteDisconnected: Remote end closed connection without response
  ```

- **原因**

  某些 stdio-to-SSE 网关在第一个 SSE 客户端断开后，没有正确释放底层 MCP transport。第二个客户端连接会触发复用冲突。本项目已用 `supergateway_fixed` 修复上游 `supergateway` 3.4.3 的单例 `Server/Protocol` 复用问题。

- **处理**

  1. 优先确认 `scripts/StartMcpGatewayLoop.bat` 正在使用 `supergateway_fixed`，而不是 `npx -y supergateway`。
  2. 若旧网关已进入坏状态，在 `StartMatlabMcp.bat` 主窗口输入 `R` 或 `restart`，清理 gateway 与 MCP server 子进程后重启。
  3. 不要把该错误误判为 MATLAB 模型错误；它发生在 MCP transport 层。
  4. 交互式建模仍建议保持一个 MCP 会话完成，减少 attach 和初始化开销。

#### 条目 2：中断长 MCP 调用后重连卡住

- **现象**

  运行长时间仿真、参数扫描或大批量 `evaluate_matlab_code` 时，客户端被
  `Ctrl-C` 或任务中止打断。网关窗口显示：

  ```text
  SSE connection closed
  Client disconnected
  ```

  随后新建 `mcp_repl.py` 连接时长时间没有 `{"ready": ...}`，或卡在
  SSE 握手阶段不返回。

- **原因**

  客户端在 MCP tool call 尚未返回时被强制中断，可能让 SSE 网关、
  `matlab-mcp-core-server` 或 MATLAB 侧调用停留在半开状态。此时旧
  session 已断开，但底层 transport 或正在执行的 MATLAB 调用未完全释放。

- **处理**

  1. 不要反复启动新的客户端重试；先停止 sandbox 侧半开的 `mcp_repl.py`。
  2. 在宿主机 `StartMatlabMcp.bat` 主窗口输入 `R` 或 `restart`，重启
     MCP SSE 网关及其 MCP server 子进程，保留 MATLAB 会话。
  3. 等网关窗口重新显示 `Listening on port 8000` 后，再启动
     `mcp_repl.py`。

     Bash-like shell:

     ```bash
     python clients/mcp_repl.py --url http://host.docker.internal:8000/sse
     ```

     Windows PowerShell:

     ```powershell
     python .\clients\mcp_repl.py --url http://host.docker.internal:8000/sse
     ```

  4. 重新连接后先执行 `detect_matlab_toolboxes` 和简单
     `evaluate_matlab_code`，确认 transport、MATLAB 和工程目录恢复正常。

- **预防**

  - 长仿真或整定扫描必须拆成小批次；不要一次提交大网格、长 StopTime、
    且中途没有输出的 MCP 调用。
  - 对参数扫描，优先先用少量候选值和短 StopTime 验证，再扩大范围。
  - 如果必须运行长任务，应在 MATLAB 代码内部定期 `fprintf` 输出进度，
    并准备可复跑的批次边界。
  - 发生该问题时，不要误判为 Simulink 模型拓扑或参数错误；先恢复 MCP
    transport。

#### 条目 3：路径校验失败

- **现象**

  ```text
  path validation failed: \c\Users\... is not a valid absolute path
  ```

- **原因**

  Windows MATLAB 侧收到 Linux/WSL 风格路径。

- **处理**

  使用 MATLAB 所在系统的绝对路径格式，例如：

  ```text
  C:\Users\<User>\<Project>
  ```

### 3.2 `model_read` / `model_edit` 参数格式

#### 条目 4：`model_read` scope 或 depth 格式错误

- **现象**

  ```text
  SCOPE_INVALID
  Use 'root', 'blk_X', 'sf_X', or 'Model/Subsystem/Path'
  ```

  或：

  ```text
  depth has type "integer", want "string"
  ```

- **处理**

  - 根作用域使用 `scope="root"`。
  - `depth` 按工具 schema 传字符串，例如 `"0"`、`"1"`、`"inf"`。

#### 条目 5：`model_query_params` schema 与直觉不一致

- **现象**

  ```text
  missing properties: ["targets" "compile"]
  compile has type "boolean", want "string"
  params has type "array", want "string"
  ```

- **处理**

  按当前工具 schema 使用：

  ```json
  {
    "model": "ModelName",
    "targets": "blk_1",
    "params": "all",
    "compile": "false"
  }
  ```

  若需要少量参数且 schema 不支持列表，可用只读 `evaluate_matlab_code` + `get_param` 复核。

### 3.3 Simscape 端口与连接

#### 条目 6：物理端口名猜错

- **现象**

  ```text
  PORT_NOT_FOUND
  Physical port 'y1' not found
  Available: LConn1/RConn1
  ```

- **原因**

  Simulink 信号端口 `y1/u1` 与 Simscape 物理/物理信号端口不是同一命名体系。

- **处理**

  1. 用 `model_read` 查看 `physical_ports`。
  2. 若有语义名，优先用语义名：`p`, `n`, `R`, `C`, `S`, `W` 等。
  3. 若只有 `LConn1/RConn1`，使用这些端口名，并在连线后立即 `model_read` 验证。
  4. Converter 的 Simulink 侧用 `u1/y1`，物理信号侧用 `LConn1/RConn1` 或 `physical_ports` 显示名。

#### 条目 7：物理域混接

- **现象**

  ```text
  点输入只能创建符合相应物理建模域的连接规则的信号线连接
  ```

- **原因**

  不同物理域混接，例如 electrical conserving port 接 mechanical port，或 physical signal 接 conserving port。

- **处理**

  1. `model_read` 查看每个 `physical_ports` 的域信息。
  2. conserving port 只能接同域 conserving port。
  3. physical signal port 只能接 physical signal port 或对应 Converter。
  4. 不确定时先小批量连接；`status: partial` 后立刻 `model_read`。

#### 条目 8：Simscape 网络浮空或缺 solver

- **现象**

  `model_read` 中大量 `where p=?`、`where n=?`；仿真报浮动节点、代数约束、无参考或网络不完整。

- **处理**

  - 每个独立 Simscape 网络必须接 Reference。
  - 每个 Simscape 网络必须接 Solver Configuration。
  - 传感器、源、负载必须形成闭合路径。
  - 先搭最小源-网-载-测，再逐步加复杂度。

### 3.4 参数与掩膜

#### 条目 9：枚举值写入后编译失败

- **现象**

  `model_edit configure` 返回 `status: ok`，但 `sim` 报：

  ```text
  类 <enum class> 没有名为 '<value>' 的常量属性或静态方法
  ```

- **原因**

  字符串被写入掩膜字段，但不是当前 MATLAB/Simscape 版本的合法枚举常量。写入成功不等于编译成功。

- **处理**

  1. `model_query_params(params="all")` 或 `get_param` 查询当前值。
  2. 从同类块默认值或合法下拉项推断枚举常量。
  3. 避免凭旧版本经验猜枚举名。
  4. 配置后必须 `sim` 或 `set_param(Model,'SimulationCommand','update')` 编译验证。

#### 条目 10：单位字段非法

- **现象**

  ```text
  Invalid unit. Unit must be a char vector, a scalar string, or a scalar unit object.
  ```

- **原因**

  值字段和 `_unit` 字段组合不合法，或复杂表达式未按掩膜解析。

- **处理**

  - 标量值和单位分开设置。
  - 用块默认单位作参考。
  - 先对单块配置并复核，再批量配置。

#### 条目 11：用户要求直接编辑 `.slx`，不允许 MATLAB 保存模型

- **场景**

  用户明确要求不要用 MATLAB、`set_param` 或 `save_system` 修改模型，只能直接编辑 `.slx`。

- **处理**

  1. 先说明 `.slx` 是 zip 包，内部 XML 是实现细节；直接编辑风险高，必须缩小修改范围。
  2. 修改前复制备份，备份名必须能说明来源和时间点。
  3. 只改已确认的标量参数，不做拓扑重排；优先修改 `simulink/systems/system_root.xml`
     和配置集 XML 中的明确字段。
  4. 用结构化 XML 解析器修改，不用正则替换整段文本。
  5. 写回 zip 后运行压缩包完整性检查，并重新读取 XML 复核关键参数。
  6. 后续可用 MATLAB 只读加载和仿真，但不要调用会保存模型的命令。

- **复核**

  - 压缩包完整性通过。
  - 关键参数从 `.slx` 内部 XML 重新读取，值与预期一致。
  - MATLAB 只读 `load_system` 后 `get_param` 与 XML 结果一致。
  - 最终正式步长仿真成功。

#### 条目 12：PI 整定时只改增益无法解释波形

- **现象**

  增大或减小 PI 后，响应时间、稳态速度或扰动恢复趋势仍不符合参考；
  某些候选能改善启动，却恶化扰动恢复。

- **原因**

  动态行为可能由多类因素共同决定：

  - 外环输出限幅决定最大内环指令。
  - 内环输出限幅决定执行器是否单象限、是否可主动制动。
  - 反馈比例决定参考值、实际值和控制器量纲是否匹配。
  - 被控对象惯量、反电动势常数、阻尼和负载决定自然加速和自然稳速。
  - 传感器方向会影响电流突变的正负号显示。

- **处理**

  1. 先记录每个关键时间点的数值，不只凭图判断。
  2. 若启动慢且电流已达限幅，优先检查惯量、转矩/反电动势参数和电流限幅。
  3. 若超速后不能回到设定，检查执行器是否单象限，以及控制器是否能输出反向控制。
  4. 若扰动后恢复方向与参考相反，检查传感器方向和电压/电流符号约定。
  5. 每轮只改变一组相关参数，并保存简短指标摘要，避免无法归因。

### 3.5 仿真求解器与采样

#### 条目 13：模型参数不存在

- **现象**

  ```text
  block_diagram 没有名为 'SimscapeLogType' 的参数
  ```

- **原因**

  不同 MATLAB/Simscape 版本的模型级参数名不同，或该参数不可在当前对象上设置。

- **处理**

  - 非必要日志参数不要作为建模前置条件。
  - 必要时用 `get_param(Model,'ObjectParameters')` 查询后再设置。

#### 条目 14：Source sample time 警告

- **现象**

  ```text
  Source ... specifies that its sample time (-1) is back-inherited.
  ```

- **处理**

  连续模型中可将源块 `SampleTime` 显式设为 `"0"`，或根据离散设计设置为具体采样时间。

#### 条目 15：过零事件过多

- **现象**

  ```text
  1000 consecutive zero crossing events
  ```

- **处理**

  - 优先配置 Simscape Solver Configuration 的局部求解器。
  - 不要先强行全局 fixed-step，除非所有离散源和脉冲参数都已对齐。
  - 必要时简化理想开关或增加物理阻尼/寄生参数。

#### 条目 16：全局 fixed-step 与脉冲采样不整除

- **现象**

  ```text
  computed sample time ... is not an integer multiple of fixed step
  ```

- **处理**

  - 恢复全局 variable-step + Simscape local solver；或
  - 调整脉冲 Period/PhaseDelay/PulseWidth，使其均为 FixedStep 整数倍。

#### 条目 17：整定时正式步长过慢

- **现象**

  需求指定很小的最大步长，单轮完整仿真耗时很长，不适合多轮参数整定。

- **处理**

  - 先经用户确认是否允许临时放宽步长或缩短 StopTime。
  - 快速整定阶段使用临时求解配置，并在产物名中标记 `fast` 或 `tuning`。
  - 每轮只导出必要指标和小图，避免产生大量难清理产物。
  - 选定候选参数后，必须恢复需求指定的正式求解配置重新仿真。
  - 最终报告只引用正式配置结果；快速配置结果只作为整定过程依据。

### 3.6 数据记录与后处理

#### 条目 18：To File / To Workspace 格式假设错误

- **现象**

  索引越界，或按矩阵读却得到 `timeseries`。

- **处理**

  ```matlab
  S = load("file.mat");
  x = S.var;
  if isa(x, "timeseries")
      t = x.Time;
      y = x.Data;
  else
      t = x(1,:);
      y = x(2:end,:);
  end
  ```

#### 条目 19：`ReturnWorkspaceOutputs` 后从错误位置取变量

- **现象**

  仿真成功，但后处理时报：

  ```text
  函数或变量 '<name>' 无法识别
  ```

- **原因**

  使用 `sim(Model, "ReturnWorkspaceOutputs", "on")` 后，`To Workspace`
  变量可能保存在 `SimulationOutput` 对象中，而不是 base workspace。

- **处理**

  ```matlab
  out = sim(Model, "ReturnWorkspaceOutputs", "on");
  disp(out.who);
  x = out.get("signal_name");
  t = x.Time;
  y = x.Data;
  ```

  若模型或旧版本行为会把变量写到 base workspace，再用 `evalin` 作为兼容路径。

#### 条目 20：Simscape 日志节点字段硬编码失败

- **现象**

  ```text
  未识别类 'simscape.logging.Node' 的方法、属性或字段
  ```

- **处理**

  - 不硬编码 `.i`、`.v`、`.children`。
  - 用 `fieldnames` 或 try/catch 探测日志树。
  - 优先通过显式传感器 + Converter + To Workspace 获取验收信号。

---

## 4. 抽象验收与交付流程

本节保持领域无关，只描述可复用验收方法。

### 4.1 分层验收

按层推进：

```text
L0 环境可用
→ L1 结构完整
→ L2 编译/仿真成功
→ L3 数据出口正确
→ L4 行为满足需求
→ L5 交付物齐全
```

任一层失败，停止向下验收，回到第 3 节定位修复。

### 4.2 L0：环境可用

| 检查 | 动作 | 通过标准 |
|------|------|----------|
| MCP 可用 | `detect_matlab_toolboxes` | 返回版本和工具箱列表 |
| MATLAB 执行通道 | `evaluate_matlab_code` 打印 `pwd` | 有 stdout，路径正确 |
| 模型读写通道 | `model_read(root)` | `status: ok` |

### 4.3 L1：结构完整

| 检查 | 动作 | 通过标准 |
|------|------|----------|
| 块存在 | `model_read(root)` | 关键层的块均存在 |
| 连接完整 | 查看 `derived_info` | 非故意悬空端口已连接 |
| 物理网络完整 | 查看 `physical_ports` | Reference 与 Solver Configuration 已接入 |
| 参数已写入 | `model_query_params` / `get_param` | 关键参数值与预期一致 |
| 可保存 | `save_system` | `.slx` 更新时间和大小合理 |

### 4.4 L2：编译与仿真

| 检查 | 动作 | 通过标准 |
|------|------|----------|
| 编译 | update 或短时 `sim` | 无拓扑/参数/单位错误 |
| 完整仿真 | `sim(..., ReturnWorkspaceOutputs="on")` | 无 Error 中断 |
| 可复现 | 保存、关闭、重载后再仿真 | 仍可运行 |

失败时采集：

```matlab
try
    out = sim(Model, "ReturnWorkspaceOutputs", "on");
catch ME
    fprintf("%s\n", getReport(ME, "extended"));
end
```

### 4.5 L3：数据出口

| 检查 | 动作 | 通过标准 |
|------|------|----------|
| 变量存在 | `whos` / `load` / `fieldnames` | 所需数据可访问 |
| 时间范围 | `min(t)`, `max(t)` | 覆盖验收窗口 |
| 数据有效 | 检查 NaN、全零、长度 | 非空、非全 NaN、非误接常数 |
| 多通道记录 | 检查每个通道 | 通道数与设计一致 |

### 4.6 L4：行为验收

行为验收应由用户需求定义。通用方法包括：

- 稳态窗口平均值、峰值、峰峰值。
- 响应时间、超调量、恢复时间。
- 事件时间戳、相位、周期。
- 参数扰动前后趋势。
- 与参考模型或参考数据的误差范数。

验收结论应包含：

- 指标名。
- 计算窗口。
- 数值结果。
- 容差或定性判断。
- 是否通过。

### 4.7 L5：交付物

交付前确认：

- [ ] `.slx` 已保存。
- [ ] 仿真至少成功运行一次。
- [ ] 若整定时使用临时求解配置，最终已恢复正式配置并重新仿真。
- [ ] 数据文件已生成。
- [ ] 波形图或数值摘要已导出。
- [ ] 中间轮次数据、临时图、缓存和无用备份已清理。
- [ ] 说明使用的求解器、关键参数和已知限制。
- [ ] 若有偏差，说明偏差来源和后续可调参数。

### 4.8 最小回滚策略

1. 参数错误：仅 `model_edit configure` 单块修正。
2. 连接错误：`model_read` 定位 `blk_*`，再 `disconnect`/`connect`。
3. 物理网络错误：退回最小源-网-载-测闭环。
4. 求解器错误：先改 Solver Configuration，再改全局 solver。
5. 数据出口错误：先改显式传感器与记录块，不从复杂日志树硬取。

---

## 附录 A：推荐自检顺序

```text
1. detect_matlab_toolboxes
2. evaluate_matlab_code(project_path): print pwd/version
3. model_read(model, root, "0")
4. model_edit configure model config
5. model_edit add/config/connect in small batches
6. After each partial/large edit: model_read(root)
7. save_system
8. sim(..., ReturnWorkspaceOutputs="on")
9. inspect data class/time range
10. export summary/figure and report PASS/FAIL
```

---

*Skill version: 1.2 — adds parameter tuning workflow, direct `.slx` edit
guardrails, formal-vs-fast simulation validation, and cleanup practices.*
