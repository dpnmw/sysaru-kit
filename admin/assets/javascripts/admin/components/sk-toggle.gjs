import Component from "@glimmer/component";
import { on } from "@ember/modifier";

export default class SkToggle extends Component {
  handleChange = (event) => {
    this.args.onChange?.(event.target.checked);
  };

  <template>
    <label class="sk-toggle {{if @disabled 'sk-toggle--disabled'}}">
      <input
        type="checkbox"
        checked={{@checked}}
        disabled={{@disabled}}
        {{on "change" this.handleChange}}
      />
      <span class="sk-toggle__track"></span>
    </label>
  </template>
}
