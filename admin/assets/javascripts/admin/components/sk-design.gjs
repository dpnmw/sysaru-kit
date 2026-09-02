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
  { key: "show_logo", title: "Logo", desc: "Your logo, bottom left (upload it below)" },
  { key: "show_cta", title: "Call To Action", desc: "Button linking viewers to your chosen URL" },
  { key: "show_chat_ticker", title: "Chat Ticker", desc: "Rotates the room's chat messages as a lower third" },
];

const PRESETS = [
  { name: "Sysaru", colors: { accent_color: "#d4af37", background_color_1: "#0f172a", background_color_2: "#1e293b", background_color_3: "#043f28", text_color: "#ffffff" } },
  { name: "Spaces Purple", colors: { accent_color: "#c084fc", background_color_1: "#1a0b2e", background_color_2: "#3b1d5e", background_color_3: "#1e0f3d", text_color: "#ffffff" } },
  { name: "Clubhouse Cream", colors: { accent_color: "#5c8a64", background_color_1: "#f2efe4", background_color_2: "#e8e2d0", background_color_3: "#ded5be", text_color: "#2b2b2b" } },
  { name: "Midnight", colors: { accent_color: "#38bdf8", background_color_1: "#020617", background_color_2: "#0b1120", background_color_3: "#020617", text_color: "#e2e8f0" } },
  { name: "Crimson", colors: { accent_color: "#f87171", background_color_1: "#1c0a0a", background_color_2: "#3f1212", background_color_3: "#180606", text_color: "#ffffff" } },
];

const COLOR_FIELDS = [
  { key: "accent_color", title: "Accent Color", desc: "Rings, waveforms and CTA" },
  { key: "background_color_1", title: "Background Start", desc: "First gradient stop" },
  { key: "background_color_2", title: "Background Middle", desc: "Second gradient stop" },
  { key: "background_color_3", title: "Background End", desc: "Third gradient stop" },
  { key: "text_color", title: "Text Color", desc: "Names and labels" },
  { key: "cta_background_color", title: "CTA Background", desc: "Fill color of the CTA pill" },
  { key: "cta_text_color", title: "CTA Text Color", desc: "Label color of the CTA pill" },
];

const TEXT_FIELDS = [
  { key: "title_override", title: "Title Override", desc: "Replaces the room name when set" },
  { key: "font_family", title: "Google Font", desc: "Font family name, e.g. Outfit" },
  { key: "background_image_opacity", title: "Background Image Opacity", desc: "0 to 1, e.g. 0.06 for a subtle wash" },
];

const FEATURE_TEXT_FIELDS = [
  { key: "cta_text", title: "CTA Text", desc: "Button label" },
  { key: "cta_url", title: "CTA URL", desc: "Where the button points (http or https)" },
];

// Server clamps on stream start: dimensions 320 to 3840, framerate 15 to 60,
// video bitrate 500 to 12000 kbps, audio bitrate 64 to 320 kbps.
const ENCODE_FIELDS = [
  { key: "width", title: "Width", desc: "Landscape output width, e.g. 1920 for 1080p" },
  { key: "height", title: "Height", desc: "Landscape output height, e.g. 1080" },
  { key: "vertical_width", title: "Vertical Width", desc: "Portrait output width, e.g. 1080" },
  { key: "vertical_height", title: "Vertical Height", desc: "Portrait output height, e.g. 1920" },
  { key: "framerate", title: "Framerate", desc: "Frames per second (15 to 60)" },
  { key: "video_bitrate", title: "Video Bitrate (kbps)", desc: "Raise alongside resolution, about 6000 for 1080p30" },
  { key: "audio_bitrate", title: "Audio Bitrate (kbps)", desc: "64 to 320" },
];

const UPLOAD_FIELDS = [
  { key: "logo_url", title: "Logo", desc: "Shown bottom left when the Logo switch is on", id: "sk-logo-uploader" },
  { key: "background_image_url", title: "Background Image", desc: "Shown over the background colors when Image Background is on", id: "sk-background-image-uploader" },
  { key: "background_image_vertical_url", title: "Background Image (Vertical)", desc: "Used automatically for vertical broadcasts; falls back to the image above", id: "sk-background-image-vertical-uploader" },
];

export default class SkDesign extends Component {
  @service toasts;
  @tracked design = {};
  @tracked features = {};
  @tracked encode = {};
  @tracked saving = false;
  @tracked dirty = false;
  @tracked previewRoom = null;
  @tracked previewLayout = "speaker";

  toggles = TOGGLES;
  colorFields = COLOR_FIELDS;
  textFields = TEXT_FIELDS;
  featureTextFields = FEATURE_TEXT_FIELDS;
  encodeFields = ENCODE_FIELDS;
  uploadFields = UPLOAD_FIELDS;
  presets = PRESETS;
  layouts = ["speaker", "grid", "vertical"];

  constructor() {
    super(...arguments);
    this.load();
  }

  async load() {
    try {
      const [d, f, e, s] = await Promise.all([
        ajax(`${BASE}/design.json`),
        ajax(`${BASE}/features.json`),
        ajax(`${BASE}/encode.json`),
        ajax("/admin/plugins/sysaru-kit/streams.json").catch(() => null),
      ]);
      this.design = Object.fromEntries(d.configs.map((c) => [c.key, c.value]));
      this.features = Object.fromEntries(f.configs.map((c) => [c.key, c.value]));
      this.encode = Object.fromEntries(e.configs.map((c) => [c.key, c.value]));
      this.previewRoom = s?.rooms?.[0] || null;
      this.dirty = false;
    } catch (err) {
      popupAjaxError(err);
    }
  }

  designValue = (key) => this.design[key] ?? "";
  featureValue = (key) => this.features[key] ?? "";
  encodeValue = (key) => this.encode[key] ?? "";
  toggleValue = (key) => (this.features[key] ?? "false") === "true";
  isPreviewLayout = (l) => this.previewLayout === l;

  get previewUrl() {
    if (!this.previewRoom) {
      return null;
    }
    return `/sysaru-kit/broadcast/${this.previewRoom.slug}?layout=${this.previewLayout}`;
  }

  @action
  setDesign(key, event) {
    this.design = { ...this.design, [key]: event.target.value };
    this.dirty = true;
  }

  @action
  setFeatureField(key, event) {
    this.features = { ...this.features, [key]: event.target.value };
    this.dirty = true;
  }

  @action
  setEncode(key, event) {
    this.encode = { ...this.encode, [key]: event.target.value };
    this.dirty = true;
  }

  @action
  setToggle(key, checked) {
    this.features = { ...this.features, [key]: checked ? "true" : "false" };
    this.dirty = true;
  }

  @action
  setPreviewLayout(layout) {
    this.previewLayout = layout;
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
      await ajax(`${BASE}/features.json`, {
        type: "PUT",
        data: { configs: this.features },
      });
      await ajax(`${BASE}/encode.json`, {
        type: "PUT",
        data: { configs: this.encode },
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
        <svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="white" stroke-width="2" stroke-linecap="round"><path d="M12 2a10 10 0 100 20 2 2 0 002-2v-1a2 2 0 012-2h1a5 5 0 005-5A10 10 0 0012 2z"/><circle cx="7" cy="11" r="1"/><circle cx="11" cy="7" r="1"/><circle cx="16" cy="9" r="1"/></svg>
      </:icon>
      <:content>
        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Dynamic Features</h3>
            {{#each this.toggles as |t|}}
              <SkRow @title={{t.title}} @desc={{t.desc}}>
                <SkToggle
                  @checked={{this.toggleValue t.key}}
                  @onChange={{fn this.setToggle t.key}}
                />
              </SkRow>
            {{/each}}
            {{#each this.featureTextFields as |f|}}
              <SkRow @title={{f.title}} @desc={{f.desc}}>
                <input
                  type="text"
                  class="sk-pfield__input"
                  value={{this.featureValue f.key}}
                  {{on "input" (fn this.setFeatureField f.key)}}
                />
              </SkRow>
            {{/each}}
          </div>
        </div>

        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Look &amp; Branding</h3>
            <div class="sk-preset-row">
              {{#each this.presets as |p|}}
                <button
                  type="button"
                  class="btn btn-default btn-small"
                  {{on "click" (fn this.applyPreset p)}}
                >{{p.name}}</button>
              {{/each}}
            </div>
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
                  class="sk-pfield__input"
                  value={{this.designValue f.key}}
                  {{on "input" (fn this.setDesign f.key)}}
                />
              </SkRow>
            {{/each}}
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

        <div class="sk-pcard sk-pcard--support">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Broadcast Quality</h3>
            <p class="sk-pcard__desc">Applies from the next stream start.
              Running streams keep their current encode. Higher resolution
              costs more egress CPU.</p>
            {{#each this.encodeFields as |f|}}
              <SkRow @title={{f.title}} @desc={{f.desc}}>
                <input
                  type="number"
                  class="sk-pfield__input"
                  value={{this.encodeValue f.key}}
                  {{on "input" (fn this.setEncode f.key)}}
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
          >{{if this.saving "Saving…" "Save Design"}}</button>
          {{#if this.dirty}}
            <span class="sk-status-pill sk-status-pill--warn">Unsaved changes</span>
          {{/if}}
        </div>

        {{#if this.previewRoom}}
          <div class="sk-pcard sk-pcard--community">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">Live Preview</h3>
              <p class="sk-pcard__desc">Renders the saved design for
                {{this.previewRoom.name}}
                exactly as egress will capture it. Save first to see changes.</p>
              <div class="sk-preset-row">
                {{#each this.layouts as |l|}}
                  <label class="sk-layout-pick">
                    <input
                      type="radio"
                      name="sk-preview-layout"
                      checked={{this.isPreviewLayout l}}
                      {{on "change" (fn this.setPreviewLayout l)}}
                    />
                    <span>{{l}}</span>
                  </label>
                {{/each}}
                <a
                  class="btn btn-default btn-small"
                  href={{this.previewUrl}}
                  target="_blank"
                  rel="noopener noreferrer"
                >Open full size</a>
              </div>
              <div
                class="sk-preview-frame
                  {{if (this.isPreviewLayout 'vertical') 'sk-preview-frame--vertical'}}"
              >
                <iframe title="Broadcast preview" src={{this.previewUrl}}></iframe>
              </div>
            </div>
          </div>
        {{/if}}
      </:content>
    </SkPageLayout>
  </template>
}
