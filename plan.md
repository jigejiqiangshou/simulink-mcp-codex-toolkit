# MATLAB/Simulink MCP 工具包独立发布计划

## 1. 发布结论

`mcp_config/` 和 `simulink_mcp_operation_skill.md` 可以单独组成一个 GitHub 项目发布。

这两部分已经具备独立项目价值：

- 提供 Windows 宿主机启动 MATLAB Agentic Toolkit MCP Server 的脚本。
- 提供从 Docker/sandbox/Codex 侧连接 MCP SSE 网关的 Python 客户端。
- 包含针对 `supergateway` 二次连接问题的本地修复版。
- 沉淀了一份可复用的 Simulink MCP 操作规范 skill。
- 记录了实际使用中遇到的 transport、路径、Simscape 端口、参数配置和仿真验证问题。

但当前目录仍带有个人工程上下文和机器绑定配置，不建议原样发布。发布前需要做一次通用化、清理和许可证整理。

## 2. 建议项目定位

建议新项目定位为：

> 面向 Codex/sandbox 的 MATLAB Simulink MCP 连接与操作工具包。

英文描述可使用：

> A practical Codex/sandbox toolkit for connecting to MATLAB/Simulink through MCP, with Windows startup scripts, SSE bridge fixes, Python MCP clients, and a reusable Simulink operation skill.

不建议把项目描述成完整 MCP server，因为当前项目主要提供的是：

- MCP 启动与桥接配置。
- sandbox 侧客户端脚本。
- `supergateway` 修复版。
- Simulink MCP 操作规范。

可选仓库名：

- `simulink-mcp-codex-toolkit`
- `matlab-simulink-mcp-codex-starter`
- `codex-simulink-mcp-bridge`
- `matlab-mcp-sandbox-toolkit`

## 3. 当前内容评估

### 3.1 建议迁移到新仓库的内容

以下内容适合作为新项目核心内容：

```text
mcp_config/README.md
mcp_config/mcp_repl.py
mcp_config/mcp_call.py
mcp_config/mcp_batch.py
mcp_config/StartMatlabMcp.bat
mcp_config/StartMcpGatewayLoop.bat
mcp_config/supergateway_fixed/
simulink_mcp_operation_skill.md
```

### 3.2 不建议迁移到工具仓库的内容

以下内容属于当前直流电机工程或仿真产物，不建议放进工具仓库：

```text
dc_motor_double_loop_mcp.slx
direct_xml_final_validation.mat
direct_xml_final_validation.png
quote/
slprj/
```

如果需要展示案例，可以后续单独建立 `examples/`，只放轻量说明、截图和最小示例，不要提交大型 `.mat`、Simulink 缓存和个人作业素材。

### 3.3 必须清理的内容

当前 `mcp_config/supergateway_fixed/node_modules` 不应提交到 GitHub。

应通过 `.gitignore` 排除：

```gitignore
node_modules/
__pycache__/
*.pyc
slprj/
*.mat
*.slxc
*.autosave
```

## 4. 建议仓库结构

建议把新仓库整理成如下结构：

```text
simulink-mcp-codex-toolkit/
  README.md
  LICENSE
  .gitignore

  skill/
    simulink_mcp_operation_skill.md

  scripts/
    StartMatlabMcp.bat
    StartMcpGatewayLoop.bat
    config.bat.example

  clients/
    mcp_repl.py
    mcp_call.py
    mcp_batch.py
    requirements.txt

  supergateway_fixed/
    README.md
    LICENSE
    package.json
    package-lock.json
    tsconfig.json
    tsconfig.build.json
    src/
    dist/
    tests/
    PATCH_NOTES.md

  examples/
    batch.example.json
```

说明：

- `skill/` 保存 Codex/agent 使用的 Simulink 操作规范。
- `scripts/` 保存 Windows 宿主机启动脚本。
- `clients/` 保存 sandbox 侧 MCP Python 客户端。
- `supergateway_fixed/` 保存修复后的网关实现。
- `examples/` 保存轻量示例，不放大型工程产物。

## 5. 具体修改意见

### 5.1 通用化 Windows 脚本配置

当前脚本中包含本机绝对路径，例如：

```bat
C:\Program Files\MATLAB\R2025b\bin\matlab.exe
C:\Users\Zhaoji\.matlab\agentic-toolkits\bin\matlab-mcp-core-server.exe
C:\Users\Zhaoji\.matlab\agentic-toolkits\simulink\tools\tools.json
```

发布版应新增 `scripts/config.bat.example`：

```bat
@echo off

set "MATLAB_EXE=C:\Program Files\MATLAB\R2025b\bin\matlab.exe"
set "MCP_SERVER=%USERPROFILE%\.matlab\agentic-toolkits\bin\matlab-mcp-core-server.exe"
set "MCP_TOOLS=%USERPROFILE%\.matlab\agentic-toolkits\simulink\tools\tools.json"
set "MCP_PORT=8000"
```

然后修改 `StartMatlabMcp.bat` 和 `StartMcpGatewayLoop.bat`：

- 优先读取同目录下的 `config.bat`。
- 如果 `config.bat` 不存在，提示用户复制 `config.bat.example`。
- 不再把个人路径硬编码为唯一配置。
- 保留默认端口 `8000`，但允许用户覆盖。

建议逻辑：

```bat
if exist "%~dp0config.bat" (
    call "%~dp0config.bat"
) else (
    echo Missing config.bat. Copy config.bat.example to config.bat and edit paths.
    pause
    exit /b 1
)
```

### 5.2 通用化 README

当前 `mcp_config/README.md` 更像当前工程记录。新仓库应将其升级为根目录 `README.md`。

建议 README 包含：

1. 项目简介。
2. 工作原理。
3. 环境要求。
4. Windows 宿主机配置。
5. sandbox/Codex 侧连接方法。
6. Python 客户端用法。
7. Simulink MCP 操作 skill 使用方式。
8. 常见问题。
9. 许可证说明。

应删除或改写强项目相关内容，例如：

```text
C:\Users\Zhaoji\Desktop\控制仿真\直流电动机双闭环控制
```

改成占位写法：

```text
C:\Users\<User>\<Project>
```

或者：

```text
<YOUR_SIMULINK_PROJECT_DIR>
```

### 5.3 整理 Python 客户端

当前 Python 客户端可用，但建议发布前增加：

- `clients/requirements.txt`
- `--url` 参数，允许覆盖默认 SSE 地址。
- 更清晰的错误信息。

建议 `requirements.txt`：

```text
mcp
httpx
anyio
```

当前默认地址：

```python
SSE_URL = "http://host.docker.internal:8000/sse"
```

建议改为：

```bash
python clients/mcp_repl.py --url http://host.docker.internal:8000/sse
```

如果不提供 `--url`，仍默认使用 `http://host.docker.internal:8000/sse`。

### 5.4 整理 `supergateway_fixed`

`supergateway_fixed` 是发布风险最高、也最有价值的部分。

必须处理：

- 保留原 `LICENSE`。
- 保留 `package.json` 中的原始 repository 信息，或在 README 中明确说明 fork 来源。
- 新增 `PATCH_NOTES.md` 说明修改点。
- 不提交 `node_modules/`。
- 确认 `package-lock.json` 和 `dist/` 是否需要保留。

建议 `PATCH_NOTES.md` 包含：

```text
# Patch Notes

This directory is based on supergateway 3.4.3.

The local patch changes the stdio-to-SSE behavior so that each SSE session owns
its own MCP Server/Protocol, SSE transport, and stdio child process. This avoids
the "Already connected to a transport" failure when a second SSE client connects
after the first client disconnects.

The original project is licensed under the MIT License. The original copyright
notice is preserved in LICENSE.
```

如果后续希望降低维护成本，可以考虑：

- 给上游 `supergateway` 提 PR。
- 或者把当前补丁整理成一个小 patch 文件，而不是长期维护完整 fork。

### 5.5 整理 Simulink MCP skill

`simulink_mcp_operation_skill.md` 本身质量较高，适合保留。

建议修改：

- 放入 `skill/` 目录。
- 文件名可以保留，或改为 `SKILL.md`。
- 保留 front matter。
- 删除过于绑定当前项目的表述。
- 保持“通用 MCP to MATLAB/Simulink 操作方法论”的定位。

建议在 README 中说明：

```text
Before using an agent to edit Simulink models, ask it to read:

skill/simulink_mcp_operation_skill.md
```

### 5.6 增加许可证

建议根目录使用 MIT License，除非你希望限制商用或再分发。

需要注意：

- 根目录 `LICENSE` 覆盖你自己写的脚本、README 和 skill。
- `supergateway_fixed/LICENSE` 保留原 MIT License。
- README 中增加第三方声明：

```text
supergateway_fixed/ is based on supergateway 3.4.3 by Supercorp, licensed under MIT.
Local modifications are documented in supergateway_fixed/PATCH_NOTES.md.
```

不要把 MathWorks/MATLAB Agentic Toolkit 的二进制、私有配置或 `tools.json` 内容提交到仓库。

## 6. 迁移执行计划

### 阶段 1：建立新仓库目录

1. 新建目录：

   ```text
   simulink-mcp-codex-toolkit/
   ```

2. 初始化 Git：

   ```bash
   git init
   ```

3. 新增基础文件：

   ```text
   README.md
   LICENSE
   .gitignore
   ```

### 阶段 2：迁移核心文件

从当前工程复制：

```text
simulink_mcp_operation_skill.md -> skill/simulink_mcp_operation_skill.md
mcp_config/mcp_repl.py -> clients/mcp_repl.py
mcp_config/mcp_call.py -> clients/mcp_call.py
mcp_config/mcp_batch.py -> clients/mcp_batch.py
mcp_config/StartMatlabMcp.bat -> scripts/StartMatlabMcp.bat
mcp_config/StartMcpGatewayLoop.bat -> scripts/StartMcpGatewayLoop.bat
mcp_config/supergateway_fixed -> supergateway_fixed
```

不要复制：

```text
mcp_config/supergateway_fixed/node_modules/
mcp_config/__pycache__/
slprj/
*.mat
```

### 阶段 3：脚本配置解耦

1. 新增 `scripts/config.bat.example`。
2. 修改 `StartMatlabMcp.bat` 读取 `config.bat`。
3. 修改 `StartMcpGatewayLoop.bat` 读取 `config.bat`。
4. 确认脚本内部没有个人路径。
5. README 中说明用户需要复制：

   ```text
   scripts/config.bat.example -> scripts/config.bat
   ```

### 阶段 4：客户端通用化

1. 新增 `clients/requirements.txt`。
2. 给 `mcp_repl.py`、`mcp_call.py`、`mcp_batch.py` 增加 `--url` 参数。
3. 默认地址保留为：

   ```text
   http://host.docker.internal:8000/sse
   ```

4. README 中补充虚拟环境和依赖安装方式：

   ```bash
   python -m venv .venv
   source .venv/bin/activate
   pip install -r clients/requirements.txt
   ```

   Windows PowerShell 可写：

   ```powershell
   .venv\Scripts\Activate.ps1
   pip install -r clients\requirements.txt
   ```

### 阶段 5：整理 `supergateway_fixed`

1. 删除 `node_modules/`。
2. 保留 `package-lock.json`。
3. 保留或重建 `dist/`。
4. 新增 `PATCH_NOTES.md`。
5. 在 `supergateway_fixed/README.md` 中补充：

   - 来源。
   - 修改原因。
   - 构建方式。
   - 运行方式。

6. 在根 README 中说明第三方许可证。

### 阶段 6：重写根 README

根 README 建议大纲：

```text
# Simulink MCP Codex Toolkit

## What This Project Provides
## Architecture
## Requirements
## Windows Host Setup
## Sandbox/Codex Client Setup
## Start MATLAB MCP Gateway
## Connect with Python REPL Client
## Use the Simulink MCP Operation Skill
## Common Failures and Recovery
## Repository Layout
## License
```

需要保留的高价值内容：

- 管理员运行 `StartMatlabMcp.bat` 的原因。
- 防火墙规则说明。
- `host.docker.internal:8000/sse` 连接方式。
- `sbx policy allow network ... localhost:8000` 示例。
- `model_read` / `model_edit` 使用边界。
- 二次连接崩溃问题和 `R/restart` 恢复流程。
- Windows MATLAB 路径不能写成 `/c/Users/...`。

需要泛化的内容：

- MATLAB 版本。
- 用户名。
- 工程路径。
- sandbox 名称。
- 具体直流电机工程上下文。

### 阶段 7：发布前本地验证

在新仓库执行：

```bash
git status
git ls-files | grep -E 'node_modules|__pycache__|slprj|\.mat$|\.pyc$'
```

期望：没有输出。

验证 Node 依赖：

```bash
cd supergateway_fixed
npm install --omit=dev --ignore-scripts
node dist/index.js --help
```

验证 Python 客户端：

```bash
python -m venv .venv
source .venv/bin/activate
pip install -r clients/requirements.txt
python clients/mcp_repl.py --help
```

在 Windows 宿主机上验证：

1. 复制 `scripts/config.bat.example` 为 `scripts/config.bat`。
2. 修改 MATLAB 和 Agentic Toolkit 路径。
3. 管理员运行 `scripts/StartMatlabMcp.bat`。
4. 确认网关窗口显示 `Listening on port 8000`。
5. 在 sandbox 中运行 `clients/mcp_repl.py`。
6. 执行 `detect_matlab_toolboxes`。
7. 执行简单 `evaluate_matlab_code`。

### 阶段 8：GitHub 发布

1. 创建 GitHub 仓库。
2. 首次提交：

   ```bash
   git add .
   git commit -m "Initial release"
   git branch -M main
   git remote add origin <repo-url>
   git push -u origin main
   ```

3. 给仓库添加 topics：

   ```text
   matlab
   simulink
   mcp
   codex
   model-context-protocol
   sandbox
   supergateway
   ```

4. 创建第一个 release：

   ```text
   v0.1.0
   ```

5. Release notes 建议写：

   ```text
   Initial release with Windows MATLAB MCP startup scripts, Python SSE clients,
   a patched supergateway for per-session stdio bridging, and a reusable
   Simulink MCP operation skill.
   ```

## 7. 发布前检查清单

- [ ] 已删除 `node_modules/`。
- [ ] 已删除 `__pycache__/`。
- [ ] 未提交 `.mat` 大型仿真数据。
- [ ] 未提交 `slprj/` Simulink 缓存。
- [ ] 未提交个人工程 `.slx`，除非它被明确放在 `examples/` 且体积可接受。
- [ ] 脚本不再硬编码个人用户名路径。
- [ ] README 使用 `<User>`、`<Project>`、`<YOUR_PATH>` 等占位符。
- [ ] `config.bat.example` 已提供。
- [ ] `config.bat` 已被 `.gitignore` 排除。
- [ ] `clients/requirements.txt` 已提供。
- [ ] `supergateway_fixed/LICENSE` 已保留。
- [ ] `supergateway_fixed/PATCH_NOTES.md` 已新增。
- [ ] 根目录 `LICENSE` 已新增。
- [ ] README 已说明 MathWorks/MATLAB Agentic Toolkit 需要用户自行安装。
- [ ] README 已说明本项目不包含 MathWorks 私有文件或工具箱。
- [ ] 本地至少跑通过一次 `detect_matlab_toolboxes`。
- [ ] 本地至少跑通过一次 `evaluate_matlab_code`。

## 8. 后续增强方向

发布 `v0.1.0` 后，可以逐步增强：

- 增加 PowerShell 版本启动脚本。
- 增加 Linux/macOS MATLAB 后端说明。
- 将 Python 客户端发布为可安装 CLI。
- 增加 GitHub Actions 做 Python lint 和 Node build。
- 把 `supergateway_fixed` 的修改整理为上游 PR。
- 增加一个最小 Simulink 示例模型，但避免提交大型仿真产物。
- 增加 Codex skill 安装说明。
- 增加故障诊断脚本，例如端口占用检查、SSE 健康检查、MATLAB session 检查。

## 9. 推荐的最小首发范围

为了尽快发布，`v0.1.0` 可以只包含：

- 通用化后的 Windows 启动脚本。
- Python MCP 客户端。
- 清理后的 `supergateway_fixed`。
- Simulink MCP operation skill。
- 完整 README。
- MIT License。

暂时不需要：

- 完整示例工程。
- PyPI 包。
- npm 包发布。
- 自动安装器。
- GitHub Actions。

首发目标应是“别人能按 README 手动跑通”，而不是一次性做成完整产品。
