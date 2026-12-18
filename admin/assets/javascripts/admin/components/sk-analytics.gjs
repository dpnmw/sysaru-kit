import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { eq } from "discourse/truth-helpers";
import { i18n } from "discourse-i18n";
import SkPageLayout from "./sk-page-layout";

const fmt = (n) => (typeof n === "number" ? n.toLocaleString() : "0");
const mins = (n) =>
  typeof n === "number" ? `${n}m` : i18n("sysaru_kit.admin.analytics.no_data");

// Analytics tab. Totals across a 7, 30 or 90 day range, read from
// sk_broadcasts and sk_schedules. Room names appear; member names and stream
// keys never do.
export default <template>
  <SkPageLayout
    @titleLabel="sysaru_kit.admin.analytics_title"
    @descriptionLabel="sysaru_kit.admin.analytics_description"
  >
    <:icon>
      <svg viewBox="0 -960 960 960" width="24" height="24" fill="white">
        <path
          d="M120-120v-80l80-80v160h-80Zm160 0v-240l80-80v320h-80Zm160 0v-320l80 81v239h-80Zm160 0v-239l80-80v319h-80Zm160 0v-400l80-80v480h-80ZM120-327v-113l280-280 160 160 280-280v113L560-447 400-607 120-327Z"
        />
      </svg>
    </:icon>
    <:content>
      <div class="sk-an-toolbar">
        <div
          class="sk-an-range"
          role="group"
          aria-label={{i18n "sysaru_kit.admin.analytics.range_label"}}
        >
          {{#each @controller.ranges as |days|}}
            <button
              type="button"
              class="sk-an-range__btn
                {{if (eq days @controller.days) 'is-active'}}"
              aria-pressed={{if (eq days @controller.days) "true" "false"}}
              disabled={{@controller.isLoading}}
              {{on "click" (fn @controller.setRange days)}}
            >{{i18n
                "sysaru_kit.admin.analytics.range_days"
                count=days
              }}</button>
          {{/each}}
        </div>
        {{#if @controller.historyNote}}
          <span class="sk-an-note">{{@controller.historyNote}}</span>
        {{/if}}
      </div>

      {{! At a Glance }}
      <div class="sk-pcard sk-pcard--settings">
        <div class="sk-pcard__body">
          <h3 class="sk-pcard__heading">{{i18n
              "sysaru_kit.admin.analytics.glance_title"
            }}</h3>
          <p class="sk-pcard__desc">{{i18n
              "sysaru_kit.admin.analytics.glance_desc"
            }}</p>
          <div class="sk-an-tiles">
            <div class="sk-an-tile">
              <span class="sk-an-tile__label">{{i18n
                  "sysaru_kit.admin.analytics.broadcasts"
                }}</span>
              <span class="sk-an-tile__value">{{fmt
                  @controller.glance.broadcasts
                }}</span>
              <span class="sk-an-tile__detail">{{i18n
                  "sysaru_kit.admin.analytics.broadcasts_detail"
                  count=@controller.days
                }}</span>
            </div>
            <div class="sk-an-tile">
              <span class="sk-an-tile__label">{{i18n
                  "sysaru_kit.admin.analytics.hours_live"
                }}</span>
              <span class="sk-an-tile__value">{{fmt
                  @controller.glance.hours_live
                }}</span>
              <span class="sk-an-tile__detail">{{i18n
                  "sysaru_kit.admin.analytics.hours_live_detail"
                }}</span>
            </div>
            <div class="sk-an-tile">
              <span class="sk-an-tile__label">{{i18n
                  "sysaru_kit.admin.analytics.live_now"
                }}</span>
              <span class="sk-an-tile__value">{{fmt
                  @controller.glance.live_now
                }}</span>
              <span class="sk-an-tile__detail">{{i18n
                  "sysaru_kit.admin.analytics.live_now_detail"
                }}</span>
            </div>
            <div class="sk-an-tile">
              <span class="sk-an-tile__label">{{i18n
                  "sysaru_kit.admin.analytics.failure_rate"
                }}</span>
              <span
                class="sk-an-tile__value"
              >{{@controller.failurePercent}}</span>
              <span class="sk-an-tile__detail">{{i18n
                  "sysaru_kit.admin.analytics.failure_rate_detail"
                  count=(fmt @controller.glance.failed)
                  total=(fmt @controller.glance.ended)
                }}</span>
            </div>
          </div>
        </div>
      </div>

      {{! Broadcast Activity }}
      <div class="sk-pcard sk-pcard--community">
        <div class="sk-pcard__body">
          <h3 class="sk-pcard__heading">{{i18n
              "sysaru_kit.admin.analytics.activity_title"
            }}</h3>
          <p class="sk-pcard__desc">{{i18n
              "sysaru_kit.admin.analytics.activity_desc"
              zone=@controller.report.time_zone
            }}</p>
          <div class="sk-an-two">
            <div class="sk-an-chart">
              <span class="sk-an-sub">{{i18n
                  "sysaru_kit.admin.analytics.per_day"
                }}</span>
              <span class="sk-an-subdesc">{{i18n
                  "sysaru_kit.admin.analytics.per_day_detail"
                }}</span>
              {{#if @controller.hasActivity}}
                {{@controller.broadcastsChart}}
              {{else}}
                <p class="sk-an-empty">{{i18n
                    "sysaru_kit.admin.analytics.none_in_range"
                  }}</p>
              {{/if}}
            </div>
            <div class="sk-an-chart">
              <span class="sk-an-sub">{{i18n
                  "sysaru_kit.admin.analytics.hours_per_day"
                }}</span>
              <span class="sk-an-subdesc">{{i18n
                  "sysaru_kit.admin.analytics.hours_per_day_detail"
                }}</span>
              {{#if @controller.hasActivity}}
                {{@controller.hoursChart}}
              {{else}}
                <p class="sk-an-empty">{{i18n
                    "sysaru_kit.admin.analytics.none_in_range"
                  }}</p>
              {{/if}}
            </div>
          </div>
          <div class="sk-an-two sk-an-two--spaced">
            <div>
              <div class="sk-an-kv">
                <span>{{i18n
                    "sysaru_kit.admin.analytics.average_length"
                  }}</span>
                <span>{{mins @controller.activity.average_minutes}}</span>
              </div>
              <div class="sk-an-kv">
                <span>{{i18n "sysaru_kit.admin.analytics.longest"}}</span>
                <span>{{mins @controller.activity.longest_minutes}}</span>
              </div>
            </div>
            <div>
              <div class="sk-an-kv">
                <span>{{i18n "sysaru_kit.admin.analytics.rooms_live"}}</span>
                <span>{{fmt @controller.activity.rooms_used}}</span>
              </div>
              <div class="sk-an-kv">
                <span>{{i18n
                    "sysaru_kit.admin.analytics.different_hosts"
                  }}</span>
                <span>{{fmt @controller.activity.hosts}}</span>
              </div>
            </div>
          </div>
        </div>
      </div>

      {{! Destinations }}
      <div class="sk-pcard sk-pcard--support">
        <div class="sk-pcard__body">
          <h3 class="sk-pcard__heading">{{i18n
              "sysaru_kit.admin.analytics.destinations_title"
            }}</h3>
          <p class="sk-pcard__desc">{{i18n
              "sysaru_kit.admin.analytics.destinations_desc"
            }}</p>
          <div class="sk-an-two">
            <div>
              <span class="sk-an-sub">{{i18n
                  "sysaru_kit.admin.analytics.by_platform"
                }}</span>
              <span class="sk-an-subdesc">{{i18n
                  "sysaru_kit.admin.analytics.by_platform_detail"
                  count=(fmt @controller.multiDestination)
                }}</span>
              {{#if @controller.destinationRows.length}}
                <div class="sk-an-rows">
                  {{#each @controller.destinationRows as |row|}}
                    <div class="sk-an-hrow">
                      <span>{{row.label}}</span>
                      <span class="sk-an-hrow__track"><span
                          class="sk-an-hrow__fill sk-an-hrow__fill--dest"
                          style={{row.style}}
                        ></span></span>
                      <span class="sk-an-hrow__n">{{fmt row.broadcasts}}</span>
                      <span class="sk-an-hrow__n sk-an-hrow__n--hours">{{fmt
                          row.hours
                        }}h</span>
                    </div>
                  {{/each}}
                </div>
              {{else}}
                <p class="sk-an-empty">{{i18n
                    "sysaru_kit.admin.analytics.no_destinations"
                  }}</p>
              {{/if}}
            </div>
            <div>
              <span class="sk-an-sub">{{i18n
                  "sysaru_kit.admin.analytics.by_layout"
                }}</span>
              <span class="sk-an-subdesc">{{i18n
                  "sysaru_kit.admin.analytics.by_layout_detail"
                }}</span>
              {{#if @controller.hasLayouts}}
                <div class="sk-an-rows">
                  {{#each @controller.layoutRows as |row|}}
                    <div class="sk-an-hrow sk-an-hrow--short">
                      <span>{{row.label}}</span>
                      <span class="sk-an-hrow__track"><span
                          class="sk-an-hrow__fill sk-an-hrow__fill--layout"
                          style={{row.style}}
                        ></span></span>
                      <span class="sk-an-hrow__n">{{fmt row.value}}</span>
                    </div>
                  {{/each}}
                </div>
              {{else}}
                <p class="sk-an-empty">{{i18n
                    "sysaru_kit.admin.analytics.none_in_range"
                  }}</p>
              {{/if}}
            </div>
          </div>
        </div>
      </div>

      {{! Rooms }}
      <div class="sk-pcard sk-pcard--settings">
        <div class="sk-pcard__body">
          <h3 class="sk-pcard__heading">{{i18n
              "sysaru_kit.admin.analytics.rooms_title"
            }}</h3>
          <p class="sk-pcard__desc">{{i18n
              "sysaru_kit.admin.analytics.rooms_desc"
            }}</p>
          {{#if @controller.roomRows.length}}
            <div class="sk-an-table-wrap">
              <table class="sk-an-table">
                <thead>
                  <tr>
                    <th>{{i18n "sysaru_kit.admin.analytics.col_room"}}</th>
                    <th>{{i18n "sysaru_kit.admin.analytics.broadcasts"}}</th>
                    <th>{{i18n "sysaru_kit.admin.analytics.col_hours"}}</th>
                    <th>{{i18n "sysaru_kit.admin.analytics.col_failed"}}</th>
                  </tr>
                </thead>
                <tbody>
                  {{#each @controller.roomRows as |room|}}
                    <tr>
                      <td>
                        <span
                          class="sk-an-table__name
                            {{if room.unnamed 'is-unnamed'}}"
                        >{{room.name}}{{#if room.live}}
                            <span
                              class="sk-status-pill sk-status-pill--ok"
                            >{{i18n
                                "sysaru_kit.admin.analytics.col_live"
                              }}</span>{{/if}}</span>
                        <span class="sk-an-hrow__track"><span
                            class="sk-an-hrow__fill sk-an-hrow__fill--rooms"
                            style={{room.style}}
                          ></span></span>
                      </td>
                      <td>{{fmt room.broadcasts}}</td>
                      <td>{{fmt room.hours}}</td>
                      <td>{{fmt room.failed}}</td>
                    </tr>
                  {{/each}}
                </tbody>
              </table>
            </div>
          {{else}}
            <p class="sk-an-empty">{{i18n
                "sysaru_kit.admin.analytics.no_rooms_live"
              }}</p>
          {{/if}}
        </div>
      </div>

      {{! Schedules }}
      <div class="sk-pcard sk-pcard--community">
        <div class="sk-pcard__body">
          <h3 class="sk-pcard__heading">{{i18n
              "sysaru_kit.admin.analytics.schedules_title"
            }}</h3>
          <p class="sk-pcard__desc">{{i18n
              "sysaru_kit.admin.analytics.schedules_desc"
            }}</p>
          <div class="sk-an-two">
            <div>
              <div class="sk-an-kv">
                <span>{{i18n
                    "sysaru_kit.admin.analytics.planned_starts"
                  }}</span>
                <span>{{fmt @controller.schedules.planned}}</span>
              </div>
              <div class="sk-an-kv">
                <span>{{i18n "sysaru_kit.admin.analytics.upcoming"}}</span>
                <span>{{fmt @controller.schedules.upcoming}}</span>
              </div>
              <div class="sk-an-ring">
                <svg viewBox="0 0 96 96" aria-hidden="true">
                  <circle class="sk-an-ring__track" cx="48" cy="48" r="38" />
                  <circle
                    class="sk-an-ring__fill"
                    cx="48"
                    cy="48"
                    r="38"
                    stroke-dasharray={{@controller.onTimeDash}}
                    transform="rotate(-90 48 48)"
                  />
                </svg>
                <div>
                  <span
                    class="sk-an-ring__value"
                  >{{@controller.onTimePercent}}</span>
                  <span class="sk-an-subdesc">{{i18n
                      "sysaru_kit.admin.analytics.on_time"
                      done=(fmt @controller.schedules.on_time)
                      total=(fmt @controller.schedules.planned)
                    }}</span>
                </div>
              </div>
            </div>
            <div>
              <span class="sk-an-sub">{{i18n
                  "sysaru_kit.admin.analytics.next_up"
                }}</span>
              <span class="sk-an-subdesc">{{i18n
                  "sysaru_kit.admin.analytics.next_up_detail"
                }}</span>
              {{#if @controller.upcomingRows.length}}
                {{#each @controller.upcomingRows as |row|}}
                  <div class="sk-an-kv">
                    <span>{{row.name}}</span>
                    <span>{{row.when}}</span>
                  </div>
                {{/each}}
              {{else}}
                <p class="sk-an-empty">{{i18n
                    "sysaru_kit.admin.analytics.nothing_scheduled"
                  }}</p>
              {{/if}}
            </div>
          </div>
        </div>
      </div>

      {{! Reliability }}
      <div class="sk-pcard sk-pcard--support">
        <div class="sk-pcard__body">
          <h3 class="sk-pcard__heading">{{i18n
              "sysaru_kit.admin.analytics.reliability_title"
            }}</h3>
          <p class="sk-pcard__desc">{{i18n
              "sysaru_kit.admin.analytics.reliability_desc"
            }}</p>
          <div class="sk-an-two">
            <div>
              <div class="sk-an-kv">
                <span>{{i18n
                    "sysaru_kit.admin.analytics.failed_broadcasts"
                  }}</span>
                <span>{{fmt @controller.reliability.failed}}</span>
              </div>
              <div class="sk-an-kv">
                <span>{{i18n
                    "sysaru_kit.admin.analytics.failed_before_egress"
                  }}</span>
                <span>{{fmt @controller.reliability.start_failures}}</span>
              </div>
              {{#if @controller.reliability.top_error}}
                <div class="sk-an-error">
                  <span class="sk-an-sub">{{i18n
                      "sysaru_kit.admin.analytics.common_error"
                    }}</span>
                  <span class="sk-an-subdesc">{{i18n
                      "sysaru_kit.admin.analytics.common_error_detail"
                      count=(fmt @controller.reliability.top_error.count)
                    }}</span>
                  <code
                    class="sk-an-error__text"
                  >{{@controller.reliability.top_error.message}}</code>
                </div>
              {{/if}}
            </div>
            <div>
              <span class="sk-an-sub">{{i18n
                  "sysaru_kit.admin.analytics.how_ended"
                }}</span>
              <span class="sk-an-subdesc">{{i18n
                  "sysaru_kit.admin.analytics.how_ended_detail"
                }}</span>
              {{#if @controller.reasonRows.length}}
                <div class="sk-an-rows">
                  {{#each @controller.reasonRows as |row|}}
                    <div class="sk-an-hrow sk-an-hrow--wide">
                      <span>{{row.label}}</span>
                      <span class="sk-an-hrow__track"><span
                          class="sk-an-hrow__fill sk-an-hrow__fill--reason"
                          style={{row.style}}
                        ></span></span>
                      <span class="sk-an-hrow__n">{{fmt row.value}}</span>
                    </div>
                  {{/each}}
                </div>
              {{else}}
                <p class="sk-an-empty">{{i18n
                    "sysaru_kit.admin.analytics.none_in_range"
                  }}</p>
              {{/if}}
            </div>
          </div>
        </div>
      </div>
    </:content>
  </SkPageLayout>
</template>
