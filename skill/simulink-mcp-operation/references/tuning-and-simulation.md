# Tuning and Simulation

Use this reference when the task is to match a waveform, tune controller
parameters, speed up simulation iterations, or compare formal validation
results.

## Tuning Sequence

Follow measurement before attribution before tuning:

```text
define metrics and event times
→ read controller, limits, feedback scaling, plant parameters
→ create fast simulation settings if allowed
→ change one related parameter group per round
→ record numeric metrics and plots
→ choose candidates
→ restore formal simulation settings
→ final validation simulation
```

## What to Inspect Before Changing PI Gains

- Controller gains and sample time.
- Output saturation and anti-windup settings.
- Feedback scaling and unit conversion.
- Inner-loop command limits when tuning an outer loop.
- Plant inertia, damping, resistance, torque constants, back EMF constants, and
  load disturbances.
- Sensor direction and sign conventions.
- Whether the actuator can apply reverse control or is single-quadrant.

## PI Tuning Heuristics

- If response is slow and the actuator is not saturated, increasing proportional
  gain may help.
- If response is slow while the actuator is saturated, gains are not the first
  bottleneck; inspect limits and plant parameters.
- If steady-state error remains without saturation, integral gain may help.
- If overshoot or disturbance recovery worsens, inspect anti-windup, output
  limits, actuator directionality, and feedback sign.
- In cascaded loops, confirm the inner loop tracks the outer-loop command
  before tuning the outer loop.
- Change one related group at a time and save a short metric summary per run.

## Fast vs Formal Simulation

Fast simulation is for search; formal simulation is for acceptance.

Fast tuning may temporarily:

- Shorten StopTime.
- Relax maximum step size.
- Reduce logging volume.
- Export only key metrics and compact plots.
- Scan a small candidate set before expanding.

Formal validation must:

- Restore requirement-specified solver, step size, StopTime, and logging.
- Re-run the selected candidate.
- Use only formal results in the final pass/fail statement.
- Note any residual mismatch and likely causes.

If the user explicitly requires fixed formal settings for every run, do not use
temporary fast settings without asking.

## Simulation Pattern

Minimum run:

```matlab
save_system(Model);
out = sim(Model, "ReturnWorkspaceOutputs", "on");
disp(out.who);
```

Capture extended errors:

```matlab
try
    out = sim(Model, "ReturnWorkspaceOutputs", "on");
catch ME
    fprintf("%s\n", getReport(ME, "extended"));
end
```

Use explicit data extraction:

```matlab
x = out.get("speed");
t = x.Time;
y = x.Data;
```

## Metrics to Record

Record enough numbers to explain decisions:

- Event times.
- Peak, trough, steady-window mean.
- Rise time, settling time, overshoot.
- Disturbance recovery time and recovered value.
- Saturation duration and max/min controller output.
- Final error against reference data or target value.

Do not rely only on plots for tuning decisions.

## Artifact Management

- Use names such as `fast_pass<N>`, `candidate_<N>`, and
  `final_validation`.
- Keep final `.slx`, final `.mat`, final figure, and summary.
- Remove obsolete candidate plots, temporary logs, caches, and abandoned
  backups unless the user asked to keep them.
- If temporary solver settings were used, make the final model state match the
  formal validation configuration.
