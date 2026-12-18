# Reopen Files

An Aseprite extension that reopens the files that were open when you last quit, in the same
order, with the same one in front. There are no menu items or settings; install it and it works.

- While you work it keeps a list of your open files. It updates when you open, save, close
  or switch files.
- At startup, if Aseprite opens with nothing open, it opens that list (after half a second).
  If you start Aseprite by opening a file, nothing is restored.
- Sprites you never saved have no file, so they aren't brought back. Files that were moved or
  deleted are skipped.
- Choosing File → Exit and then cancelling (for example at a "save changes?" prompt) is handled:
  the list keeps updating.
- After a crash, the list is the last one saved while you worked.

To turn it off, disable it in Edit → Preferences → Extensions.

## Install

In Aseprite: Edit → Preferences → Extensions → Add Extension, and pick
`plugins/Reopen Files.aseprite-extension`. Restart Aseprite afterwards.

## Rebuild the package

```sh
cd "plugins/src/Reopen Files"
rm -f "../../Reopen Files.aseprite-extension"
zip "../../Reopen Files.aseprite-extension" package.json "Reopen Files.lua"
```

## Tests

`tests/run.sh` checks the list logic headless. The startup restore and the quit handling
need the UI and aren't covered.
