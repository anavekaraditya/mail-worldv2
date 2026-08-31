# Mailroom asset audit — second pass

## Verdict

The current assets are enough to establish the look of the room and create a first visual prototype. They are not yet enough for a production-ready game loop. The missing work is concentrated in four areas: camera-facing variants, interaction states, animation coverage, and import metadata.

## Ready now

| Area | Status | Notes |
|---|---|---|
| Room style | Ready | Palette, materials, lighting, and silhouette language are coherent. |
| Floor platform | Mostly ready | Top plane and fascia exist; additional edge/corner variants still needed. |
| Walls | Mostly ready | Straight wall modules exist; inside/outside corner and occlusion variants are missing. |
| Window, door, whiteboard | Base ready | Need open/closed or active/inactive states. |
| Bookcase, coat rack, plants | Ready for set dressing | Need back-facing/occluded variants only if camera can rotate. |
| Desk/furniture kits | Ready for set dressing | Specialist kits have useful identity differences. |
| Mail props | Base ready | Need state and category variants for gameplay feedback. |
| Character identities | Style ready | Need production animation sheets with locked frame specs. |

## Missing room assets

### Camera and occlusion variants

- Left-facing and right-facing versions of every freestanding prop
- Back-facing versions for characters and desks if the camera can pan or rotate
- Inside-left, inside-right, and rear wall corners
- Floor edge segments for all four sides plus corner caps
- Door open, door closed, and door with courier half-in/half-out
- Window daylight, evening, rain, and blinds/curtain state (one lighting set is enough for v1)
- Occlusion masks or depth layers for walls, desks, shelves, and characters
- Walkable floor mask and non-walkable furniture mask

### Missing set dressing

- Wall clock
- Framed art / notice print
- Wastebasket
- Rug or floor mat
- Cable bundle and power strip
- Small parcel stack / cardboard box cluster
- Server/router or printer prop for office texture
- Door-side delivery cart or parcel shelf

## Missing interaction-state assets

- Empty, half-full, and overflowing inbox trays
- Normal, unread, starred, priority, attachment, and urgent envelope variants
- Open envelope with letter, receipt, calendar invite, application, and invoice inserts
- Manager sorting stack: incoming, reading, categorized, handoff-ready
- Category-colored handoff folders for finance, calendar, tasks, applications, and urgent
- Summary card / thought bubble variants: new, processing, ready, needs user, completed
- Attention indicators: calm, watch, urgent, blocked, success, synced
- Click-to-walk marker, selection ring, path marker, handoff sparkle, and tray-drop effect

## Missing character motion

The current character atlas is a style/animation reference, not a final animation pack. For each of the six default characters, production needs:

- 8-frame walk cycle, three-quarter front
- 8-frame walk cycle, three-quarter back
- Mirrored left/right direction rules with tested foot anchors
- 4-frame idle loop with blink and breathing
- Sit, stand, and chair interaction transition
- Desk work loop matched to role
- Mail receive, inspect, handoff, point, wave, celebrate, and concerned poses
- Needs-attention, urgent, processing, and completed overhead states
- Consistent feet pivot, shadow size, frame dimensions, and origin metadata

Role-specific work loops:

- Mara: opens mail, scans, sorts into folders, hands off packet
- Fin: checks receipt, taps calculator, files payment
- Cleo: pins calendar card, checks time, highlights meeting
- Toby: writes checklist, checks item, stacks next action
- June: opens laptop, reads application, marks response
- Courier: enters, walks, presents envelope, exits
- User: walk, idle, greet, inspect desk, talk, receive summary

## Motion that is not character animation

- Door handle turn and door swing
- Door arrival bell / entry cue
- Courier bag sway while walking
- Envelope pickup, carry, handoff, flight, arrival, and tray drop
- Paper shuffle and folder stack movement
- Monitor glow / typing indicator
- Calendar page flip and clock tick
- Plant leaf sway (optional, low priority)
- Toast/panel transitions and reduced-motion versions

## Import and macOS-readiness gaps

The images are RGBA PNGs, but a production pack still needs:

- Exact atlas frame dimensions and row/column declarations
- JSON or YAML frame metadata for Phaser / SpriteKit import
- Stable pivot/anchor at the character feet and prop base
- 1× and 2× export policy (or a single retina-safe master)
- sRGB color profile and alpha-edge check on every export
- Naming convention for character, state, direction, and frame
- Collision polygons / walkable masks separate from visible art
- Individual preview thumbnails for art review
- Source/reference attribution and prompt/version record

## Recommended second-generation asset waves

### Wave A — room geometry and occlusion (highest priority)

Floor edges/corners, wall corners, door states, window state, occlusion/depth masks, walkable mask, delivery cart.

The first directional geometry generation was rejected during validation because its checkerboard background was baked into an RGB PNG. It must be regenerated with true RGBA alpha before it enters the production pack.

### Wave B — gameplay mail language

Envelope states, inbox tray states, category folders, summary bubbles, attention markers, handoff effects.

Generated and validated: `public/assets/mailroom-mail-states-atlas.png` and `public/assets/mailroom-interaction-effects-atlas.png` (both RGBA). They still need frame metadata and alpha-edge QA before runtime import.

### Wave C — character production motion

Directional walk, idle, role work loops, handoff poses, attention states, consistent frame metadata.

### Wave D — polish

Audio, lighting variants, small office set dressing, accessibility/reduced-motion alternates, import QA thumbnails.

## Final assessment

Do not generate more generic desks yet. The highest-value next assets are the room’s directional/depth variants and the mail handoff state library. Once those exist, the six character motion sets can be authored against a stable floor, occlusion, and interaction contract.
