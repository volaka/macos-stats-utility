# Run MenuStats at login

Start the app and register it to start at login:

```bash
brew services start volaka/tap/menustats
```

**Quit** stops the app until your next login. To start it again sooner:

```bash
brew services restart volaka/tap/menustats
```

To stop it and no longer start it at login:

```bash
brew services stop volaka/tap/menustats
```

To check whether it is running:

```bash
brew services info menustats
```

## Start it once, without login

```bash
menustats
```

This opens the app for the current session only.

## Add it to Applications

If you want to find MenuStats in Spotlight or Launchpad, link it into Applications. Remove any copy
you put there by hand first.

```bash
ln -s "$(brew --prefix menustats)/MenuStats.app" /Applications/MenuStats.app
```

Only one copy of MenuStats runs at a time. Starting it again, from there or anywhere else, does nothing
while it is running.
