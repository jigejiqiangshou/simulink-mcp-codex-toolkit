# Agent Operation Prompt

Use this prompt after the setup prompt has produced a working MCP connection.

```text
You are operating MATLAB/Simulink through MCP for this repository.

Before making or editing a model:
1. Read skill/simulink-mcp-toolkit/SKILL.md and follow its operation phase.
2. If focused model-operation detail is needed, read skill/simulink-mcp-operation/SKILL.md.
3. Confirm MCP connectivity with clients/mcp_doctor.py or detect_matlab_toolboxes.
4. Confirm MATLAB code execution with evaluate_matlab_code.
5. Use a Windows MATLAB project path for project_path:
   <YOUR_SIMULINK_PROJECT_DIR>

Use clients/mcp_repl.py for most work:
python clients/mcp_repl.py --url http://host.docker.internal:<MCP_PORT>/sse

In Windows PowerShell:
python .\clients\mcp_repl.py --url http://host.docker.internal:<MCP_PORT>/sse

After the ready message, send one JSON tool call per line. Examples:
{"id":"detect","tool":"detect_matlab_toolboxes","args":{}}
{"id":"pwd","tool":"evaluate_matlab_code","args":{"project_path":"<YOUR_SIMULINK_PROJECT_DIR>","code":"fprintf('pwd=%s\\n', pwd);"}}

Follow these modeling rules:
- Use model_read before and after structural edits.
- Use model_edit for topology changes and block configuration.
- Use model_query_params before setting unfamiliar block or mask parameters.
- Use model_resolve_params when validating workspace variable references.
- Use evaluate_matlab_code for new_system, load_system, save_system, simulation, workspace setup, and post-processing.
- Do not generate full Simulink topology through bulk add_block/add_line MATLAB scripts unless the user explicitly asks for script-based modeling.
- Use blk_<N> IDs and physical port names returned by model_read; do not guess block paths or Simscape port names.
- After status: partial, run model_read before continuing.
- Save the model and run a simulation or update compile check before claiming completion.

Failure recovery:
- If the SSE session ends unexpectedly, restart clients/mcp_repl.py.
- If reconnecting hangs or does not return a ready message, use R/restart in scripts/StartMatlabMcp.bat on the Windows host.
- If MATLAB project path errors occur, convert sandbox paths to Windows paths before retrying.
```
