# Design QA — Mailroom world view

## Evidence

- Source visual truth: `/var/folders/_2/52t2l5wn481g6w5j47tlh36w0000gn/T/codex-clipboard-efacdf31-2a8c-4210-9e40-6e92392a856b.png`
- Source image: 2514 × 1393 px.
- Implementation screenshot: `/private/tmp/mailroom-implementation-qa.png`
- Implementation image: 1280 × 720 px at a 1280 × 720 CSS viewport, 1× density.
- Comparison image: `/private/tmp/mailroom-comparison-qa.png` (both views normalized to 1280 × 720 before composition).
- State: main Mailroom world, detail drawer closed, initial inbox count.

## Comparison history

### Pass 1

The earlier implementation used fixed application chrome and CSS-rendered room pieces. It materially missed the reference’s full-canvas diorama hierarchy.

**Fix applied:** rebuilt the layout around a generated isometric office asset; replaced permanent sidebars with a floating upper-left roster, upper-right processing counter, and lower-right inbox toast.

### Pass 2

The normalized side-by-side comparison confirms the primary-state composition now matches: warm neutral full canvas, large elevated isometric room, translucent rounded utility cards, sparse screen edges, and left-to-right visual weight.

## Required fidelity surfaces

- **Fonts and typography:** Compact mono labels and high-contrast, simple display weights reproduce the reference’s small-interface character without using the source product naming.
- **Spacing and layout rhythm:** The 25–28 px edge offsets, 382 px roster, upper-right counter, central room mass, and bottom-right status toast follow the source composition at the normalized viewport.
- **Colors and tokens:** Warm beige background, cream utility surfaces, muted sage foundation, faded coral action/status accents, and gentle elevation map to the reference’s soft 3D palette.
- **Image quality and asset fidelity:** The visible world is a generated 2.5D office illustration with coherent light, perspective, and object density. It is used as a full-resolution raster asset rather than recreated with CSS or glyph art.
- **Copy and content:** The roster and toast are adapted to Mailroom’s Gmail sorting model while retaining the source’s compact status-first information density.

## Interaction checks

- Opened the Finance desk and confirmed its category drawer updates to "Fin is on it."
- Routed a new message and confirmed the active count becomes `2 ACTIVE` and the Applications drawer opens for June.
- Click-to-walk and arrow/WASD movement now drive a real-time player avatar overlay; arriving at a selected desk opens that desk’s briefing.
- Incoming mail is rendered as a moving message traveling from the inbox edge to its assigned desk before the destination briefing opens.
- The room now has a continuous simulation loop: five specialists run independent desk loops; the Courier enters via the door, hands the mail to Mara, then exits while Mara routes the envelope to the destination specialist.
- Browser console: no errors.

## Findings

No actionable P0, P1, or P2 fidelity findings remain for the requested primary screen.

## Follow-up polish

- [P3] If the room later needs a richer simulation, create individual animated character and mail assets so activity can move independently instead of keeping the scene as a composed world image.

final result: passed
