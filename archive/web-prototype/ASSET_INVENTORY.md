# Mailroom game — asset inventory (pre-build)

This is the proposed collection plan for the interactive 2.5D low-poly personal mailroom. No game implementation is implied by this document; it is the art, motion, audio, and data checklist to approve before production.

## 1. Visual foundation

- Isometric room tile/grid guide and camera-safe composition guide
- Warm neutral palette: honey wood, butter floor, sage furniture, dusty coral accents, pale teal glass
- Material references: painted plaster, wood grain, frosted glass, paper, ceramic, brushed metal
- Lighting set: soft key light, contact shadows, warm bounce, subtle ambient occlusion
- Background/environment treatment: quiet warm exterior gradient behind the room

## 2. Room architecture

- Floor platform: top plane, left fascia, right fascia, corner caps
- Two back walls with baseboards and top trim
- Window module: frame, glass, mullions, sky/city reflection, curtain option
- Door module: frame, blue glass panel, handle, hinges, threshold mat
- Wall sockets, light switch, small wall lamp
- Whiteboard: frame, board surface, pins, notes, marker tray
- Bookcase: frame, shelves, colorful books, boxes, trailing plant
- Coat rack with hooks and base
- Filing cabinet and drawer handles
- Plant set: tall, medium, tabletop, planter variations
- Meeting area: table, four chairs, papers, plant centerpiece
- Decorative set dressing: framed prints, wall clock, rug, wastebasket, cardboard boxes

## 3. Specialist desk kits

Every specialist needs a unique desk kit so the room reads as a working office rather than repeated furniture.

- Manager / Mara: central desk, monitor, inbox tray, sorter, red priority flag, tablet
- Finance / Fin: desk, monitor, calculator, receipt stack, coffee cup, green filing cabinet
- Calendar / Cleo: desk, monitor, calendar board, appointment cards, desk plant
- Tasks / Toby: desk, checklist stack, sticky notes, timer, pencil cup
- Applications / June: desk, laptop, folder stack, interview cards, small lamp
- User character: approachable “home base” desk or free-standing personal station
- Courier drop zone: door mat, delivery bag, mail cart, incoming-mail tray

## 4. Characters

Six primary character identities, each with a consistent silhouette, palette, accessory, and animation set:

- Mara — manager, coral cardigan, tablet
- Fin — finance, mustard sweater, lanyard and coffee
- Cleo — calendar, teal top, calendar folder
- Toby — tasks, lavender sweater, glasses and checklist
- June — applications, sage jacket, slim laptop
- Courier — blue uniform, cap, satchel, sealed envelope

For each character, collect:

- Idle loop (breathing, blink, small prop motion)
- Four/eight-frame walk cycle
- Walk directions: three-quarter front, three-quarter back, left/right flip where acceptable
- Sit/stand transition for desk work
- Work loop: typing, reading, sorting, checking, filing
- Attention states: calm, thinking, needs attention, urgent, success
- Interaction poses: greeting, receiving mail, handing off mail, pointing, celebrating
- Shadow/contact blob and selection ring
- Portrait/icon crop for the side panel and roster

## 5. Mail and information objects

- Sealed envelope variants: normal, priority, unread, starred
- Open envelope and letter insert
- Mail stack, paper sheet, receipt, invoice, meeting invite, job application, payment notice
- Inbox tray with empty, half-full, and overflowing states
- Manager’s summary card / handoff packet
- Specialist handoff packet with category color
- Floating “mail in transit” envelope animation
- Notification badge, attention bubble, urgent marker, completed marker
- Optional Gmail source indicators: sender avatar, attachment chip, thread count

## 6. Game interaction assets

- Click-to-walk destination marker
- Character selection ring and hover glow
- Door arrival cue and courier path marker
- Mail handoff sparkle / paper trail
- Desk interaction hotspot marker
- “Needs your attention” overhead icon set
- Success burst, unread pulse, and quiet idle state
- Optional thought bubbles for short summaries

## 7. Interface assets around the room

- Team roster panel and character dots
- Room status counter and inbox/routed counters
- Mailroom toast notification
- Specialist detail side panel
- Message list rows with sender initials/avatars
- Priority callout card
- Keyboard/mouse movement hint
- Focus list button and archive button states
- Settings, Gmail connection, sync status, and account avatar icons
- Empty, loading, offline, permission-denied, and sync-error illustrations

## 8. Animation and motion library

- Character locomotion, easing, turns, pauses, path-following
- Door open/close and courier entrance/exit
- Envelope pickup, handoff, flight, arrival, and tray drop
- Desk work loops with subtle prop movement
- Attention pulses that do not overwhelm the room
- Panel open/close, toast enter/exit, hover feedback
- Reduced-motion variants for every nonessential loop

## 9. Audio (optional but recommended)

- Room ambience: soft HVAC, distant city, paper movement
- Footsteps by floor surface
- Door open/close and soft arrival chime
- Paper shuffle, tray drop, envelope handoff
- Desk-specific micro sounds: keyboard, calculator, pen, calendar flip
- Notification, urgent, success, and panel-open cues
- Calm looping music layer with reduced-motion/reduced-audio consideration

## 10. Gmail/data content requirements

- OAuth/connect account illustration and permission state
- Sync progress and last-synced indicator
- Representative message fixtures for each specialist category
- Sender avatar fallback, attachment icon, thread count, timestamp, labels
- Summary content schema: what it is, why it matters, suggested next action, due date, confidence
- Routing rules for payments, meetings, applications, tasks, urgent information, and uncategorized mail
- Privacy states: hidden message body, redacted preview, disconnected account, failed classification

## 11. Delivery formats

- Character sprites: transparent PNG or texture atlas, fixed cell size, consistent anchor at feet
- Room props: transparent PNG atlas and/or layered vector/Phaser-native equivalents
- UI icons: SVG or monochrome vector set
- Audio: WAV for short effects, OGG/AAC for loops
- Data fixtures: JSON with stable IDs and category metadata
- Export checklist: alpha preserved, no baked labels, no cropped shadows, consistent scale, retina-safe resolution

## Current generated references

- `public/assets/mailroom-characters-sprite-atlas.png` — style/animation reference atlas
- `public/assets/mailroom-props-atlas.png` — room prop reference atlas

## Confirmed production decisions

- Assets should be production-ready for the macOS desktop app: transparent RGBA PNGs, retina-safe resolution, stable anchors, and modular exports.
- The default roster is six characters: Mara, Fin, Cleo, Toby, June, and the Courier. Travel, shopping, and health are later expansion categories.
- The first asset pass prioritizes the complete room kit and furnishing system before character animation integration.

## Room-first generated assets

- `public/assets/mailroom-room-kit-atlas.png` — floor platform variants, wall modules, window, door, whiteboard, bookcase, coat rack, wall lamp.
- `public/assets/mailroom-furniture-kit-atlas.png` — specialist desks, user desk, meeting table, chairs, mail cart, filing cabinets, paper stacks, envelope tray, mug, lamp, keyboard, monitor, pencil cup, boxes.
- `public/assets/mailroom-props-atlas.png` — additional prop/style reference atlas.
- `public/assets/mailroom-characters-sprite-atlas.png` — character style/animation reference atlas for the later character pass.
- `public/assets/mailroom-mail-states-atlas.png` — normal, unread, priority, urgent, attachment, category, and tray states.
- `public/assets/mailroom-interaction-effects-atlas.png` — walk markers, selection rings, handoff trails, attention bubbles, success, sync, and contact effects.
- `public/assets/mailroom-geometry-variants-atlas.png` — floor, wall, window, door, threshold, cart, and depth-panel variants.
