# Mailroom — overall asset final audit

**Scope:** final pre-implementation review of the complete visual, motion, data, audio, and packaging asset set for the macOS 2.5D isometric mailroom game.

**Verdict:** **Conditional pass — broad visual coverage is present, but the pack is not yet runtime-production-ready.** The room and character art direction is sufficiently covered to begin a controlled integration phase. Before calling the collection “complete,” the remaining runtime contracts, missing non-visual assets, and QA exports below must be closed.

## Coverage matrix

| Area | Current evidence | Status | Release note |
|---|---|---|---|
| Room shell | `mailroom-room-kit-atlas.png`, `mailroom-geometry-variants-atlas.png` | Present | Needs named slices, pivots, collision/depth metadata, and occlusion ordering. |
| Furniture and set dressing | `mailroom-furniture-kit-atlas.png` plus room kit | Present | Add isolated exports for any prop that must animate or be recolored. |
| Mail states | `mailroom-mail-states-atlas.png` | Present | Validate every state at runtime size; add attachment/thread variants if Gmail fixtures need them. |
| Interaction effects | `mailroom-interaction-effects-atlas.png` | Present | Define loop durations and reduced-motion alternatives. |
| Characters | 6 role characters + 2 onboarding avatars in `public/assets/characters/` | Present visually | Sheets are not yet a reliable fixed-grid runtime contract; add manifests, pivots, frame names, and normalized cells. |
| Character motion | Walk/idle/work/interaction intent documented | Partial | Current exports do not prove complete directional, seated, handoff, or work-loop coverage. |
| UI support art | No dedicated production UI/icon/empty-state pack identified | Gap | Needed for roster, side panel, Gmail connect, sync, offline, permission, and error states. |
| Audio | No shipped audio assets identified | Gap | Needed for room presence, door, footsteps, paper, handoff, notifications, and reduced-audio mode. |
| Gmail/data fixtures | Schema and categories documented, no fixture bundle identified | Partial | Add deterministic representative messages, sender/avatar fallbacks, labels, attachments, timestamps, and privacy states. |
| macOS delivery | PNG masters exist; no final import manifest or size budget | Partial | Add @1x/@2x policy, atlas packing, color/alpha checks, and packaging inventory. |

## What is ready

- The room has a coherent isometric visual language: floor platform, walls, windows, door, whiteboard, bookcase, coat rack, lighting, plants, desks, meeting area, mail cart, trays, and office clutter.
- The six default specialists and Courier are represented, plus male and female user onboarding characters.
- Mail progression and interaction feedback have dedicated visual references: incoming, unread, priority, urgent, categorized, routed, selection, path, handoff, sync, success, and attention cues.
- Older `mailroom-office.png` and `mailroom-props-atlas.png` files are RGB reference images, not production-transparent assets. They should remain reference-only.

## Remaining blockers (P1)

1. **Character import contract:** normalize every sheet to a documented grid/cell size; provide animation/state names, frame counts, feet pivot, draw order, shadow policy, and per-character JSON manifests. Do not rely on visual column counting.
2. **Motion completeness:** verify three-quarter front/back (and side or flip policy), idle, walk, turn, sit/stand, role work loop, receive, inspect, handoff, greet, urgent, success, and needs-attention states for every role.
3. **Room depth data:** provide walkable polygon, desk/door obstacles, interaction hotspots, floor height/depth bands, and foreground occluder masks. A visual atlas alone cannot drive navigation or correct sprite overlap.
4. **Non-visual support pack:** create audio plus production UI states/icons and Gmail connection/sync/error/privacy illustrations.
5. **Asset manifest and provenance:** list stable IDs, source file, atlas rectangle, logical size, pivot, scale, intended use, license/source, and checksum/version for every deliverable.

## Important follow-up gaps (P2)

- Isolated transparent exports for freestanding furniture and animated props (door, cart, tray, monitor, papers, plants), including left/right/back variants where the camera exposes them.
- Alpha-edge cleanup and matte-fringe inspection at retina scale; ensure no baked labels, opaque background pixels, or clipped contact shadows.
- Consistent shadow/contact blobs and selection rings for all characters and movable objects.
- Performance variants: packed atlases, compressed WebP/PNG policy where supported, texture-size budget, and a lower-cost effects set for reduced graphics mode.
- Localization-safe UI badges and text-free art; color plus shape/icon redundancy for urgency and status.
- Accessibility variants: reduced motion, reduced audio, high-contrast attention indicators, and non-color status cues.
- Additional decor/lighting variants can wait until after the room interaction loop is proven.

## Suggested acceptance gates

### Gate A — visual handoff

Every production asset is transparent where required, has a stable ID, contains no accidental baked UI text, and is delivered at the agreed logical/retina scale.

### Gate B — runtime import

A loader can import any room prop or character from metadata alone, place its pivot at the floor contact point, and select a named animation without manual cropping.

### Gate C — playable room loop

Courier enters through the door, delivers a mail object to Mara, Mara routes it, the responsible specialist reacts, and the user avatar can walk to and inspect that specialist without depth-order errors.

### Gate D — product states

Connected, syncing, offline, permission denied, classification failure, empty inbox, urgent mail, and completed mail all have visual/audio treatment and a reduced-motion path.

## Readiness snapshot

- **Art-direction coverage:** strong
- **Room object coverage:** strong
- **Character identity coverage:** complete for the default roster
- **Animation production readiness:** conditional
- **Runtime metadata/collision readiness:** not complete
- **UI/audio/data-state coverage:** incomplete
- **macOS packaging readiness:** conditional

No implementation changes were made during this audit. The next asset task should be the deterministic manifest/normalization pass and the missing UI, audio, room-depth, and Gmail-state assets—not another broad decorative generation pass.
