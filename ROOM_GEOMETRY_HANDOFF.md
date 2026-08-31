# Wave A room geometry handoff

This is the approved target for the next asset generation pass. It is intentionally implementation-free.

## Required exports

- `floor-top.png`
- `floor-edge-left.png`
- `floor-edge-right.png`
- `floor-corner-front-left.png`
- `floor-corner-front-right.png`
- `wall-straight.png`
- `wall-corner-inside-left.png`
- `wall-corner-inside-right.png`
- `window-closed.png`
- `window-blinds.png`
- `door-closed.png`
- `door-open-45.png`
- `delivery-threshold-mat.png`
- `delivery-cart.png`
- `occlusion-wall-left.png`
- `occlusion-wall-right.png`

## Geometry contract

- Every asset uses the same three-quarter isometric camera and scale.
- Base/pivot is at the bottom contact point.
- Freestanding props include a contained contact shadow; wall pieces do not.
- Room pieces must tile without visible seams at 1× and 2×.
- Occlusion pieces are separate from visible art.
- Collision and walkable masks are separate deliverables, never baked into the color art.

## Acceptance checks

- PNG reports `RGBA`, not `RGB`.
- Transparent pixels are real alpha, not a checkerboard.
- No cropped geometry or clipped shadows.
- No labels, text, logos, or watermark.
- Left/right variants preserve matching bounds.
- Door-open state shares the same frame and hinge anchor as door-closed.
- Window variants share the same frame and sill anchor.
