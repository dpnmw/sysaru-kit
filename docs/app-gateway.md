# App gateway

Sysaru Kit is the Sysaru app's gateway to the Discourse Voice stack. Every
endpoint composes Voice's own service objects, so a Voice upstream change is
absorbed by a server deploy rather than an app release.

All endpoints accept the usual Discourse auth (User-Api-Key, Api-Key, or
cookie plus CSRF). Room ids are numeric.

## `GET /sysaru-kit/config`

Anonymous-safe capability probe. A 404 means the plugin is not installed;
cache that for a day.

```json
{
  "installed": true,
  "enabled": true,
  "voice": true,
  "voice_rooms": true,
  "livekit": true,
  "room_policy": "per_room",
  "hide_web_sidebar": false,
  "layouts": ["speaker", "grid", "vertical"],
  "platforms": ["youtube", "facebook", "twitch", "kick", "custom"],
  "live_room_ids": [3]
}
```

`voice_rooms` is the one flag to branch on: plugin on, Voice on, LiveKit
configured, rooms allowed onto LiveKit.

## `GET /sysaru-kit/rooms/:id/snapshot`

Room screen open. Replaces the fetch cluster (room, participants, recording,
stream status, saved destinations) with one request.

```json
{
  "room": { "...Voice::RoomSerializer, plus streaming": true },
  "participants": [{ "id": 1, "username": "…", "avatar_template": "…", "role": "moderator", "is_muted": false, "hand_raised_at": null, "idle_state": "active" }],
  "recording": null,
  "stream": {
    "can_go_live": true,
    "live": false,
    "layout": null,
    "started_at": null,
    "started_by_self": false,
    "destinations": [{ "platform": "youtube", "saved": true }],
    "busy": false,
    "broadcastable": true,
    "scheduled_at": null
  }
}
```

Joining still goes through Voice: `POST /voice/rooms/:id/join` returns the
`participant_session_id` and the LiveKit `{ url, token }`.

## `POST /sysaru-kit/rooms/:id/beat`

Heartbeat that returns the roster. Send it every 10 seconds while a room
screen is foregrounded. Body: `participant_session_id` (from join, required)
and optional `idle_state` (`active`, `idle`, `afk`).

Semantics mirror Voice's `rooms#heartbeat` exactly: a beat after leave is a
no-op, a missing or stale session is a 403 with
`{ "error": "participant_session_required" }` and the app should rejoin.

```json
{
  "participants": [ "…same shape as snapshot…" ],
  "recording": { "started_at": "…", "started_by": { "id": 1, "username": "…" } },
  "streaming": true
}
```

## `GET|POST|DELETE /sysaru-kit/rooms/:id/stream`

Go Live from the app. Requires membership in `sysaru_kit_go_live_allowed_groups`
and presence in the room.

`GET` returns the stream status (same as `snapshot.stream`) plus `can_stop`,
`platforms`, `layouts` and `transport`.

`POST` body:

```json
{
  "layout": "vertical",
  "destinations": [
    { "platform": "youtube", "stream_key": "abcd-efgh" },
    { "platform": "twitch", "use_saved": true },
    { "platform": "custom", "url": "rtmps://host/app/key" }
  ]
}
```

Keys are stored per user and room and never returned. `use_saved` replays a
stored destination without the key leaving the server.

Responses: `201`-style `{ stream: {...} }` on success, `403` not allowed or
not present, `409` already live or busy (concurrency cap), `422` no valid
destinations or room not on LiveKit, `503` egress failed to start.

`DELETE` stops your own stream, or any stream if you can manage the room.

## MessageBus

On `/voice/rooms/<id>` Kit publishes `{ "type": "stream", "live": true,
"layout": "speaker", "started_at": "…", "room_id": 3 }` on every start and
stop. The directory channel `/voice/rooms/index` re-serializes the room with
`streaming` at the same time.
