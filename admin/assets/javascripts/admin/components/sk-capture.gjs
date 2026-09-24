import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { eq, not } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import SkPageLayout from "./sk-page-layout";

const BASE = "/admin/plugins/sysaru-kit/capture";

// Capture tab: stream a room from a local switcher instead of an egress.
//
// The broadcast page is a subscribe-only, hidden viewer that renders on its
// own, so handing the same page to a switcher lets the operator's machine do
// the encoding.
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

  // The server builds each URL with the default scene; the pickers rewrite it
  connectedLabel = (room) => {
    if (room.connected === null || room.connected === undefined) {
      return i18n("sysaru_kit.admin.capture.connection_unknown");
    }
    if (room.connected === 0) {
      return i18n("sysaru_kit.admin.capture.nothing_connected");
    }
    return i18n("sysaru_kit.admin.capture.connected", {
      count: room.connected,
    });
  };

  connectedState = (room) => {
    if (room.connected === null || room.connected === undefined) {
      return "unknown";
    }
    return room.connected > 0 ? "on" : "off";
  };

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
      i18n("sysaru_kit.admin.capture.prompt_name", { room: room.name }),
      "OBS"
    );
    if (name === null) {
      return;
    }
    const days = window.prompt(
      i18n("sysaru_kit.admin.capture.prompt_expiry"),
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
        data: { message: i18n("sysaru_kit.admin.capture.key_created") },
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
      title: i18n("sysaru_kit.admin.capture.revoke_title", { name: key.name }),
      message: i18n("sysaru_kit.admin.capture.revoke_message"),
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
        data: { message: i18n("sysaru_kit.admin.capture.url_copied") },
        duration: 2000,
      });
    } catch {
      this.toasts.error({
        data: { message: i18n("sysaru_kit.admin.capture.copy_failed") },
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
        <svg
          viewBox="0 0 24 24"
          width="24"
          height="24"
          fill="none"
          stroke="white"
          stroke-width="2"
          stroke-linecap="round"
          stroke-linejoin="round"
        ><polygon points="23 7 16 12 23 17 23 7" /><rect
            x="1"
            y="5"
            width="15"
            height="14"
            rx="2"
            ry="2"
          /></svg>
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
            <h3 class="sk-pcard__heading">{{i18n
                "sysaru_kit.admin.capture.how_title"
              }}</h3>
            <p class="sk-pcard__desc">{{i18n
                "sysaru_kit.admin.capture.how_description"
              }}</p>
            <ol class="sk-steps">
              <li>{{i18n "sysaru_kit.admin.capture.step_key"}}</li>
              <li>{{trustHTML
                  (i18n "sysaru_kit.admin.capture.step_browser")
                }}</li>
              <li>{{trustHTML
                  (i18n "sysaru_kit.admin.capture.step_audio")
                }}</li>
              <li>{{i18n "sysaru_kit.admin.capture.step_scenes"}}</li>
            </ol>
            <p class="sk-pcard__desc">{{i18n
                "sysaru_kit.admin.capture.other_switchers"
              }}</p>
          </div>
        </div>

        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">
              {{i18n "sysaru_kit.admin.capture.rooms_title"}}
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
              Every scene except Full stage renders on transparency, so stack it
              over your own background. A capture URL lets whoever holds it hear
              the room, so treat it like a password.
            </p>

            {{#unless this.loading}}
              {{#each this.rooms as |room|}}
                <div class="sk-prow sk-capture__room">
                  <div class="sk-prow__label">
                    <div class="sk-prow__title">
                      {{room.name}}
                      {{#if room.live}}
                        <span class="sk-capture__tag">{{i18n
                            "sysaru_kit.admin.capture.tag_on_air"
                          }}</span>
                      {{/if}}
                      {{#if (not room.livekit)}}
                        <span
                          class="sk-capture__tag sk-capture__tag--dead"
                        >{{i18n
                            "sysaru_kit.admin.capture.tag_not_livekit"
                          }}</span>
                      {{else if (eq room.transport "mesh")}}
                        <span
                          class="sk-capture__tag sk-capture__tag--dead"
                        >{{i18n "sysaru_kit.admin.capture.tag_mesh"}}</span>
                      {{/if}}
                      <span
                        class="sk-capture__conn sk-capture__conn--{{this.connectedState
                            room
                          }}"
                      >{{this.connectedLabel room}}</span>
                    </div>

                    <div class="sk-capture__keys">
                      {{#if (not room.livekit)}}
                        <div class="sk-prow__desc">{{i18n
                            "sysaru_kit.admin.capture.p2p_notice"
                          }}</div>
                      {{else if (eq room.transport "mesh")}}
                        <div class="sk-prow__desc">{{i18n
                            "sysaru_kit.admin.capture.mesh_notice"
                          }}</div>
                      {{/if}}
                      {{#each room.keys as |key|}}
                        <div class="sk-capture__key">
                          <div class="sk-capture__keyhead">
                            <strong>{{key.name}}</strong>
                            {{#if key.expired}}
                              <span
                                class="sk-capture__tag sk-capture__tag--dead"
                              >{{i18n
                                  "sysaru_kit.admin.capture.tag_expired"
                                }}</span>
                            {{else if key.expires_at}}
                              <span class="sk-capture__meta">{{i18n
                                  "sysaru_kit.admin.capture.expires"
                                  date=key.expires_at
                                }}</span>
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
                                @label="sysaru_kit.admin.capture.copy"
                                class="btn-primary btn-small"
                              />
                            {{/unless}}
                            <DButton
                              @action={{fn this.revoke room key}}
                              @label="sysaru_kit.admin.capture.revoke"
                              class="btn-danger btn-small"
                            />
                          </div>
                        </div>
                      {{else}}
                        <div class="sk-prow__desc">{{i18n
                            "sysaru_kit.admin.capture.no_keys"
                          }}</div>
                      {{/each}}
                    </div>
                  </div>

                  <div class="sk-prow__control">
                    <DButton
                      @action={{fn this.addKey room}}
                      @disabled={{this.busy}}
                      @icon="plus"
                      @label="sysaru_kit.admin.capture.add_key"
                      class="btn-default btn-small"
                    />
                  </div>
                </div>
              {{else}}
                <p class="sk-pcard__desc">{{i18n
                    "sysaru_kit.admin.capture.no_rooms"
                  }}</p>
              {{/each}}
            {{/unless}}
          </div>
        </div>
      </:content>
    </SkPageLayout>
  </template>
}
