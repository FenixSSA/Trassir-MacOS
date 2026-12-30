# TRASSIR on Mac

Run the Windows TRASSIR Client from a Finder app on Apple silicon. The launcher
downloads its own Wine runtime and creates its own Windows installation. You
supply the official DSSL/TRASSIR client installer.

## Install

1. Download **TRASSIR-Client x64 for Windows** from
   [DSSL](https://www.dssl.ru/support/tech/soft/) or
   [TRASSIR](https://trassir.ru/support/soft/). This launcher accepts the exact
   4.9.19.0 and 4.9.18.0 installers listed in
   [Components.json](Resources/Components.json). Recent installers require
   an updated launcher manifest. Select the client `.exe` for first-time setup.
2. Double-click **TRASSIR.app** in Finder. Select **Choose Client
   Installer…** and pick the downloaded file. The first installation downloads
   the pinned Wine engine and shared library archives (270 MB combined) from
   their upstream GitHub Releases and verifies both SHA-256 digests before
   unpacking. Allow around 4 GB of free disk space for setup and temporary files.
3. Choose **Open DSSL Setup** to review and accept the license in the official
   installer. Keep the install directory **C:\TRASSIR**. If Setup offers to
   start the client, clear that checkbox and then use the launcher's **Open
   Client** button. If you already accepted this installer's license, **I
   Accept, Install** runs the vendor installer with standard options.
4. Open the same Finder app for subsequent launches. The launcher reads its
   private installation in `~/Library/Application Support/TrassirMac`.

Apple silicon and Rosetta are required. If the launcher asks for Rosetta,
install it using the macOS system prompt for a trusted Intel app, then reopen
the launcher. Apple provides general Rosetta support through macOS 27.
See [Apple's Rosetta notes](https://support.apple.com/en-ie/102527).

## Build the launcher

On an Apple silicon Mac with Xcode Command Line Tools or Xcode installed, run:

```sh
./scripts/build.sh
```

Open `.local/build/TRASSIR.app` in Finder. You can move the built
release app to Applications. The build uses the macOS SDK and produces a
locally ad-hoc signed arm64 bundle. A downloaded distribution would need its
own Developer ID signing and notarization for a seamless first launch.
Release archives contain the independent launcher. Building locally is the
tested installation path for the ad-hoc signed app.

After installation, the launcher reads the original PNG icon from the official
Windows client. The TRASSIR client window and Dock item use that icon. To give a
local Finder bundle the same icon, build it with the icon that the launcher
saved in its data folder:

```sh
TRASSIR_ICON_FILE="$HOME/Library/Application Support/TrassirMac/TRASSIR.icns" ./scripts/build.sh
```

A custom icon supplied this way stays in your local build. Redistribution
rights for the vendor artwork are separate.

For independent test profiles, run the same script with `qa-fresh` or
`qa-upgrade`. Each QA app keeps a **Test Data** folder next to its bundle in
`.local`. Keep the QA app in its build folder when testing. Build requirements
set a macOS 14 deployment target for the launcher. See the
[verification record](docs/verification.md) for the macOS version and client
behavior actually tested.

## Update the local client

1. Close the client and let it finish exiting. In Finder, use **Go to Folder**
   to open `~/Library/Application Support/TrassirMac`. Duplicate the `prefix`
   folder alongside it. The prefix may contain private configuration.
2. Reopen the client. Open the **local client** settings and choose
   **Software Update → Check for Service Pack…**. If the client presents a
   compatible update, apply it and verify the new version after restart.
3. To use the file path, download **Trassir-sp-client** for your installed
   branch from the official catalog. In local client settings use
   **Software Update → Install from file…**. Wine's Windows file picker shows
   the macOS filesystem on `Z:`. For example, Downloads can be reached at
   `Z:\Users\<macOS name>\Downloads`. Select the client `.pack` file, apply it
   and verify the version after restart. For a historical starting version
   consult the [DSSL archive](https://www.dssl.ru/support/tech/soft/previous_soft.php).
4. To restore the backup, fully quit the client and launcher again. Move the
   updated `prefix` folder aside and rename the backup to `prefix` in the
   original location. Reopen the Finder app and verify the previous version
   and settings.

Do this from the local client node. Server updates use a separate workflow.
The [vendor update guide](https://storage.trassir.com/manual/en/setup-vms-update.html)
describes the built-in Windows menus and restart behavior.

## Troubleshooting and removal

- **Installer hash mismatch** — finish the official download and select the
  exact client `.exe` listed in the manifest. The current DSSL and TRASSIR
  catalogs may carry different versions. The launcher verifies the complete
  installer file and rejects mismatches before execution.
- **Wine download failed** — check HTTPS access to GitHub Releases and its
  asset CDN, then retry. The runtime remains pinned for existing profiles.
- **Setup cancelled or interrupted** — reopen the launcher and select the
  installer again. For a clean retry of a brand-new installation, quit setup
  and the launcher, and move the incomplete `prefix` folder aside in Finder.
- **Client fails to start** — use **Show Data Folder** and inspect
  `launcher.log` locally. If reporting a problem, share only the relevant
  redacted error lines.
- **Remove** — quit the client and move the app to Trash. To remove its Wine
  runtime and client profile as well, move
  `~/Library/Application Support/TrassirMac` to Trash after backing up
  anything you want to keep.

## Runtime and ownership

The arm64 AppKit launcher starts the pinned x86_64 Wine release directly under
Rosetta. Wine WoW64 runs the 32-bit Inno Setup installer and the 64-bit client.
Sikarugir Wine 10.0 revision 6 is paired with shared libraries from Sikarugir
Template 1.0.31, including libinotify and GStreamer. The launcher extracts the
library payload only and opens the Windows client with the upstream Wine
loader in a local app bundle named **TRASSIR**. Wine's macOS display driver provides native window controls. The client uses
the bundled Windows OpenGL DLL with Mesa's software renderer and disables
QtWebEngine GPU compositing. This restored visible settings and live cameras
in testing. The project's prefix, runtime, child home and temporary
files live together under the app's data folder. The Windows client runs with
your macOS user's privileges, and Wine exposes the host filesystem through its
drive mappings.

See [verification](docs/verification.md) for the results, [components](Resources/Components.json)
for source URLs and SHA-256 values, and [notices](NOTICE.md) for licenses.
