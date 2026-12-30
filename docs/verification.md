# Verification

## Scope

Apple silicon on macOS 27.2.1 (26B131), using Rosetta. Both test profiles were
created locally under paths containing spaces and Cyrillic. A second or
factory-clean Mac, Intel Macs and other macOS versions are unverified.

The existing Highball-backed launcher was inspected without changing its
bundle or launching it. It hardcodes a Highball bottle and the
\`x64-sikarugir10.0_6-r30\` Wine library directory, and requests native OpenGL
first. Highball's engine manifest describes patched Wine components.
The new launcher uses the original Sikarugir Engine archive, with shared
libraries from the separate Sikarugir Template release.

WineHQ 11.23 could create a Windows 10 prefix. TRASSIR Setup failed in the
interactive trial and stalled in the unattended trial. The Sikarugir engine
alone was missing \`libinotify.0.dylib\`. The selected two-archive runtime
provided that dependency and completed the client installation. An Inno Setup
warning about the Windows NTP service appeared at the end of installation.
macOS supplies the host clock.

## Results

| Test | Result |
| --- | --- |
| Clean 4.9.19.0 installation | DSSL build 1334456 installed from the GUI file picker into a fresh prefix. Installation completed and Open Client started the Windows client. |
| Separate upgrade baseline | TRASSIR 4.9.18.0 build 1331105 installed in another fresh prefix and displayed the local login and main panel. |
| Local software update | The local settings window opened, but its content was blank in the capture. Feed detection, update application and restart are unverified. |
| File-based ServicePack | Official 4.9.19.0 client pack downloaded, identified and hashed. Applying it, preserving test settings across an update and restoring a post-update backup are unverified. |
| Runtime independence | The running test client loaded Wine's \`ntdll\`, \`winemac\`, \`opengl32\` and the macOS AppleMetalOpenGLRenderer. Wine and shared libraries resolved under project-owned runtime directories. The production Wine server likewise loaded its app-owned libinotify. |
| Rendering | Login and main panel were visible. The local settings window had a blank-content failure during testing; the diagnostic native OpenGL override logged a Vulkan renderer initialization error. DirectDraw, live video and archive playback are unverified. |
| Local installation and profile import | The separately installed macOS app started client 4.9.19.0 with external network access blocked. The existing client configuration was copied into the new prefix and checked byte for byte before launching. No private feed or authentication flow was exercised. |

## Package provenance

Both official Windows installers are 32-bit Inno Setup executables carrying a
DSSL LLC Authenticode certificate. The installed client payload is x86_64.
The manifest records byte-for-byte SHA-256 digests from official HTTPS
downloads. Certificate identification does not assert Windows trust-chain or
revocation validation. The Windows client ServicePack is a 7z archive with a
\`.pack\` extension. DSSL's versioned download URLs replied HTTP 200 and
advertised byte ranges on 2026-12-30. The TRASSIR catalog listed 4.9.18.0 and
the DSSL catalog listed 4.9.19.0 on that date.
