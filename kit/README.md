# The kit

Final's copy of MarrowKit's `kit/`, in Final's namespace: tokens (`theme.blood`), motion, the pixel
primitives, and a file a family of components with its tests beside it. What each is and how it is used is
MarrowKit's `kit/README.md`; every variant and state is drawn in `window/gallery.blood`.

`kit.lock` says of each file whether it is MarrowKit's as it stands (`same`), Final's own (`own`) or not
copied (`out`), and why. `design_tests` fails on a `same` file changed here.

A look of Final's is never an edit of a component. It lies in one of three places, tried in this order:

1. **A token** in `theme.blood`: an ink, a size, a space, a height. The file then becomes `own`, and a pull merges it.
2. **A variant or a parameter** the component gains in MarrowKit, said there in general words, Final passing its value.
3. **A file of Final's own** here, listed `own`: a component MarrowKit has no use for.

A fix or a better behaviour goes to MarrowKit and comes back: `sh ../kit.sh` from here, or `sh kit.sh` at the
root, says how (`local`, `diff`, `pull`, `pin`).
