# Troubleshooting

Use this reference when MCP calls fail or when model edits compile poorly.
Classify the error first: transport, path, schema, Simscape port, parameter,
solver, or data logging.

## Transport and Gateway

### 1. SSE gateway crashes on a second connection

Symptoms:

```text
Error: Already connected to a transport. Call close() before connecting to a new transport,
or use a separate Protocol instance per connection.
RemoteProtocolError: Server disconnected without sending a response
RemoteDisconnected: Remote end closed connection without response
```

Cause: some stdio-to-SSE gateways fail to release the underlying MCP transport
after the first SSE client disconnects. This repository carries a fixed gateway
for that failure mode.

Handling:

- Confirm the gateway launcher uses the fixed gateway in this repository, not a
  plain upstream `supergateway` invocation.
- If the gateway is stuck, use the MCP launcher restart command in the host
  window to restart the gateway and MCP server child process while preserving
  MATLAB when possible.
- Do not treat this as a Simulink model failure.
- Prefer one MCP session for an interactive modeling run.

### 2. Reconnect hangs after interrupting a long MCP call

Symptoms:

```text
SSE connection closed
Client disconnected
```

New clients then hang during the SSE handshake or never produce a ready message.

Cause: the client was interrupted while a tool call was still running, leaving
the gateway, MCP server, or MATLAB-side call half-open.

Handling:

- Stop half-open client processes first.
- Restart the MCP gateway/server from the host launcher.
- Reconnect only after the gateway reports it is listening.
- Run `detect_matlab_toolboxes` and a small `evaluate_matlab_code` before
  continuing.

Prevention:

- Split long simulations and parameter scans into small batches.
- Start with short StopTime and few candidate values.
- Add MATLAB `fprintf` progress for long calls.

## Paths

### 3. Path validation fails

Symptom:

```text
path validation failed: \c\Users\... is not a valid absolute path
```

Cause: Windows MATLAB received a Linux/WSL-style path.

Handling: pass the absolute path in MATLAB's host OS format, such as
`C:/Users/<User>/<Project>` or escaped backslashes.

## MCP Schema

### 4. `model_read` scope or depth format error

Symptoms:

```text
SCOPE_INVALID
Use 'root', 'blk_X', 'sf_X', or 'Model/Subsystem/Path'
depth has type "integer", want "string"
```

Handling:

- Root scope is `"root"`.
- Use a returned ID such as `"blk_4"` for block scope.
- Pass `depth` as `"0"`, `"1"`, or `"inf"`.

### 5. `model_query_params` schema conflicts with intuition

Symptoms:

```text
missing properties: ["targets" "compile"]
compile has type "boolean", want "string"
params has type "array", want "string"
```

Handling:

```json
{
  "model": "ModelName",
  "targets": "[\"blk_1\"]",
  "params": "[\"all\"]",
  "compile": "false"
}
```

For selected params:

```json
{
  "model": "ModelName",
  "targets": "[\"blk_1\"]",
  "params": "[\"Gain\",\"SampleTime\"]",
  "compile": "false"
}
```

## Simscape Ports and Networks

### 6. Physical port name guessed wrong

Symptom:

```text
PORT_NOT_FOUND
Physical port 'y1' not found
Available: LConn1/RConn1
```

Handling:

- Read `physical_ports` from `model_read`.
- Prefer semantic physical port names when available.
- Use `LConn1`/`RConn1` only when those are the exposed names.
- Converter Simulink-side ports use `u1`/`y1`; physical-signal-side ports use
  `physical_ports`.

### 7. Physical domains are mixed

Symptom:

```text
点输入只能创建符合相应物理建模域的连接规则的信号线连接
```

Handling:

- Check each physical port's domain with `model_read`.
- Connect conserving ports only within the same domain.
- Connect physical signal ports only to physical signal ports or compatible
  converters.
- After `status: partial`, stop and read the model again.

### 8. Simscape network floats or lacks solver

Symptoms: `where p=?`, `where n=?`, floating node, algebraic constraint, no
reference, or incomplete network errors.

Handling:

- Add a Reference for each independent physical network.
- Add a Solver Configuration for each Simscape network.
- Build the minimum source-network-load-measurement loop first.

## Parameters and Masks

### 9. Enum value writes but compile fails

Symptom:

```text
类 <enum class> 没有名为 '<value>' 的常量属性或静态方法
```

Cause: `model_edit configure` can write a string that is not a legal enum value
for the current MATLAB/Simscape version.

Handling:

- Query all params or inspect default block values.
- Infer legal dropdown values from the current version, not old memory.
- Compile with update or `sim` after configuration.

### 10. Unit field is illegal

Symptom:

```text
Invalid unit. Unit must be a char vector, a scalar string, or a scalar unit object.
```

Handling:

- Keep value fields and `_unit` fields separate.
- Use default units as examples.
- Configure and verify one block before batching.

### 11. User demands direct `.slx` editing

This is high risk and outside normal MCP operation. Read
[slx-direct-edit.md](slx-direct-edit.md) and only proceed when the user
explicitly disallows MATLAB saving commands.

### 12. PI tuning cannot be explained by gain changes alone

Symptoms: changing PI gains does not explain response time, steady value, or
disturbance recovery; one candidate improves startup but worsens recovery.

Handling:

- Record numeric metrics at key times, not only plots.
- If startup is slow while current is saturated, inspect inertia, torque/back
  EMF parameters, and current limits.
- If overspeed cannot recover, inspect actuator directionality and whether
  reverse control is possible.
- If disturbance recovery has the wrong sign, inspect sensor direction and
  voltage/current sign conventions.
- Change one related parameter group per round.

## Solver and Sampling

### 13. Model parameter does not exist

Symptom:

```text
block_diagram 没有名为 'SimscapeLogType' 的参数
```

Handling:

- Do not make nonessential logging parameters prerequisites.
- Query `get_param(Model, "ObjectParameters")` before setting version-dependent
  model parameters.

### 14. Source sample time warning

Symptom:

```text
Source ... specifies that its sample time (-1) is back-inherited.
```

Handling: in continuous models, set source `SampleTime` to `"0"` when
appropriate; in discrete models, set the intended sample time.

### 15. Too many zero-crossing events

Symptom:

```text
1000 consecutive zero crossing events
```

Handling:

- Prefer configuring the Simscape Solver Configuration local solver first.
- Avoid forcing global fixed-step before discrete sources and pulses are
  aligned.
- Simplify ideal switches or add physical damping/parasitics when appropriate.

### 16. Fixed-step is not divisible by pulse/sample settings

Symptom:

```text
computed sample time ... is not an integer multiple of fixed step
```

Handling:

- Restore global variable-step with Simscape local solver, or
- Adjust Period, PhaseDelay, and PulseWidth to be integer multiples of
  FixedStep.

### 17. Formal step size is too slow for tuning

Handling:

- Ask whether temporary faster settings are allowed when the requirement fixes
  a very small maximum step.
- Use temporary StopTime/step settings only during tuning.
- Mark intermediate artifacts with `fast` or `tuning`.
- Restore formal solver and step settings for final validation.

## Data Recording and Postprocessing

### 18. To File / To Workspace format assumption fails

Symptom: indexing errors, or code expects a matrix but receives `timeseries`.

Use defensive extraction:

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

### 19. `ReturnWorkspaceOutputs` stores data elsewhere

Symptom:

```text
函数或变量 '<name>' 无法识别
```

Cause: with `sim(Model, "ReturnWorkspaceOutputs", "on")`, To Workspace values
may live in the returned `SimulationOutput`, not base workspace.

Handling:

```matlab
out = sim(Model, "ReturnWorkspaceOutputs", "on");
disp(out.who);
x = out.get("signal_name");
t = x.Time;
y = x.Data;
```

Use `evalin` only as a compatibility fallback when a model or MATLAB version
writes values to base workspace.

### 20. Simscape logging node fields are hard-coded

Symptom:

```text
未识别类 'simscape.logging.Node' 的方法、属性或字段
```

Handling:

- Do not hard-code `.i`, `.v`, or `.children`.
- Probe the logging tree with `fieldnames` or try/catch.
- Prefer explicit sensors, converters, and To Workspace blocks for acceptance
  signals.
