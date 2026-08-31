# Character animation asset audit

## Verdict

The current `mailroom-characters-sprite-atlas.png` is a useful style reference, but it is not ready for runtime animation.

## Problems found

- The generated sheet does not follow the requested 8-column layout; it contains six visible poses per row.
- Character identity drifts between frames. For example, the finance row contains a calendar character in one pose.
- The poses are nearly identical, so there is not a reliable walk-cycle cadence.
- There is only one camera direction: three-quarter front.
- There are no three-quarter back, side, idle, seated, or work-loop poses.
- Foot positions and bottom anchors are not locked across frames.
- Accessories are not guaranteed to remain consistent in every frame.
- There is no frame JSON, pivot metadata, or per-character texture manifest.
- The alpha edges show small colored generation fringes that need cleanup at retina scale.

## What is still required per character

- 8-frame three-quarter-front walk cycle
- 8-frame three-quarter-back walk cycle
- 4-frame idle loop with blink and breathing
- Sit/stand transition
- Role-specific work loop
- Receive, inspect, handoff, greet, urgent, success, and needs-attention poses
- Fixed cell size, feet pivot, shadow treatment, and frame naming
- 1×/2× export or one retina-safe master

## Role-specific motion coverage

- Mara: sort, read, categorize, hand off
- Fin: inspect receipt, calculate, file payment
- Cleo: check calendar, pin invite, signal meeting
- Toby: write checklist, check item, stack action
- June: open laptop, read application, mark response
- Courier: enter, present envelope, hand off, exit
- User: walk, idle, greet, inspect, receive summary

## Recommended generation format

Generate one character per file, not one mixed atlas. Each file should be a strict 8-column strip per animation state, with identical character identity across every frame and an explicit transparent RGBA background.

## Current generation run

- Accepted into `public/assets/characters/`: Mara, Fin, Cleo, Toby, June, Courier, User Male, User Female.
- All eight current exports report RGBA and have transparent empty pixels at the image bounds.
- A strict fixed-grid regeneration pilot still returned a 1536 × 1024 sheet with a visually seven-column layout instead of the requested 1536 × 1152, eight-column contract.
- The sheets are visually consistent enough for the art handoff, but still require deterministic frame slicing, cell-boundary normalization, anchor metadata, and alpha-edge QA before runtime import.
