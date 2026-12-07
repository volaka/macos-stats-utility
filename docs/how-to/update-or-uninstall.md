# Update or uninstall MenuStats

## Update

```bash
brew update
brew upgrade volaka/tap/menustats
```

If you started MenuStats with `brew services`, restart it to run the new version:

```bash
brew services restart volaka/tap/menustats
```

Otherwise, choose **Quit** in any popup, then start MenuStats again. While the old version is still
running, starting the new one does nothing.

The Settings window shows the version you are running. To check it from Terminal:

```bash
"$(brew --prefix menustats)/MenuStats.app/Contents/MacOS/MenuStats" --version
```

MenuStats does not update itself and never checks for updates.

## Uninstall

```bash
brew services stop volaka/tap/menustats
brew uninstall menustats
```

Remove the link in Applications if you made one:

```bash
rm /Applications/MenuStats.app
```

## Remove saved settings, history and logs

Uninstalling leaves your settings, the graph history and the log file behind. To remove them:

```bash
defaults delete com.volaka.menustats
rm -r ~/Library/Application\ Support/MenuStats
rm "$(brew --prefix)/var/log/menustats.log"
```
