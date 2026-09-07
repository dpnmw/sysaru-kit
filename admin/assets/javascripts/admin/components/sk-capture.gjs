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
// egress only adds a server-side Chrome and an encoder that LiveKit bills as
// transcode minutes on top of the connection. Hand the same page to OBS and
// the operator's machine does that work instead, to any RTMP they like.
export default class SkCapture extends Component {
  @service dialog;
  @service toasts;

  @tracked rooms = [];
  @tracked layouts = ["speaker", "grid", "vertical"];
  @tracked configured = true;
  @tracked layout = "speaker";
  @tracked loading = true;
  @tracked busyId = null;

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
      this.configured = data.configured;
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.loading = false;
    }
  }

  // The stored URL carries the layout the server defaulted to; the picker
  // rewrites it so a switcher can point each scene at a different one.
  urlFor = (room) =>
    room.url ? room.url.replace(/layout=[^&]*/, `layout=${this.layout}`) : null;

  @action
  setLayout(event) {
    this.layout = event.target.value;
  }

  @action
  async enable(room) {
    this.busyId = room.id;
    try {
      await ajax(`${BASE}/${room.id}.json`, { type: "POST" });
      await this.load();
      this.toasts.success({
        data: { message: `Capture URL ready for ${room.name}` },
        duration: 3000,
      });
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.busyId = null;
    }
  }

  @action
  regenerate(room) {
    this.dialog.yesNoConfirm({
      message: `Replace the capture URL for ${room.name}? Anything still using the old one stops working immediately, including a capture that is on air right now.`,
      didConfirm: () => this.enable(room),
    });
  }

  @action
  revoke(room) {
    this.dialog.deleteConfirm({
      title: `Turn off capture for ${room.name}?`,
      message:
        "The URL stops working at once. Server-side streaming from the Streams tab is unaffected.",
      didConfirm: async () => {
        try {
          await ajax(`${BASE}/${room.id}.json`, { type: "DELETE" });
          await this.load();
        } catch (e) {
          popupAjaxError(e);
        }
      },
    });
  }

  @action
  async copy(room) {
    const url = this.urlFor(room);
    try {
      await navigator.clipboard.writeText(url);
      this.toasts.success({
        data: { message: "Capture URL copied" },
        duration: 2000,
      });
    } catch {
      // Clipboard access is denied in some contexts; the field is selectable.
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
              encodes the stream instead of LiveKit's egress, which is billed
              as transcode minutes on top of the connection. The conversation
              still runs on LiveKit; only the encoding moves.
            </p>
            <ol class="sk-steps">
              <li>Turn on capture for a room below and copy its URL.</li>
              <li>
                In OBS, add a
                <strong>Browser</strong>
                source and paste the URL. Set it to 1920 by 1080 for the
                speaker and grid layouts, or 1080 by 1920 for vertical.
              </li>
              <li>
                Tick
                <strong>Control audio via OBS</strong>
                on that source, or you will see the room and hear nothing.
              </li>
              <li>
                Add your own camera, overlays and scenes around it, then stream
                to any RTMP destination OBS supports.
              </li>
            </ol>
            <p class="sk-pcard__desc">
              vMix, Wirecast, XSplit, Ecamm Live and mimoLive all take a web
              page the same way; the source is called a Web Browser or Web Page
              input. Anything that can render a URL and encode works.
            </p>
          </div>
        </div>

        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">
              Rooms
              <select {{on "change" this.setLayout}}>
                {{#each this.layouts as |l|}}
                  <option value={{l}} selected={{if (eq l this.layout) true}}>
                    {{l}}
                  </option>
                {{/each}}
              </select>
            </h3>
            <p class="sk-pcard__desc">
              A capture URL lets whoever holds it hear the room, so treat it
              like a password. Regenerate to revoke one that has got out.
            </p>

            {{#unless this.loading}}
              {{#each this.rooms as |room|}}
                <div class="sk-prow sk-capture__row">
                  <div class="sk-prow__label">
                    <div class="sk-prow__title">
                      {{room.name}}
                      {{#if room.live}}
                        <span class="sk-capture__tag">On air</span>
                      {{/if}}
                    </div>
                    {{#if room.enabled}}
                      <input
                        class="sk-capture__url"
                        type="text"
                        readonly
                        value={{this.urlFor room}}
                      />
                    {{else}}
                      <div class="sk-prow__desc">Capture is off. Turn it on to
                        get a URL for this room.</div>
                    {{/if}}
                  </div>
                  <div class="sk-prow__control sk-capture__actions">
                    {{#if room.enabled}}
                      <DButton
                        @action={{fn this.copy room}}
                        @translatedLabel="Copy"
                        class="btn-primary btn-small"
                      />
                      <DButton
                        @action={{fn this.regenerate room}}
                        @translatedLabel="Regenerate"
                        class="btn-default btn-small"
                      />
                      <DButton
                        @action={{fn this.revoke room}}
                        @translatedLabel="Turn off"
                        class="btn-danger btn-small"
                      />
                    {{else}}
                      <DButton
                        @action={{fn this.enable room}}
                        @disabled={{eq this.busyId room.id}}
                        @translatedLabel="Turn on"
                        class="btn-primary btn-small"
                      />
                    {{/if}}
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
