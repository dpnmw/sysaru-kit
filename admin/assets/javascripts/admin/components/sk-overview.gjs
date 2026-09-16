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
    return this.loaded ? this.streams?.rooms?.length ?? 0 : "…";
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
        error: e?.jqXHR?.responseJSON?.error || i18n("sysaru_kit.admin.overview.probe_failed"),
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
        <svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="white" stroke-width="2" stroke-linecap="round"><path d="M4.9 19.1C1 15.2 1 8.8 4.9 4.9M7.8 16.2c-2.3-2.3-2.3-6.1 0-8.5M16.2 7.8c2.3 2.3 2.3 6.1 0 8.5M19.1 4.9c3.9 3.9 3.9 10.2 0 14.2"/><circle cx="12" cy="12" r="2"/></svg>
      </:icon>
      <:content>
        {{#if this.voiceMissing}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n "sysaru_kit.admin.overview.voice_missing_title"}}</h3>
              <p class="sk-pcard__desc">{{i18n
                  "sysaru_kit.admin.overview.voice_missing_description"
                }}</p>
            </div>
          </div>
        {{/if}}

        {{#if this.voiceDisabled}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n "sysaru_kit.admin.overview.voice_off_title"}}</h3>
              <p class="sk-pcard__desc">{{trustHTML
                  (i18n "sysaru_kit.admin.overview.voice_off_description")
                }}</p>
            </div>
          </div>
        {{/if}}

        {{#if this.notConfigured}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n "sysaru_kit.admin.overview.not_configured_title"}}</h3>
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
            <h3 class="sk-pcard__heading">{{i18n "sysaru_kit.admin.overview.live_now"}}</h3>
            <div class="sk-stats">
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.roomCount}}</span>
                <span class="sk-stat__label">{{i18n "sysaru_kit.admin.overview.stat_rooms"}}</span>
              </div>
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.liveCount}}</span>
                <span class="sk-stat__label">{{i18n "sysaru_kit.admin.overview.stat_live"}}</span>
              </div>
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.participantCount}}</span>
                <span class="sk-stat__label">{{i18n "sysaru_kit.admin.overview.stat_people"}}</span>
              </div>
            </div>
          </div>
        </div>

        {{#if this.ready}}
          <div class="sk-pcard sk-pcard--community">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">{{i18n "sysaru_kit.admin.overview.connection_title"}}</h3>
              <p class="sk-pcard__desc">{{i18n
                  "sysaru_kit.admin.overview.connection_description"
                }}</p>
              <div class="sk-links__actions">
                <button
                  type="button"
                  class="btn btn-default"
                  disabled={{this.probing}}
                  {{on "click" this.runProbe}}
                >{{if this.probing (i18n "sysaru_kit.admin.overview.checking") (i18n "sysaru_kit.admin.overview.test_connection")}}</button>
                {{#if this.probe}}
                  <span
                    class="sk-status-pill
                      {{if this.probe.ok 'sk-status-pill--ok' 'sk-status-pill--bad'}}"
                  >{{if this.probe.ok (i18n "sysaru_kit.admin.overview.reachable") (i18n "sysaru_kit.admin.overview.unreachable")}}</span>
                  <span class="sk-mono">{{this.probeLabel}}</span>
                {{/if}}
              </div>
            </div>
          </div>
        {{/if}}

        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">{{i18n "sysaru_kit.admin.overview.how_title"}}</h3>
            <p class="sk-pcard__desc">{{i18n "sysaru_kit.admin.overview.how_description"}}</p>
          </div>
        </div>
      </:content>
    </SkPageLayout>
  </template>
}
