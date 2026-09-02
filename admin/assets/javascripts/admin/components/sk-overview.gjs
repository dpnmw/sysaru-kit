import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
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
      return `SFU ${this.probe.rooms.latency_ms} ms, ${this.probe.rooms.count} rooms · Egress ${this.probe.egress.latency_ms} ms, ${this.probe.egress.active} active`;
    }
    return (
      this.probe.error ||
      this.probe.rooms?.error ||
      this.probe.egress?.error ||
      "Probe failed"
    );
  }

  @action
  async runProbe() {
    this.probing = true;
    try {
      this.probe = await ajax(`${STREAMS}/probe.json`, { type: "POST" });
    } catch (e) {
      this.probe = { ok: false, error: e?.jqXHR?.responseJSON?.error || "Probe failed" };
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
              <h3 class="sk-pcard__heading">Discourse Voice Required</h3>
              <p class="sk-pcard__desc">Sysaru Kit is an addon for the Discourse
                Voice plugin that ships with Discourse core. Enable it, then
                configure its LiveKit connection. Sysaru Kit reuses it
                automatically.</p>
            </div>
          </div>
        {{/if}}

        {{#if this.voiceDisabled}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">Discourse Voice Is Off</h3>
              <p class="sk-pcard__desc">Turn on the
                <code>voice_enabled</code>
                site setting. Rooms only exist while Voice is enabled.</p>
            </div>
          </div>
        {{/if}}

        {{#if this.notConfigured}}
          <div class="sk-pcard sk-pcard--support">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">LiveKit Not Configured</h3>
              <p class="sk-pcard__desc">No LiveKit connection found. Set the
                Discourse Voice LiveKit URL, API key and secret (or the
                sysaru_kit override settings) to enable broadcasting.</p>
            </div>
          </div>
        {{/if}}

        {{#if this.policyDisabled}}
          <div class="sk-notice sk-notice--warn">The Voice LiveKit room policy
            is
            <strong>disabled</strong>, so rooms run on mesh and cannot be
            captured. Going live raises it to
            <strong>per_room</strong>
            automatically; set it to
            <strong>all_rooms</strong>
            if every room should be broadcastable.</div>
        {{/if}}

        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Live Right Now</h3>
            <div class="sk-stats">
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.roomCount}}</span>
                <span class="sk-stat__label">Voice rooms</span>
              </div>
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.liveCount}}</span>
                <span class="sk-stat__label">Streaming live</span>
              </div>
              <div class="sk-stat">
                <span class="sk-stat__value">{{this.participantCount}}</span>
                <span class="sk-stat__label">People in rooms</span>
              </div>
            </div>
          </div>
        </div>

        {{#if this.ready}}
          <div class="sk-pcard sk-pcard--community">
            <div class="sk-pcard__body">
              <h3 class="sk-pcard__heading">Connection Check</h3>
              <p class="sk-pcard__desc">One round trip to the LiveKit
                RoomService and one to the Egress service. If Go Live does
                nothing, start here.</p>
              <div class="sk-licensed__actions">
                <button
                  type="button"
                  class="btn btn-default"
                  disabled={{this.probing}}
                  {{on "click" this.runProbe}}
                >{{if this.probing "Checking…" "Test Connection"}}</button>
                {{#if this.probe}}
                  <span
                    class="sk-status-pill
                      {{if this.probe.ok 'sk-status-pill--ok' 'sk-status-pill--bad'}}"
                  >{{if this.probe.ok "Reachable" "Unreachable"}}</span>
                  <span class="sk-mono">{{this.probeLabel}}</span>
                {{/if}}
              </div>
            </div>
          </div>
        {{/if}}

        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">How It Works</h3>
            <p class="sk-pcard__desc">Pick a room in the Streams tab, add one or
              more RTMP destinations, and go live. LiveKit egress renders your
              branded broadcast page, configured in the Broadcast Design tab,
              and pushes it to every destination. Vertical layout is available
              for portrait platforms. Members of the allowed groups can also go
              live from the Sysaru app to their own channels.</p>
          </div>
        </div>
      </:content>
    </SkPageLayout>
  </template>
}
