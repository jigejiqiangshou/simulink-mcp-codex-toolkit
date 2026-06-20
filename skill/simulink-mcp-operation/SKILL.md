---
name: simulink-mcp-operation
description: >-
  Use this skill when operating MATLAB/Simulink or Simscape models through the
  MATLAB Agentic Toolkit MCP server, especially with model_read, model_edit,
  model_query_params, model_resolve_params, and evaluate_matlab_code for safe
  model inspection, structural edits, simulation, tuning, and validation.
---

# Simulink MCP Operation

This compatibility skill is the lightweight entry point for already-connected
MATLAB MCP work. It covers how to inspect, edit, simulate, tune, and validate
Simulink or Simscape models without loading every schema and troubleshooting
detail up front.

For the default end-to-end workflow, prefer `simulink-mcp-toolkit`, which first
runs the connection and doctor phases and then applies these operation rules.

For MCP setup, Windows host startup, SSE gateway diagnostics, sandbox Python
client preparation, proxy issues, or network-policy failures, return to the
connection phase in `simulink-mcp-toolkit` or use `matlab-mcp-connection` as the
focused reference.

## Scope

Use this skill for:

- Reading Simulink/Simscape model structure through `model_read`.
- Editing model topology or configuration through `model_edit`.
- Querying and resolving parameters through `model_query_params` and
  `model_resolve_params`.
- Running MATLAB code for model lifecycle, simulation, postprocessing, and
  artifact export through `evaluate_matlab_code`.
- Diagnosing model-operation failures after the MCP client is expected to be
  connected.

Do not use this skill as a setup guide for MCP server registration, client
implementation, gateway startup, sandbox environment variables, network policy,
or operating-system bootstrap scripts. Use `simulink-mcp-toolkit` or
`matlab-mcp-connection` for those connection-layer tasks.

## MCP Operating Rules

- Start with low-risk read-only checks before modifying models:
  `detect_matlab_toolboxes`, a small `evaluate_matlab_code`, then
  `model_read(model, scope="root", depth="0")`.
- Structural edits must use `model_edit` unless the user explicitly requests
  script-based modeling or direct `.slx` editing.
- Do not bulk-generate a full topology with `add_block` and `add_line` in
  MATLAB code to bypass `model_edit`.
- Use `blk_<N>` identifiers returned by `model_read` for connections and
  configuration targets. Do not hand-build block paths when IDs are available.
- `model_edit.operations` must be a single-line JSON array string.
- Every `model_edit` call must include `layout_mode`: `"full"` or
  `"incremental"`.
- After `status: partial`, immediately run `model_read`; do not continue from
  stale topology assumptions.
- Query mask/configuration parameters before setting unfamiliar fields.
- A successful `model_edit configure` does not prove the model compiles. Verify
  with update or `sim`.
- Keep generated `.slx`, `.mat`, images, and summaries inside the project
  directory.

## Tool Responsibilities

| Tool | Responsibility | Boundary |
| --- | --- | --- |
| `detect_matlab_toolboxes` | MATLAB/toolbox/license handshake | Read-only environment check |
| `evaluate_matlab_code` | `new_system`, `load_system`, `open_system`, `save_system`, workspace variables, `sim`, postprocessing, export | Do not use as the default topology editor |
| `model_read` | Read topology, ports, physical ports, `blk_*` IDs, derived structure | Run before and after structural edits |
| `model_edit` | Add/delete/configure/connect/disconnect blocks and model settings | Preferred tool for structural change |
| `model_query_params` | Inspect legal parameter names and current values | Use before unfamiliar mask edits |
| `model_resolve_params` | Resolve workspace references such as gains or config structs | Use when values are symbolic or inherited |

## Standard Workflow

### 1. Verify Connection

Use a staged check:

```text
detect_matlab_toolboxes
→ evaluate_matlab_code: print MATLAB version and pwd
→ model_read(model, scope="root", depth="0")
```

If `project_path` is passed to `evaluate_matlab_code`, verify MATLAB `pwd`.
Windows MATLAB needs a Windows absolute path such as
`C:/Users/<User>/<Project>` or escaped backslashes, not a WSL-style path.

For transport, gateway, proxy, sandbox network, or attach errors, switch to
`matlab-mcp-connection`. For schema, solver, Simscape, parameter, or logging
errors during model work, read
[references/troubleshooting.md](references/troubleshooting.md).

### 2. Read and Plan

Translate the request into:

- Model boundary: new or existing model, preserved interfaces, required files.
- Structure boundary: control/algorithm domain, Simscape physical domain,
  measurement/logging domain.
- Parameter boundary: known values, unknown values, tunable values.
- Acceptance boundary: required signals, metrics, tolerances, and artifacts.

Then run `model_read(root)` and inspect the current structure before editing.

### 3. Edit in Layers

Prefer small batches:

```text
model_read(scope)
→ model_edit add_block
→ model_read(scope) for blk_* and physical_ports
→ model_query_params for unfamiliar blocks
→ model_edit configure
→ model_edit connect/disconnect
→ model_read(scope) to verify
```

Common layers:

- Inputs and excitation.
- Control, algorithm, filtering, logic, saturation.
- Simscape physical network.
- Measurement bridges and converters.
- Logging, scopes, workspace outputs, file outputs.

For exact call shapes and JSON-string schemas, read
[references/tool-schemas.md](references/tool-schemas.md).

### 4. Handle Simscape Deliberately

Signal lines and physical connections are different:

```text
Simulink signal: blk_A.y1 -> blk_B.u1
Physical connection: blk_A.port <-> blk_B.port
```

Use `model_read.physical_ports` as the source of truth. Conserving ports,
physical signal ports, converters, references, and Solver Configuration blocks
have strict rules. For Simscape-specific connection guidance, read
[references/simscape-connections.md](references/simscape-connections.md).

### 5. Configure Parameters

Use this order:

```text
model_query_params
→ identify value/unit/enum fields
→ model_edit configure
→ model_query_params or get_param verification
→ update or sim compile check
```

If behavior must match a reference waveform or dynamic metric, read
[references/tuning-and-simulation.md](references/tuning-and-simulation.md).

### 6. Simulate and Inspect Data

Minimum MATLAB simulation pattern:

```matlab
save_system(Model);
out = sim(Model, "ReturnWorkspaceOutputs", "on");
```

Before simulation:

- Critical inputs should not remain as `?` in `model_read`.
- Each independent Simscape network must have a Reference.
- Each Simscape network must have a Solver Configuration.
- Acceptance signals should have explicit data exits.

After simulation:

- `sim` completed without an error.
- Required variables exist.
- Time range covers the requested StopTime or acceptance window.
- Key signals are not empty, all NaN, all zero by accident, or obviously
  disconnected.

### 7. Validate and Deliver

Use the layered acceptance model:

```text
L0 environment works
→ L1 structure complete
→ L2 compile/simulation succeeds
→ L3 data exits are correct
→ L4 behavior meets requirements
→ L5 deliverables are complete
```

For the detailed checklist and self-check order, read
[references/validation-checklist.md](references/validation-checklist.md).

## On-Demand References

- Load [references/tool-schemas.md](references/tool-schemas.md) when preparing
  MCP calls, writing `model_edit.operations`, querying parameters, or resolving
  workspace variables.
- Load [references/simscape-connections.md](references/simscape-connections.md)
  when editing physical networks, converters, conserving ports, Reference
  blocks, or Solver Configuration blocks.
- Load [references/troubleshooting.md](references/troubleshooting.md) when a
  schema, path, parameter, solver, simulation, or logging issue appears after
  the MCP connection is already healthy.
- Load [references/tuning-and-simulation.md](references/tuning-and-simulation.md)
  when tuning controllers, comparing waveforms, switching between fast and
  formal simulation settings, or cleaning tuning artifacts.
- Load [references/validation-checklist.md](references/validation-checklist.md)
  before final acceptance or delivery.
- Load [references/slx-direct-edit.md](references/slx-direct-edit.md) only when
  the user explicitly requires direct `.slx` zip/XML editing without MATLAB
  saving the model.
