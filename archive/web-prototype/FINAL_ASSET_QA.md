# Final asset QA

## Overall result

**Conditional pass — visual collection complete, runtime pack not yet import-ready.**

The room, furniture, geometry, mail, effects, and eight character sheets are present and visually coherent. The pack still needs a technical import pass before animation can be wired into a desktop app.

## Verified passes

- 8 character sheets exist: Mara, Fin, Cleo, Toby, June, Courier, User Male, User Female.
- Character sheets report PNG RGBA with transparent corner pixels.
- Room geometry atlas reports PNG RGBA with transparent corner pixels.
- Mail-state atlas reports PNG RGBA with transparent corner pixels.
- Interaction-effects atlas reports PNG RGBA with transparent corner pixels.
- Furniture kit and room kit are present.
- Six default specialists plus two onboarding choices are covered.
- Room-first categories from the inventory are represented: architecture, desks, props, mail, and interaction feedback.

## Failed or conditional checks

### P1 — Character frame contract

The generated character sheets have inconsistent canvas dimensions and do not reliably follow the requested strict 8-column grid. Several visually read as seven columns. They need deterministic frame slicing and a final per-sheet manifest.

### P1 — Animation coverage

Front/back walk, idle, work, and interaction rows are represented visually, but motion cadence, identity lock, and accessory continuity need frame-by-frame review. The sheets are not yet proven as seamless loops.

### P1 — Import metadata

No JSON/YAML frame rectangles, animation names, FPS, pivots, feet anchors, or texture scale metadata exists yet.

### P1 — Collision and depth data

The visual room kit does not include authored walkable polygons, furniture collision polygons, or a verified occlusion/depth order file.

### P2 — Alpha-edge cleanup

Generated character and prop edges show colored matte fringes in places. These may be acceptable at small scale but require a retina-size alpha-edge inspection.

### P2 — Directional prop coverage

Room architecture now has useful directional variants. Freestanding furniture still needs a formal decision on whether the camera rotates; if it does, left/right and back-facing versions remain necessary.

### P2 — Audio

No audio assets have been collected yet: room ambience, footsteps, door, handoff, paper, notification, and success cues remain open.

## Asset quality matrix

| Pack | Present | RGBA | Runtime metadata | QA status |
|---|---:|---:|---:|---|
| Room geometry | Yes | Yes | No | Conditional |
| Furniture | Yes | Yes | No | Conditional |
| Mail states | Yes | Yes | No | Conditional |
| Interaction effects | Yes | Yes | No | Conditional |
| Characters (8) | Yes | Yes | No | Conditional |
| Audio | No | n/a | n/a | Missing |

## Release gate

The asset collection is ready to move into a dedicated import/cleanup phase. It is not ready to be called a finished animation runtime pack until the frame manifests, pivots, collision masks, depth rules, and alpha cleanup are complete.

The older RGB files `mailroom-office.png` and `mailroom-props-atlas.png` remain reference-only and should not be imported as runtime sprites.
