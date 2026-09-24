import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { i18n } from "discourse-i18n";
import guardUnsavedChanges from "../lib/sk-unsaved-guard";
import SkPageLayout from "./sk-page-layout";
import SkRow from "./sk-row";
import SkToggle from "./sk-toggle";

const BASE = "/admin/plugins/sysaru-kit/configs";

const TOGGLES = [
  { key: "animated_background" },
  { key: "show_background_image" },
  { key: "show_live_badge" },
  { key: "show_recording_badge" },
  { key: "show_listener_count" },
  { key: "show_waveforms" },
  { key: "show_speaking_rings" },
  { key: "hero_speaker_swap" },
  { key: "show_hand_raised" },
  { key: "show_join_toasts" },
  { key: "show_room_name" },
  { key: "show_site_name" },
  { key: "show_logo" },
  { key: "show_cta" },
  { key: "show_chat_ticker" },
];

const CTA_FIELDS = [
  {
    key: "cta_text",
  },
];

// Broadcast tab: the dynamic features of the broadcast page (the

// Labels are resolved at render, not where the arrays above are declared:
// those run when the file is imported, which can be before the locale is
// loaded, so an i18n call there would freeze English in.
function withLabels(fields, ns) {
  return fields.map((f) => ({
    ...f,
    title: i18n(`${ns}.${f.key}.title`),
    desc: i18n(`${ns}.${f.key}.desc`),
  }));
}

// `features` config section). Colors, fonts and images live on Design.
export default class SkBroadcast extends Component {
  @service toasts;

  @tracked features = {};
  @tracked loaded = false;
  @tracked saving = false;
  @tracked dirty = false;

  featureValue = (key) => this.features[key] ?? "";

  toggleValue = (key) => (this.features[key] ?? "false") === "true";

  constructor() {
    super(...arguments);
    guardUnsavedChanges(this, () => this.dirty);
    this.load();
  }

  get toggles() {
    return withLabels(TOGGLES, "sysaru_kit.admin.broadcast.fields");
  }

  get ctaFields() {
    return withLabels(CTA_FIELDS, "sysaru_kit.admin.broadcast.fields");
  }

  async load() {
    try {
      const f = await ajax(`${BASE}/features.json`);
      this.features = Object.fromEntries(
        f.configs.map((c) => [c.key, c.value])
      );
      this.dirty = false;
    } catch (err) {
      popupAjaxError(err);
    } finally {
      this.loaded = true;
    }
  }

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
        <svg
          viewBox="0 0 24 24"
          width="24"
          height="24"
          fill="none"
          stroke="white"
          stroke-width="2"
          stroke-linecap="round"
        ><path
            d="M4.9 19.1C1 15.2 1 8.8 4.9 4.9M7.8 16.2c-2.3-2.3-2.3-6.1 0-8.5M16.2 7.8c2.3 2.3 2.3 6.1 0 8.5M19.1 4.9c3.9 3.9 3.9 10.2 0 14.2"
          /><circle cx="12" cy="12" r="2" /></svg>
      </:icon>
      <:content>
        {{#if this.loaded}}
          <div class="sk-pcard sk-pcard--settings">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.broadcast.features_title"
                }}</h3>
              <p class="sk-pcard__desc">{{i18n
                  "sysaru_kit.admin.broadcast.features_description"
                }}</p>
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
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.broadcast.cta_title"
                }}</h3>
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

          <div class="sk-links__actions">
            <button
              type="button"
              class="btn btn-primary"
              disabled={{this.saving}}
              {{on "click" this.save}}
            >{{if
                this.saving
                (i18n "sysaru_kit.admin.broadcast.saving")
                (i18n "sysaru_kit.admin.broadcast.save")
              }}</button>
            {{#if this.dirty}}
              <span class="sk-status-pill sk-status-pill--warn">{{i18n
                  "sysaru_kit.admin.broadcast.unsaved"
                }}</span>
            {{/if}}
          </div>
        {{/if}}
      </:content>
    </SkPageLayout>
  </template>
}
