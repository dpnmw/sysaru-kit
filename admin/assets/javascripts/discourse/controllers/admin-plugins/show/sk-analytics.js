import { tracked } from "@glimmer/tracking";
import Controller from "@ember/controller";
import { action } from "@ember/object";
import { trustHTML } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { escapeExpression } from "discourse/lib/utilities";
import { i18n } from "discourse-i18n";

const W = 460;
const H = 190;
const PAD = { left: 38, right: 8, top: 10, bottom: 24 };

const PLATFORMS = ["youtube", "facebook", "twitch", "kick", "custom"];

function platformLabel(key) {
  return PLATFORMS.includes(key)
    ? i18n(`sysaru_kit.admin.streams.platforms.${key}.label`)
    : key;
}

const LAYOUTS = ["speaker", "grid", "vertical"];

// Order and wording for how broadcasts ended. The first two are clean ends.
const REASONS = [
  "stopped",
  "completed",
  "live",
  "failed",
  "lost",
  "limit_reached",
  "aborted",
  "unknown",
];

// Rounds the axis top so the four gridlines land on whole, readable steps.
function niceMax(value) {
  const v = Math.max(value, 4);
  const raw = v / 4;
  const p = Math.pow(10, Math.floor(Math.log10(raw)));
  const m = raw / p;
  const step = (m <= 1 ? 1 : m <= 2 ? 2 : m <= 2.5 ? 2.5 : m <= 5 ? 5 : 10) * p;
  return step * 4;
}

function daysAgo(i, count) {
  const ago = count - 1 - i;
  return escapeExpression(
    ago === 0
      ? i18n("sysaru_kit.admin.analytics.chart.today")
      : i18n("sysaru_kit.admin.analytics.chart.days_ago", { count: ago })
  );
}

// Gridlines, the value axis, and labels under the first, middle and last
// points.
function axisFrame(max, count) {
  const w = W - PAD.left - PAD.right;
  const h = H - PAD.top - PAD.bottom;
  let out = "";
  for (let k = 0; k <= 4; k++) {
    const y = PAD.top + h - (h * k) / 4;
    const label = Math.round((max * k) / 4).toLocaleString();
    out += `<line class="sk-an-grid" x1="${PAD.left}" x2="${W - PAD.right}" y1="${y}" y2="${y}"/>`;
    out += `<text x="${PAD.left - 6}" y="${y + 3}" text-anchor="end">${label}</text>`;
  }
  const marks = [0, Math.floor((count - 1) / 2), count - 1];
  [...new Set(marks)].forEach((i) => {
    const x = PAD.left + (count === 1 ? 0 : (w * i) / (count - 1));
    const anchor = i === 0 ? "start" : i === count - 1 ? "end" : "middle";
    out += `<text x="${x}" y="${H - 6}" text-anchor="${anchor}">${daysAgo(i, count)}</text>`;
  });
  return { out, w, h };
}

function lineChart(series, label) {
  const count = series.length;
  const max = niceMax(count ? Math.max(...series) : 4);
  const { out, w, h } = axisFrame(max, count);
  const points = series.map((v, i) => [
    PAD.left + (count === 1 ? 0 : (w * i) / (count - 1)),
    PAD.top + h - (h * v) / max,
  ]);

  let path = "";
  let area = "";
  let last = "";
  if (points.length) {
    path = points
      .map((p, j) => `${j ? "L" : "M"}${p[0].toFixed(1)} ${p[1].toFixed(1)}`)
      .join(" ");
    area = `${path} L${points[points.length - 1][0].toFixed(1)} ${PAD.top + h} L${points[0][0].toFixed(1)} ${PAD.top + h} Z`;
    const [x, y] = points[points.length - 1];
    last = `<circle class="sk-an-dot" cx="${x}" cy="${y}" r="3.5"/>`;
  }

  return trustHTML(
    `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${escapeExpression(label)}">${out}` +
      `<path class="sk-an-area" d="${area}"/><path class="sk-an-line" d="${path}"/>${last}</svg>`
  );
}

// Today's bar is drawn in the accent colour.
function barChart(series, label) {
  const count = series.length;
  const max = niceMax(Math.max(...series, 0));
  const { out, w, h } = axisFrame(max, count);
  const bw = Math.max(1.5, (w / count) * 0.62);
  let bars = "";
  series.forEach((v, i) => {
    const cx = PAD.left + (count === 1 ? 0 : (w * i) / (count - 1));
    const bh = (h * v) / max;
    const x = Math.min(Math.max(cx - bw / 2, PAD.left), PAD.left + w - bw);
    const cls = i === count - 1 ? "sk-an-bar sk-an-bar--accent" : "sk-an-bar";
    bars += `<rect class="${cls}" x="${x.toFixed(1)}" y="${(PAD.top + h - bh).toFixed(1)}" width="${bw.toFixed(1)}" height="${bh.toFixed(1)}" rx="1.5"/>`;
  });
  return trustHTML(
    `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${escapeExpression(label)}">${out}${bars}</svg>`
  );
}

function ringDash(percent) {
  const c = 2 * Math.PI * 38;
  const filled = (Math.max(0, Math.min(100, percent || 0)) / 100) * c;
  return `${filled.toFixed(1)} ${c.toFixed(1)}`;
}

function widthStyle(value, max) {
  return trustHTML(`width: ${max > 0 ? ((value / max) * 100).toFixed(1) : 0}%`);
}

function rows(entries) {
  const max = Math.max(...entries.map((e) => e[1]), 0);
  return entries.map(([label, value]) => ({
    label,
    value,
    style: widthStyle(value, max),
  }));
}

export default class SkAnalyticsController extends Controller {
  @tracked isLoading = false;
  ranges = [7, 30, 90];
  @tracked _report = null;

  get report() {
    return this._report ?? this.model ?? {};
  }

  resetState() {
    this._report = null;
  }

  get days() {
    return this.report.days ?? 30;
  }

  get glance() {
    return this.report.glance ?? {};
  }

  get activity() {
    return this.report.activity ?? {};
  }

  get schedules() {
    return this.report.schedules ?? {};
  }

  get reliability() {
    return this.report.reliability ?? {};
  }

  // Broadcast rows are kept indefinitely, so the only gap is before the
  // first broadcast ever recorded.
  get historyNote() {
    const earliest = this.report.earliest_broadcast;
    const first = this.report.dates?.[0];
    if (!earliest) {
      return i18n("sysaru_kit.admin.analytics.no_broadcasts_yet");
    }
    if (first && earliest > first) {
      return i18n("sysaru_kit.admin.analytics.first_broadcast_on", {
        date: earliest,
      });
    }
    return null;
  }

  get failurePercent() {
    const value = this.glance.failure_percent;
    return typeof value === "number"
      ? `${value}%`
      : i18n("sysaru_kit.admin.analytics.no_data");
  }

  get hasActivity() {
    return (
      (this.activity.broadcasts_series ?? []).some((v) => v > 0) ||
      (this.activity.hours_series ?? []).some((v) => v > 0)
    );
  }

  get broadcastsChart() {
    return barChart(
      this.activity.broadcasts_series ?? [],
      i18n("sysaru_kit.admin.analytics.per_day")
    );
  }

  get hoursChart() {
    return lineChart(
      this.activity.hours_series ?? [],
      i18n("sysaru_kit.admin.analytics.hours_per_day")
    );
  }

  get destinationRows() {
    const list = this.report.destinations?.rows ?? [];
    const max = Math.max(...list.map((r) => r.broadcasts), 0);
    return list.map((r) => ({
      label: platformLabel(r.platform),
      broadcasts: r.broadcasts,
      hours: r.hours,
      style: widthStyle(r.broadcasts, max),
    }));
  }

  get multiDestination() {
    return this.report.destinations?.multi_destination ?? 0;
  }

  get layoutRows() {
    const layouts = this.report.layouts ?? {};
    return rows(
      LAYOUTS.map((key) => [
        i18n(`sysaru_kit.admin.streams.layouts.${key}`),
        layouts[key] || 0,
      ])
    );
  }

  get hasLayouts() {
    return this.layoutRows.some((r) => r.value > 0);
  }

  get roomRows() {
    const list = this.report.rooms ?? [];
    const max = Math.max(...list.map((r) => r.hours), 0);
    return list.map((room) => ({
      ...room,
      style: widthStyle(room.hours, max),
    }));
  }

  get onTimeDash() {
    return ringDash(this.schedules.on_time_percent);
  }

  get onTimePercent() {
    const value = this.schedules.on_time_percent;
    return typeof value === "number"
      ? `${value}%`
      : i18n("sysaru_kit.admin.analytics.no_data");
  }

  get upcomingRows() {
    return (this.schedules.next ?? []).map((s) => ({
      name: s.name,
      when: new Date(s.starts_at).toLocaleString(undefined, {
        weekday: "short",
        month: "short",
        day: "numeric",
        hour: "numeric",
        minute: "2-digit",
      }),
    }));
  }

  get reasonRows() {
    const reasons = this.reliability.reasons ?? {};
    return rows(
      REASONS.filter((key) => reasons[key] > 0).map((key) => [
        i18n(`sysaru_kit.admin.analytics.end_reasons.${key}`),
        reasons[key],
      ])
    );
  }

  @action
  async setRange(days) {
    if (days === this.days || this.isLoading) {
      return;
    }
    this.isLoading = true;
    try {
      this._report = await ajax("/admin/plugins/sysaru-kit/analytics.json", {
        data: { days },
      });
    } catch (e) {
      popupAjaxError(e);
    } finally {
      this.isLoading = false;
    }
  }
}
