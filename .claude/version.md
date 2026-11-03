# Release notes for storyboard

- **verify is null on purpose.** markdownlint and cspell both skip `CHANGELOG.md`, so no
  narrow check covers a release diff. The full `pnpm check` gate runs at every checkpoint
  and at the end of every agent turn.
- **Nothing is pushed.** The repo has no publish workflow yet, so `/jig:version` commits and
  tags locally. Push `main` and the tag by hand. When a tag-triggered publish workflow lands,
  set `publish.pushTag` and `publish.confirm` to true and say here what the tag starts.
