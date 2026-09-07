import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { eq } from "truth-helpers";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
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
    return `/sysaru-kit/broadcast/${this.room.slug}?layout=${this.layout}&r=${this.reloadKey}`;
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
        <svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="white" stroke-width="2" stroke-linecap="round"><rect x="2" y="4" width="20" height="14" rx="2"/><path d="M8 21h8M12 18v3"/><polygon points="10 8 15 11 10 14 10 8"/></svg>
      </:icon>
      <:content>
        {{#if this.loaded}}
          {{#if this.room}}
            <div class="sk-pcard sk-pcard--community">
              <div class="sk-pcard__body">
                <h3 class="sk-pcard__heading">
                  {{this.room.name}}
                  {{#if this.room.live}}
                    <span class="sk-stream-live">● ON AIR ({{this.room.layout}})</span>
                  {{/if}}
                </h3>
                <p class="sk-pcard__desc">
                  {{#if this.room.live}}
                    This is the real stage as the stream sees it right now.
                  {{else}}
                    The room is idle, so the stage shows placeholder tiles with
                    your saved design and features.
                  {{/if}}
                  Save on the Broadcast or Design tabs, then reload here.
                </p>
                <div class="sk-preview-toolbar">
                  <select {{on "change" this.selectRoom}}>
                    {{#each this.rooms as |r|}}
                      <option value={{r.id}} selected={{eq r.id this.roomId}}>
                        {{r.name}}{{#if r.live}} (on air){{/if}}
                      </option>
                    {{/each}}
                  </select>
                  {{#each this.layouts as |l|}}
                    <label class="sk-layout-pick">
                      <input
                        type="radio"
                        name="sk-preview-layout"
                        checked={{eq this.layout l}}
                        {{on "change" (fn this.setLayout l)}}
                      />
                      <span>{{l}}</span>
                    </label>
                  {{/each}}
                  <button
                    type="button"
                    class="btn btn-default btn-small"
                    {{on "click" this.reload}}
                  >Reload</button>
                  <a
                    class="btn btn-default btn-small"
                    href={{this.previewUrl}}
                    target="_blank"
                    rel="noopener noreferrer"
                  >Open full size</a>
                </div>
                <div
                  class="sk-preview-frame
                    {{if this.isVertical 'sk-preview-frame--vertical'}}"
                >
                  <iframe
                    title="Broadcast preview"
                    src={{this.previewUrl}}
                    allow="autoplay"
                  ></iframe>
                </div>
              </div>
            </div>
          {{else}}
            <div class="sk-pcard sk-pcard--support">
              <div class="sk-pcard__body">
                <h3 class="sk-pcard__heading">No Rooms Yet</h3>
                <p class="sk-pcard__desc">Create a room in Discourse Voice
                  first. The preview renders the broadcast page for a room.</p>
              </div>
            </div>
          {{/if}}
        {{/if}}
      </:content>
    </SkPageLayout>
  </template>
}
