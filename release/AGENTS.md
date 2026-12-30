# release/

How a version is made and released: `RELEASE.md` is the owner's steps.

## Brand and release

The mark is the Flag F (the final-ui skill's Brand section; sources and `build.sh` in `assets/brand`). The window finds its files (`assets`, `servers`) beside the executable, or in `Contents/Resources` when it is Final.app's (`resources_dir` in `window/loop_jobs.blood`), so `blood run` and the app work alike. `./marrow build` (MarrowKit's `marrow`, a package of this workspace fetched by commit) makes Final.app, its zip and DMG in `dist/` from `ship.blood`, the app's one description, signed ad hoc, or given a Developer ID identity and a notarytool profile, signed, notarized and stapled; its hook builds the Linux servers when they are stale. On GitHub `.github/workflows/marrowkit.yml`, which MarrowKit Cloud writes (Final's page there, Add to GitHub) and nothing here edits, packs it unsigned; the cloud signs and notarizes it and releases it at `https://dl.marrowkit.com/d/wannabespace/final/`; `release/RELEASE.md` is how the owner releases, and says what marrow lacks. The version is `package.blood`'s, the build number the count of commits.
