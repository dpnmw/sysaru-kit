export default {
  resource: "admin.adminPlugins.show",
  path: "/plugins",
  map() {
    this.route("sk-overview");
    this.route("sk-analytics");
    this.route("sk-broadcast");
    this.route("sk-design");
    this.route("sk-streams");
    this.route("sk-preview");
    this.route("sk-capture");
    this.route("sk-support");
  },
};
