import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class SkAnalyticsRoute extends DiscourseRoute {
  model() {
    return ajax("/admin/plugins/sysaru-kit/analytics.json", {
      data: { days: 30 },
    });
  }

  resetController(controller, isExiting) {
    if (isExiting) {
      controller.resetState();
    }
  }
}
