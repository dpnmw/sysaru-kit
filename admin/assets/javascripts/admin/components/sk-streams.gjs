import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { eq } from "truth-helpers";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import SkPageLayout from "./sk-page-layout";
import SkToggle from "./sk-toggle";

const BASE = "/admin/plugins/sysaru-kit/streams";

const PLATFORMS = [
  { key: "youtube", label: "YouTube", hint: "Stream key from YouTube Studio", keyed: true },
  { key: "facebook", label: "Facebook", hint: "Stream key from Live Producer", keyed: true },
  { key: "twitch", label: "Twitch", hint: "Primary stream key", keyed: true },
  { key: "kick", label: "Kick", hint: "Stream key from creator settings", keyed: true },
  { key: "custom", label: "Custom RTMP", hint: "Full rtmp:// or rtmps:// URL including the key", keyed: false },
];

// Broadcast quality belongs to the stream it encodes: a 1080p landscape feed
// and a portrait feed should not share one global setting. Defaults come
// from the server; switching layout carries the standard dimensions along.
const ENCODE_FIELDS = [
  { key: "width", title: "Width", desc: "Output width, e.g. 1920 for 1080p" },
  { key: "height", title: "Height", desc: "Output height, e.g. 1080" },
  { key: "framerate", title: "Framerate", desc: "Frames per second (15 to 60)" },
  { key: "video_bitrate", title: "Video Bitrate (kbps)", desc: "About 4500 for 720p30, 6000 for 1080p30" },
  { key: "audio_bitrate", title: "Audio Bitrate (kbps)", desc: "64 to 320" },
];

const LANDSCAPE_DIMS = { width: 1280, height: 720 };
const VERTICAL_DIMS = { width: 1080, height: 1920 };

const END_REASONS = {
  stopped: "Stopped",
  completed: "Completed",
  failed: "Failed",
  aborted: "Aborted",
  limit_reached: "Limit reached",
  lost: "Lost",
};

// Streams tab: a LIST of rooms; each row's Edit opens a per-room subscreen
// (back link + settings card + save bar) where the stream values live. Save
// persists destinations, layout and schedule WITHOUT going live; Go Live
// stays a separate, deliberate action inside the same card.
export default class SkStreams extends Component {
  @service toasts;
  @tracked data = null;
  @tracked loaded = false;
  @tracked busyId = null;
  @tracked saving = false;
  @tracked editingRoomId = null;
  @tracked edits = {};
  @tracked layoutByRoom = {};
  @tracked encodeByRoom = {};
  @tracked scheduleAt = "";

  layouts = ["speaker", "grid", "vertical"];
  platforms = PLATFORMS;
  encodeFields = ENCODE_FIELDS;

  constructor() {
    super(...arguments);
    this.load();
  }

  async load() {
    try {
      this.data = await ajax(`${BASE}.json`);
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.loaded = true;
    }
  }

  get rooms() {
    return this.data?.rooms || [];
  }

  get notConfigured() {
    return this.loaded && this.data && !this.data.configured;
  }

  get editingRoom() {
    return this.rooms.find((r) => r.id === this.editingRoomId) || null;
  }

  previewUrl = (room, layout) =>
    `/sysaru-kit/broadcast/${room.slug}?layout=${layout || "speaker"}`;

  layoutFor = (room) =>
    this.layoutByRoom[room.id] ?? room.layout ?? room.saved_layout ?? "speaker";

  isLayoutFor = (room, l) => this.layoutFor(room) === l;

  encodeFor = (room) => this.encodeByRoom[room.id] ?? room.encode ?? {};
  encodeValue = (room, key) => this.encodeFor(room)[key] ?? "";

  qualitySummary = (room) => {
    const e = this.encodeFor(room);
    if (!e.width || !e.height) {
      return "";
    }
    return `${e.width}×${e.height}${e.framerate ? ` @${e.framerate}` : ""}`;
  };

  isMeshPinned = (room) => room.participants > 0 && room.transport === "mesh";

  savedDestinations = (room) =>
    (room.destinations || []).filter((d) => d.saved && d.enabled).length;

  destinationState = (room, platform) => {
    const edit = this.edits[room.id]?.[platform.key];
    const saved = (room.destinations || []).find((d) => d.platform === platform.key);
    return {
      enabled: edit?.enabled ?? saved?.enabled ?? false,
      value: edit?.value ?? "",
      saved: !!saved?.saved,
    };
  };

  destinationEnabled = (room, platform) => this.destinationState(room, platform).enabled;
  destinationValue = (room, platform) => this.destinationState(room, platform).value;
  destinationSaved = (room, platform) => this.destinationState(room, platform).saved;

  destinationPlaceholder = (room, platform) => {
    if (this.destinationSaved(room, platform)) {
      return "Saved. Type to replace";
    }
    return platform.keyed ? "Stream key" : "rtmp://host/app/key";
  };

  formatDate = (iso) => (iso ? new Date(iso).toLocaleString() : "");

  formatDuration = (seconds) => {
    if (seconds == null) {
      return "";
    }
    const m = Math.floor(seconds / 60);
    const s = seconds % 60;
    return m ? `${m}m ${s}s` : `${s}s`;
  };

  endReason = (h) => END_REASONS[h.end_reason] || h.end_reason || "";

  #setEdit(room, platformKey, patch) {
    const roomEdits = { ...(this.edits[room.id] || {}) };
    roomEdits[platformKey] = { ...(roomEdits[platformKey] || {}), ...patch };
    this.edits = { ...this.edits, [room.id]: roomEdits };
  }

  // Only touched platforms are sent. Keyed platforms send stream_key,
  // custom sends url; a blank value with enabled keeps the saved key.
  #destinationPayload(room) {
    const roomEdits = this.edits[room.id] || {};
    return Object.keys(roomEdits).map((platform) => {
      const e = roomEdits[platform];
      const def = PLATFORMS.find((p) => p.key === platform);
      const entry = { platform, enabled: !!e.enabled };
      if (e.value) {
        if (def.keyed) {
          entry.stream_key = e.value;
        } else {
          entry.url = e.value;
        }
      }
      return entry;
    });
  }

  @action
  openEdit(room) {
    this.editingRoomId = room.id;
    this.scheduleAt = "";
  }

  @action
  closeEdit() {
    this.editingRoomId = null;
  }

  // Switching orientation carries the standard dimensions with it unless
  // the admin already typed a custom size for that orientation.
  @action
  setLayout(room, layout) {
    const previous = this.layoutFor(room);
    this.layoutByRoom = { ...this.layoutByRoom, [room.id]: layout };
    const wasVertical = previous === "vertical";
    const isVertical = layout === "vertical";
    if (wasVertical !== isVertical) {
      const dims = isVertical ? VERTICAL_DIMS : LANDSCAPE_DIMS;
      this.encodeByRoom = {
        ...this.encodeByRoom,
        [room.id]: { ...this.encodeFor(room), ...dims },
      };
    }
  }

  @action
  setEncode(room, key, event) {
    this.encodeByRoom = {
      ...this.encodeByRoom,
      [room.id]: { ...this.encodeFor(room), [key]: event.target.value },
    };
  }

  @action
  toggleDestination(room, platform, enabled) {
    this.#setEdit(room, platform.key, { enabled });
  }

  @action
  setDestinationValue(room, platform, event) {
    this.#setEdit(room, platform.key, {
      value: event.target.value,
      enabled: this.destinationEnabled(room, platform) || event.target.value.length > 0,
    });
  }

  @action
  setScheduleAt(event) {
    this.scheduleAt = event.target.value;
  }

  @action
  async save(room) {
    this.saving = true;
    try {
      await ajax(`${BASE}/${room.id}/settings.json`, {
        type: "PUT",
        data: {
          destinations: this.#destinationPayload(room),
          layout: this.layoutFor(room),
          encode: this.encodeFor(room),
        },
      });
      if (this.scheduleAt) {
        await ajax(`${BASE}/${room.id}/schedule.json`, {
          type: "PUT",
          data: { starts_at: this.scheduleAt },
        });
      }
      this.toasts.success({
        data: { message: `${room.name} stream settings saved` },
        duration: 3000,
      });
      this.edits = { ...this.edits, [room.id]: {} };
      this.encodeByRoom = { ...this.encodeByRoom, [room.id]: undefined };
      this.scheduleAt = "";
      await this.load();
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.saving = false;
    }
  }

  @action
  async clearSchedule(room) {
    try {
      await ajax(`${BASE}/${room.id}/schedule.json`, { type: "DELETE" });
      await this.load();
    } catch (e) {
      popupAjaxError(e);
    }
  }

  @action
  async start(room) {
    this.busyId = room.id;
    try {
      await ajax(`${BASE}/${room.id}/start.json`, {
        type: "POST",
        data: {
          destinations: this.#destinationPayload(room),
          layout: this.layoutFor(room),
          encode: this.encodeFor(room),
        },
      });
      this.toasts.success({
        data: { message: `${room.name} is on air` },
        duration: 3000,
      });
      this.edits = { ...this.edits, [room.id]: {} };
      this.encodeByRoom = { ...this.encodeByRoom, [room.id]: undefined };
      await this.load();
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.busyId = null;
    }
  }

  @action
  async stop(room) {
    this.busyId = room.id;
    try {
      await ajax(`${BASE}/${room.id}/stop.json`, { type: "POST" });
      this.toasts.success({
        data: { message: `${room.name} stream stopped` },
        duration: 3000,
      });
      await this.load();
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.busyId = null;
    }
  }

  @action
  async switchLayout(room, layout) {
    this.busyId = room.id;
    try {
      await ajax(`${BASE}/${room.id}/layout.json`, {
        type: "PUT",
        data: { layout },
      });
      await this.load();
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.busyId = null;
    }
  }

  <template>
    <SkPageLayout
      @titleLabel="sysaru_kit.admin.streams_title"
      @descriptionLabel="sysaru_kit.admin.streams_description"
    >
      <:icon>
        <svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="white" stroke-width="2" stroke-linecap="round"><polygon points="10 8 16 12 10 16 10 8"/><circle cx="12" cy="12" r="10"/></svg>
      </:icon>
      <:content>
        {{#if this.loaded}}
          {{#if this.notConfigured}}
            <div class="sk-notice sk-notice--warn">LiveKit is not configured.
              Set the Discourse Voice LiveKit URL, key and secret before going
              live.</div>
          {{/if}}

          {{#if this.editingRoom}}
            {{#let this.editingRoom as |room|}}
              <button
                class="sk-subscreen__back"
                type="button"
                {{on "click" this.closeEdit}}
              >← Back to Streams</button>

              <div class="sk-pcard sk-pcard--settings">
                <div class="sk-pcard__body">
                  <h3 class="sk-pcard__heading">
                    {{room.name}}
                    {{#if room.live}}
                      <span class="sk-stream-live">● ON AIR ({{room.layout}})</span>
                    {{/if}}
                    {{#if room.recording}}
                      <span class="sk-status-pill sk-status-pill--bad">REC</span>
                    {{/if}}
                  </h3>
                  <p class="sk-pcard__desc">{{room.participants}}
                    in the room ·
                    {{room.room_type}}
                    room ·
                    <a
                      href={{this.previewUrl room (this.layoutFor room)}}
                      target="_blank"
                      rel="noopener noreferrer"
                    >preview broadcast page</a></p>

                  {{#if (this.isMeshPinned room)}}
                    <p class="sk-notice sk-notice--warn">The current session is
                      running on mesh, so audio cannot reach the broadcast.
                      Participants must leave and rejoin to move onto LiveKit.
                      Going live enforces LiveKit for all future sessions
                      automatically.</p>
                  {{/if}}

                  {{#if room.live}}
                    <p class="sk-pcard__desc">Started
                      {{this.formatDate room.started_at}}
                      {{#if room.started_by}}by @{{room.started_by}}{{/if}}</p>
                    <div class="sk-licensed__actions">
                      {{#each this.layouts as |l|}}
                        <button
                          type="button"
                          class="btn btn-small
                            {{if (eq room.layout l) 'btn-primary' 'btn-default'}}"
                          disabled={{eq this.busyId room.id}}
                          {{on "click" (fn this.switchLayout room l)}}
                        >{{l}}</button>
                      {{/each}}
                      <button
                        type="button"
                        class="btn btn-danger btn-small"
                        disabled={{eq this.busyId room.id}}
                        {{on "click" (fn this.stop room)}}
                      >Stop Stream</button>
                    </div>
                  {{else}}
                    <div class="sk-prow">
                      <div class="sk-prow__label">
                        <span class="sk-prow__title">Destinations</span>
                        <span class="sk-prow__desc">Every enabled destination
                          receives the stream. Keys are stored server side and
                          never shown again.</span>
                      </div>
                    </div>
                    {{#each this.platforms as |platform|}}
                      <div class="sk-dest">
                        <SkToggle
                          @checked={{this.destinationEnabled room platform}}
                          @onChange={{fn this.toggleDestination room platform}}
                        />
                        <div class="sk-dest__body">
                          <span class="sk-dest__label">{{platform.label}}
                            {{#if (this.destinationSaved room platform)}}
                              <span class="sk-status-pill sk-status-pill--ok">saved</span>
                            {{/if}}
                          </span>
                          <input
                            type={{if platform.keyed "password" "text"}}
                            class="sk-pfield__input"
                            autocomplete="off"
                            placeholder={{this.destinationPlaceholder room platform}}
                            value={{this.destinationValue room platform}}
                            {{on "input" (fn this.setDestinationValue room platform)}}
                          />
                          <span class="sk-dest__hint">{{platform.hint}}</span>
                        </div>
                      </div>
                    {{/each}}

                    <div class="sk-prow">
                      <div class="sk-prow__label">
                        <span class="sk-prow__title">Layout</span>
                        <span class="sk-prow__desc">Vertical targets portrait
                          platforms (1080×1920). Can be switched while live.</span>
                      </div>
                      <div class="sk-prow__control">
                        {{#each this.layouts as |l|}}
                          <label class="sk-layout-pick">
                            <input
                              type="radio"
                              name="sk-layout-{{room.id}}"
                              checked={{this.isLayoutFor room l}}
                              {{on "change" (fn this.setLayout room l)}}
                            />
                            <span>{{l}}</span>
                          </label>
                        {{/each}}
                      </div>
                    </div>
                    <div class="sk-prow">
                      <div class="sk-prow__label">
                        <span class="sk-prow__title">Scheduled Start</span>
                        <span class="sk-prow__desc">{{if
                            room.scheduled_at
                            (this.formatDate room.scheduled_at)
                            "Optional. The broadcast page shows a countdown until this time"
                          }}</span>
                      </div>
                      <div class="sk-prow__control">
                        <input
                          type="datetime-local"
                          class="sk-pfield__input"
                          value={{this.scheduleAt}}
                          {{on "input" this.setScheduleAt}}
                        />
                        {{#if room.scheduled_at}}
                          <button
                            type="button"
                            class="btn btn-default btn-small"
                            {{on "click" (fn this.clearSchedule room)}}
                          >Clear</button>
                        {{/if}}
                      </div>
                    </div>
                    <div class="sk-save-bar">
                      <button
                        type="button"
                        class="btn btn-primary"
                        disabled={{this.saving}}
                        {{on "click" (fn this.save room)}}
                      >{{if this.saving "Saving…" "Save"}}</button>
                      <button
                        type="button"
                        class="btn btn-danger"
                        disabled={{eq this.busyId room.id}}
                        {{on "click" (fn this.start room)}}
                      >{{if (eq this.busyId room.id) "Starting…" "Go Live"}}</button>
                    </div>
                  {{/if}}
                </div>
              </div>

              {{#unless room.live}}
                <div class="sk-pcard sk-pcard--support">
                  <div class="sk-pcard__body">
                    <h3 class="sk-pcard__heading">Broadcast Quality</h3>
                    <p class="sk-pcard__desc">Applies to this room's next
                      stream start. A running stream keeps the encode it began
                      with. Higher resolution costs more egress CPU. Saved
                      together with the destinations above.</p>
                    {{#each this.encodeFields as |f|}}
                      <div class="sk-prow">
                        <div class="sk-prow__label">
                          <span class="sk-prow__title">{{f.title}}</span>
                          <span class="sk-prow__desc">{{f.desc}}</span>
                        </div>
                        <div class="sk-prow__control">
                          <input
                            type="number"
                            value={{this.encodeValue room f.key}}
                            {{on "input" (fn this.setEncode room f.key)}}
                          />
                        </div>
                      </div>
                    {{/each}}
                  </div>
                </div>
              {{/unless}}

              {{#if room.history.length}}
                <div class="sk-pcard sk-pcard--settings">
                  <div class="sk-pcard__body">
                    <h3 class="sk-pcard__heading">Recent Broadcasts</h3>
                    <div class="sk-history">
                      {{#each room.history as |h|}}
                        <div class="sk-history__row">
                          <span>{{this.formatDate h.started_at}}
                            {{#if h.started_by}}· @{{h.started_by}}{{/if}}
                            · {{h.layout}}</span>
                          <span>{{this.formatDuration h.duration_seconds}}
                            · {{this.endReason h}}
                            {{#if h.error}}
                              <span class="sk-stream-item__error">{{h.error}}</span>
                            {{/if}}</span>
                        </div>
                      {{/each}}
                    </div>
                  </div>
                </div>
              {{/if}}
            {{/let}}
          {{else}}
            <div class="sk-pcard sk-pcard--settings">
              <div class="sk-pcard__body">
                <h3 class="sk-pcard__heading">Voice Rooms</h3>
                <div class="sk-stream-list">
                  {{#each this.rooms as |room|}}
                    <div class="sk-stream-item">
                      <div class="sk-stream-item__info">
                        <span class="sk-stream-item__name">
                          {{room.name}}
                          {{#if room.live}}
                            <span class="sk-stream-live">● ON AIR ({{room.layout}})</span>
                          {{else if room.participants}}
                            <span class="sk-status-pill sk-status-pill--ok">Room live</span>
                          {{/if}}
                        </span>
                        <span class="sk-stream-item__meta">
                          {{room.participants}} in the room
                          {{#if room.scheduled_at}}
                            · scheduled {{this.formatDate room.scheduled_at}}
                          {{/if}}
                          {{#if (this.savedDestinations room)}}
                            · {{this.savedDestinations room}} destination(s) saved
                          {{/if}}
                          {{#if (this.qualitySummary room)}}
                            · {{this.qualitySummary room}}
                          {{/if}}
                          {{#unless room.broadcastable}}
                            · not on LiveKit yet
                          {{/unless}}
                        </span>
                      </div>
                      <div class="sk-stream-item__actions">
                        {{#if room.live}}
                          <button
                            type="button"
                            class="btn btn-danger btn-small"
                            disabled={{eq this.busyId room.id}}
                            {{on "click" (fn this.stop room)}}
                          >Stop</button>
                        {{/if}}
                        <button
                          type="button"
                          class="btn btn-default btn-small"
                          {{on "click" (fn this.openEdit room)}}
                        >Edit</button>
                      </div>
                    </div>
                  {{else}}
                    <p class="sk-pcard__desc">No Discourse Voice rooms found.
                      Create a room in Voice first. It will appear here ready
                      to broadcast.</p>
                  {{/each}}
                </div>
              </div>
            </div>
          {{/if}}
        {{/if}}
      </:content>
    </SkPageLayout>
  </template>
}
