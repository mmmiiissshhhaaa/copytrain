<p align="center">
  <img src="docs/icon.png" width="128" alt="CopyTrain icon: the front of a train on purple">
</p>

# CopyTrain

A macOS menu bar clipboard history. It keeps the last 20 things you copied:
text, images and files.

## Build and install

Needs macOS 26 and Xcode 26 or later.

```sh
./build.sh
cp -R build/CopyTrain.app /Applications/
```

If CopyTrain is already installed, quit it and remove the old copy first.

## Using it

Press ⌘⇧C anywhere, or click the train in the menu bar.

Hover over an image or a long piece of text to preview it. CopyTrain opens at
login; you can turn that off in the ⋯ menu.

| Key | Action |
|---|---|
| ↑ ↓ | Move |
| Return, click or 1–9 | Copy the item |
| Delete | Remove the item |
| Esc | Close |

## Privacy

History is stored unencrypted in
`~/Library/Application Support/CopyTrain/history.plist`, readable by your user
account. Items that apps mark as passwords or temporary are skipped, as is
anything over 20 MB.
