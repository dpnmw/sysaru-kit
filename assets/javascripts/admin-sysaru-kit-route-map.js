export default {
  resource: "admin.adminPlugins.show",
  path: "/plugins",
  map() {
    this.route("sk-overview");
    this.route("sk-design");
    this.route("sk-streams");
  },
};
