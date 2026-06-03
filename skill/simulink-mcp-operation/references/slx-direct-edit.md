# Direct `.slx` Editing

Use this only when the user explicitly requires direct `.slx` zip/XML editing
and disallows MATLAB commands such as `set_param` or `save_system` from
modifying the model.

## Risk Boundary

`.slx` files are zip archives containing implementation-detail XML. Direct
editing can corrupt the model or silently break version-specific metadata.

Allowed only for narrow changes:

- Confirmed scalar parameter edits.
- Clearly identified configuration values.
- No topology rewiring.
- No block layout regeneration.
- No broad XML text replacement.

## Procedure

1. Confirm the user really forbids MATLAB save operations.
2. Create a timestamped backup that identifies the source model.
3. Inspect the zip contents and identify the smallest XML target, commonly
   `simulink/systems/system_root.xml` or a configuration-set XML.
4. Use a structured XML parser. Do not use regex to rewrite XML sections.
5. Change only confirmed fields.
6. Write the XML back into the zip while preserving unrelated entries.
7. Run a zip integrity check.
8. Re-read the edited XML and verify the exact values.
9. If allowed, load the model read-only in MATLAB and compare `get_param`
   results without saving.
10. Run final simulation only if the user's constraints allow it.

## Verification

Pass conditions:

- Backup exists.
- Zip integrity check passes.
- Edited XML can be parsed.
- Key parameters read back from the archive match the requested values.
- MATLAB read-only `load_system` and `get_param` agree when allowed.
- Formal simulation succeeds when allowed.

## Do Not

- Do not rewrite the entire `.slx`.
- Do not modify topology, line routing, or block IDs by hand.
- Do not use regex for XML structure.
- Do not call `save_system` after a direct edit unless the user relaxes the
  direct-edit constraint.
