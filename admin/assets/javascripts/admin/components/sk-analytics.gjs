import Component from "@glimmer/component";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { eq } from "discourse/truth-helpers";
import SkPageLayout from "./sk-page-layout";

const fmt = (n) => (typeof n === "number" ? n.toLocaleString() : "0");
const mins = (n) => (typeof n === "number" ? `${n}m` : "No data");

// Analytics tab. Totals across a 7, 30 or 90 day range, read from
// sk_broadcasts and sk_schedules. Room names appear; member names and stream
// keys never do.
export default class SkAnalytics extends Component {
  <template>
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
          <div class="sk-an-range" role="group" aria-label="Date range">
            {{#each @controller.ranges as |days|}}
              <button
                type="button"
                class="sk-an-range__btn {{if (eq days @controller.days) 'is-active'}}"
                aria-pressed={{if (eq days @controller.days) "true" "false"}}
                disabled={{@controller.isLoading}}
                {{on "click" (fn @controller.setRange days)}}
              >{{days}} days</button>
            {{/each}}
          </div>
          {{#if @controller.historyNote}}
            <span class="sk-an-note">{{@controller.historyNote}}</span>
          {{/if}}
        </div>

        {{! At a Glance }}
        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">At a Glance</h3>
            <p class="sk-pcard__desc">Rooms sent live to RTMP destinations
              through LiveKit egress.</p>
            <div class="sk-an-tiles">
              <div class="sk-an-tile">
                <span class="sk-an-tile__label">Broadcasts</span>
                <span class="sk-an-tile__value">{{fmt
                    @controller.glance.broadcasts
                  }}</span>
                <span class="sk-an-tile__detail">Started in the last
                  {{@controller.days}}
                  days</span>
              </div>
              <div class="sk-an-tile">
                <span class="sk-an-tile__label">Hours live</span>
                <span class="sk-an-tile__value">{{fmt
                    @controller.glance.hours_live
                  }}</span>
                <span class="sk-an-tile__detail">Egress time inside this range</span>
              </div>
              <div class="sk-an-tile">
                <span class="sk-an-tile__label">Live now</span>
                <span class="sk-an-tile__value">{{fmt
                    @controller.glance.live_now
                  }}</span>
                <span class="sk-an-tile__detail">Rooms streaming right now</span>
              </div>
              <div class="sk-an-tile">
                <span class="sk-an-tile__label">Failure rate</span>
                <span
                  class="sk-an-tile__value"
                >{{@controller.failurePercent}}</span>
                <span class="sk-an-tile__detail">{{fmt
                    @controller.glance.failed
                  }}
                  of
                  {{fmt @controller.glance.ended}}
                  ended broadcasts</span>
              </div>
            </div>
          </div>
        </div>

        {{! Broadcast Activity }}
        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Broadcast Activity</h3>
            <p class="sk-pcard__desc">Broadcasts and live time day by day, in
              the forum time zone ({{@controller.report.time_zone}}).</p>
            <div class="sk-an-two">
              <div class="sk-an-chart">
                <span class="sk-an-sub">Broadcasts per day</span>
                <span class="sk-an-subdesc">Counted on the day each one started</span>
                {{#if @controller.hasActivity}}
                  {{@controller.broadcastsChart}}
                {{else}}
                  <p class="sk-an-empty">No broadcasts in this range.</p>
                {{/if}}
              </div>
              <div class="sk-an-chart">
                <span class="sk-an-sub">Hours live per day</span>
                <span class="sk-an-subdesc">A broadcast that crosses midnight
                  counts toward both days</span>
                {{#if @controller.hasActivity}}
                  {{@controller.hoursChart}}
                {{else}}
                  <p class="sk-an-empty">No broadcasts in this range.</p>
                {{/if}}
              </div>
            </div>
            <div class="sk-an-two sk-an-two--spaced">
              <div>
                <div class="sk-an-kv">
                  <span>Average length</span>
                  <span>{{mins @controller.activity.average_minutes}}</span>
                </div>
                <div class="sk-an-kv">
                  <span>Longest broadcast</span>
                  <span>{{mins @controller.activity.longest_minutes}}</span>
                </div>
              </div>
              <div>
                <div class="sk-an-kv">
                  <span>Rooms that went live</span>
                  <span>{{fmt @controller.activity.rooms_used}}</span>
                </div>
                <div class="sk-an-kv">
                  <span>Different hosts</span>
                  <span>{{fmt @controller.activity.hosts}}</span>
                </div>
              </div>
            </div>
          </div>
        </div>

        {{! Destinations }}
        <div class="sk-pcard sk-pcard--support">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Destinations</h3>
            <p class="sk-pcard__desc">Where broadcasts were sent, read from the
              ingest address of each destination. A broadcast sent to several
              platforms counts toward each of them.</p>
            <div class="sk-an-two">
              <div>
                <span class="sk-an-sub">By platform</span>
                <span class="sk-an-subdesc">{{fmt @controller.multiDestination}}
                  broadcasts went to more than one platform</span>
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
                  <p class="sk-an-empty">No destinations used in this range.</p>
                {{/if}}
              </div>
              <div>
                <span class="sk-an-sub">By layout</span>
                <span class="sk-an-subdesc">Layout each broadcast started with</span>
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
                  <p class="sk-an-empty">No broadcasts in this range.</p>
                {{/if}}
              </div>
            </div>
          </div>
        </div>

        {{! Rooms }}
        <div class="sk-pcard sk-pcard--settings">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Rooms</h3>
            <p class="sk-pcard__desc">Up to ten rooms ranked by hours live in
              this range. Call rooms are never named.</p>
            {{#if @controller.roomRows.length}}
              <div class="sk-an-table-wrap">
                <table class="sk-an-table">
                  <thead>
                    <tr>
                      <th>Room</th>
                      <th>Broadcasts</th>
                      <th>Hours</th>
                      <th>Failed</th>
                    </tr>
                  </thead>
                  <tbody>
                    {{#each @controller.roomRows as |room|}}
                      <tr>
                        <td>
                          <span
                            class="sk-an-table__name {{if room.unnamed 'is-unnamed'}}"
                          >{{room.name}}{{#if room.live}}
                              <span
                                class="sk-status-pill sk-status-pill--ok"
                              >Live</span>{{/if}}</span>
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
              <p class="sk-an-empty">No room went live in this range.</p>
            {{/if}}
          </div>
        </div>

        {{! Schedules }}
        <div class="sk-pcard sk-pcard--community">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Schedules</h3>
            <p class="sk-pcard__desc">Planned starts drive the countdown on the
              broadcast page and never start anything by themselves. Each room
              keeps only its latest plan, so an earlier plan that was replaced
              is not counted.</p>
            <div class="sk-an-two">
              <div>
                <div class="sk-an-kv">
                  <span>Planned starts in this range</span>
                  <span>{{fmt @controller.schedules.planned}}</span>
                </div>
                <div class="sk-an-kv">
                  <span>Upcoming planned starts</span>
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
                    <span class="sk-an-subdesc">went live on time,
                      {{fmt @controller.schedules.on_time}}
                      of
                      {{fmt @controller.schedules.planned}}
                      started within an hour of the planned time</span>
                  </div>
                </div>
              </div>
              <div>
                <span class="sk-an-sub">Next up</span>
                <span class="sk-an-subdesc">The soonest planned starts, in your
                  local time</span>
                {{#if @controller.upcomingRows.length}}
                  {{#each @controller.upcomingRows as |row|}}
                    <div class="sk-an-kv">
                      <span>{{row.name}}</span>
                      <span>{{row.when}}</span>
                    </div>
                  {{/each}}
                {{else}}
                  <p class="sk-an-empty">Nothing is scheduled.</p>
                {{/if}}
              </div>
            </div>
          </div>
        </div>

        {{! Reliability }}
        <div class="sk-pcard sk-pcard--support">
          <div class="sk-pcard__body">
            <h3 class="sk-pcard__heading">Reliability</h3>
            <p class="sk-pcard__desc">How broadcasts in this range ended.
              Anything other than a host pressing stop or LiveKit completing
              the egress counts as a failure. A room deleted while live counts
              as aborted.</p>
            <div class="sk-an-two">
              <div>
                <div class="sk-an-kv">
                  <span>Failed broadcasts</span>
                  <span>{{fmt @controller.reliability.failed}}</span>
                </div>
                <div class="sk-an-kv">
                  <span>Failed before egress started</span>
                  <span>{{fmt @controller.reliability.start_failures}}</span>
                </div>
                {{#if @controller.reliability.top_error}}
                  <div class="sk-an-error">
                    <span class="sk-an-sub">Most common error</span>
                    <span class="sk-an-subdesc">Seen
                      {{fmt @controller.reliability.top_error.count}}
                      times. Addresses and ids are hidden.</span>
                    <code
                      class="sk-an-error__text"
                    >{{@controller.reliability.top_error.message}}</code>
                  </div>
                {{/if}}
              </div>
              <div>
                <span class="sk-an-sub">How broadcasts ended</span>
                <span class="sk-an-subdesc">Broadcasts started in this range</span>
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
                  <p class="sk-an-empty">No broadcasts in this range.</p>
                {{/if}}
              </div>
            </div>
          </div>
        </div>
      </:content>
    </SkPageLayout>
  </template>
}
