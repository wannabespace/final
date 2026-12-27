# Third-party notices

Bloodkit is built on these works of others. It ships no logo or trademark of any other party.

## Blood and its packages

https://github.com/anomalyco/blood, MIT License. The packages here depend on Blood's standard
library and on its packages `ui`, `ui.doc` and `html`; their tests on `verify`; the kit on
`motion`; the example on `ui.app`. They are fetched by Blood's package manager at the compiler's
release tag and are not copied into this repository. The kit's menus, checkboxes, tooltips and
toasts use the state machines of `ui.kit` as they are.

`install.sh`, which the CI workflow runs, is Blood's own installer, copied unchanged.

## Geist, Geist Mono and Geist Pixel

`fonts/`: Copyright (c) 2023 Vercel, in collaboration with basement.studio. Licensed under the
SIL Open Font License, Version 1.1, whose full text is `fonts/OFL.txt`. The fonts stay under
that licence whatever licence the rest has; an app that copies the kit and its fonts copies
`OFL.txt` with them.

## The ideas

The packages are counterparts of web libraries and copy no code of theirs: Solid (`rx`, `flow`),
TanStack Router (`route`), Testing Library (`probe`), shadcn/ui (the kit as a folder you copy).
