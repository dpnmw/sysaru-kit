import Component from "@glimmer/component";
import DPageSubheader from "discourse/components/d-page-subheader";
import { i18n } from "discourse-i18n";

const VERSION = "1.0.0";

export default class SkPageLayout extends Component {
  get currentYear() {
    return new Date().getFullYear();
  }

  <template>
    <section class="sk-page">
      <div class="sk-page__hero">
        <div class="sk-page__hero-glow"></div>
        <div class="sk-page__hero-content">
          <div class="sk-page__icon">
            {{yield to="icon"}}
          </div>
          <DPageSubheader
            @titleLabel={{i18n @titleLabel}}
            @descriptionLabel={{i18n @descriptionLabel}}
          />
          <div class="sk-page__version">
            <span class="sk-page__version-badge">v{{VERSION}}</span>
          </div>
        </div>
      </div>

      <div class="sk-page__content">
        {{yield to="content"}}
      </div>

      <div class="sk-page__footer">
        <div class="sk-page__footer-divider"></div>
        <p class="sk-page__footer-text">
          Powered by
          <a
            href="https://sysaru.app"
            target="_blank"
            rel="noopener noreferrer"
          >Sysaru</a>.
          {{i18n "sysaru_kit.admin.tagline"}}
        </p>
        <p class="sk-page__footer-copy">
          &copy;
          {{this.currentYear}}
          <a
            href="https://dpnmediaworks.com"
            target="_blank"
            rel="noopener noreferrer"
          >DPN MEDIA WORKS</a>. All rights reserved.
        </p>
      </div>
    </section>
  </template>
}
