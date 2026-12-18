import { withPluginApi } from "discourse/lib/plugin-api";

export default {
  name: "sk-admin-nav",
  initialize(container) {
    const currentUser = container.lookup("service:current-user");
    if (!currentUser?.admin) {
      return;
    }
    withPluginApi((api) => {
      api.setAdminPluginIcon("sysaru-kit", "podcast");
      api.addAdminPluginConfigurationNav("sysaru-kit", [
        {
          label: "sysaru_kit.admin.overview_title",
          route: "adminPlugins.show.sk-overview",
        },
        {
          label: "sysaru_kit.admin.analytics_title",
          route: "adminPlugins.show.sk-analytics",
        },
        {
          label: "sysaru_kit.admin.broadcast_title",
          route: "adminPlugins.show.sk-broadcast",
        },
        {
          label: "sysaru_kit.admin.design_title",
          route: "adminPlugins.show.sk-design",
        },
        {
          label: "sysaru_kit.admin.streams_title",
          route: "adminPlugins.show.sk-streams",
        },
        {
          label: "sysaru_kit.admin.preview_title",
          route: "adminPlugins.show.sk-preview",
        },
        {
          label: "sysaru_kit.admin.capture_title",
          route: "adminPlugins.show.sk-capture",
        },
        {
          label: "sysaru_kit.admin.support_title",
          route: "adminPlugins.show.sk-support",
        },
      ]);
    });
  },
};
