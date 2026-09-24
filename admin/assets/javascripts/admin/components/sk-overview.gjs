import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { trustHTML } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";
import SkPageLayout from "./sk-page-layout";

const STREAMS = "/admin/plugins/sysaru-kit/streams";

export default class SkOverview extends Component {
  @tracked streams = null;
  @tracked loaded = false;
  @tracked probe = null;
  @tracked probing = false;

  constructor() {
    super(...arguments);
    this.load();
  }

  async load() {
    try {
      this.streams = await ajax(`${STREAMS}.json`);
    } catch {
      this.streams = { rooms: [], voice: false, configured: false };
    } finally {
      this.loaded = true;
    }
  }

  get roomCount() {
    return this.loaded ? (this.streams?.rooms?.length ?? 0) : "…";
  }

  get liveCount() {
    return this.loaded
      ? (this.streams?.rooms || []).filter((r) => r.live).length
      : "…";
  }

  get participantCount() {
    return this.loaded
      ? (this.streams?.rooms || []).reduce(
          (sum, r) => sum + (r.participants || 0),
          0
        )
      : "…";
  }

  get voiceMissing() {
    return this.loaded && !this.streams.voice;
  }

  get voiceDisabled() {
    return this.loaded && this.streams.voice && !this.streams.voice_enabled;
  }

  get notConfigured() {
    return this.loaded && this.streams.voice && !this.streams.configured;
  }

  get policyDisabled() {
    return (
      this.loaded &&
      this.streams.configured &&
      this.streams.room_policy === "disabled"
    );
  }

  get ready() {
    return (
      this.loaded &&
      this.streams.voice &&
      this.streams.voice_enabled &&
      this.streams.configured
    );
  }

  get probeLabel() {
    if (!this.probe) {
      return null;
    }
    if (this.probe.ok) {
      return i18n("sysaru_kit.admin.overview.probe_result", {
        sfu_ms: this.probe.rooms.latency_ms,
        rooms: this.probe.rooms.count,
        egress_ms: this.probe.egress.latency_ms,
        active: this.probe.egress.active,
      });
    }
    return (
      this.probe.error ||
      this.probe.rooms?.error ||
      this.probe.egress?.error ||
      i18n("sysaru_kit.admin.overview.probe_failed")
    );
  }

  @action
  async runProbe() {
    this.probing = true;
    try {
      this.probe = await ajax(`${STREAMS}/probe.json`, { type: "POST" });
    } catch (e) {
      this.probe = {
        ok: false,
        error:
          e?.jqXHR?.responseJSON?.error ||
          i18n("sysaru_kit.admin.overview.probe_failed"),
      };
    } finally {
      this.probing = false;
    }
  }

  <template>
    <SkPageLayout
      @titleLabel="sysaru_kit.admin.overview_title"
      @descriptionLabel="sysaru_kit.admin.overview_description"
    >
      <:icon>
        <svg viewBox="0 0 448 512" width="24" height="24" fill="white"><path
            d="M319.4 372c48.5-31.3 80.6-85.9 80.6-148c0-97.2-78.8-176-176-176S48 126.8 48 224c0 62.1 32.1 116.6 80.6 148c1.2 17.3 4 38 7.2 57.1l.2 1C56 395.8 0 316.5 0 224C0 100.3 100.3 0 224 0S448 100.3 448 224c0 92.5-56 171.9-136 206.1l.2-1.1c3.1-19.2 6-39.8 7.2-57zm-2.3-38.1c-1.6-5.7-3.9-11.1-7-16.2c-5.8-9.7-13.5-17-21.9-22.4c19.5-17.6 31.8-43 31.8-71.3c0-53-43-96-96-96s-96 43-96 96c0 28.3 12.3 53.8 31.8 71.3c-8.4 5.4-16.1 12.7-21.9 22.4c-3.1 5.1-5.4 10.5-7 16.2C99.8 307.5 80 268 80 224c0-79.5 64.5-144 144-144s144 64.5 144 144c0 44-19.8 83.5-50.9 109.9zM224 312c32.9 0 64 8.6 64 43.8c0 33-12.9 104.1-20.6 132.9c-5.1 19-24.5 23.4-43.4 23.4s-38.2-4.4-43.4-23.4c-7.8-28.5-20.6-99.7-20.6-132.8c0-35.1 31.1-43.8 64-43.8zm0-144a56 56 0 1 1 0 112 56 56 0 1 1 0-112z"
          /></svg>
      </:icon>
      <:content>
        {{#if this.voiceMissing}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.overview.voice_missing_title"
                }}</h3>
              <p class="sk-pcard__desc">{{i18n
                  "sysaru_kit.admin.overview.voice_missing_description"
                }}</p>
            </div>
          </div>
        {{/if}}

        {{#if this.voiceDisabled}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.overview.voice_off_title"
                }}</h3>
              <p class="sk-pcard__desc">{{trustHTML
                  (i18n "sysaru_kit.admin.overview.voice_off_description")
                }}</p>
            </div>
          </div>
        {{/if}}

        {{#if this.notConfigured}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.overview.not_configured_title"
                }}</h3>
              <p class="sk-pcard__desc">{{i18n
                  "sysaru_kit.admin.overview.not_configured_description"
                }}</p>
            </div>
          </div>
        {{/if}}

        {{#if this.policyDisabled}}
          <div class="sk-notice sk-notice--warn">{{trustHTML
              (i18n "sysaru_kit.admin.overview.policy_notice")
            }}</div>
        {{/if}}

        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">{{i18n
                "sysaru_kit.admin.overview.live_now"
              }}</h3>
            <div class="sk-stats">
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.roomCount}}</span>
                <span class="sk-stat__label">{{i18n
                    "sysaru_kit.admin.overview.stat_rooms"
                  }}</span>
              </div>
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.liveCount}}</span>
                <span class="sk-stat__label">{{i18n
                    "sysaru_kit.admin.overview.stat_live"
                  }}</span>
              </div>
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.participantCount}}</span>
                <span class="sk-stat__label">{{i18n
                    "sysaru_kit.admin.overview.stat_people"
                  }}</span>
              </div>
            </div>
          </div>
        </div>

        {{#if this.ready}}
          <div class="sk-pcard sk-pcard--community">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n
                  "sysaru_kit.admin.overview.connection_title"
                }}</h3>
              <p class="sk-pcard__desc">{{i18n
                  "sysaru_kit.admin.overview.connection_description"
                }}</p>
              <div class="sk-links__actions">
                <button
                  type="button"
                  class="btn btn-default"
                  disabled={{this.probing}}
                  {{on "click" this.runProbe}}
                >{{if
                    this.probing
                    (i18n "sysaru_kit.admin.overview.checking")
                    (i18n "sysaru_kit.admin.overview.test_connection")
                  }}</button>
                {{#if this.probe}}
                  <span
                    class="sk-status-pill
                      {{if
                        this.probe.ok
                        'sk-status-pill--ok'
                        'sk-status-pill--bad'
                      }}"
                  >{{if
                      this.probe.ok
                      (i18n "sysaru_kit.admin.overview.reachable")
                      (i18n "sysaru_kit.admin.overview.unreachable")
                    }}</span>
                  <span class="sk-mono">{{this.probeLabel}}</span>
                {{/if}}
              </div>
            </div>
          </div>
        {{/if}}

        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">{{i18n
                "sysaru_kit.admin.overview.how_title"
              }}</h3>
            <p class="sk-pcard__desc">{{i18n
                "sysaru_kit.admin.overview.how_description"
              }}</p>
          </div>
        </div>
      </:content>
    </SkPageLayout>
  </template>
}
