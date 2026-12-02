# Room geometry variants atlas

`mailroom-geometry-variants-atlas.png` is a validated RGBA atlas (1312 × 1199) for the Wave A room pass.

It contains modular floor, wall, window, door, threshold, delivery cart, and depth-panel variants. The sheet is a visual source atlas; final frame boundaries and collision polygons should be authored during import QA.

Required companion metadata for the implementation pass:

- frame rectangles and stable base pivots
- door hinge anchor shared by open/closed states
- window sill anchor shared by closed/blinds states
- left/right occlusion layer order
- walkable polygon for the floor top
- blocked polygons for walls, desks, bookcase, door, and delivery cart
