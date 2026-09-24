/* Sysaru Kit: dynamic broadcast scene for Discourse Voice rooms.
   Loaded by the encoder's browser, or by a staff preview tab. Connects as a
   hidden subscriber-only participant and renders the stage that becomes the
   video. Audio is attached per subscribed track, so what is captured is
   what this page plays. */
(function () {
  "use strict";

  var boot = {};
  try {
    boot = JSON.parse(document.getElementById("sk-boot").textContent);
  } catch (e) {
    boot = {};
  }
  var CFG = boot.config || {};
  var FEATURES = CFG.features || {};
  var PREVIEW = !!boot.preview;

  // The egress path arrives with url= and token= in the query string; the
  // staff preview gets a server-minted token instead.
  var qs = new URLSearchParams(window.location.search);
  var LIVEKIT_URL = qs.get("url") || boot.livekit_url || "";
  var LIVEKIT_TOKEN = qs.get("token") || boot.livekit_token || "";

  var participants = {}; // identity -> { identity, fallbackName, speaking, muted, hasAudio, presenceOnly }
  var directory = {}; // identity -> profile from the participants feed
  var heroIdentity = null;
  var speakerClearTimers = {};
  var directoryLoaded = false;
  var startSignalSent = false;
  var audioElements = {};

  var DIRECTORY_INTERVAL_MS = 4000;
  var RATE_LIMIT_PAUSE_MS = 30000;
  var feedsPausedUntil = 0;

  function feedFetch(url) {
    if (Date.now() < feedsPausedUntil) {
      return Promise.reject(new Error("paused"));
    }
    return fetch(url, { credentials: "include" }).then(function (r) {
      if (r.status === 429) {
        var wait = parseInt(r.headers.get("Retry-After"), 10);
        feedsPausedUntil = Date.now() + (wait > 0 ? wait * 1000 : RATE_LIMIT_PAUSE_MS);
        throw new Error("rate limited");
      }
      if (!r.ok) throw new Error("HTTP " + r.status);
      return r.json();
    });
  }

  var $ = function (id) {
    return document.getElementById(id);
  };

  // ── boot flags from config ──
  if (FEATURES.animated_background) document.body.classList.add("sk-animated-bg");
  if (FEATURES.speaking_rings) document.body.classList.add("sk-rings");
  if (FEATURES.waveforms) document.body.classList.add("sk-waves");
  if (FEATURES.hand_raised) document.body.classList.add("sk-hands");

  if (FEATURES.logo && CFG.design && CFG.design.logo_url) {
    var img = document.createElement("img");
    img.className = "sk-brand__logo";
    img.src = CFG.design.logo_url;
    img.alt = "";
    $("sk-brand").insertBefore(img, $("sk-brand").firstChild);
  }
  if (FEATURES.site_name) {
    $("sk-site").textContent = CFG.site_name || "";
    $("sk-site").hidden = false;
  }
  if (FEATURES.room_name) {
    $("sk-room-name").textContent = (CFG.room && CFG.room.name) || "";
    $("sk-topbar-center").hidden = false;
  }
  if (FEATURES.live_badge) $("sk-live").hidden = false;
  if (FEATURES.listener_count) $("sk-listeners").hidden = false;
  if (FEATURES.cta) {
    $("sk-cta").textContent = FEATURES.cta_text;
    $("sk-cta").hidden = false;
  }

  function initials(nameish) {
    return (nameish || "?")
      .split(/[\s_.-]+/)
      .map(function (w) {
        return w.charAt(0);
      })
      .join("")
      .slice(0, 2)
      .toUpperCase();
  }

  function escapeHtml(text) {
    return String(text == null ? "" : text).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }

  function avatarUrl(template) {
    if (!template) return null;
    var path = template.replace("{size}", "240");
    if (path.indexOf("http") === 0) return path;
    if (path.indexOf("//") === 0) return window.location.protocol + path;
    return window.location.origin + path;
  }

  function setStatus(message) {
    var el = $("sk-status");
    if (!el) return;
    if (!message) {
      el.hidden = true;
      return;
    }
    el.textContent = message;
    el.hidden = false;
  }

  function toast(message) {
    if (!FEATURES.join_toasts) return;
    var box = $("sk-toasts");
    if (!box || box.children.length >= 3) return;
    var el = document.createElement("div");
    el.className = "sk-toast";
    el.textContent = message;
    box.appendChild(el);
    setTimeout(function () {
      el.remove();
    }, 4000);
  }

  // ── directory: LiveKit identities are Discourse user ids; avatars, roles
  //    and hands come from the per-room feed since Voice tokens carry no
  //    metadata. Also covers presence-only people (mesh, mid-connect). ──
  function refreshDirectory() {
    if (!boot.participants_url) return;
    feedFetch(boot.participants_url)
      .then(function (data) {
        var fresh = {};
        (data.participants || []).forEach(function (p) {
          fresh[p.identity] = p;
        });

        if (directoryLoaded) {
          Object.keys(fresh).forEach(function (id) {
            if (!directory[id]) toast("@" + fresh[id].username + " joined");
          });
          Object.keys(directory).forEach(function (id) {
            if (!fresh[id] && !participants[id]) toast("@" + directory[id].username + " left");
          });
        }

        directory = fresh;
        directoryLoaded = true;

        if (FEATURES.recording_badge) $("sk-rec").hidden = !data.recording;
        render();
      })
      .catch(function () {});
  }

  // ── chat ticker: one message at a time, fades between rotations ──
  var tickerMessages = [];
  var tickerIndex = -1;

  function refreshChat() {
    if (!FEATURES.chat_ticker || !boot.chat_url) return;
    feedFetch(boot.chat_url)
      .then(function (data) {
        tickerMessages = data.messages || [];
        if (PREVIEW && !tickerMessages.length) {
          tickerMessages = [{ username: "listener", text: "Chat messages from the room show up here." }];
        }
      })
      .catch(function () {});
  }

  function rotateTicker() {
    var box = $("sk-ticker");
    if (!box) return;
    if (!tickerMessages.length) {
      box.classList.remove("on");
      return;
    }
    box.classList.remove("on");
    setTimeout(function () {
      tickerIndex = (tickerIndex + 1) % tickerMessages.length;
      var m = tickerMessages[tickerIndex];
      $("sk-ticker-user").textContent = m.username ? "@" + m.username : "";
      $("sk-ticker-text").textContent = m.text || "";
      box.classList.add("on");
    }, 400);
  }

  function pad(n) {
    return (n < 10 ? "0" : "") + n;
  }

  function startCountdown() {
    if (!CFG.scheduled_at) return false;
    var target = CFG.scheduled_at * 1000;
    if (target <= Date.now()) return false;

    var overlay = $("sk-countdown");
    var timeEl = $("sk-countdown-time");
    $("sk-countdown-room").textContent = (CFG.room && CFG.room.name) || "";
    overlay.classList.add("on");

    var iv = setInterval(function () {
      var s = Math.floor((target - Date.now()) / 1000);
      if (s <= 0) {
        clearInterval(iv);
        overlay.classList.remove("on");
        return;
      }
      var h = Math.floor(s / 3600);
      var m = Math.floor((s % 3600) / 60);
      var sec = s % 60;
      timeEl.textContent = h ? h + ":" + pad(m) + ":" + pad(sec) : pad(m) + ":" + pad(sec);
    }, 250);
    return true;
  }

  function startTimer() {
    var el = $("sk-timer");
    if (!el) return;
    var startedAt = CFG.broadcast_started_at ? CFG.broadcast_started_at * 1000 : Date.now();
    setInterval(function () {
      var s = Math.max(0, Math.floor((Date.now() - startedAt) / 1000));
      var h = Math.floor(s / 3600);
      var m = Math.floor((s % 3600) / 60);
      var sec = s % 60;
      el.textContent = "· " + (h ? h + ":" + pad(m) : m) + ":" + pad(sec);
    }, 1000);
  }

  function profileFor(identity, fallbackName) {
    var d = directory[identity] || {};
    return {
      name: d.name || d.username || fallbackName || "Guest",
      username: d.username || fallbackName || "",
      avatar: avatarUrl(d.avatar_template),
      handRaised: !!d.hand_raised,
      role: d.role || null,
    };
  }

  var MIC_ON =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#4ade80" stroke-width="2" stroke-linecap="round"><rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 10v1a7 7 0 0014 0v-1M12 18v4"/></svg>';
  var MIC_OFF =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#f87171" stroke-width="2" stroke-linecap="round"><rect x="9" y="2" width="6" height="12" rx="3"/><path d="M5 10v1a7 7 0 0014 0v-1M12 18v4M4 4l16 16"/></svg>';
  var ROLE_LABELS = { host: "Host", mod: "Mod", speaker: "Speaker" };

  function tileHtml(p, isHero) {
    var prof = profileFor(p.identity, p.fallbackName);
    var avatar = prof.avatar
      ? '<img class="sk-tile__avatar" src="' + escapeHtml(prof.avatar) + '" alt="">'
      : '<div class="sk-tile__initials">' + escapeHtml(initials(prof.name)) + "</div>";
    var wave = isHero ? '<div class="sk-wave">' + new Array(9).join("<span></span>") + "</div>" : "";
    var micIcon = p.hasAudio && !p.muted ? MIC_ON : MIC_OFF;
    var label = prof.username ? "@" + prof.username : prof.name;
    return (
      '<div class="sk-tile' +
      (p.speaking ? " speaking" : "") +
      (p.muted ? " muted" : "") +
      (prof.handRaised ? " hand" : "") +
      (p.presenceOnly ? " sk-tile--presence" : "") +
      (p.placeholder ? " sk-tile--placeholder" : "") +
      '" data-identity="' +
      escapeHtml(p.identity) +
      '">' +
      '<div class="sk-tile__avatar-wrap">' +
      avatar +
      '<div class="sk-tile__mic">' +
      micIcon +
      "</div>" +
      '<span class="sk-tile__hand">✋</span>' +
      "</div>" +
      '<span class="sk-tile__name-pill">' +
      escapeHtml(label) +
      "</span>" +
      (prof.role ? '<span class="sk-tile__role">' + (ROLE_LABELS[prof.role] || prof.role) + "</span>" : "") +
      wave +
      "</div>"
    );
  }

  function audienceHtml(list) {
    var cap = 12;
    var shown = list.slice(0, cap);
    var html = shown
      .map(function (p) {
        var prof = profileFor(p.identity, p.fallbackName);
        return prof.avatar
          ? '<img class="sk-audience__avatar" src="' + escapeHtml(prof.avatar) + '" alt="">'
          : '<div class="sk-audience__initials">' + escapeHtml(initials(prof.name)) + "</div>";
      })
      .join("");
    if (list.length > cap) {
      html += '<span class="sk-audience__more">+' + (list.length - cap) + " more</span>";
    }
    return html;
  }

  function pickHero(list) {
    if (!FEATURES.hero_speaker_swap && heroIdentity && participants[heroIdentity]) {
      return heroIdentity;
    }
    var speaking = list.filter(function (p) {
      return p.speaking && p.hasAudio;
    });
    // Sticky while the current hero is still among the speakers, so two
    // people talking over each other do not make the hero flicker.
    if (speaking.length) {
      for (var i = 0; i < speaking.length; i++) {
        if (speaking[i].identity === heroIdentity) return heroIdentity;
      }
      return speaking[0].identity;
    }
    if (heroIdentity && participants[heroIdentity] && participants[heroIdentity].hasAudio) {
      return heroIdentity;
    }
    var publishers = list.filter(function (p) {
      return p.hasAudio;
    });
    return publishers.length ? publishers[0].identity : list.length ? list[0].identity : null;
  }

  function combinedList() {
    var list = Object.keys(participants).map(function (k) {
      var p = participants[k];
      var d = directory[k];
      if (!d) {
        return p;
      }
      // Voice mutes by flipping `enabled` on the local MediaStreamTrack, not
      // by muting the LiveKit publication, so the track keeps flowing (as
      // silence) and no TrackMuted event ever reaches this page. The server
      // records the mute either way, so the presence feed is the authority.
      // A genuine publication mute still counts, hence the OR.
      return Object.assign({}, p, { muted: p.muted || !!d.muted });
    });
    // The presence directory covers everyone in the room regardless of
    // transport: render them too, dimmed, so the stage mirrors the room
    // even when LiveKit sees nobody yet.
    Object.keys(directory).forEach(function (identity) {
      if (!participants[identity]) {
        list.push({
          identity: identity,
          fallbackName: directory[identity].username,
          speaking: false,
          muted: !!directory[identity].muted,
          hasAudio: false,
          presenceOnly: true,
        });
      }
    });
    // Hosts and mods first, then speakers, so the row order is stable.
    var rank = { host: 0, mod: 1, speaker: 2 };
    list.sort(function (a, b) {
      var ra = rank[profileFor(a.identity).role] === undefined ? 3 : rank[profileFor(a.identity).role];
      var rb = rank[profileFor(b.identity).role] === undefined ? 3 : rank[profileFor(b.identity).role];
      return ra - rb;
    });
    return list;
  }

  function placeholderList() {
    return [
      { identity: "p1", fallbackName: "Host", speaking: true, hasAudio: true, placeholder: true },
      { identity: "p2", fallbackName: "Guest", speaking: false, hasAudio: true, placeholder: true },
      { identity: "p3", fallbackName: "Guest", speaking: false, hasAudio: true, muted: true, placeholder: true },
      { identity: "p4", fallbackName: "Listener", speaking: false, hasAudio: false, placeholder: true },
      { identity: "p5", fallbackName: "Listener", speaking: false, hasAudio: false, placeholder: true },
    ];
  }

  function render() {
    var list = combinedList();
    if (PREVIEW && !list.length) list = placeholderList();

    var layout = CFG.layout || "speaker";
    var heroEl = $("sk-hero");
    var rowEl = $("sk-row");
    var audEl = $("sk-audience");

    var speakers = list.filter(function (p) {
      return p.hasAudio;
    });
    var listeners = list.filter(function (p) {
      return !p.hasAudio;
    });
    $("sk-listener-count").textContent = String(listeners.length);

    if (!list.length) {
      heroEl.innerHTML = "";
      rowEl.innerHTML = '<div class="sk-empty">Waiting for speakers</div>';
      audEl.innerHTML = "";
      return;
    }

    if (layout === "grid") {
      heroEl.innerHTML = "";
      var gridList = speakers.length ? speakers : list;
      rowEl.innerHTML = gridList
        .map(function (p) {
          return tileHtml(p, false);
        })
        .join("");
      audEl.innerHTML = speakers.length ? audienceHtml(listeners) : "";
      return;
    }

    heroIdentity = pickHero(speakers.length ? speakers : list);
    var hero = null;
    for (var i = 0; i < list.length; i++) {
      if (list[i].identity === heroIdentity) hero = list[i];
    }
    heroEl.innerHTML = hero ? tileHtml(hero, true) : "";

    rowEl.innerHTML = speakers
      .filter(function (p) {
        return p.identity !== heroIdentity;
      })
      .map(function (p) {
        return tileHtml(p, false);
      })
      .join("");

    audEl.innerHTML = audienceHtml(
      listeners.filter(function (p) {
        return p.identity !== heroIdentity;
      })
    );
  }

  function upsert(identity, fallbackName) {
    if (!participants[identity]) {
      participants[identity] = {
        identity: identity,
        fallbackName: fallbackName,
        speaking: false,
        muted: false,
        hasAudio: false,
      };
      if (!directory[identity]) refreshDirectory();
    }
    return participants[identity];
  }

  // ── Level metering ────────────────────────────────────────────
  //
  // The stage used to animate from speaker-change events, plus an 800ms hold
  // here to stop the ring strobing between words. Both delays are invisible
  // to people in the room, who never see this page, but the viewer hears the
  // voice and the audio and the animation are encoded from the SAME page, so
  // the lag went out on air.
  //
  // Reading the audio directly removes both delays: the analyser sees the
  // waveform we are already playing, so it reacts in a frame. The events stay
  // as the fallback for any track we could not analyse, and for browsers with
  // no AudioContext.
  var audioCtx = null;
  var meters = {}; // identity -> { source, analyser, freq, time }
  var levelFrame = null;

  // Hysteresis, so a voice trailing off does not chatter the ring on and off
  // around a single threshold.
  var SPEAK_ON = 0.05;
  var SPEAK_OFF = 0.025;
  // Short enough to track a pause, long enough to ride through the gap
  // between words. The old value was 800ms and looked like lag.
  var SPEAK_RELEASE_MS = 260;

  function ensureAudioCtx() {
    if (audioCtx) return audioCtx;
    var Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return null;
    try {
      audioCtx = new Ctx();
    } catch (e) {
      debug("audiocontext failed: " + e.message);
      return null;
    }
    return audioCtx;
  }

  function meter(identity, stream) {
    var ctx = ensureAudioCtx();
    if (!ctx) return;
    try {
      var source = ctx.createMediaStreamSource(stream);
      var analyser = ctx.createAnalyser();
      analyser.fftSize = 512;
      // Some smoothing on the bars; the speaking decision does its own.
      analyser.smoothingTimeConstant = 0.6;
      // Deliberately NOT connected to the destination: the <audio> element is
      // already playing this track, and connecting here would play it twice.
      source.connect(analyser);
      meters[identity] = {
        source: source,
        analyser: analyser,
        freq: new Uint8Array(analyser.frequencyBinCount),
        time: new Uint8Array(analyser.fftSize),
      };
      document.body.classList.add("sk-levels");
      if (!levelFrame) levelFrame = requestAnimationFrame(readLevels);
      debug("metering " + identity);
    } catch (e) {
      debug("meter failed for " + identity + ": " + e.message);
    }
  }

  function unmeter(identity) {
    var m = meters[identity];
    if (!m) return;
    try {
      m.source.disconnect();
      m.analyser.disconnect();
    } catch (e) {
      // Already torn down with the track.
    }
    delete meters[identity];
    if (!Object.keys(meters).length) document.body.classList.remove("sk-levels");
  }

  function readLevels() {
    levelFrame = requestAnimationFrame(readLevels);

    var wave = document.querySelector(".sk-hero .sk-wave");
    var bars = wave ? wave.children : null;

    Object.keys(meters).forEach(function (identity) {
      var m = meters[identity];
      var p = participants[identity];
      if (!p) return;

      m.analyser.getByteTimeDomainData(m.time);
      var sum = 0;
      for (var i = 0; i < m.time.length; i++) {
        var v = (m.time[i] - 128) / 128;
        sum += v * v;
      }
      var rms = Math.sqrt(sum / m.time.length);

      var speaking = p.speaking ? rms > SPEAK_OFF : rms > SPEAK_ON;
      if (speaking) {
        clearTimeout(speakerClearTimers[identity]);
        speakerClearTimers[identity] = null;
        if (!p.speaking) {
          p.speaking = true;
          render();
        }
      } else if (p.speaking && !speakerClearTimers[identity]) {
        speakerClearTimers[identity] = setTimeout(function () {
          speakerClearTimers[identity] = null;
          p.speaking = false;
          render();
        }, SPEAK_RELEASE_MS);
      }

      // The bars belong to the hero, so only the hero's track drives them.
      if (!bars || !bars.length || identity !== heroIdentity) return;
      m.analyser.getByteFrequencyData(m.freq);
      // Voice lives low in the spectrum, so spread the bars across the bottom
      // third of the bins rather than the whole range, where the top half
      // would sit dead and the wave would look half broken.
      var span = Math.max(1, Math.floor(m.freq.length / 3 / bars.length));
      for (var b = 0; b < bars.length; b++) {
        var total = 0;
        for (var k = 0; k < span; k++) total += m.freq[b * span + k] || 0;
        var level = total / span / 255;
        bars[b].style.height = Math.max(14, Math.min(100, level * 165)) + "%";
      }
    });
  }

  function setSpeaking(identity, speaking) {
    // A metered track is the better authority: it is the audio itself,
    // arriving a frame later instead of a detection interval later.
    if (meters[identity]) return;
    var p = participants[identity];
    if (!p) return;
    clearTimeout(speakerClearTimers[identity]);
    if (speaking) {
      if (!p.speaking) {
        p.speaking = true;
        render();
      }
    } else {
      speakerClearTimers[identity] = setTimeout(function () {
        p.speaking = false;
        render();
      }, 800);
    }
  }

  function attachAudio(identity, track) {
    detachAudio(identity);
    var stream = new MediaStream([track.mediaStreamTrack]);
    var el = document.createElement("audio");
    el.autoplay = true;
    document.body.appendChild(el);
    el.srcObject = stream;
    el.play().catch(function () {});
    audioElements[identity] = el;
    // Same stream, read rather than played, so the stage animates from the
    // audio instead of from speaker events.
    meter(identity, stream);
  }

  function detachAudio(identity) {
    unmeter(identity);
    var el = audioElements[identity];
    if (el) {
      el.srcObject = null;
      el.remove();
      delete audioElements[identity];
    }
  }

  function signalStart() {
    if (startSignalSent) return;
    startSignalSent = true;
    // Console signal that the stage is up and ready to be captured.
    console.log("START_RECORDING");
  }

  function syncRoom(room, LK) {
    room.remoteParticipants.forEach(function (participant) {
      var p = upsert(participant.identity, participant.name);
      participant.audioTrackPublications.forEach(function (pub) {
        if (pub.track) {
          if (!audioElements[participant.identity]) attachAudio(participant.identity, pub.track);
          p.hasAudio = true;
        }
        p.muted = pub.isMuted;
      });
    });
    render();
  }

  // ?debug=1 narrates the connection handshake on the page. Off by default,
  // because this text would otherwise go out on air; on, it is the only way
  // to see why a browser source is silent, since a switcher has no console.
  var DEBUG = /[?&]debug=1\b/.test(location.search);
  function debug(message) {
    if (!DEBUG) return;
    var el = document.getElementById("sk-debug");
    if (!el) {
      el = document.createElement("div");
      el.id = "sk-debug";
      el.style.cssText =
        "position:fixed;left:0;bottom:0;z-index:9999;max-width:100%;padding:6px 10px;" +
        "background:rgba(0,0,0,.75);color:#0f0;font:12px monospace;white-space:pre-wrap";
      document.body.appendChild(el);
    }
    el.textContent += (el.textContent ? "\n" : "") + message;
  }

  function connect(LK) {
    debug(
      "sdk=" + (LK ? "loaded" : "MISSING") +
      " url=" + (LIVEKIT_URL || "MISSING") +
      " token=" + (LIVEKIT_TOKEN ? "present" : "MISSING")
    );
    if (!LK || !LIVEKIT_URL || !LIVEKIT_TOKEN) {
      setStatus(PREVIEW ? "" : "No LiveKit connection");
      signalStart();
      return;
    }

    var room = new LK.Room({ adaptiveStream: false, dynacast: false });

    room.on(LK.RoomEvent.ParticipantConnected, function (participant) {
      upsert(participant.identity, participant.name || participant.identity);
      render();
    });

    room.on(LK.RoomEvent.ParticipantDisconnected, function (participant) {
      detachAudio(participant.identity);
      delete participants[participant.identity];
      render();
    });

    room.on(LK.RoomEvent.TrackSubscribed, function (track, _pub, participant) {
      debug("track " + track.kind + " from " + participant.identity);
      if (track.kind === "audio") {
        attachAudio(participant.identity, track);
        upsert(participant.identity, participant.name).hasAudio = true;
        render();
      }
    });

    room.on(LK.RoomEvent.TrackUnsubscribed, function (track, _pub, participant) {
      if (track.kind === "audio") {
        detachAudio(participant.identity);
        var p = participants[participant.identity];
        if (p) p.hasAudio = false;
        render();
      }
    });

    room.on(LK.RoomEvent.TrackMuted, function (_pub, participant) {
      var p = participants[participant.identity];
      if (p) p.muted = true;
      render();
    });

    room.on(LK.RoomEvent.TrackUnmuted, function (_pub, participant) {
      var p = participants[participant.identity];
      if (p) p.muted = false;
      render();
    });

    // Browsers refuse to start audio without a user gesture, and the page has
    // no one to click it. A capture browser runs with autoplay allowed, so
    // this only ever bites a plain tab (the admin Preview), where it used to
    // fail silently: video-less stage, everything moving, no sound, no clue.
    // startAudio() is the unblock, and any click on the page satisfies the
    // gesture requirement.
    room.on(LK.RoomEvent.AudioPlaybackStatusChanged, function () {
      if (room.canPlaybackAudio) {
        setStatus("");
        return;
      }
      setStatus("Audio blocked. Click the page to start it.");

      // A click is the reliable unblock, but nothing can click a browser
      // source, so keep asking for a while as well: playback can become
      // allowed later, and a retry then recovers without anyone touching the
      // page.
      var tries = 0;
      var retry = setInterval(function () {
        if (room.canPlaybackAudio || ++tries > 10) {
          clearInterval(retry);
          return;
        }
        room.startAudio().catch(function () {});
        if (audioCtx && audioCtx.state === "suspended") {
          audioCtx.resume().catch(function () {});
        }
      }, 2000);

      document.addEventListener(
        "click",
        function () {
          room.startAudio().catch(function () {});
          if (audioCtx && audioCtx.state === "suspended") {
            audioCtx.resume().catch(function () {});
          }
        },
        { once: true }
      );
    });

    room.on(LK.RoomEvent.ActiveSpeakersChanged, function (speakers) {
      var active = {};
      speakers.forEach(function (s) {
        active[s.identity] = true;
        setSpeaking(s.identity, true);
      });
      Object.keys(participants).forEach(function (identity) {
        if (!active[identity]) setSpeaking(identity, false);
      });
    });

    room.on(LK.RoomEvent.Reconnecting, function () {
      setStatus("Reconnecting");
    });
    room.on(LK.RoomEvent.Reconnected, function () {
      setStatus("");
      syncRoom(room, LK);
    });
    room.on(LK.RoomEvent.ConnectionStateChanged, function (state) {
      debug("connection " + state);
    });

    room.on(LK.RoomEvent.Disconnected, function () {
      // The room ended (Voice deletes empty rooms) or the egress is being
      // torn down. Clear the stage rather than showing ghosts.
      Object.keys(audioElements).forEach(detachAudio);
      participants = {};
      render();
      setStatus(PREVIEW ? "Disconnected" : "");
    });

    room
      .connect(LIVEKIT_URL, LIVEKIT_TOKEN, { autoSubscribe: true })
      .then(function () {
        var attempts = 0;
        function tryLoad() {
          syncRoom(room, LK);
          if (room.remoteParticipants.size > 0 || attempts >= 20) {
            signalStart();
          } else {
            attempts++;
            setTimeout(tryLoad, 500);
          }
        }
        tryLoad();
      })
      .catch(function (err) {
        setStatus("LiveKit connect failed: " + ((err && err.message) || err));
        signalStart();
      });
  }

  function loadSdk() {
    if (!boot.sdk_url) return Promise.resolve(null);
    return import(boot.sdk_url).catch(function (err) {
      setStatus("LiveKit client failed to load: " + ((err && err.message) || err));
      return null;
    });
  }

  refreshDirectory();
  // Mute and raised hands only reach the page through this feed (see
  // combinedList), so the interval is the delay before either shows on the
  // stream. Kept short enough to look responsive on air without making the
  // roster query hot.
  setInterval(refreshDirectory, DIRECTORY_INTERVAL_MS);
  if (FEATURES.chat_ticker) {
    refreshChat();
    setInterval(refreshChat, 10000);
    setInterval(rotateTicker, 6000);
  }
  startCountdown();
  if (!PREVIEW) startTimer();
  render();
  loadSdk().then(connect);
})();
