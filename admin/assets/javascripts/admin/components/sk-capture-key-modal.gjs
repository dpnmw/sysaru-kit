import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";

export default class SkCaptureKeyModal extends Component {
  @tracked name = "OBS";
  @tracked days = "";

  get canSubmit() {
    return this.name.trim().length > 0;
  }

  @action
  updateName(event) {
    this.name = event.target.value;
  }

  @action
  updateDays(event) {
    this.days = event.target.value;
  }

  @action
  submit(event) {
    event?.preventDefault();
    if (!this.canSubmit) {
      return;
    }
    this.args.closeModal({ name: this.name.trim(), days: this.days.trim() });
  }

  <template>
    <DModal
      @title={{i18n "sysaru_kit.admin.capture.add_key"}}
      @closeModal={{@closeModal}}
      class="sk-capture-key-modal"
    >
      <:body>
        <form class="sk-capture-key-modal__form" {{on "submit" this.submit}}>
          <label class="sk-capture-key-modal__field">
            <span>{{i18n
                "sysaru_kit.admin.capture.prompt_name"
                room=@model.roomName
              }}</span>
            <input
              type="text"
              value={{this.name}}
              {{on "input" this.updateName}}
            />
          </label>
          <label class="sk-capture-key-modal__field">
            <span>{{i18n "sysaru_kit.admin.capture.prompt_expiry"}}</span>
            <input
              type="number"
              min="1"
              step="1"
              value={{this.days}}
              {{on "input" this.updateDays}}
            />
          </label>
        </form>
      </:body>
      <:footer>
        <DButton
          @label="sysaru_kit.admin.capture.add_key"
          @action={{this.submit}}
          @disabled={{if this.canSubmit false true}}
          class="btn-primary"
        />
        <DButton @label="cancel" @action={{@closeModal}} class="btn-flat" />
      </:footer>
    </DModal>
  </template>
}
