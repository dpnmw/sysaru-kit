import Component from "@glimmer/component";
import { trustHTML } from "@ember/template";
import DPageSubheader from "discourse/ui-kit/d-page-subheader";
import { i18n } from "discourse-i18n";

// The two footer links. Kept out of the locale files so a translator never
// carries a URL.
const SYSARU_URL = "https://sysaru.app";
const DPN_URL = "https://dpnmediaworks.com";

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
          {{trustHTML
            (i18n "sysaru_kit.admin.footer.powered_by" url=SYSARU_URL)
          }}
          {{i18n "sysaru_kit.admin.tagline"}}
        </p>
        <p class="sk-page__footer-copy">
          {{trustHTML
            (i18n
              "sysaru_kit.admin.footer.copyright"
              year=this.currentYear
              url=DPN_URL
            )
          }}
        </p>
      </div>
    </section>
  </template>
}
