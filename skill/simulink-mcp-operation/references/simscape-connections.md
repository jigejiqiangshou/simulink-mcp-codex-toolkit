# Simscape Connections

Use this reference when working with Simscape physical networks, conserving
ports, physical signal ports, converters, Reference blocks, or Solver
Configuration blocks.

## Port Types

Simulink signal ports:

```text
blk_A.y1 -> blk_B.u1
```

Simscape physical or physical signal ports:

```text
blk_A.port <-> blk_B.port
```

Rules:

- Use `model_read.physical_ports` as the source of truth.
- Conserving ports connect only to conserving ports from the same physical
  domain.
- Physical signal ports connect only to physical signal ports or the physical
  side of converters.
- Converter Simulink-side ports use `u1`/`y1`; converter physical-signal-side
  ports use names shown in `physical_ports`, often `LConn1` or `RConn1`.
- Do not guess `y1`/`u1` for Simscape physical ports.

## Port Names

Prefer semantic names when `model_read` provides them:

```text
p, n, R, C, S, W, A, B, +, -
```

If `model_read` only shows `LConn1` and `RConn1`, use those names and run
`model_read` again after connecting to verify the result.

## Reference and Solver Requirements

Each independent Simscape network needs:

- A domain Reference, such as Electrical Reference or Mechanical Rotational
  Reference.
- A Solver Configuration block connected to the physical network.
- A closed source-network-load-measurement path where required by the domain.

Symptoms of missing requirements:

- `model_read` shows many physical ports with `where p=?` or `where n=?`.
- Simulation reports floating nodes, missing reference, network incomplete, or
  algebraic constraint errors.

## Rewiring

An already-connected conserving port can represent an intentional branch. A new
connection may create a parallel network instead of replacing an old wire.

Before changing physical topology:

```text
model_read(scope)
→ disconnect old physical connection if it is not a branch
→ connect new physical connection
→ model_read(scope)
→ update or sim
```

## Safe Build Pattern

Build physical networks from a minimum closed network:

```text
source
→ network element
→ load/reference
→ sensor/converter
→ Solver Configuration
→ Reference
```

Then add complexity in small batches:

- Add one component or branch.
- Read physical ports.
- Connect only same-domain ports.
- Compile or run a short simulation.
- Continue only after the network remains valid.

## Frequent Failures

Physical port guessed as signal port:

```text
PORT_NOT_FOUND
Physical port 'y1' not found
Available: LConn1/RConn1
```

Fix: read `physical_ports` and use physical port names.

Mixed domains:

```text
点输入只能创建符合相应物理建模域的连接规则的信号线连接
```

Fix: inspect domains in `physical_ports`; do not connect electrical conserving
ports to mechanical ports or physical signal ports to conserving ports.

Floating network or missing solver:

Fix: add the required Reference and Solver Configuration, then verify with
`model_read` and compile.
