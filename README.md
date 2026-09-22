# Sysaru Kit

LiveKit audio broadcasting for Discourse Voice.

Sysaru Kit is an addon for the [Discourse Voice](https://github.com/discourse/discourse/tree/main/plugins/voice)
plugin that ships with Discourse core. Pick a Voice room, add RTMP destinations,
go live: LiveKit egress renders a branded broadcast page and streams it to every
destination at once.

It is the successor of sysaru-mic, which did the same job on top of resenha.
Resenha became Discourse Voice; sysaru-mic became sysaru-kit. Nothing here
depends on sysaru-vox and nothing collides with it: tables are `sk_*`, settings
are `sysaru_kit_*`, routes live under `/sysaru-kit`, CSS classes are `sk-`.

## Features

- **Dynamic broadcast page**: active-speaker hero tile, CSS waveforms,
  speaking rings, ON AIR badge and timer, REC badge, listener count, raised
  hands, host and mod pills, join and leave toasts, chat ticker, countdown to
  a scheduled start, animated or solid background, logo and call to action.
  Everything is toggleable per forum.
- **Layouts**: `speaker`, `grid` and `vertical` (1080×1920) for portrait
  platforms. Layouts switch live without restarting the stream.
- **Multi-destination**: YouTube, Facebook, Twitch, Kick or any custom RTMP
  URL, several at once. Keys are stored server side and never shown again.
- **Admin**: Overview (with a LiveKit connection check), Broadcast (dynamic
  features), Design (look and branding), Streams (destinations, per-room
  broadcast quality, history) and Preview under Admin, Plugins, Sysaru Kit.
- **Self-healing state**: a webhook hook plus a reconcile job mean a crashed
  egress never leaves a room reading ON AIR.

## Requirements

- Discourse with the core `voice` plugin enabled and configured for LiveKit
  (`voice_livekit_url`, `voice_livekit_api_key`, `voice_livekit_api_secret`).
  Sysaru Kit reads those directly and has no connection settings of its own,
  because the egress must join the rooms Voice created on the cluster it
  created them on.
- `voice_livekit_room_policy` set to `per_room` or `all_rooms`. Going live
  raises `disabled` to `per_room` automatically and flags the room.
- A self-hosted LiveKit server **with the egress service** (`livekit/egress`
  container sharing Redis with `livekit-server`).
- The LiveKit webhook pointed at `https://your-forum/voice/livekit/webhook`
  (Voice's own URL). Kit listens on the same one.

## Installation

Add to your `app.yml`:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/dpnmw/sysaru-kit.git
```

Rebuild, enable `sysaru_kit_enabled`, then open Admin, Plugins, Sysaru Kit.

## How broadcasting works

Go Live starts a LiveKit RoomComposite egress whose template URL is this
plugin's broadcast page (`/sysaru-kit/broadcast/:slug?k=<per-stream key>`).
The egress service loads the page in headless Chrome on the LiveKit host, where
it joins the room as a hidden subscriber-only participant (with the token
LiveKit hands the page), attaches every audio track and renders the stage; that
rendering is the video pushed to your RTMP destinations. Discourse only serves
the page. All compositing and encoding happens on the egress host.

The page loads the LiveKit client from Voice's own vendored bundle
(`/plugins/voice/javascripts/<version>/livekit/livekit-client.js`), so the SDK
version always matches what Voice was tested against.

The per-stream key is rotated on every start and dies with the stream. Without
it, only a staff session can open the page (the admin preview), and everyone
else gets a 404.

## Endpoints

| Purpose | Route | Auth |
|---|---|---|
| Broadcast page and feeds | `GET /sysaru-kit/broadcast/:slug[/participants|/chat]` | stream key or staff |
| Admin | `/admin/plugins/sysaru-kit/{configs,pin-upload,streams}` | admin |

## Relationship to Discourse Voice

Kit never writes Voice's tables or Redis keys. It reads rooms, presence and chat
through Voice's service objects, publishes a `{ type: "stream" }` event on the
room's MessageBus channel, and adds a `streaming` attribute to Voice's room
serializer. Voice's recording (file egress) and Kit's broadcast (RTMP egress)
can run on the same room at once; each ignores the other's egress ids.

## If the forum will not start

`./launcher rebuild app` stops the running container **before** it builds the
new one, so a build that fails leaves the site down rather than falling back.
Bring it straight back up on the last working build:

```bash
cd /var/discourse && ./launcher start app
```

The forum is online again in seconds, on the image it was running before, with
Sysaru Kit at its previous version. Nothing is lost and there is no rush to fix
anything. Work out the cause afterwards:

| Symptom | Where to look |
|---|---|
| The rebuild failed | Scroll up through the rebuild output, there is often more than one error. `DEBUG=1 ./launcher rebuild app` keeps the failed build as the image `local_discourse/app-debug` so it can be inspected. |
| Site up, Sysaru Kit missing entirely | `./launcher logs app`, look for `[sysaru-kit] load failed` |
| Site up, Sysaru Kit partly working | Admin, Logs (`/logs`), look for `[sysaru-kit] initialization failed` |
| Admin pages broken after an update | Open `/safe-mode?no_unofficial_plugins=true`, which loads the forum without any third party plugin JavaScript |

`./discourse-doctor` checks the common container problems.

Sysaru Kit will not take the forum down by itself. `plugin.rb` traps anything
raised while it loads or initialises, records it and leaves the plugin
inactive, so a bad release costs you the plugin rather than the site.

To remove it completely, delete this line from `containers/app.yml` and
rebuild:

```
- git clone https://github.com/dpnmw/sysaru-kit.git
```

Send `./launcher logs app` output, or the failed rebuild output, with any
support request.

## Licence

Copyright DPN Media Works. Free software under the GNU General Public
License, version 2 or later: see [LICENSE](LICENSE) and [COPYRIGHT.md](COPYRIGHT.md).
Sysaru is a trademark of DPN Media Works; the licence grants no right to use
the name.
