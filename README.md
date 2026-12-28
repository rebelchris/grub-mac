# Grub

A small garbage monster who lives in the Mac menu bar and eats rebuildable caches and old installers.

    scripts/build.sh && open build/Grub.app
    swift test
    scripts/check-sandbox.sh
    swift run GrubSnapshots <folder>

## Safety rules

- Grub only eats from the list in `Sources/GrubCore/Place.swift`. The same list is in `Support/Grub.entitlements`, so macOS enforces it too. A test keeps them in step.
- The app is sandboxed with no network access, no admin rights and no third-party code.
- Every item is shown before it is eaten, then checked again right before removal.
- The Trash is emptied by Finder, after showing what is in it and a second click. macOS asks once for permission, on the first use.
- "What’s big?" only looks. macOS gives it read-only access to the folder you pick, until Grub quits. It cannot delete.
- Links are never followed. Xcode and Chrome caches are skipped while those apps are open.
- Eating deletes for good, so the space is really freed. Installers are never ticked for you and need a second click.
- `GrubSnapshots` and `GrubProbe` are development tools and are not in the app.
