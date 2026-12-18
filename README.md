<div align="center">

<a href="https://sysaru.com"><img src=".github/assets/banner.svg" width="100%" alt="Sysaru Kit: A LiveKit Broadcast Addon For Discourse Live"></a>

<br>

<a href="https://github.com/dpnmw/sysaru-kit/releases"><img alt="Version 1.0.0" src=".github/assets/badge-version.svg"></a>
<img alt="Discourse plugin" src=".github/assets/badge-discourse.svg">
<a href="LICENSE"><img alt="License: Sysaru Plugin License" src=".github/assets/badge-license.svg"></a>

<br>
<br>

<b>
<a href="#features">Features</a> &nbsp;&nbsp;•&nbsp;&nbsp;
<a href="#requirements">Requirements</a> &nbsp;&nbsp;•&nbsp;&nbsp;
<a href="#installation">Installation</a> &nbsp;&nbsp;•&nbsp;&nbsp;
<a href="#support">Support</a> &nbsp;&nbsp;•&nbsp;&nbsp;
<a href="#troubleshooting">Troubleshooting</a> &nbsp;&nbsp;•&nbsp;&nbsp;
<a href="#license">License</a>
</b>

</div>

<br>

## Overview

Sysaru Kit is an add-on for the
[Discourse Live](https://github.com/discourse/discourse/tree/main/plugins/live)
plugin that ships with Discourse core. Pick a Live room, add RTMP destinations
and go live. LiveKit egress renders a branded broadcast page and streams it to
every destination at once, so many people can watch and listen without joining
the room.

> [!IMPORTANT]
> **Voice only.** Sysaru Kit broadcasts the audio of a Live room on a branded
> stage. Camera video and screen sharing are not supported.

## Features

<table>
<tr>
<td width="50%" valign="top">
<br>
<b>Broadcast</b>
<p>Active speaker hero tile, CSS waveforms, speaking rings, ON AIR badge and timer, REC badge, listener count, raised hands, host and mod pills, join and leave toasts, chat ticker, countdown to a scheduled start, animated or solid background, logo and call to action. All toggleable per forum.</p>
</td>
<td width="50%" valign="top">
<br>
<b>Streams</b>
<p>Go live to YouTube, Facebook, Twitch, Kick or any custom RTMP URL, several at once. Set quality and layout per room, and stop streams. Keys are stored server-side and never shown again.</p>
</td>
</tr>
<tr>
<td width="50%" valign="top">
<br>
<b>Design</b>
<p>Colours, fonts, logo and images for the broadcast page.</p>
</td>
<td width="50%" valign="top">
<br>
<b>Preview</b>
<p>See how the stream looks before going live.</p>
</td>
</tr>
<tr>
<td width="50%" valign="top">
<br>
<b>Capture</b>
<p>Use your own switcher instead of paying for egress.</p>
</td>
<td width="50%" valign="top">
<br>
<b>Analytics</b>
<p>How rooms go live from this forum, as totals only.</p>
</td>
</tr>
<tr>
<td width="50%" valign="top">
<br>
<b>Support</b>
<p>Updates, the diagnostic report and troubleshooting.</p>
</td>
<td width="50%" valign="top"></td>
</tr>
</table>

### Highlights

- **Three layouts**, `speaker`, `grid` and `vertical` (1080×1920) for portrait
  platforms, switching live without restarting the stream.
- **Self-healing state.** A webhook hook plus a reconcile job mean a crashed
  egress never leaves a room reading ON AIR.
- **No collisions.** Tables are `sk_*`, settings `sysaru_kit_*`, routes live
  under `/sysaru-kit` and CSS classes are `sk-`, so it runs alongside Sysaru Vox.

## Requirements

- Discourse 2026.10 or newer, with the core `live` plugin enabled and configured for LiveKit
  (`live_livekit_url`, `live_livekit_api_key`, `live_livekit_api_secret`).
  Sysaru Kit reads those directly and has no connection settings of its own,
  because the egress must join the rooms Live created on the cluster it
  created them on.
- `live_livekit_room_policy` set to `per_room` or `all_rooms`. Going live
  raises `disabled` to `per_room` automatically and flags the room.
- A LiveKit server **with egress configured**: hosted egress, or the self-hosted
  `livekit/egress` container sharing Redis with `livekit-server`.
- The LiveKit webhook pointed at `https://your-forum/live/livekit/webhook`,
  Live's own URL. Sysaru Kit listens on the same one.

> [!WARNING]
> **For advanced users.** Hosted egress is billed by usage, so know the costs
> before you go live. Self-hosted egress needs about 2 CPU cores per broadcast,
> so make sure the server can handle the load. Keep the room to the speakers
> you need; the broadcast is for everyone else.

## Installation

Add the plugin to `containers/app.yml`, under `hooks` and `after_code`:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/dpnmw/sysaru-kit.git
```

Then rebuild the container:

```bash
cd /var/discourse && ./launcher rebuild app
```

Enable `sysaru_kit_enabled`, then open **Admin → Plugins → Sysaru Kit**.

### Quick start

1. Confirm that Discourse Live can create and join rooms through LiveKit.
2. Enable `sysaru_kit_enabled` and open **Admin → Plugins → Sysaru Kit**.
3. Set the broadcast appearance under **Design** and the layout under
   **Broadcast**.
4. Add RTMP destinations under **Streams**, then use **Preview** before going
   live from a Voice room.

### Updating

Rebuild the container to fetch the latest plugin code and apply any migrations:

```bash
cd /var/discourse && ./launcher rebuild app
```

<details>
<summary><b>How broadcasting works</b></summary>
<br>

Go Live starts a LiveKit RoomComposite egress whose template URL is this
plugin's broadcast page (`/sysaru-kit/broadcast/:slug?k=<per-stream key>`).
The egress service loads the page in headless Chrome on the LiveKit host, where
it joins the room as a hidden subscriber only participant (with the token
LiveKit hands the page), attaches every audio track and renders the stage. That
rendering is the video pushed to your RTMP destinations. Discourse only serves
the page; all compositing and encoding happens on the egress host.

The page loads the LiveKit client from Live's own vendored bundle
(`/plugins/live/javascripts/<version>/livekit/livekit-client.js`), so the SDK
version always matches what Live was tested against.

The per-stream key is rotated on every start and dies with the stream. Without
it, only a staff session can open the page (the admin preview), and everyone
else gets a 404.

</details>

<details>
<summary><b>Endpoints</b></summary>
<br>

| Purpose | Route | Auth |
|---|---|---|
| Broadcast page and feeds | `GET /sysaru-kit/broadcast/:slug[/participants\|/chat]` | stream key or staff |
| Admin | `/admin/plugins/sysaru-kit/{configs,pin-upload,streams}` | admin |

</details>

<details>
<summary><b>Relationship to Discourse Live</b></summary>
<br>

Sysaru Kit never writes Live's tables or Redis keys. It reads rooms, presence
and chat through Live's service objects, publishes a `{ type: "stream" }` event
on the room's MessageBus channel, and adds a `streaming` attribute to Live's
room serializer. Live's recording (file egress) and Kit's broadcast (RTMP
egress) can run on the same room at once; each ignores the other's egress ids.

Discourse Voice was renamed Discourse Live in Discourse 2026.10, and Sysaru Kit
follows Live.

</details>

## Support

The **Support** tab under **Admin → Plugins → Sysaru Kit** shows the installed
version and current commit, whether an update is waiting, and lets you copy or
download a diagnostic report. Secrets in the report are masked.

Get support at the following links.

<a href="https://community.sysaru.com"><img alt="Sysaru Community Forum" src=".github/assets/badge-forum.svg"></a>
<a href="https://sysaru.com/support"><img alt="Support Guides" src=".github/assets/badge-support.svg"></a>

## Troubleshooting

### If the forum will not start

`./launcher rebuild app` stops the running container **before** it builds the
new one, so a build that fails leaves the site down rather than falling back.

> [!TIP]
> Bring the forum straight back up on the last working build:
>
> ```bash
> cd /var/discourse && ./launcher start app
> ```

If the previous image is still available, this starts the forum with the
version of Sysaru Kit it contained. You can then investigate the failed rebuild:

| Symptom | Where to look |
|---|---|
| The rebuild failed | Scroll up through the rebuild output, as there is often more than one error. `DEBUG=1 ./launcher rebuild app` keeps the failed build as the image `local_discourse/app-debug` so it can be inspected. |
| Site up, Sysaru Kit missing entirely | `./launcher logs app`, look for `[sysaru-kit] load failed` |
| Site up, Sysaru Kit partly working | Admin, Logs (`/logs`), look for `[sysaru-kit] initialization failed` |
| Admin pages broken after an update | Open `/safe-mode?no_unofficial_plugins=true`, which loads the forum without any third-party plugin JavaScript |

`./discourse-doctor` checks the common container problems.

> [!NOTE]
> Sysaru Kit includes a load guard designed to keep Discourse bootable if the
> plugin fails while loading or initialising. The failure is logged and the
> affected plugin functionality remains inactive.

<details>
<summary><b>Removing Sysaru Kit</b></summary>
<br>

Remove this line from `containers/app.yml`, remove any `exec` block left empty
by that change, and rebuild:

```yaml
- git clone https://github.com/dpnmw/sysaru-kit.git
```

</details>

Send `./launcher logs app` output, or the failed rebuild output, with any
support request.

## License

Sysaru Kit is licensed under the **Sysaru Plugin License**. You may run and
modify it on forums you own or operate, including commercial ones. You may not
resell or redistribute it, offer it as a hosted service, or use it to build a
competing product. See [LICENSE](LICENSE) and [COPYRIGHT.md](COPYRIGHT.md).

Sysaru is a trademark of DPN Media Works. The license grants no right to use the
Sysaru name or logo.


<br>

<div align="center">
<a href="https://sysaru.com">© Sysaru.com 2026</a>
<br>
<sub>Developed by <b>DPN Media Works</b></sub>
</div>
