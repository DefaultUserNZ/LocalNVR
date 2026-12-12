# Changelog

## 1.2.2 — 2026-12-12
- Fix: some ONVIF cameras were added with blank stream addresses, so their
  tiles showed "Not an rtsp:// URL". The camera's reply was misread when it put
  a line break after `<MediaUri>`. After updating, open **Devices** and click
  **Reconnect** on the camera.
- A channel with no stream address now says so, and how to fix it.

## 1.2.1 — 2026-12-05
- **Sound in full view.** Double-click a camera to hear it. A Sound on / Sound
  off button (or the M key) mutes it, and the choice is remembered. Works with
  XMEye NVR audio (G.711) and RTSP cameras that send G.711, L16 or AAC audio.
  Tiles in the grid stay silent.
- The **Full screen** button changes to **Exit full screen** while in full
  screen, so you can get back to a normal, resizable window.
- Fix: the window title could be drawn over the close / minimise / zoom buttons
  after zooming or minimising. The title bar no longer shows the name, which the
  app already shows at the top of the page.

## 1.2.0 — 2026-12-05
- **Requires macOS 27 or later.** Still universal for Apple Silicon and Intel.
- Live view keeps streams playing when you change the layout, swap tiles or edit
  devices, instead of reconnecting every tile.
- Clearer connection errors, such as "Camera didn't answer in time", instead of
  raw network error text. Error badges are grey with a red dot.
- Full view opens from the tile you double-clicked, has a Close button, and
  returns focus to the tile when it closes. Esc closes it at any point.
- Tiles can be selected with the keyboard (Tab, then Enter for full view), and
  the HD button shows whether it is on.
- Fix: "Live" could be drawn over the video when a running stream was added to a tile.

## 1.1.1 — 2026-11-29
- Fix: recording playback showed a black screen, and exports failed, on NVRs whose
  firmware flags the codec byte (e.g. `0x13` for H.265). The codec is now read from
  the low nibble, with a fallback that checks the video data itself.
  This also fixes live view over the NVR protocol on those models.

## 1.1.0 — 2026-11-29
- Native macOS app built with Xcode (Swift + WebKit), universal for Apple Silicon and Intel
- Its own window and no browser needed; Chrome is no longer required
- Native menus: Live / Playback / Devices (⌘1–3), Reload, zoom, full screen, Open Exports Folder
- The server starts and stops with the app; an existing server is reused
- Snapshots save through a standard Save dialog; links open in your default browser
- Clear message with a download link if Python 3 is missing

## 1.0.0 — 2026-11-29
First release.
- Live view of XMEye NVRs, ONVIF, RTSP and MJPEG cameras, in layouts from 1 to 36 tiles
- Recording search, timeline, playback and MP4/raw export for XMEye NVRs
- Multiple NVRs and sites
- Light, Dark and Auto themes
- Self-contained macOS app (Apple Silicon and Intel) with its own icon
