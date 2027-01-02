# CCEdit

iOS 18 style Control Center editing for jailbroken iOS 15 and 16, in the iOS 16 look.

- **Pencil** at the bottom of Control Center (or long-press an empty area) starts editing.
- **Move**: drag a control to any cell. The others make room, and gaps are allowed.
- **Resize**: drag the corner handle. Toggles can be 1x1, 2x1 or 2x2 and show their name when wide;
  sliders 1x2, 1x3 or 2x2; Now Playing 2x2 or 4x2; Focus 2x1 or 4x1.
- **Remove** with the minus badge, **Add a Control** with the plus. *Reset* is in the add sheet.

Editing is for portrait (and both orientations on iPad) and is unavailable while the device is locked.
iPhone landscape follows the same order. The connectivity tile keeps its size. [CCSupport](https://github.com/opa334/CCSupport) is optional
and its third-party modules show up in the add sheet.

## Install

Every push builds two packages: download a `CCEdit-macos-*` artifact (they are equivalent) from the latest run under **Actions**.

| Jailbreak | Package |
| --- | --- |
| Rootless (Dopamine, palera1n) | `..._iphoneos-arm64.deb` |
| Rootful (palera1n rootful) | `..._iphoneos-arm.deb` |

If something goes wrong, delete `/var/mobile/Library/Preferences/com.majisk.ccedit.plist` and respring.

## Build

With [Theos](https://theos.dev) and the iOS 16.5 SDK on macOS:

```sh
make package FINALPACKAGE=1                                  # rootful
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless    # rootless
make -C tests                                                # layout engine tests, any OS
```

Theos on Linux compiles this too, but its arm64e slice uses the old ABI, which A12 and newer devices reject on iOS 15+.
