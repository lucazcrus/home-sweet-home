# Home project conventions

- Maintain one Godot project at the repository root. Do not create another app, web runtime, or versioned room folder. Git history provides previous revisions.
- The current app targets personal use on Macs. iPad/iPhone work is deferred.
- Preserve furniture IDs, meter units, floor pivots and layout compatibility. New collision metadata belongs in the authored asset manifest.
- Keep per-object materials independent so changing a color never edits another object or its wood/metal accents.
- Validate imported geometry, physics, actual input and persistence through the real Godot engine. Do not equate headless tests or Blender previews with native Mac GPU validation.
- Use `tools/validate-godot.sh` for relevant regression gates and keep generated builds/caches outside Git.
- Update `STATUS.md` with completed work, concrete limitations and the next useful task. Do not mark the user's Mac folder or GitHub updated until confirmed.
