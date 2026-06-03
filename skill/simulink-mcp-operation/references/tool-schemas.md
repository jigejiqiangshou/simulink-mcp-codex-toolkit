# MCP Tool Schemas and Call Templates

Use these details when forming MCP calls. Several parameters are JSON strings,
not native arrays or booleans.

## General Rules

- Prefer `model_read` to obtain `blk_<N>` IDs before configuration or
  connection.
- Keep `model_edit.operations` as a single-line JSON array string.
- Keep `model_query_params.targets` as a JSON array string such as
  `"[\"blk_1\"]"`.
- Keep `model_query_params.params` as a JSON array string such as
  `"[\"all\"]"` or `"[\"Gain\",\"SampleTime\"]"`.
- Keep `compile` as a string: `"false"` or `"true"`.
- Keep `depth` as a string: `"0"`, `"1"`, or `"inf"`.
- After `status: partial`, run `model_read` before further edits.

## `model_read`

Purpose: read model structure, ports, physical ports, `blk_*` IDs, connections,
and derived information.

Common arguments:

```json
{
  "model": "ModelName",
  "scope": "root",
  "depth": "0"
}
```

Valid `scope` forms:

- `"root"`
- `"blk_12"`
- `"sf_3"`
- `"Model/Subsystem/Path"`

Use `depth="0"` for root status, `"1"` for local context, and `"inf"` only when
the extra context is worth the response size.

## `model_edit`

Purpose: add/delete/configure/connect/disconnect blocks and model settings.

Common shape:

```json
{
  "model": "ModelName",
  "layout_mode": "incremental",
  "operations": "[{\"op\":\"configure\",\"target\":\"blk_1\",\"params\":{\"Gain\":\"Kp\"}}]"
}
```

Configure a model-level setting:

```json
{
  "model": "ModelName",
  "layout_mode": "full",
  "operations": "[{\"op\":\"configure_model\",\"params\":{\"StopTime\":\"10\",\"Solver\":\"ode23t\"}}]"
}
```

Add a block:

```json
{
  "model": "ModelName",
  "layout_mode": "incremental",
  "operations": "[{\"op\":\"add_block\",\"source\":\"simulink/Math Operations/Gain\",\"name\":\"Kp\"}]"
}
```

Configure a block:

```json
{
  "model": "ModelName",
  "layout_mode": "incremental",
  "operations": "[{\"op\":\"configure\",\"target\":\"blk_4\",\"params\":{\"Gain\":\"Kp\",\"SampleTime\":\"0\"}}]"
}
```

Connect Simulink signal ports:

```json
{
  "model": "ModelName",
  "layout_mode": "incremental",
  "operations": "[{\"op\":\"connect\",\"src\":\"blk_1.y1\",\"dst\":\"blk_2.u1\"}]"
}
```

Connect Simscape physical ports:

```json
{
  "model": "ModelName",
  "layout_mode": "incremental",
  "operations": "[{\"op\":\"connect\",\"src\":\"blk_5.p\",\"dst\":\"blk_6.p\"}]"
}
```

Disconnect before rewiring:

```json
{
  "model": "ModelName",
  "layout_mode": "incremental",
  "operations": "[{\"op\":\"disconnect\",\"src\":\"blk_5.p\",\"dst\":\"blk_6.p\"}]"
}
```

## `model_query_params`

Purpose: inspect parameter names, current values, mask fields, and sometimes
legal object parameters before configuration.

All examples below use JSON array strings for `targets` and `params`.

Query all parameters for one target:

```json
{
  "model": "ModelName",
  "targets": "[\"blk_1\"]",
  "params": "[\"all\"]",
  "compile": "false"
}
```

Query selected parameters:

```json
{
  "model": "ModelName",
  "targets": "[\"blk_1\"]",
  "params": "[\"Gain\",\"SampleTime\"]",
  "compile": "false"
}
```

Query multiple targets:

```json
{
  "model": "ModelName",
  "targets": "[\"blk_1\",\"blk_2\"]",
  "params": "[\"all\"]",
  "compile": "false"
}
```

Use `compile="true"` only when compiled values are needed and the model is
expected to compile. For fragile models, start with `compile="false"`.

## `model_resolve_params`

Purpose: resolve workspace references, expressions, or inherited values used by
blocks and model settings.

Typical use:

```json
{
  "model": "ModelName",
  "targets": "[\"blk_1\"]",
  "params": "[\"Gain\"]"
}
```

Use it when `model_query_params` returns symbolic values such as `Kp`, a
structure field, or a mask expression and the actual numeric value matters for
simulation or validation.

## `evaluate_matlab_code`

Use this for model lifecycle, workspace setup, simulation, postprocessing, and
export:

```matlab
v = ver("MATLAB");
fprintf("MATLAB %s ready. pwd=%s\n", v.Release, pwd);
```

```matlab
new_system(Model);
open_system(Model);
save_system(Model);
```

```matlab
assignin("base", "Kp", 2.5);
out = sim(Model, "ReturnWorkspaceOutputs", "on");
disp(out.who);
```

Avoid using it to generate an entire model topology unless the user asked for a
scripted model builder.

## Common Schema Mistakes

- `depth` as an integer instead of a string.
- `compile` as a boolean instead of `"false"` or `"true"`.
- `targets` as `"blk_1"` instead of `"[\"blk_1\"]"`.
- `params` as `"all"` or `["all"]` instead of `"[\"all\"]"`.
- `operations` as a native array instead of a single-line JSON array string.
