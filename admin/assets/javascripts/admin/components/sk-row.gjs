import Component from "@glimmer/component";

export default class SkRow extends Component {
  <template>
    <div class="sk-prow">
      <div class="sk-prow__label">
        <span class="sk-prow__title">{{@title}}</span>
        {{#if @desc}}<span class="sk-prow__desc">{{@desc}}</span>{{/if}}
      </div>
      <div class="sk-prow__control">
        {{yield}}
      </div>
    </div>
  </template>
}
