import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { htmlSafe } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import SkPageLayout from "./sk-page-layout";
import SkRow from "./sk-row";

const STATUS = "/admin/plugins/sysaru-kit/support/status";
const REPO = "https://github.com/dpnmw/sysaru-kit";
const SUPPORT_PORTAL = "https://portal.dpnmediaworks.com/support";

const ICONS = {
  list: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/><line x1="3" y1="6" x2="3.01" y2="6"/><line x1="3" y1="12" x2="3.01" y2="12"/><line x1="3" y1="18" x2="3.01" y2="18"/></svg>',
  about:
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
  ticket:
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 9V7a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v2a2 2 0 0 0 0 4v2a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-2a2 2 0 0 0 0-4Z"/><line x1="13" y1="5" x2="13" y2="19"/></svg>',
  server:
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="2" width="20" height="8" rx="2"/><rect x="2" y="14" width="20" height="8" rx="2"/><line x1="6" y1="6" x2="6.01" y2="6"/><line x1="6" y1="18" x2="6.01" y2="18"/></svg>',
};

function iconHtml(name) {
  return htmlSafe(ICONS[name] || "");
}

// Kit is free and public. Bugs are fixed for free through GitHub issues;
// paid support is one time work on a forum's own setup, LiveKit self
// hosting above all. Said plainly here so the free tier never reads as bait.
export default class SkSupport extends Component {
  @tracked version = "…";
  @tracked latestVersion = null;
  @tracked loaded = false;

  constructor() {
    super(...arguments);
    this.load();
  }

  async load() {
    try {
      const status = await ajax(`${STATUS}.json`);
      this.version = status.version || "unknown";
      this.latestVersion = status.latest_version || null;
    } catch {
      this.version = "unknown";
    } finally {
      this.loaded = true;
    }
  }

  get updateAvailable() {
    return (
      this.latestVersion !== null &&
      this.version !== "unknown" &&
      this.latestVersion !== this.version
    );
  }

  get latestLabel() {
    if (!this.loaded) {
      return "Checking…";
    }
    return this.latestVersion ?? "Unavailable";
  }

  get safeModeUrl() {
    return `${window.location.origin}/?safe_mode=no_plugins`;
  }

  get issuesUrl() {
    return `${REPO}/issues`;
  }

  get changelogUrl() {
    return `${REPO}/releases`;
  }

  <template>
    <SkPageLayout
      @titleLabel="sysaru_kit.admin.support_title"
      @descriptionLabel="sysaru_kit.admin.support_description"
    >
      <:icon>
        <svg viewBox="0 -960 960 960" width="24" height="24" fill="white">
          <path d="M478-240q21 0 35.5-14.5T528-290q0-21-14.5-35.5T478-340q-21 0-35.5 14.5T428-290q0 21 14.5 35.5T478-240Zm-36-154h74q0-33 7.5-52t42.5-52q26-26 41-49.5t15-56.5q0-56-41-86t-97-30q-57 0-92.5 30T342-618l66 26q5-18 22.5-39t53.5-21q32 0 48 17.5t16 38.5q0 20-12 37.5T506-526q-44 39-54 59t-10 73Zm38 314q-83 0-156-31.5T197-197q-54-54-85.5-127T80-480q0-83 31.5-156T197-763q54-54 127-85.5T480-880q83 0 156 31.5T763-763q54 54 85.5 127T880-480q0 83-31.5 156T763-197q-54 54-127 85.5T480-80Z" />
        </svg>
      </:icon>
      <:content>

        {{! ── Get Help ── }}
        <div class="sk-pcard sk-pcard--support">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading"><span
                class="sk-pcard__heading-icon"
              >{{iconHtml "ticket"}}</span>Get Help</h3>
            <p class="sk-pcard__desc">Sysaru Kit is free and open source. Bugs
              in the plugin are fixed at no charge through GitHub issues. Paid
              support is a one time charge for work on your own forum: setup,
              custom changes and upgrade help.</p>
            <div class="sk-support__links">
              <a
                href={{this.issuesUrl}}
                target="_blank"
                rel="noopener noreferrer"
                class="sk-support__link"
              >
                <span>Report a Bug on GitHub</span>
                <span class="sk-support__arrow">&rarr;</span>
              </a>
              <a
                href={{SUPPORT_PORTAL}}
                target="_blank"
                rel="noopener noreferrer"
                class="sk-support__link"
              >
                <span>Request Paid Support</span>
                <span class="sk-support__arrow">&rarr;</span>
              </a>
            </div>
          </div>
        </div>

        {{! ── LiveKit setup service ── }}
        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading"><span
                class="sk-pcard__heading-icon"
              >{{iconHtml "server"}}</span>Self Hosted LiveKit Setup</h3>
            <p class="sk-pcard__desc">Kit broadcasts through the LiveKit
              server that Discourse Voice is connected to. Running your own
              LiveKit with egress takes a server, TLS, TURN and a few config
              files. We set it up for you as a one time job and hand over the
              keys, so Voice and Kit both work on hardware you control.</p>
            <div class="sk-support__links">
              <a
                href={{SUPPORT_PORTAL}}
                target="_blank"
                rel="noopener noreferrer"
                class="sk-support__link"
              >
                <span>Request LiveKit Setup</span>
                <span class="sk-support__arrow">&rarr;</span>
              </a>
            </div>
          </div>
        </div>

        {{! ── Documentation ── }}
        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading"><span
                class="sk-pcard__heading-icon"
              >{{iconHtml "list"}}</span>Documentation</h3>
            <div class="sk-support__links">
              <a
                href={{REPO}}
                target="_blank"
                rel="noopener noreferrer"
                class="sk-support__link"
              >
                <span>README</span>
                <span class="sk-support__arrow">&rarr;</span>
              </a>
              <a
                href={{this.changelogUrl}}
                target="_blank"
                rel="noopener noreferrer"
                class="sk-support__link"
              >
                <span>Releases and Changelog</span>
                <span class="sk-support__arrow">&rarr;</span>
              </a>
            </div>
          </div>
        </div>

        {{! ── Plugin Info ── }}
        <div class="sk-pcard sk-pcard--support">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading"><span
                class="sk-pcard__heading-icon"
              >{{iconHtml "about"}}</span>Plugin Info</h3>
            <SkRow @title="Installed Version"><span>{{this.version}}</span></SkRow>
            <SkRow
              @title="Latest Release"
              @desc={{if
                this.updateAvailable
                "An update is available. Pull the latest release and rebuild to get it."
              }}
            >
              {{#if this.updateAvailable}}
                <span class="sk-support__update">{{this.latestLabel}}</span>
              {{else}}
                <span>{{this.latestLabel}}</span>
              {{/if}}
            </SkRow>
            <SkRow @title="Identifier"><span>sysaru-kit</span></SkRow>
            <SkRow @title="Safe Mode URL"><code>{{this.safeModeUrl}}</code></SkRow>
          </div>
        </div>

      </:content>
    </SkPageLayout>
  </template>
}
