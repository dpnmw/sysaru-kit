import { registerDestructor } from "@ember/destroyable";
import { getOwner } from "@ember/owner";
import { i18n } from "discourse-i18n";

export default function guardUnsavedChanges(context, isDirty) {
  const owner = getOwner(context);
  const router = owner.lookup("service:router");
  const dialog = owner.lookup("service:dialog");
  let allowLeave = false;

  const onRouteWillChange = (transition) => {
    if (allowLeave || !isDirty() || transition.isAborted || !transition.to) {
      return;
    }
    if (transition.from && transition.to.name === transition.from.name) {
      return;
    }
    transition.abort();
    dialog.confirm({
      message: i18n("admin.customize.theme.unsaved_changes_alert"),
      confirmButtonLabel: "admin.customize.theme.discard",
      cancelButtonLabel: "admin.customize.theme.stay",
      didConfirm: () => {
        allowLeave = true;
        transition.retry();
      },
    });
  };

  const onBeforeUnload = (event) => {
    if (isDirty()) {
      event.preventDefault();
      event.returnValue = "";
    }
  };

  router.on("routeWillChange", onRouteWillChange);
  window.addEventListener("beforeunload", onBeforeUnload);

  registerDestructor(context, () => {
    router.off("routeWillChange", onRouteWillChange);
    window.removeEventListener("beforeunload", onBeforeUnload);
  });
}
