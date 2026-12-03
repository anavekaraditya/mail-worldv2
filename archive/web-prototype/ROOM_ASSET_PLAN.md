# Mailroom Isometric Asset Plan

## Geometry baseline

- Coordinate space: SpriteKit world coordinates, origin at the rear floor point `(640, 40)`.
- Floor: 10×10 walkable grid, diamond footprint from `(110,260)` to `(1170,260)` with rear point `(640,40)` and front point `(640,505)`.
- Tile footprint: one diamond cell; every object must declare the tile cells it occupies.
- Left wall plane: floor edge `(110,260) → (640,505)`.
- Right wall plane: floor edge `(640,505) → (1170,260)`.
- Wall height: one consistent architectural height; wall-mounted assets use a wall anchor, not a floor anchor.
- Depth rule: lower SpriteKit Y is nearer the viewer; z-order is derived from the object’s contact point, not its sprite center.

## Asset contract

Every production asset must include:

1. Transparent PNG, no baked background.
2. Isometric projection matching the room (same camera angle and light direction).
3. Explicit contact point at the floor or wall anchor.
4. Declared footprint in grid cells and intended display size.
5. Idle asset plus interaction/animation frames where required.

## Room build order

### Architectural shell

- Floor tile (10×10 repeated wooden tile)
- Front floor fascia / raised border
- Left wall module
- Right wall module
- Corner connector
- Wall top cap and baseboard

### Openings and wall fixtures

- Three-pane left-wall window
- Right-wall entry door
- Door mat (floor object, aligned to threshold)
- Coat holder (wall-mounted)
- Wall lamp, left and right
- Whiteboard / pinboard

### Storage and greenery

- Bookcase (right wall)
- Filing cabinet
- Mail cart
- Large entrance plant
- Small desk plants (variant set)

### Workstations

- Manager desk
- Finance desk
- Scheduling desk
- Applications desk
- Tasks desk
- User desk
- Meeting table with chairs
- Desk lamp
- Monitor, keyboard, laptop, notebook, pen cup
- Paper stacks, envelope tray, parcels, folders

### Mail-flow objects

- Incoming envelope parcel
- Mail stack / tray states
- Priority badge / attention marker
- Routed mail card
- Courier handoff parcel

## Motion-frame requirements

- Courier: enter, walk, handoff, exit (8 frames per direction minimum).
- Mail parcel: carried, placed in tray, picked up, routed (4–6 frames each).
- Door: closed, opening, open, closing (4–6 frames).
- Door mat: static only.
- Coat holder: static; optional hanging-coat sway loop.
- Wall lamp: off/on glow states.
- Mail cart: idle, rolling, parked (6–8 frames).
- Desk specialists: idle, typing/processing, stand, walk, handoff gesture.
- Plants: static; optional two-frame leaf sway.
- Filing cabinet: closed, drawer open, drawer closing (4 frames).
- Bookcase: static; optional highlight interaction state.

## Placement rules

- Floor objects sit on a tile contact point and never use the sprite center as ground height.
- Wall objects use the wall’s parametric edge position plus a perpendicular wall offset.
- Tall props receive a contact shadow at their actual base, not a fixed global offset.
- No asset is rotated unless its source projection requires it; most generated kit assets already contain isometric perspective.
- Validate one object at a time against the empty shell before adding the next.

