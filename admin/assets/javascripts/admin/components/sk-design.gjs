import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn, hash } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import UppyImageUploader from "discourse/components/uppy-image-uploader";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { i18n } from "discourse-i18n";
import guardUnsavedChanges from "../lib/sk-unsaved-guard";
import SkPageLayout from "./sk-page-layout";
import SkRow from "./sk-row";

const BASE = "/admin/plugins/sysaru-kit/configs";

const PRESETS = [
  {
    key: "sysaru",
    colors: {
      accent_color: "#d4af37",
      background_color_1: "#0f172a",
      background_color_2: "#1e293b",
      background_color_3: "#043f28",
      text_color: "#ffffff",
    },
  },
  {
    key: "spaces_purple",
    colors: {
      accent_color: "#c084fc",
      background_color_1: "#1a0b2e",
      background_color_2: "#3b1d5e",
      background_color_3: "#1e0f3d",
      text_color: "#ffffff",
    },
  },
  {
    key: "clubhouse_cream",
    colors: {
      accent_color: "#5c8a64",
      background_color_1: "#f2efe4",
      background_color_2: "#e8e2d0",
      background_color_3: "#ded5be",
      text_color: "#2b2b2b",
    },
  },
  {
    key: "midnight",
    colors: {
      accent_color: "#38bdf8",
      background_color_1: "#020617",
      background_color_2: "#0b1120",
      background_color_3: "#020617",
      text_color: "#e2e8f0",
    },
  },
  {
    key: "crimson",
    colors: {
      accent_color: "#f87171",
      background_color_1: "#1c0a0a",
      background_color_2: "#3f1212",
      background_color_3: "#180606",
      text_color: "#ffffff",
    },
  },
];

const COLOR_FIELDS = [
  { key: "accent_color" },
  { key: "background_color_1" },
  { key: "background_color_2" },
  { key: "background_color_3" },
  { key: "text_color" },
  { key: "cta_background_color" },
  { key: "cta_text_color" },
];

const TEXT_FIELDS = [
  { key: "title_override" },
  { key: "font_family" },
  { key: "background_image_opacity" },
];

const UPLOAD_FIELDS = [
  { key: "logo_url", id: "sk-logo-uploader" },
  { key: "background_image_url", id: "sk-background-image-uploader" },
  {
    key: "background_image_vertical_url",
    id: "sk-background-image-vertical-uploader",
  },
];

function withLabels(fields) {
  return fields.map((f) => ({
    ...f,
    title: i18n(`sysaru_kit.admin.design.fields.${f.key}.title`),
    desc: i18n(`sysaru_kit.admin.design.fields.${f.key}.desc`),
  }));
}

const BACKGROUND_STYLES = ["gradient", "solid"];

// Design tab: look and branding of the broadcast page (the `design` config
// section). Feature switches live on Broadcast.
export default class SkDesign extends Component {
  @service toasts;

  @tracked design = {};
  @tracked loaded = false;
  @tracked saving = false;
  @tracked dirty = false;

  designValue = (key) => this.design[key] ?? "";

  isBackgroundStyle = (s) => (this.design.background_style || "gradient") === s;

  constructor() {
    super(...arguments);
    guardUnsavedChanges(this, () => this.dirty);
    this.load();
  }

  get presets() {
    return PRESETS.map((preset) => ({
      ...preset,
      name: i18n(`sysaru_kit.admin.design.preset_names.${preset.key}`),
    }));
  }

  get colorFields() {
    return withLabels(COLOR_FIELDS);
  }

  get textFields() {
    return withLabels(TEXT_FIELDS);
  }

  get uploadFields() {
    return withLabels(UPLOAD_FIELDS);
  }

  get backgroundStyleOptions() {
    return BACKGROUND_STYLES.map((value) => ({
      value,
      label: i18n(`sysaru_kit.admin.design.background_style.${value}`),
    }));
  }

  async load() {
    try {
      const d = await ajax(`${BASE}/design.json`);
      this.design = Object.fromEntries(d.configs.map((c) => [c.key, c.value]));
      this.dirty = false;
    } catch (err) {
      popupAjaxError(err);
    } finally {
      this.loaded = true;
    }
  }

  @action
  setDesign(key, event) {
    this.design = { ...this.design, [key]: event.target.value };
    this.dirty = true;
  }

  @action
  setBackgroundStyle(style) {
    this.design = { ...this.design, background_style: style };
    this.dirty = true;
  }

  // Pinning creates an UploadReference on the config row so the upload
  // survives Discourse's orphan-upload cleanup.
  @action
  async imageUploaded(key, upload) {
    this.design = { ...this.design, [key]: upload.url };
    this.dirty = true;
    try {
      await ajax("/admin/plugins/sysaru-kit/pin-upload.json", {
        type: "POST",
        data: { upload_id: upload.id, config_key: key },
      });
    } catch (err) {
      popupAjaxError(err);
    }
  }

  @action
  imageDeleted(key) {
    this.design = { ...this.design, [key]: "" };
    this.dirty = true;
  }

  @action
  applyPreset(preset) {
    this.design = { ...this.design, ...preset.colors };
    this.dirty = true;
  }

  @action
  async save() {
    this.saving = true;
    try {
      await ajax(`${BASE}/design.json`, {
        type: "PUT",
        data: { configs: this.design },
      });
      this.dirty = false;
      this.toasts.success({
        data: { message: i18n("sysaru_kit.admin.design_saved") },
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
      @titleLabel="sysaru_kit.admin.design_title"
      @descriptionLabel="sysaru_kit.admin.design_description"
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
            d="M12 2a10 10 0 100 20 2 2 0 002-2v-1a2 2 0 012-2h1a5 5 0 005-5A10 10 0 0012 2z"
          /><circle cx="7" cy="11" r="1" /><circle
            cx="11"
            cy="7"
            r="1"
          /><circle cx="16" cy="9" r="1" /></svg>
      </:icon>
      <:content>
        {{#if this.loaded}}
          <div class="sk-pcard sk-pcard--community">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.design.heading"
                }}</h3>
              <div class="sk-preset-row">
                {{#each this.presets as |p|}}
                  <button
                    type="button"
                    class="btn btn-default btn-small"
                    {{on "click" (fn this.applyPreset p)}}
                  >{{p.name}}</button>
                {{/each}}
              </div>
              <SkRow
                @title={{i18n "sysaru_kit.admin.design.background_style.title"}}
                @desc={{i18n "sysaru_kit.admin.design.background_style.desc"}}
              >
                {{#each this.backgroundStyleOptions as |s|}}
                  <label class="sk-layout-pick">
                    <input
                      type="radio"
                      name="sk-background-style"
                      checked={{this.isBackgroundStyle s.value}}
                      {{on "change" (fn this.setBackgroundStyle s.value)}}
                    />
                    <span>{{s.label}}</span>
                  </label>
                {{/each}}
              </SkRow>
              {{#each this.colorFields as |f|}}
                <SkRow @title={{f.title}} @desc={{f.desc}}>
                  <input
                    type="color"
                    class="sk-color-input"
                    value={{this.designValue f.key}}
                    {{on "input" (fn this.setDesign f.key)}}
                  />
                </SkRow>
              {{/each}}
              {{#each this.textFields as |f|}}
                <SkRow @title={{f.title}} @desc={{f.desc}}>
                  <input
                    type="text"
                    value={{this.designValue f.key}}
                    {{on "input" (fn this.setDesign f.key)}}
                  />
                </SkRow>
              {{/each}}
            </div>
          </div>

          <div class="sk-pcard sk-pcard--settings">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.design.images_title"
                }}</h3>
              {{#each this.uploadFields as |u|}}
                <SkRow @title={{u.title}} @desc={{u.desc}}>
                  {{! for_site_setting keeps the upload public (secure: false):
                      the broadcast page is fetched unauthenticated by egress }}
                  <UppyImageUploader
                    @id={{u.id}}
                    @type="sk_broadcast_asset"
                    @additionalParams={{hash for_site_setting="true"}}
                    @imageUrl={{this.designValue u.key}}
                    @onUploadDone={{fn this.imageUploaded u.key}}
                    @onUploadDeleted={{fn this.imageDeleted u.key}}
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
                (i18n "sysaru_kit.admin.design.saving")
                (i18n "sysaru_kit.admin.design.save")
              }}</button>
            {{#if this.dirty}}
              <span class="sk-status-pill sk-status-pill--warn">{{i18n
                  "sysaru_kit.admin.design.unsaved"
                }}</span>
            {{/if}}
          </div>
        {{/if}}
      </:content>
    </SkPageLayout>
  </template>
}
