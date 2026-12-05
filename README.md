<p align="center"><img src="docs/icon.png" width="128" alt="LocalNVR icon"></p>

# LocalNVR

<p align="center">
  <a href="https://github.com/DefaultUserNZ/LocalNVR/releases/latest/download/LocalNVR-macOS.dmg"><img alt="Download for macOS" src="https://img.shields.io/badge/Download-macOS%20DMG-1d4ed8?style=for-the-badge&logo=apple&logoColor=white"></a>
  <br><sub>Universal: Apple Silicon and Intel · macOS 27+ · <a href="https://github.com/DefaultUserNZ/LocalNVR/releases">All releases</a></sub>
</p>

<p align="center"><img src="docs/screenshot.png" width="900" alt="LocalNVR live view with four cameras in the 4-tile layout (example images)"></p>

A fully local CCTV viewer for macOS that runs natively on Apple Silicon. It
replaces the old Intel-only XMEye "VMS" desktop client: watch live cameras and
play back and export recordings stored on XMEye / Xiongmai NVRs and DVRs,
without any cloud account.

Nothing leaves your network. LocalNVR is a native macOS app (universal:
Apple Silicon and Intel). It runs a small server on `127.0.0.1` and shows the
viewer in its own window, with no browser needed.

## Features

- **Live view** in 1, 4, 6, 8, 9, 13, 16, 25 or 36 tile layouts, with paging,
  page cycling, drag-and-drop tiles, full screen, and a double-click
  full-quality view.
- **Sound** in the double-click full view, with a Sound on / off button (or the
  M key). Works with XMEye NVR audio and RTSP cameras that send G.711, L16 or
  AAC audio.
- **Many devices at once**: several NVRs, plus any number of standalone cameras.
- **Recordings** (XMEye / Xiongmai NVRs and DVRs): search by day and channel,
  a zoomable timeline coloured by event type, and playback at 0.5× to 16×.
- **Export** recordings to MP4 (QuickTime, Photos, VLC) or raw H.264/H.265,
  either as whole files or as a time range across several channels. Exports
  are saved to `~/Movies/LocalNVR Exports`.
- **Camera types**
  - XMEye / Xiongmai NVRs and DVRs (DVR-IP protocol on port 34567, or RTSP)
  - ONVIF cameras and NVRs, with network discovery
  - Any RTSP camera (`rtsp://…`, H.264 or H.265)
  - MJPEG HTTP cameras, such as ESP32-CAM `http://…:81/stream`
- **Light, Dark and Auto themes.**
- Hardware video decoding through WebKit (WebCodecs). It needs no ffmpeg and
  nothing besides Python.
- Native menus and shortcuts: ⌘1/⌘2/⌘3 switch views, ⌃⌘F enters full screen,
  and ⇧⌘E opens the exports folder.

## Screenshots

**Playback & Export:** search a day's recordings on up to four channels,
scrub the event timeline, and export a time range to MP4.

<p align="center"><img src="docs/playback.png" width="900" alt="LocalNVR Playback and Export view with four channels, the event timeline and the recordings list (example images)"></p>

**Devices:** add XMEye NVRs, ONVIF cameras (with network discovery) and
RTSP / MJPEG cameras.

<p align="center"><img src="docs/devices.png" width="900" alt="LocalNVR Devices view with a device list and the Edit device form"></p>

## Install

1. **[Download LocalNVR-macOS.dmg](https://github.com/DefaultUserNZ/LocalNVR/releases/latest/download/LocalNVR-macOS.dmg)**,
   which is always the newest version. Older versions are under
   [Releases](https://github.com/DefaultUserNZ/LocalNVR/releases).
2. Open the DMG and drag **LocalNVR** into **Applications**.
3. The first time, **right-click LocalNVR → Open → Open**. The app isn't
   notarised by Apple. If macOS still blocks it, go to **System Settings →
   Privacy & Security** and click **Open Anyway**.
4. Open **Devices → Add device** and enter your NVR or camera details.

**Requirements**

- macOS 27 or later, on Apple Silicon or Intel.
- Python 3.8 or later. macOS doesn't include Python; get it free from
  [python.org](https://www.python.org/downloads/macos/) or with
  `brew install python`. LocalNVR uses only the standard library, so you don't
  need to install any packages.

## Your settings and privacy

- Device addresses, usernames and passwords are stored only on your Mac, in
  `~/Library/Application Support/LocalNVR/config.json`. That file is readable
  only by your user account.
- The server listens only on `127.0.0.1`. It rejects requests from other
  websites by checking the Host and Origin headers and requiring a custom
  header on changes.
- Nothing is sent to XMEye cloud servers or anywhere else.

> **Tip:** XMEye NVRs lock the account for about 30 minutes after a few wrong
> passwords. If you see "account locked", wait, or reboot the NVR. LocalNVR
> backs off automatically instead of retrying.

## Run from source

```bash
python3 app/server.py          # then open http://127.0.0.1:8765
```

## Build the Mac app and DMG

Open `macos/LocalNVR.xcodeproj` in Xcode and press **Run**, or from Terminal:

```bash
./build.sh                     # creates dist/LocalNVR.app and dist/LocalNVR-<version>-macOS.dmg
```

With Xcode installed, `build.sh` builds the native universal Swift app.
For a release, also upload the DMG as `LocalNVR-macOS.dmg` so that the
README's download button points at it. Without Xcode, `build.sh` falls back to a small script-launcher app that opens the
viewer in Chrome or Safari. Bump `VERSION` in `app/server.py` before a release. To regenerate the icon from `icon/source.png`, run
`python3 icon/make_icon.py && iconutil -c icns icon/LocalNVR.iconset -o icon/LocalNVR.icns`.

## Project layout

| Path | What |
|------|------|
| `app/server.py` | Local web server: device config, live hub, playback, export jobs |
| `app/xm.py` | XMEye / Xiongmai DVR-IP ("Sofia") protocol client |
| `app/rtsp.py` | RTSP client: RTP over TCP, Basic/Digest auth, H.264/H.265 |
| `app/onvif.py` | ONVIF discovery and stream URIs |
| `app/codecs_util.py` | H.264/H.265 parsing and the MP4 writer |
| `app/static/` | Viewer UI (HTML/CSS/JS, WebCodecs player) |
| `macos/LocalNVR.xcodeproj`, `macos/LocalNVR/` | Native Swift app: window, menus, server start/stop |
| `macos/launcher.sh` | Fallback script launcher, used when Xcode isn't available |
| `icon/` | App icon source and generator |

## Disclaimer

This is an independent project, not affiliated with Xiongmai, XMEye or any
camera maker. Use it only with cameras and recorders you own or are
authorised to access.

## License

MIT. See [LICENSE](LICENSE).

The example camera images in `docs/screenshot.png` and `docs/playback.png` are frames from
"Fox (security camera footage)" by Mike's Birds, from
[Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Fox_(security_camera_footage)_(27965679324).jpg),
licensed [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0/).
They are cropped and overlaid with "Example image" text.
