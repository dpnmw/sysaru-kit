import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import getURL from "discourse/lib/get-url";
import { eq } from "discourse/truth-helpers";
import { i18n } from "discourse-i18n";
import SkPageLayout from "./sk-page-layout";

const STREAMS = "/admin/plugins/sysaru-kit/streams";

// Live Preview tab: renders the broadcast page for a room exactly as egress
// captures it. A room that is live shows the real stage (the staff session
// gets in without the stream key); an idle room shows placeholder tiles.
export default class SkPreview extends Component {
  @tracked rooms = [];
  @tracked loaded = false;
  @tracked roomId = null;
  @tracked layout = "speaker";
  @tracked reloadKey = 0;

  layouts = ["speaker", "grid", "vertical"];

  constructor() {
    super(...arguments);
    this.load();
  }

  get layoutOptions() {
    return this.layouts.map((value) => ({
      value,
      label: i18n(`sysaru_kit.admin.preview.layouts.${value}`),
    }));
  }

  async load() {
    try {
      const data = await ajax(`${STREAMS}.json`);
      this.rooms = data.rooms || [];
      const live = this.rooms.find((r) => r.live);
      const first = live || this.rooms[0];
      if (first) {
        this.roomId = first.id;
        this.layout = first.layout || first.saved_layout || "speaker";
      }
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.loaded = true;
    }
  }

  get room() {
    return this.rooms.find((r) => r.id === this.roomId) || null;
  }

  get previewUrl() {
    if (!this.room) {
      return null;
    }
    return getURL(
      `/sysaru-kit/broadcast/${encodeURIComponent(this.room.slug)}?layout=${this.layout}&r=${this.reloadKey}`
    );
  }

  get isVertical() {
    return this.layout === "vertical";
  }

  @action
  selectRoom(event) {
    this.roomId = Number(event.target.value);
    const room = this.room;
    if (room?.live && room.layout) {
      this.layout = room.layout;
    }
  }

  @action
  setLayout(layout) {
    this.layout = layout;
  }

  @action
  reload() {
    this.reloadKey++;
  }

  <template>
    <SkPageLayout
      @titleLabel="sysaru_kit.admin.preview_title"
      @descriptionLabel="sysaru_kit.admin.preview_description"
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
        ><rect x="2" y="4" width="20" height="14" rx="2" /><path
            d="M8 21h8M12 18v3"
          /><polygon points="10 8 15 11 10 14 10 8" /></svg>
      </:icon>
      <:content>
        {{#if this.loaded}}
          {{#if this.room}}
            <div class="sk-pcard sk-pcard--community">
              <div class="sk-pcard__body">
                <h3 class="sk-pcard__heading">
                  {{this.room.name}}
                  {{#if this.room.live}}
                    <span class="sk-stream-live">●&nbsp;{{i18n
                        "sysaru_kit.admin.preview.on_air"
                        layout=this.room.layout
                      }}</span>
                  {{/if}}
                </h3>
                <p class="sk-pcard__desc">
                  {{#if this.room.live}}
                    {{i18n "sysaru_kit.admin.preview.live_note"}}
                  {{else}}
                    {{i18n "sysaru_kit.admin.preview.idle_note"}}
                  {{/if}}
                  {{i18n "sysaru_kit.admin.preview.save_hint"}}
                </p>
                <div class="sk-preview-toolbar">
                  <select {{on "change" this.selectRoom}}>
                    {{#each this.rooms as |r|}}
                      <option value={{r.id}} selected={{eq r.id this.roomId}}>
                        {{r.name}}{{#if r.live}}
                          {{i18n "sysaru_kit.admin.preview.room_on_air"}}{{/if}}
                      </option>
                    {{/each}}
                  </select>
                  {{#each this.layoutOptions as |opt|}}
                    <label class="sk-layout-pick">
                      <input
                        type="radio"
                        name="sk-preview-layout"
                        checked={{eq this.layout opt.value}}
                        {{on "change" (fn this.setLayout opt.value)}}
                      />
                      <span>{{opt.label}}</span>
                    </label>
                  {{/each}}
                  <button
                    type="button"
                    class="btn btn-default btn-small"
                    {{on "click" this.reload}}
                  >{{i18n "sysaru_kit.admin.preview.reload"}}</button>
                  <a
                    class="btn btn-default btn-small"
                    href={{this.previewUrl}}
                    target="_blank"
                    rel="noopener noreferrer"
                  >{{i18n "sysaru_kit.admin.preview.open_full"}}</a>
                </div>
                <div
                  class="sk-preview-frame
                    {{if this.isVertical 'sk-preview-frame--vertical'}}"
                >
                  <iframe
                    title={{i18n "sysaru_kit.admin.preview.frame_title"}}
                    src={{this.previewUrl}}
                    allow="autoplay"
                  ></iframe>
                </div>
              </div>
            </div>
          {{else}}
            <div class="sk-pcard sk-pcard--support">
              <div class="sk-pcard__body">
                <h3 class="sk-pcard__heading">{{i18n
                    "sysaru_kit.admin.preview.empty_title"
                  }}</h3>
                <p class="sk-pcard__desc">{{i18n
                    "sysaru_kit.admin.preview.empty_description"
                  }}</p>
              </div>
            </div>
          {{/if}}
        {{/if}}
      </:content>
    </SkPageLayout>
  </template>
}
