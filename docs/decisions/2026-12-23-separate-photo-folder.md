# Keep photos in a separate folder

**Date:** 2026-12-23

## Decision

PhotoFramer works on a photo folder outside of this repository:

```
photoframer/   public: script, README, photoframer.conf.example
my-photos/     private: edit/, framed/, unframed/, photoframer.conf
```

`photoframer.sh [PHOTO_DIR]` frames the photos in `PHOTO_DIR/edit`
(default: current directory) into `PHOTO_DIR/framed` and moves the
originals to `PHOTO_DIR/unframed` at the end. Personal settings (avatar,
font, email) live in `PHOTO_DIR/photoframer.conf`, which the script reads
after its defaults.

## Reason

The repository is public. We first tried keeping the photos inside it,
protected only by `.gitignore`. That still allowed accidents:
`git add -f` could publish photos with GPS data, and `git clean -fdx`
would delete them. With a separate folder, git can't touch them at all,
and the script contains no personal paths.

## Safety measures

- The script refuses to work on a photo folder inside the repository.
- The script requires an existing `edit/` folder, so running it from the
  wrong directory doesn't create folders there.
- `.gitignore` still lists photo folders, `*.ods`, `CLAUDE.md` and
  `photoframer.conf` as a safety net.

## Trade-offs

- The script must be called with a path (or from the photo folder),
  instead of just `./photoframer.sh`.
- `photoframer.conf` is sourced as shell code, so it can run commands.
  That's acceptable because it's the user's own file.
