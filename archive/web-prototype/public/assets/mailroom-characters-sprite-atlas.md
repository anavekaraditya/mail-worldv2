# Mailroom character sprite atlas

`mailroom-characters-sprite-atlas.png` is an RGBA character atlas generated from the supplied reference style.

- Rows: Mara, Fin, Cleo, Toby, June, Courier (top to bottom)
- Each row contains a consistent sequence of walking poses
- The file is 1224 × 1285 px with transparent background
- Keep each row’s transparent padding when importing into Phaser; the master atlas is the source of truth for frame boundaries

The current prototype still uses procedural Phaser avatars so the room remains immediately playable. This atlas is ready for the texture-based character pass.
