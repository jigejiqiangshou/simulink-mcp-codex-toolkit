# Validation Checklist

Use this before final acceptance or delivery. Validate in layers and stop at
the first failed layer.

## Layered Acceptance

```text
L0 environment works
→ L1 structure complete
→ L2 compile/simulation succeeds
→ L3 data exits are correct
→ L4 behavior meets requirements
→ L5 deliverables are complete
```

## L0 Environment

| Check | Action | Pass condition |
| --- | --- | --- |
| MCP reachable | `detect_matlab_toolboxes` | MATLAB version and toolboxes returned |
| MATLAB code channel | `evaluate_matlab_code` prints version and `pwd` | stdout returns and path is correct |
| Model read channel | `model_read(root)` | `status: ok` |

## L1 Structure

| Check | Action | Pass condition |
| --- | --- | --- |
| Blocks exist | `model_read(root)` | Required layers and blocks are present |
| Connections complete | Inspect `derived_info` and ports | No unintended floating ports |
| Physical network complete | Inspect `physical_ports` | Reference and Solver Configuration connected |
| Parameters written | `model_query_params` or `get_param` | Key values match intent |
| Saved model | `save_system` | `.slx` timestamp and size are plausible |

## L2 Compile and Simulation

| Check | Action | Pass condition |
| --- | --- | --- |
| Compile | update or short `sim` | No topology, parameter, or unit errors |
| Full simulation | `sim(..., ReturnWorkspaceOutputs="on")` | No error interruption |
| Reproducible run | Save, close, reload, simulate | Still runs |

Error capture:

```matlab
try
    out = sim(Model, "ReturnWorkspaceOutputs", "on");
catch ME
    fprintf("%s\n", getReport(ME, "extended"));
end
```

## L3 Data Exits

| Check | Action | Pass condition |
| --- | --- | --- |
| Variables exist | `out.who`, `load`, `fieldnames` | Required data is accessible |
| Time range | `min(t)`, `max(t)` | Covers acceptance window |
| Data valid | check size, NaN, all-zero | Nonempty and plausibly connected |
| Channels correct | inspect channel count/order | Matches design |

## L4 Behavior

Define behavior from the user request. Common metrics:

- Steady-window mean, peak, trough, peak-to-peak value.
- Rise time, overshoot, settling time, recovery time.
- Event timestamps, phase, period.
- Trends before and after parameter disturbances.
- Error norm against reference model or reference data.

Acceptance statement should include:

- Metric name.
- Calculation window.
- Numeric result.
- Tolerance or qualitative criterion.
- Pass/fail conclusion.

## L5 Deliverables

Before final response:

- `.slx` is saved.
- Simulation ran successfully at least once.
- Formal solver and step settings were restored after any fast tuning.
- Final data file exists when requested.
- Final plot or numeric summary exists when requested.
- Intermediate tuning files, temporary plots, caches, and obsolete backups are
  cleaned up.
- Solver, key parameters, and known limitations are documented in the response
  or generated summary.
- Any mismatch is explained with likely source and next tunable parameters.

## Minimum Rollback Strategy

1. Parameter error: use `model_edit configure` on the specific block.
2. Connection error: `model_read`, then targeted `disconnect`/`connect`.
3. Physical network error: return to a minimum source-network-load-measurement
   loop.
4. Solver error: adjust Solver Configuration before changing global solver.
5. Data exit error: add explicit sensors and logging blocks before mining
   complex logs.

## Quick Self-Check Order

```text
1. detect_matlab_toolboxes
2. evaluate_matlab_code(project_path): print pwd/version
3. model_read(model, root, "0")
4. model_edit configure model settings
5. model_edit add/config/connect in small batches
6. model_read(root) after each partial or large edit
7. save_system
8. sim(..., ReturnWorkspaceOutputs="on")
9. inspect data class and time range
10. export summary/figure and report PASS/FAIL
```
