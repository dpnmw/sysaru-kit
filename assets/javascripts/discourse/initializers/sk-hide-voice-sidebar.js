// App-first mode: the site setting hides Discourse Voice's rooms section from
// the web sidebar so rooms are reached from the native app only. Purely
// cosmetic; the Voice endpoints stay live for the app.
export default {
  name: "sk-hide-voice-sidebar",
  initialize(container) {
    const siteSettings = container.lookup("service:site-settings");
    if (
      siteSettings.sysaru_kit_enabled &&
      siteSettings.sysaru_kit_hide_voice_sidebar
    ) {
      document.body.classList.add("sk-hide-voice-sidebar");
    }
  },
};
