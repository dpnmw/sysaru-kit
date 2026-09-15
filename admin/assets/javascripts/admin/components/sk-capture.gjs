import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { eq } from "truth-helpers";
import DButton from "discourse/components/d-button";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import SkPageLayout from "./sk-page-layout";

const BASE = "/admin/plugins/sysaru-kit/capture";

// Capture tab: stream a room from a local switcher instead of paying for
// LiveKit egress.
//
// The broadcast page has always been an ordinary LiveKit viewer, subscribe
// only and hidden. Egress does not make it render; it renders on its own, and
// egress only adds a server-side Chrome and an encoder LiveKit bills as
// transcode minutes on top of the connection. Hand the same page to OBS and
// the operator's machine does that work, to any RTMP they like.
export default class SkCapture extends Component {
  @service dialog;
  @service toasts;

  @tracked rooms = [];
  @tracked layouts = ["speaker", "grid", "vertical"];
  @tracked scenes = [];
  @tracked configured = true;
  @tracked maxKeys = 10;

  @tracked layout = "speaker";
  @tracked scene = "full";
  @tracked loading = true;
  @tracked busy = false;

  constructor() {
    super(...arguments);
    this.load();
  }

  async load() {
    this.loading = true;
    try {
      const data = await ajax(`${BASE}.json`);
      this.rooms = data.rooms || [];
      this.layouts = data.layouts || this.layouts;
      this.scenes = data.scenes || [];
      this.configured = data.configured;
      this.maxKeys = data.max_keys ?? this.maxKeys;
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.loading = false;
    }
  }

  get sceneInfo() {
    return this.scenes.find((s) => s.name === this.scene) || null;
  }

  // The server builds each URL with the default scene; the pickers rewrite it
  // so one key serves every scene rather than needing a key per scene.
  urlFor = (key) => {
    if (!key.url) {
      return "";
    }
    const url = new URL(key.url, window.location.origin);
    url.searchParams.set("layout", this.layout);
    url.searchParams.delete("bg");
    url.searchParams.delete("only");

    const scene = this.sceneInfo;
    if (scene && scene.name !== "full") {
      url.searchParams.set("bg", "transparent");
      if (scene.keep) {
        url.searchParams.set("only", scene.keep.join(","));
      }
    }
    return url.toString();
  };

  connectedLabel = (room) => {
    if (room.connected === null || room.connected === undefined) {
      return "Connection unknown";
    }
    if (room.connected === 0) {
      return "Nothing connected";
    }
    return room.connected === 1
      ? "1 capture connected"
      : `${room.connected} captures connected`;
  };

  connectedState = (room) => {
    if (room.connected === null || room.connected === undefined) {
      return "unknown";
    }
    return room.connected > 0 ? "on" : "off";
  };

  @action
  setLayout(event) {
    this.layout = event.target.value;
  }

  @action
  setScene(event) {
    this.scene = event.target.value;
  }

  @action
  async addKey(room) {
    if (this.busy) {
      return;
    }
    const name = window.prompt(
      `Name this capture key for ${room.name}, so you know whose it is when you revoke it.`,
      "OBS"
    );
    if (name === null) {
      return;
    }
    const days = window.prompt(
      "Expire it after how many days? Leave blank to never expire.",
      ""
    );
    if (days === null) {
      return;
    }

    this.busy = true;
    try {
      await ajax(`${BASE}/${room.id}.json`, {
        type: "POST",
        data: { name, expires_in_days: days },
      });
      await this.load();
      this.toasts.success({
        data: { message: "Capture key created" },
        duration: 3000,
      });
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.busy = false;
    }
  }

  @action
  revoke(room, key) {
    this.dialog.deleteConfirm({
      title: `Revoke ${key.name}?`,
      message:
        "Its URL stops working at once, including a capture that is on air right now. Other keys for this room keep working.",
      didConfirm: async () => {
        try {
          await ajax(`${BASE}/${room.id}/${key.id}.json`, { type: "DELETE" });
          await this.load();
        } catch (e) {
          popupAjaxError(e);
        }
      },
    });
  }

  @action
  async copy(key) {
    try {
      await navigator.clipboard.writeText(this.urlFor(key));
      this.toasts.success({
        data: { message: "Capture URL copied" },
        duration: 2000,
      });
    } catch {
      this.toasts.error({
        data: { message: "Could not copy. Select the URL and copy it." },
        duration: 4000,
      });
    }
  }

  <template>
    <SkPageLayout
      @titleLabel="sysaru_kit.admin.capture_title"
      @descriptionLabel="sysaru_kit.admin.capture_description"
    >
      <:icon>
        <svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="white" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="23 7 16 12 23 17 23 7"/><rect x="1" y="5" width="15" height="14" rx="2" ry="2"/></svg>
      </:icon>
      <:content>
        {{#unless this.configured}}
          <div class="sk-notice">
            LiveKit is not configured, so the broadcast page has nothing to
            connect to. Set Discourse Voice's LiveKit settings first.
          </div>
        {{/unless}}

        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">How this works</h3>
            <p class="sk-pcard__desc">
              The broadcast page is a normal LiveKit viewer: it subscribes to
              the room, renders your layout and branding, and publishes
              nothing. Give that page to a switcher on your own machine and it
              encodes the stream, instead of LiveKit's egress which is billed
              as transcode minutes on top of the connection. The conversation
              still runs on LiveKit; only the encoding moves.
            </p>
            <ol class="sk-steps">
              <li>Add a capture key to a room below and copy its URL.</li>
              <li>
                In OBS, add a
                <strong>Browser</strong>
                source and paste it. Use 1920 by 1080 for the speaker and grid
                layouts, or 1080 by 1920 for vertical.
              </li>
              <li>
                Tick
                <strong>Control audio via OBS</strong>
                on that source, or you will see the room and hear nothing.
              </li>
              <li>
                Add more sources for the other scenes, stack them, and stream
                to any RTMP destination OBS supports.
              </li>
            </ol>
            <p class="sk-pcard__desc">
              vMix, Wirecast, XSplit, Ecamm Live and mimoLive take a web page
              the same way; the input is called a Web Browser or Web Page
              source. Anything that renders a URL and encodes will work.
            </p>
          </div>
        </div>

        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">
              Rooms
              <span class="sk-capture__pickers">
                <select {{on "change" this.setScene}}>
                  {{#each this.scenes as |s|}}
                    <option
                      value={{s.name}}
                      selected={{if (eq s.name this.scene) true}}
                    >{{s.label}}</option>
                  {{/each}}
                </select>
                <select {{on "change" this.setLayout}}>
                  {{#each this.layouts as |l|}}
                    <option
                      value={{l}}
                      selected={{if (eq l this.layout) true}}
                    >{{l}}</option>
                  {{/each}}
                </select>
              </span>
            </h3>

            {{#if this.sceneInfo}}
              <p class="sk-pcard__desc">{{this.sceneInfo.description}}</p>
            {{/if}}
            <p class="sk-pcard__desc">
              Every scene except Full stage renders on transparency, so stack
              it over your own background. A capture URL lets whoever holds it
              hear the room, so treat it like a password.
            </p>

            {{#unless this.loading}}
              {{#each this.rooms as |room|}}
                <div class="sk-prow sk-capture__room">
                  <div class="sk-prow__label">
                    <div class="sk-prow__title">
                      {{room.name}}
                      {{#if room.live}}
                        <span class="sk-capture__tag">On air</span>
                      {{/if}}
                      {{#unless room.livekit}}
                        <span
                          class="sk-capture__tag sk-capture__tag--dead"
                        >Not on LiveKit</span>
                      {{else if (eq room.transport "mesh")}}
                        <span
                          class="sk-capture__tag sk-capture__tag--dead"
                        >Pinned to mesh</span>
                      {{/unless}}
                      <span
                        class="sk-capture__conn sk-capture__conn--{{this.connectedState
                          room
                        }}"
                      >{{this.connectedLabel room}}</span>
                    </div>

                    <div class="sk-capture__keys">
                      {{#unless room.livekit}}
                      <div class="sk-prow__desc">This room runs peer to peer,
                        so its audio never reaches LiveKit and a capture shows
                        an empty stage with everyone's mic off. Turn on the
                        SFU for this room in Discourse Voice, then have
                        everyone leave before rejoining.</div>
                    {{else if (eq room.transport "mesh")}}
                      <div class="sk-prow__desc">The SFU is on for this room,
                        but the call in progress started before it was and is
                        pinned to peer to peer for its lifetime. A capture
                        will show an empty stage until everyone leaves and
                        rejoins.</div>
                    {{/unless}}
                    {{#each room.keys as |key|}}
                        <div class="sk-capture__key">
                          <div class="sk-capture__keyhead">
                            <strong>{{key.name}}</strong>
                            {{#if key.expired}}
                              <span
                                class="sk-capture__tag sk-capture__tag--dead"
                              >Expired</span>
                            {{else if key.expires_at}}
                              <span class="sk-capture__meta">expires
                                {{key.expires_at}}</span>
                            {{/if}}
                          </div>
                          {{#unless key.expired}}
                            <input
                              class="sk-capture__url"
                              type="text"
                              readonly
                              value={{this.urlFor key}}
                            />
                          {{/unless}}
                          <div class="sk-capture__keyactions">
                            {{#unless key.expired}}
                              <DButton
                                @action={{fn this.copy key}}
                                @translatedLabel="Copy"
                                class="btn-primary btn-small"
                              />
                            {{/unless}}
                            <DButton
                              @action={{fn this.revoke room key}}
                              @translatedLabel="Revoke"
                              class="btn-danger btn-small"
                            />
                          </div>
                        </div>
                      {{else}}
                        <div class="sk-prow__desc">No capture keys. Add one to
                          stream this room from your own switcher.</div>
                      {{/each}}
                    </div>
                  </div>

                  <div class="sk-prow__control">
                    <DButton
                      @action={{fn this.addKey room}}
                      @disabled={{this.busy}}
                      @icon="plus"
                      @translatedLabel="Add key"
                      class="btn-default btn-small"
                    />
                  </div>
                </div>
              {{else}}
                <p class="sk-pcard__desc">No voice rooms yet.</p>
              {{/each}}
            {{/unless}}
          </div>
        </div>
      </:content>
    </SkPageLayout>
  </template>
}
