import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { trustHTML } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { deliverBlobDownload } from "discourse/lib/download-blob";
import getURL from "discourse/lib/get-url";
import { clipboardCopyAsync } from "discourse/lib/utilities";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import SkPageLayout from "./sk-page-layout";
import SkRow from "./sk-row";

const PLUGIN_ID = "sysaru-kit";
const STATUS = "/admin/plugins/sysaru-kit/support/status";
const REPO = "https://github.com/dpnmw/sysaru-kit";
const PAID_SUPPORT_URL =
  "https://portal.dpnmediaworks.com/products/plugin/sysaru-plugin-support";
const SUPPORT_TICKET_URL = "https://portal.dpnmediaworks.com/account/tickets";

// Admin endpoints for the installed repo list and its latest remote commit.
// When they are not available they 404 and the card falls back to a plain
// link.
const DOCKER_REPOS = "/admin/docker/repos";
const DOCKER_LATEST = "/admin/docker/latest";
const UPDATE_PAGE = "/admin/update";

const ICONS = {
  report:
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z"/><polyline points="14 2 14 8 20 8"/><line x1="16" y1="13" x2="8" y2="13"/><line x1="16" y1="17" x2="8" y2="17"/></svg>',
  repo: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="16 18 22 12 16 6"/><polyline points="8 6 2 12 8 18"/></svg>',
  cart: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="9" cy="21" r="1"/><circle cx="20" cy="21" r="1"/><path d="M1 1h4l2.68 13.39a2 2 0 0 0 2 1.61h9.72a2 2 0 0 0 2-1.61L23 6H6"/></svg>',
  github:
    '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 .5C5.65.5.5 5.65.5 12c0 5.08 3.29 9.39 7.86 10.91.58.1.79-.25.79-.56v-2.17c-3.2.7-3.87-1.37-3.87-1.37-.52-1.33-1.28-1.68-1.28-1.68-1.04-.71.08-.7.08-.7 1.15.08 1.76 1.18 1.76 1.18 1.03 1.76 2.7 1.25 3.35.96.1-.75.4-1.25.73-1.54-2.55-.29-5.24-1.28-5.24-5.68 0-1.26.45-2.28 1.18-3.09-.12-.29-.51-1.46.11-3.04 0 0 .97-.31 3.17 1.18a11 11 0 0 1 5.77 0c2.2-1.49 3.17-1.18 3.17-1.18.62 1.58.23 2.75.11 3.04.74.81 1.18 1.83 1.18 3.09 0 4.41-2.69 5.38-5.25 5.67.41.36.78 1.05.78 2.12v3.14c0 .31.21.67.8.56A11.51 11.51 0 0 0 23.5 12C23.5 5.65 18.35.5 12 .5z"/></svg>',
  ticket:
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 9V7a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v2a2 2 0 0 0 0 4v2a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-2a2 2 0 0 0 0-4Z"/><line x1="13" y1="5" x2="13" y2="19"/></svg>',
  update:
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>',
};

function iconHtml(name) {
  return trustHTML(ICONS[name] || "");
}

export default class SkSupport extends Component {
  @tracked version = "…";

  // Update check state: "checking", "current", "behind", "unavailable".
  @tracked updateState = "checking";
  @tracked commitsBehind = null;
  @tracked repoId = null;
  // Docker Manager reports the repo's latest LOCAL commit as `version`, except
  // while an upgrade runs, when it swaps in the commit being upgraded TO. Only
  // the former is the current commit, so the upgrading case stores nothing.
  @tracked installedCommit = null;
  // The commit an update would move us to (latest_origin_commit).
  @tracked latestCommit = null;

  // "idle", "working", "copied", "downloaded" or "failed".
  @tracked reportState = "idle";

  constructor() {
    super(...arguments);
    this.load();
    this.checkForUpdates();
  }

  async load() {
    try {
      const status = await ajax(`${STATUS}.json`);
      this.version = status.version || "unknown";
    } catch {
      this.version = "unknown";
    }
  }

  // List the repos, find ours, ask for its latest remote commit, compare.
  // Every field is guarded because the response shape is not ours.
  async checkForUpdates() {
    try {
      const data = await ajax(`${DOCKER_REPOS}.json`);
      const repos = data?.repos || [];
      const repo = repos.find(
        (r) =>
          r?.name === PLUGIN_ID ||
          r?.path?.split("/").pop() === PLUGIN_ID ||
          (r?.url || "").includes(`dpnmw/${PLUGIN_ID}`)
      );
      if (!repo) {
        this.updateState = "unavailable";
        return;
      }
      this.repoId = repo.id ?? null;
      this.installedCommit = repo.upgrading ? null : (repo.version ?? null);

      const latest = await ajax(`${DOCKER_LATEST}.json`, {
        data: { path: repo.path },
      });
      const remote = latest?.latest;
      if (!remote?.version || !repo.version) {
        this.updateState = "unavailable";
        return;
      }
      if (remote.version === repo.version) {
        this.updateState = "current";
      } else {
        this.updateState = "behind";
        this.latestCommit = remote.version;
        const behind = Number(remote.commits_behind);
        this.commitsBehind =
          Number.isFinite(behind) && behind > 0 ? behind : null;
      }
    } catch {
      this.updateState = "unavailable";
    }
  }

  get updateLabel() {
    switch (this.updateState) {
      case "checking":
        return i18n("sysaru_kit.admin.support.status.checking");
      case "current":
        return i18n("sysaru_kit.admin.support.status.current");
      case "behind":
        // i18n picks one or other from the count, so a language with more
        // plural forms than English gets them.
        return this.commitsBehind
          ? i18n("sysaru_kit.admin.support.status.behind", {
              count: this.commitsBehind,
            })
          : i18n("sysaru_kit.admin.support.status.update_available");
      default:
        return i18n("sysaru_kit.admin.support.status.unavailable");
    }
  }

  get updateBadgeClass() {
    if (this.updateState === "current") {
      return "sk-support__badge sk-support__badge--on";
    }
    if (this.updateState === "behind") {
      return "sk-support__badge sk-support__badge--off";
    }
    return "sk-support__muted";
  }

  get updateUnavailable() {
    return this.updateState === "unavailable";
  }

  get updatePageUrl() {
    return getURL(this.repoId ? `${UPDATE_PAGE}/${this.repoId}` : UPDATE_PAGE);
  }

  get commitsUrl() {
    return `${REPO}/commits`;
  }

  get shortCommit() {
    return this.installedCommit
      ? String(this.installedCommit).slice(0, 7)
      : null;
  }

  // GitHub's diff between the commit running here and the one an update would
  // move to. Only while behind, and only when both commits are known.
  get compareUrl() {
    if (this.updateState !== "behind") {
      return null;
    }
    if (!this.installedCommit || !this.latestCommit) {
      return null;
    }
    return `${REPO}/compare/${this.installedCommit}...${this.latestCommit}`;
  }

  // Fetched once per press. The bundle is built server side on demand rather
  // than kept fresh, because building it reads Redis and the database.
  async fetchReport() {
    const report = await ajax(
      `/admin/plugins/sysaru-kit/support/diagnostics.json`
    );
    return JSON.stringify(report, null, 2);
  }

  @action
  async copyReport() {
    this.reportState = "working";
    try {
      await clipboardCopyAsync(() =>
        this.fetchReport().then(
          (text) => new Blob([text], { type: "text/plain" })
        )
      );
      this.reportState = "copied";
    } catch (e) {
      this.reportState = "failed";
      popupAjaxError(e);
    }
  }

  // Offered alongside copying because a long report is easier to attach to a
  // ticket as a file, and some browsers refuse a large clipboard write.
  @action
  async downloadReport() {
    this.reportState = "working";
    try {
      await deliverBlobDownload(
        new Blob([await this.fetchReport()], { type: "application/json" }),
        {
          fallbackFilename: `sysaru-kit-diagnostics-${new Date()
            .toISOString()
            .slice(0, 10)}.json`,
        }
      );
      this.reportState = "downloaded";
    } catch (e) {
      this.reportState = "failed";
      popupAjaxError(e);
    }
  }

  get reportBusy() {
    return this.reportState === "working";
  }

  get reportStateLabel() {
    return this.reportState === "copied"
      ? i18n("sysaru_kit.admin.support.diagnostics.copied")
      : i18n("sysaru_kit.admin.support.diagnostics.downloaded");
  }

  get reportDone() {
    return this.reportState === "copied" || this.reportState === "downloaded";
  }

  <template>
    <SkPageLayout
      @titleLabel="sysaru_kit.admin.support_title"
      @descriptionLabel="sysaru_kit.admin.support_description"
    >
      <:icon>
        <svg viewBox="0 0 512 512" width="24" height="24" fill="white"><path
            d="M367.2 412.5C335.9 434.9 297.5 448 256 448s-79.9-13.1-111.2-35.5l58-58c15.8 8.6 34 13.5 53.3 13.5s37.4-4.9 53.3-13.5l58 58zm90.7 .8c33.8-43.4 54-98 54-157.3s-20.2-113.9-54-157.3c9-12.5 7.9-30.1-3.4-41.3S425.8 45 413.3 54C369.9 20.2 315.3 0 256 0S142.1 20.2 98.7 54c-12.5-9-30.1-7.9-41.3 3.4S45 86.2 54 98.7C20.2 142.1 0 196.7 0 256s20.2 113.9 54 157.3c-9 12.5-7.9 30.1 3.4 41.3S86.2 467 98.7 458c43.4 33.8 98 54 157.3 54s113.9-20.2 157.3-54c12.5 9 30.1 7.9 41.3-3.4s12.4-28.8 3.4-41.3zm-45.5-46.1l-58-58c8.6-15.8 13.5-34 13.5-53.3s-4.9-37.4-13.5-53.3l58-58C434.9 176.1 448 214.5 448 256s-13.1 79.9-35.5 111.2zM367.2 99.5l-58 58c-15.8-8.6-34-13.5-53.3-13.5s-37.4 4.9-53.3 13.5l-58-58C176.1 77.1 214.5 64 256 64s79.9 13.1 111.2 35.5zM157.5 309.3l-58 58C77.1 335.9 64 297.5 64 256s13.1-79.9 35.5-111.2l58 58c-8.6 15.8-13.5 34-13.5 53.3s4.9 37.4 13.5 53.3zM208 256a48 48 0 1 1 96 0 48 48 0 1 1 -96 0z"
          /></svg>
      </:icon>
      <:content>

        {{! ── Plugin Repository ── }}
        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading"><span
                class="sk-pcard__heading-icon"
              >{{iconHtml "github"}}</span>{{i18n
                "sysaru_kit.admin.support.repo.title"
              }}</h3>
            <p class="sk-pcard__desc">{{i18n
                "sysaru_kit.admin.support.repo.description"
              }}</p>
            <div class="sk-support__links">
              <a
                href={{REPO}}
                target="_blank"
                rel="noopener noreferrer"
                class="sk-support__link"
              >
                <span>{{i18n
                    "sysaru_kit.admin.support.links.repository"
                  }}</span>
                <span class="sk-support__arrow">&rarr;</span>
              </a>
            </div>
          </div>
        </div>

        {{! ── Paid Support: the prominent card ── }}
        <div class="sk-pcard sk-pcard--support sk-pcard--paid">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading"><span
                class="sk-pcard__heading-icon"
              >{{iconHtml "cart"}}</span>{{i18n
                "sysaru_kit.admin.support.paid.title"
              }}</h3>
            <p class="sk-pcard__desc">{{i18n
                "sysaru_kit.admin.support.paid.description"
              }}</p>
            <div class="sk-support__actions">
              <a
                href={{PAID_SUPPORT_URL}}
                target="_blank"
                rel="noopener noreferrer"
                class="btn btn-success btn-small"
              >{{i18n "sysaru_kit.admin.support.links.purchase"}}</a>
              <a
                href={{SUPPORT_TICKET_URL}}
                target="_blank"
                rel="noopener noreferrer"
                class="btn btn-default btn-small"
              >{{i18n "sysaru_kit.admin.support.links.ticket"}}</a>
            </div>
          </div>
        </div>

        {{! ── Plugin Details. Updates left, diagnostics right, with the
             troubleshooting note and its buttons shared underneath. ── }}
        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading"><span
                class="sk-pcard__heading-icon"
              >{{iconHtml "ticket"}}</span>{{i18n
                "sysaru_kit.admin.support.plugin_details.title"
              }}</h3>

            <div class="sk-support__split">
              <div class="sk-support__split-col">
                <h4 class="sk-support__subhead">{{i18n
                    "sysaru_kit.admin.support.updates.title"
                  }}</h4>
                <SkRow
                  @title={{i18n
                    "sysaru_kit.admin.support.updates.installed_version"
                  }}
                >
                  <a
                    href={{this.updatePageUrl}}
                    class="sk-support__value-link"
                    aria-label={{i18n
                      "sysaru_kit.admin.support.links.update_page"
                    }}
                  >{{this.version}}</a>
                </SkRow>
                {{#if this.shortCommit}}
                  <SkRow
                    @title={{i18n "sysaru_kit.admin.support.updates.commit"}}
                  >
                    <a
                      href={{this.commitsUrl}}
                      target="_blank"
                      rel="noopener noreferrer"
                      class="sk-support__value-link"
                      aria-label={{i18n
                        "sysaru_kit.admin.support.links.commits"
                      }}
                    >{{this.shortCommit}}</a>
                  </SkRow>
                {{/if}}
                <SkRow
                  @title={{i18n "sysaru_kit.admin.support.updates.status"}}
                  @desc={{if
                    this.updateUnavailable
                    (i18n
                      "sysaru_kit.admin.support.updates.unavailable_description"
                    )
                  }}
                >
                  {{#if this.compareUrl}}
                    <a
                      href={{this.compareUrl}}
                      target="_blank"
                      rel="noopener noreferrer"
                      class="sk-support__badge-link"
                    ><span
                        class={{this.updateBadgeClass}}
                      >{{this.updateLabel}}</span></a>
                  {{else}}
                    <span
                      class={{this.updateBadgeClass}}
                    >{{this.updateLabel}}</span>
                  {{/if}}
                </SkRow>
              </div>

              <div class="sk-support__split-col">
                <h4 class="sk-support__subhead">{{i18n
                    "sysaru_kit.admin.support.diagnostics.title"
                  }}</h4>
                {{! One paragraph: what the report holds and the caution about
                    sending it are the same message. }}
                <p class="sk-pcard__desc">{{i18n
                    "sysaru_kit.admin.support.diagnostics.description"
                  }}
                  {{i18n "sysaru_kit.admin.support.diagnostics.privacy"}}</p>
                <div class="sk-support__actions">
                  <DButton
                    @label="sysaru_kit.admin.support.diagnostics.copy"
                    @isLoading={{this.reportBusy}}
                    @action={{this.copyReport}}
                    class="btn-primary btn-small"
                  />
                  <DButton
                    @label="sysaru_kit.admin.support.diagnostics.download"
                    @isLoading={{this.reportBusy}}
                    @action={{this.downloadReport}}
                    class="btn-default btn-small"
                  />
                  {{#if this.reportDone}}
                    <span
                      class="sk-support__badge sk-support__badge--on"
                    >{{this.reportStateLabel}}</span>
                  {{/if}}
                </div>
              </div>
            </div>

            <div class="sk-support__footer">
              <p class="sk-pcard__desc">{{trustHTML
                  (i18n "sysaru_kit.admin.support.plugin_details.description")
                }}</p>
              <div class="sk-support__actions">
                <a
                  href={{getURL "/safe-mode"}}
                  class="btn btn-primary btn-small"
                >{{i18n "sysaru_kit.admin.support.links.safe_mode"}}</a>
                <a
                  href={{getURL "/logs"}}
                  class="btn btn-default btn-small"
                >{{i18n "sysaru_kit.admin.support.links.error_logs"}}</a>
              </div>
            </div>
          </div>
        </div>

      </:content>
    </SkPageLayout>
  </template>
}
