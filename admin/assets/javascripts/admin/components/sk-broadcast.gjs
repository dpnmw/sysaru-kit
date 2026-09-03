import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { i18n } from "discourse-i18n";
import SkPageLayout from "./sk-page-layout";
import SkRow from "./sk-row";
import SkToggle from "./sk-toggle";

const BASE = "/admin/plugins/sysaru-kit/configs";

const TOGGLES = [
  { key: "animated_background", title: "Animated Background", desc: "Slow gradient drift behind the stage" },
  { key: "show_background_image", title: "Image Background", desc: "Layer the uploaded image over the background colors" },
  { key: "show_live_badge", title: "ON AIR Badge", desc: "Pulsing ON AIR indicator with the stream timer, top left" },
  { key: "show_recording_badge", title: "REC Badge", desc: "Shows REC while Discourse Voice is recording the room" },
  { key: "show_listener_count", title: "Listener Count", desc: "Live count of people listening, top right" },
  { key: "show_waveforms", title: "Waveforms", desc: "Audio-level bars under the active speaker" },
  { key: "show_speaking_rings", title: "Speaking Rings", desc: "Accent ring around whoever is talking" },
  { key: "hero_speaker_swap", title: "Active Speaker Hero", desc: "Large tile follows the current speaker" },
  { key: "show_hand_raised", title: "Raised Hands", desc: "Hand badge on listeners waiting to speak" },
  { key: "show_join_toasts", title: "Join and Leave Toasts", desc: "Small notices when someone joins or leaves" },
  { key: "show_room_name", title: "Room Name", desc: "Room title on the stage" },
  { key: "show_site_name", title: "Site Name", desc: "Forum name, bottom left" },
  { key: "show_logo", title: "Logo", desc: "Your logo, bottom left (upload it on the Design tab)" },
  { key: "show_cta", title: "Call To Action", desc: "A promotional line along the bottom of the stage" },
  { key: "show_chat_ticker", title: "Chat Ticker", desc: "Rotates the room's chat messages as a lower third" },
];

const CTA_FIELDS = [
  {
    key: "cta_text",
    title: "CTA Text",
    desc: "The line itself, e.g. \"Listen live on sysaru.app\". The stage is captured as video, so it is shown as text and cannot be clicked",
  },
];

// Broadcast tab: the dynamic features of the broadcast page (the
// `features` config section). Colors, fonts and images live on Design.
export default class SkBroadcast extends Component {
  @service toasts;
  @tracked features = {};
  @tracked loaded = false;
  @tracked saving = false;
  @tracked dirty = false;

  toggles = TOGGLES;
  ctaFields = CTA_FIELDS;

  constructor() {
    super(...arguments);
    this.load();
  }

  async load() {
    try {
      const f = await ajax(`${BASE}/features.json`);
      this.features = Object.fromEntries(f.configs.map((c) => [c.key, c.value]));
      this.dirty = false;
    } catch (err) {
      popupAjaxError(err);
    } finally {
      this.loaded = true;
    }
  }

  featureValue = (key) => this.features[key] ?? "";
  toggleValue = (key) => (this.features[key] ?? "false") === "true";

  @action
  setToggle(key, checked) {
    this.features = { ...this.features, [key]: checked ? "true" : "false" };
    this.dirty = true;
  }

  @action
  setField(key, event) {
    this.features = { ...this.features, [key]: event.target.value };
    this.dirty = true;
  }

  @action
  async save() {
    this.saving = true;
    try {
      await ajax(`${BASE}/features.json`, {
        type: "PUT",
        data: { configs: this.features },
      });
      this.dirty = false;
      this.toasts.success({
        data: { message: i18n("sysaru_kit.admin.broadcast_saved") },
        duration: 3000,
      });
    } catch (err) {
      popupAjaxError(err);
    } finally {
      this.saving = false;
    }
  }

  <template>
    <SkPageLayout
      @titleLabel="sysaru_kit.admin.broadcast_title"
      @descriptionLabel="sysaru_kit.admin.broadcast_description"
    >
      <:icon>
        <svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="white" stroke-width="2" stroke-linecap="round"><path d="M4.9 19.1C1 15.2 1 8.8 4.9 4.9M7.8 16.2c-2.3-2.3-2.3-6.1 0-8.5M16.2 7.8c2.3 2.3 2.3 6.1 0 8.5M19.1 4.9c3.9 3.9 3.9 10.2 0 14.2"/><circle cx="12" cy="12" r="2"/></svg>
      </:icon>
      <:content>
        {{#if this.loaded}}
          <div class="sk-pcard sk-pcard--settings">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">Dynamic Features</h3>
              <p class="sk-pcard__desc">Everything the broadcast page can show
                while a room is on air. Changes apply to the next page load,
                so a running stream keeps what it started with.</p>
              {{#each this.toggles as |t|}}
                <SkRow @title={{t.title}} @desc={{t.desc}}>
                  <SkToggle
                    @checked={{this.toggleValue t.key}}
                    @onChange={{fn this.setToggle t.key}}
                  />
                </SkRow>
              {{/each}}
            </div>
          </div>

          <div class="sk-pcard sk-pcard--community">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">Call To Action</h3>
              {{#each this.ctaFields as |f|}}
                <SkRow @title={{f.title}} @desc={{f.desc}}>
                  <input
                    type="text"
                    value={{this.featureValue f.key}}
                    {{on "input" (fn this.setField f.key)}}
                  />
                </SkRow>
              {{/each}}
            </div>
          </div>

          <div class="sk-licensed__actions">
            <button
              type="button"
              class="btn btn-primary"
              disabled={{this.saving}}
              {{on "click" this.save}}
            >{{if this.saving "Saving…" "Save Broadcast"}}</button>
            {{#if this.dirty}}
              <span class="sk-status-pill sk-status-pill--warn">Unsaved changes</span>
            {{/if}}
          </div>
        {{/if}}
      </:content>
    </SkPageLayout>
  </template>
}
