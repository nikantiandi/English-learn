(() => {
  "use strict";

  const state = {
    tab: "overview",
    authMode: "login",
    inviteCodeRequired: false,
    user: null,
    overview: null,
    vocabKind: "words",
    vocabSource: "all",
    vocabQuery: "",
    flashcardMode: false,
    wrongStatus: "active",
    episodes: [],
    currentEpisode: null,
    activeSentenceIdx: -1,
    loopSentence: false,
    studyMode: "bilingual", // bilingual | en | blind
    onlyStarred: false,
    speedIndex: 1,
    vocabReqSeq: 0,
    wrongReqSeq: 0,
    overviewReqSeq: 0,
    episodesReqSeq: 0,
  };

  const SPEEDS = [0.75, 1.0, 1.15, 1.25, 1.5];
  const MODES = ["bilingual", "en", "blind"];
  const MODE_LABELS = { bilingual: "中英", en: "英文", blind: "盲听" };
  const SOURCE_LABELS = { reading: "阅读", listening: "精听", practice: "练习" };
  const EXAM_LABELS = { english1: "英语一", english2: "英语二" };
  const SECTION_LABELS = {
    cloze: "完形",
    reading: "阅读",
    reading_a: "阅读",
    partB: "新题型",
    part_b: "新题型",
    reading_b: "新题型",
    new_type: "新题型",
    translation: "翻译",
    writing: "写作",
    writingA: "小作文",
    writing_a: "小作文",
    writingB: "大作文",
    writing_b: "大作文",
  };

  const $ = (sel) => document.querySelector(sel);
  const $$ = (sel) => Array.from(document.querySelectorAll(sel));

  function escapeHtml(raw) {
    return String(raw ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function renderSafeMarkdown(md) {
    const escaped = escapeHtml(md || "");
    const lines = escaped.split(/\r?\n/);
    let html = "";
    let inList = false;
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (!line) {
        if (inList) {
          html += "</ul>";
          inList = false;
        }
        continue;
      }
      const formatted = line
        .replace(/\*\*(.+?)\*\*/g, "<strong>$1</strong>")
        .replace(/`([^`]+)`/g, "<code>$1</code>");
      if (/^#{1,3}\s+/.test(line)) {
        if (inList) {
          html += "</ul>";
          inList = false;
        }
        html += `<h4>${formatted.replace(/^#{1,3}\s+/, "")}</h4>`;
      } else if (/^[-*]\s+/.test(line)) {
        if (!inList) {
          html += "<ul>";
          inList = true;
        }
        html += `<li>${formatted.replace(/^[-*]\s+/, "")}</li>`;
      } else {
        if (inList) {
          html += "</ul>";
          inList = false;
        }
        html += `<p>${formatted}</p>`;
      }
    }
    if (inList) html += "</ul>";
    return html || "<p>暂无讲解内容</p>";
  }

  function formatBytes(bytes) {
    if (!bytes || bytes <= 0) return "0 B";
    if (bytes < 1024) return `${bytes} B`;
    if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
    if (bytes < 1024 * 1024 * 1024) return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    return `${(bytes / (1024 * 1024 * 1024)).toFixed(2)} GB`;
  }

  function formatClock(sec) {
    const s = Math.max(0, Math.floor(sec || 0));
    const m = Math.floor(s / 60);
    const r = s % 60;
    return `${String(m).padStart(2, "0")}:${String(r).padStart(2, "0")}`;
  }

  function formatIsoLocal(iso) {
    if (!iso) return "尚未同步";
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return iso;
    return d.toLocaleString("zh-CN", {
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
    });
  }

  let toastTimer = null;
  function showToast(msg) {
    const el = $("#toast");
    el.textContent = msg;
    el.classList.remove("hidden");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.add("hidden"), 2400);
  }

  async function apiFetch(url, options = {}) {
    const resp = await fetch(url, { credentials: "same-origin", ...options });
    if (resp.status === 401) {
      showLogin();
      throw new Error("UNAUTHORIZED");
    }
    if (!resp.ok) {
      let detail = `请求失败 (${resp.status})`;
      try {
        const err = await resp.json();
        if (err && err.detail) detail = err.detail;
      } catch (_) {}
      throw new Error(detail);
    }
    return resp.json();
  }

  function applyTheme(theme) {
    document.documentElement.setAttribute("data-theme", theme);
    localStorage.setItem("el_cloud_theme", theme);
  }

  function initTheme() {
    const saved = localStorage.getItem("el_cloud_theme");
    if (saved === "dark" || saved === "light") {
      applyTheme(saved);
    } else if (window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches) {
      applyTheme("dark");
    }
  }

  function showLogin() {
    $("#app-shell").classList.add("hidden");
    $("#login-view").classList.remove("hidden");
    $("#username-input").focus();
  }

  function setAuthMode(mode) {
    state.authMode = mode;
    const isReg = mode === "register";
    $("#tab-auth-login").classList.toggle("active", !isReg);
    $("#tab-auth-register").classList.toggle("active", isReg);
    $("#display-name-wrap").classList.toggle("hidden", !isReg);
    $("#invite-code-wrap").classList.toggle("hidden", !isReg || !state.inviteCodeRequired);
    $("#login-btn").textContent = isReg ? "注册并进入" : "登录";
    $("#login-error").classList.add("hidden");
  }

  function syncTopbarHeightVar() {
    const bar = $(".topbar");
    if (!bar) return;
    const h = Math.ceil(bar.getBoundingClientRect().height);
    if (h > 0) {
      document.documentElement.style.setProperty("--topbar-height", `${h}px`);
    }
  }

  function showApp() {
    $("#login-view").classList.add("hidden");
    $("#app-shell").classList.remove("hidden");
    syncTopbarHeightVar();
  }

  function switchTab(tabName) {
    state.tab = tabName;
    $$(".nav-item").forEach((btn) => btn.classList.toggle("active", btn.dataset.tab === tabName));
    $$(".tab-panel").forEach((sec) => sec.classList.toggle("active", sec.id === `tab-${tabName}`));
    if (tabName === "overview") loadOverview();
    if (tabName === "vocab") loadVocab();
    if (tabName === "wrong") loadWrongBook();
    if (tabName === "listening") loadEpisodes();
  }

  // ------------------------------------------------------------------
  // 1. Overview
  // ------------------------------------------------------------------
  async function loadOverview() {
    const container = $("#tab-overview");
    const reqSeq = ++state.overviewReqSeq;
    try {
      const data = await apiFetch("/api/review/overview");
      if (reqSeq !== state.overviewReqSeq) return;
      state.overview = data;
      const syncText = data.backup
        ? `上次同步：${formatIsoLocal(data.backup.uploadedAt)} · 云端已用 ${formatBytes(data.storageUsageBytes)}`
        : `尚未收到电脑端备份 · 云端已用 ${formatBytes(data.storageUsageBytes)}`;
      $("#sync-subtitle").textContent = syncText;

      const listenedMin = Math.floor((data.listening.totalListenedSeconds || 0) / 60);
      const checkedDays = data.checkIns.days || {};

      // Build last 28 days calendar grid
      const today = new Date();
      let calCells = "";
      for (let i = 27; i >= 0; i--) {
        const d = new Date(today.getFullYear(), today.getMonth(), today.getDate() - i);
        const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
        const hit = Object.prototype.hasOwnProperty.call(checkedDays, key);
        calCells += `<div class="cal-cell ${hit ? "checked" : ""}" title="${key}">${d.getDate()}</div>`;
      }

      container.innerHTML = `
        <div class="stat-grid">
          <div class="stat-card">
            <div class="stat-label">累计打卡</div>
            <div class="stat-value">${data.checkIns.totalDays}<span class="stat-unit">天</span></div>
            <div class="stat-sub">最长连续 ${data.checkIns.longestStreak} 天</div>
          </div>
          <div class="stat-card">
            <div class="stat-label">累计精听</div>
            <div class="stat-value">${listenedMin}<span class="stat-unit">分钟</span></div>
            <div class="stat-sub">已推云端 ${data.listening.cloudEpisodeCount} 集</div>
          </div>
          <div class="stat-card">
            <div class="stat-label">积累本生词</div>
            <div class="stat-value">${data.reading.savedWordCount}<span class="stat-unit">词</span></div>
            <div class="stat-sub">短语与笔记 ${data.reading.annotationCount} 条</div>
          </div>
          <div class="stat-card">
            <div class="stat-label">待复习错题</div>
            <div class="stat-value">${data.practice.activeWrongCount}<span class="stat-unit">题</span></div>
            <div class="stat-sub">共提交练习 ${data.practice.submittedAttempts} 次</div>
          </div>
        </div>
        <div class="panel-card">
          <h3 class="panel-title">近 28 天学习打卡</h3>
          <div class="calendar-grid">${calCells}</div>
        </div>
        <div class="panel-card">
          <h3 class="panel-title">同步状态</h3>
          <div class="word-meta">
            ${data.hasBackup
              ? `最新备份导出于 ${escapeHtml(formatIsoLocal(data.backup.exportedAt))}，压缩包大小 ${formatBytes(data.backup.sizeBytes)}。`
              : "还没有从电脑端上传过学习数据。请打开 Windows 桌面端 → 档案页 → 云端同步 → 点击「上传到云端」。"}
          </div>
        </div>
      `;
    } catch (err) {
      if (err.message !== "UNAUTHORIZED") {
        container.innerHTML = `<div class="empty-state">加载概览失败：${escapeHtml(err.message)}</div>`;
      }
    }
  }

  // ------------------------------------------------------------------
  // 2. Vocabulary
  // ------------------------------------------------------------------
  async function loadVocab() {
    const listEl = $("#vocab-list");
    const reqSeq = ++state.vocabReqSeq;
    try {
      const qs = new URLSearchParams({
        q: state.vocabQuery,
        source_type: state.vocabSource,
      });
      const data = await apiFetch(`/api/review/vocabulary?${qs.toString()}`);
      if (reqSeq !== state.vocabReqSeq) return;

      if (state.vocabKind === "annotations") {
        const items = data.annotations || [];
        if (!items.length) {
          listEl.innerHTML = `<div class="empty-state">暂无匹配的短语或笔记</div>`;
          return;
        }
        listEl.innerHTML = items
          .map(
            (a) => `
            <article class="item-card">
              <div class="item-head">
                <div class="word-title">${escapeHtml(a.selectedText || "段落笔记")}</div>
                <span class="badge">${escapeHtml(a.kind)}</span>
              </div>
              ${a.meaning ? `<div class="word-body ${state.flashcardMode ? "masked" : ""}">${escapeHtml(a.meaning)}</div>` : ""}
              ${a.note ? `<div class="word-sentence">笔记：${escapeHtml(a.note)}</div>` : ""}
              <div class="word-meta">${escapeHtml(a.articleTitle || "")} · ${escapeHtml(formatIsoLocal(a.createdAt))}</div>
            </article>`
          )
          .join("");
      } else {
        const words = data.savedWords || [];
        if (!words.length) {
          listEl.innerHTML = `<div class="empty-state">暂无匹配的生词记录</div>`;
          return;
        }
        listEl.innerHTML = words
          .map(
            (w) => `
            <article class="item-card">
              <div class="item-head">
                <div>
                  <span class="word-title">${escapeHtml(w.lemma)}</span>
                  ${w.pronunciation ? `<span class="word-phonetic">${escapeHtml(w.pronunciation)}</span>` : ""}
                </div>
                <span class="badge accent">${escapeHtml(SOURCE_LABELS[w.sourceType] || w.sourceType)}</span>
              </div>
              <div class="word-body ${state.flashcardMode ? "masked" : ""}">
                <div>${escapeHtml(w.contextMeaning || w.definition)}</div>
                ${w.contextMeaning && w.definition && w.contextMeaning !== w.definition ? `<div class="word-meta">${escapeHtml(w.definition)}</div>` : ""}
                ${w.note ? `<div class="word-meta">笔记：${escapeHtml(w.note)}</div>` : ""}
              </div>
              ${w.sentence ? `<div class="word-sentence">${escapeHtml(w.sentence)}${w.sentenceTranslation ? `<div class="word-meta">${escapeHtml(w.sentenceTranslation)}</div>` : ""}</div>` : ""}
              <div class="word-meta">${escapeHtml(w.sourceTitle || "")} · ${escapeHtml(formatIsoLocal(w.createdAt))}</div>
            </article>`
          )
          .join("");
      }

      $$("#vocab-list .word-body.masked").forEach((el) => {
        el.setAttribute("role", "button");
        el.setAttribute("tabindex", "0");
        el.setAttribute("aria-label", "点击或按回车切换显示释义");
        const toggleMask = () => el.classList.toggle("masked");
        el.addEventListener("click", toggleMask);
        el.addEventListener("keydown", (e) => {
          if (e.key === "Enter" || e.key === " ") {
            e.preventDefault();
            toggleMask();
          }
        });
      });
    } catch (err) {
      if (reqSeq !== state.vocabReqSeq) return;
      if (err.message !== "UNAUTHORIZED") {
        listEl.innerHTML = `<div class="empty-state">加载生词本失败：${escapeHtml(err.message)}</div>`;
      }
    }
  }

  // ------------------------------------------------------------------
  // 3. Wrong Book
  // ------------------------------------------------------------------
  async function loadWrongBook() {
    const listEl = $("#wrong-list");
    const reqSeq = ++state.wrongReqSeq;
    try {
      const qs = new URLSearchParams({ status: state.wrongStatus });
      const data = await apiFetch(`/api/review/wrong-book?${qs.toString()}`);
      if (reqSeq !== state.wrongReqSeq) return;
      const items = data.items || [];
      if (!items.length) {
        listEl.innerHTML = `<div class="empty-state">当前筛选下暂无错题</div>`;
        return;
      }
      listEl.innerHTML = items
        .map((item, idx) => {
          const exam = EXAM_LABELS[item.examType] || item.examType || "考研英语";
          const section = SECTION_LABELS[item.sectionKind] || item.sectionKind || "";
          const title = `${item.year || ""} ${exam} · ${section} 第 ${item.questionNumber || "?"} 题`;
          const hasExp = item.explanations && item.explanations.length > 0;
          const expHtml = hasExp
            ? `<div id="exp-${idx}" class="md-box hidden">${renderSafeMarkdown(item.explanations[0].contentMarkdown)}</div>`
            : "";
          return `
            <article class="item-card">
              <div class="item-head">
                <div class="word-title" style="font-size:15.5px">${escapeHtml(title)}</div>
                <span class="badge ${item.status === "active" ? "accent" : ""}">错 ${item.wrongCount} 次</span>
              </div>
              <div class="word-meta">题号标识：${escapeHtml(item.questionKey)} ${item.lastWrongAnswer ? `· 上次作答：${escapeHtml(item.lastWrongAnswer)}` : ""}</div>
              ${item.userNote ? `<div class="word-sentence">笔记：${escapeHtml(item.userNote)}</div>` : ""}
              ${hasExp ? `<div style="margin-top:8px"><button class="chip" data-toggle-exp="exp-${idx}">查看 AI 讲解</button></div>${expHtml}` : `<div class="word-meta">暂无已缓存的 AI 讲解</div>`}
            </article>`;
        })
        .join("");

      $$("[data-toggle-exp]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const target = $(`#${btn.dataset.toggleExp}`);
          const willShow = target.classList.contains("hidden");
          target.classList.toggle("hidden", !willShow);
          btn.textContent = willShow ? "收起 AI 讲解" : "查看 AI 讲解";
        });
      });
    } catch (err) {
      if (err.message !== "UNAUTHORIZED") {
        listEl.innerHTML = `<div class="empty-state">加载错题本失败：${escapeHtml(err.message)}</div>`;
      }
    }
  }

  // ------------------------------------------------------------------
  // 4. Listening Episodes & Synced Player
  // ------------------------------------------------------------------
  async function loadEpisodes() {
    if (state.currentEpisode) return;
    const listEl = $("#episodes-list");
    const reqSeq = ++state.episodesReqSeq;
    try {
      const data = await apiFetch("/api/episodes");
      if (reqSeq !== state.episodesReqSeq) return;
      state.episodes = data.episodes || [];
      if (!state.episodes.length) {
        listEl.innerHTML = `<div class="empty-state">云端还没有推送精听素材。<br/>请在电脑端打开任意精听集，点击顶部「推送手机」按钮。</div>`;
        return;
      }
      listEl.innerHTML = state.episodes
        .map(
          (ep) => `
          <article class="item-card">
            <div class="item-head">
              <div class="word-title" style="font-size:15.5px">${escapeHtml(ep.title)}</div>
              <span class="badge">${formatBytes(ep.audioSizeBytes)}</span>
            </div>
            <div class="word-meta">${escapeHtml(ep.series)} · ${ep.sentenceCount} 句 · ${formatClock(ep.duration)} · 推送于 ${escapeHtml(formatIsoLocal(ep.pushedAt))}</div>
            <div class="chip-row" style="margin-top:10px">
              <button class="chip active" data-open-ep="${escapeHtml(ep.id)}">开始精听</button>
              ${ep.isDemo ? '<span class="badge accent">公共示例</span>' : `<button class="chip danger" data-del-ep="${escapeHtml(ep.id)}">从云端删除</button>`}
            </div>
          </article>`
        )
        .join("");

      $$("[data-open-ep]").forEach((btn) =>
        btn.addEventListener("click", () => openEpisodePlayer(btn.dataset.openEp))
      );
      $$("[data-del-ep]").forEach((btn) =>
        btn.addEventListener("click", () => deleteEpisode(btn.dataset.delEp))
      );
    } catch (err) {
      if (err.message !== "UNAUTHORIZED") {
        listEl.innerHTML = `<div class="empty-state">加载精听列表失败：${escapeHtml(err.message)}</div>`;
      }
    }
  }

  async function deleteEpisode(id) {
    if (!window.confirm("确定从云端删除这一集精听以释放服务器空间吗？（不影响电脑本地文件）")) {
      return;
    }
    try {
      await apiFetch(`/api/episodes/${encodeURIComponent(id)}`, { method: "DELETE" });
      showToast("已从云端删除");
      loadEpisodes();
    } catch (err) {
      if (err.message !== "UNAUTHORIZED") showToast(err.message);
    }
  }

  async function openEpisodePlayer(id) {
    try {
      const ep = await apiFetch(`/api/episodes/${encodeURIComponent(id)}`);
      state.currentEpisode = ep;
      state.activeSentenceIdx = -1;
      state.onlyStarred = false;
      $("#episodes-list-view").classList.add("hidden");
      $("#episode-player-view").classList.remove("hidden");
      $("#player-title").textContent = ep.title;

      const starBtn = $("#btn-star-only");
      const hasStars = Array.isArray(ep.starredIndices) && ep.starredIndices.length > 0;
      starBtn.classList.toggle("hidden", !hasStars);
      starBtn.classList.remove("active");

      const audio = $("#audio-el");
      audio.src = ep.audioUrl;
      audio.playbackRate = SPEEDS[state.speedIndex];
      renderSentences();
    } catch (err) {
      if (err.message !== "UNAUTHORIZED") showToast(err.message);
    }
  }

  function closeEpisodePlayer() {
    const audio = $("#audio-el");
    audio.pause();
    audio.removeAttribute("src");
    audio.load();
    state.currentEpisode = null;
    $("#episode-player-view").classList.add("hidden");
    $("#episodes-list-view").classList.remove("hidden");
    loadEpisodes();
  }

  function renderSentences() {
    const ep = state.currentEpisode;
    if (!ep) return;
    const starSet = new Set(ep.starredIndices || []);
    const listEl = $("#sentences-list");
    const sentences = ep.sentences || [];
    const html = sentences
      .map((s, idx) => {
        const starred = starSet.has(idx);
        if (state.onlyStarred && !starred) return "";
        const isBlind = state.studyMode === "blind";
        const showZh = state.studyMode === "bilingual" && s.zh;
        return `
          <div class="sent-row ${idx === state.activeSentenceIdx ? "active" : ""}" data-sent-idx="${idx}" role="button" tabindex="0"${idx === state.activeSentenceIdx ? ' aria-current="true"' : ""}>
            <div class="sent-idx">
              <span>#${s.index} · ${formatClock(s.start)}</span>
              ${starred ? '<span class="star-mark">★ 难句</span>' : ""}
            </div>
            <div class="sent-en ${isBlind ? "sent-hidden" : ""}">${isBlind ? "（盲听模式 · 点击播放该句）" : escapeHtml(s.text)}</div>
            ${showZh ? `<div class="sent-zh">${escapeHtml(s.zh)}</div>` : ""}
          </div>`;
      })
      .join("");
    listEl.innerHTML = html || `<div class="empty-state">没有可显示的句子</div>`;
    $$(".sent-row").forEach((row) => {
      const activate = () => {
        const idx = Number(row.dataset.sentIdx);
        jumpToSentence(idx, true);
      };
      row.addEventListener("click", activate);
      row.addEventListener("keydown", (e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          activate();
        }
      });
    });
  }

  function jumpToSentence(idx, autoPlay = true) {
    const ep = state.currentEpisode;
    if (!ep || !ep.sentences[idx]) return;
    const audio = $("#audio-el");
    const target = ep.sentences[idx];
    audio.currentTime = Math.max(0, target.start);
    setActiveSentence(idx, false);
    if (autoPlay) audio.play().catch(() => {});
  }

  function findSentenceIndexAtTime(sentences, t) {
    let lo = 0;
    let hi = sentences.length - 1;
    let candidate = -1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      if (sentences[mid].start <= t) {
        candidate = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    if (candidate >= 0 && t < sentences[candidate].end) {
      return candidate;
    }
    return -1;
  }

  function setActiveSentence(idx, shouldScroll = true) {
    if (state.activeSentenceIdx === idx) return;
    const prevIdx = state.activeSentenceIdx;
    state.activeSentenceIdx = idx;
    if (prevIdx >= 0) {
      const prevEl = document.querySelector(`.sent-row[data-sent-idx="${prevIdx}"]`);
      if (prevEl) {
        prevEl.classList.remove("active");
        prevEl.removeAttribute("aria-current");
      }
    }
    if (idx >= 0) {
      const nextEl = document.querySelector(`.sent-row[data-sent-idx="${idx}"]`);
      if (nextEl) {
        nextEl.classList.add("active");
        nextEl.setAttribute("aria-current", "true");
        if (shouldScroll) {
          nextEl.scrollIntoView({ behavior: "smooth", block: "center" });
        }
      }
    }
  }

  function bindEvents() {
    $("#tab-auth-login").addEventListener("click", () => setAuthMode("login"));
    $("#tab-auth-register").addEventListener("click", () => setAuthMode("register"));

    $("#login-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      const btn = $("#login-btn");
      const errEl = $("#login-error");
      const username = $("#username-input").value.trim();
      const password = $("#password-input").value;
      const displayName = $("#display-name-input").value.trim();
      const inviteCode = $("#invite-code-input").value.trim();
      errEl.classList.add("hidden");
      btn.disabled = true;
      try {
        const isReg = state.authMode === "register";
        const url = isReg ? "/api/auth/register" : "/api/auth/login";
        const body = isReg
          ? { username, password, displayName, inviteCode, deviceName: "Web Browser" }
          : { username, password, deviceName: "Web Browser" };
        const resp = await fetch(url, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          credentials: "same-origin",
          body: JSON.stringify(body),
        });
        if (!resp.ok) {
          let detail = isReg ? "注册失败" : "登录失败";
          try {
            const j = await resp.json();
            if (j.detail) detail = j.detail;
          } catch (_) {}
          throw new Error(detail);
        }
        const data = await resp.json();
        state.user = data.user || null;
        $("#password-input").value = "";
        showApp();
        switchTab("overview");
      } catch (err) {
        errEl.textContent = err.message;
        errEl.classList.remove("hidden");
      } finally {
        btn.disabled = false;
      }
    });

    $("#btn-refresh").addEventListener("click", () => {
      switchTab(state.tab);
      showToast("已刷新");
    });

    $("#btn-theme").addEventListener("click", () => {
      const curr = document.documentElement.getAttribute("data-theme") === "dark" ? "dark" : "light";
      applyTheme(curr === "dark" ? "light" : "dark");
    });

    $("#btn-logout").addEventListener("click", async () => {
      const audio = $("#audio-el");
      if (audio) {
        audio.pause();
        audio.removeAttribute("src");
        audio.load();
      }
      state.currentEpisode = null;
      state.user = null;
      try {
        await fetch("/api/auth/logout", { method: "POST", credentials: "same-origin" });
      } catch (_) {
        showToast("已本地退出，云端登出请求未能送达");
      } finally {
        showLogin();
      }
    });

    window.addEventListener("resize", syncTopbarHeightVar);
    if (typeof ResizeObserver === "function" && $(".topbar")) {
      new ResizeObserver(syncTopbarHeightVar).observe($(".topbar"));
    }

    $$(".nav-item").forEach((btn) =>
      btn.addEventListener("click", () => {
        if (btn.dataset.tab !== "listening" && state.currentEpisode) {
          $("#audio-el").pause();
        }
        switchTab(btn.dataset.tab);
      })
    );

    // Vocab controls
    let searchTimer = null;
    $("#vocab-search").addEventListener("input", (e) => {
      state.vocabQuery = e.target.value;
      clearTimeout(searchTimer);
      searchTimer = setTimeout(loadVocab, 180);
    });

    $$("[data-vocab-kind]").forEach((btn) =>
      btn.addEventListener("click", () => {
        state.vocabKind = btn.dataset.vocabKind;
        $$("[data-vocab-kind]").forEach((b) => b.classList.toggle("active", b === btn));
        loadVocab();
      })
    );

    $$("[data-vocab-src]").forEach((btn) =>
      btn.addEventListener("click", () => {
        state.vocabSource = btn.dataset.vocabSrc;
        $$("[data-vocab-src]").forEach((b) => b.classList.toggle("active", b === btn));
        loadVocab();
      })
    );

    $("#btn-flashcard").addEventListener("click", (e) => {
      state.flashcardMode = !state.flashcardMode;
      e.target.classList.toggle("active", state.flashcardMode);
      e.target.textContent = `闪卡遮义：${state.flashcardMode ? "开" : "关"}`;
      loadVocab();
    });

    // Wrong book controls
    $$("[data-wrong-status]").forEach((btn) =>
      btn.addEventListener("click", () => {
        state.wrongStatus = btn.dataset.wrongStatus;
        $$("[data-wrong-status]").forEach((b) => b.classList.toggle("active", b === btn));
        loadWrongBook();
      })
    );

    // Player controls
    $("#btn-back-episodes").addEventListener("click", closeEpisodePlayer);
    $("#btn-prev-sent").addEventListener("click", () => {
      const nextIdx = Math.max(0, state.activeSentenceIdx - 1);
      jumpToSentence(nextIdx, true);
    });
    $("#btn-next-sent").addEventListener("click", () => {
      if (!state.currentEpisode) return;
      const maxIdx = state.currentEpisode.sentences.length - 1;
      const nextIdx = Math.min(maxIdx, state.activeSentenceIdx + 1);
      jumpToSentence(nextIdx, true);
    });
    $("#btn-loop-sent").addEventListener("click", (e) => {
      state.loopSentence = !state.loopSentence;
      e.target.classList.toggle("active", state.loopSentence);
      e.target.textContent = `单句循环：${state.loopSentence ? "开" : "关"}`;
    });
    $("#btn-mode-sent").addEventListener("click", (e) => {
      const next = (MODES.indexOf(state.studyMode) + 1) % MODES.length;
      state.studyMode = MODES[next];
      e.target.textContent = `模式：${MODE_LABELS[state.studyMode]}`;
      renderSentences();
    });
    $("#btn-speed-sent").addEventListener("click", (e) => {
      state.speedIndex = (state.speedIndex + 1) % SPEEDS.length;
      const rate = SPEEDS[state.speedIndex];
      $("#audio-el").playbackRate = rate;
      e.target.textContent = `${rate}x`;
    });
    $("#btn-star-only").addEventListener("click", (e) => {
      state.onlyStarred = !state.onlyStarred;
      e.target.classList.toggle("active", state.onlyStarred);
      renderSentences();
    });

    const audio = $("#audio-el");
    audio.addEventListener("timeupdate", () => {
      const ep = state.currentEpisode;
      if (!ep || !ep.sentences.length) return;
      const t = audio.currentTime;
      if (state.loopSentence && state.activeSentenceIdx >= 0) {
        const cur = ep.sentences[state.activeSentenceIdx];
        if (cur && t >= cur.end) {
          audio.currentTime = cur.start;
          return;
        }
      }
      const hit = findSentenceIndexAtTime(ep.sentences, t);
      if (hit >= 0) {
        setActiveSentence(hit, true);
      }
    });
  }

  async function bootstrap() {
    initTheme();
    bindEvents();
    try {
      const healthResp = await fetch("/api/health", { credentials: "same-origin" });
      if (healthResp.ok) {
        const h = await healthResp.json();
        state.inviteCodeRequired = Boolean(h.inviteCodeRequired);
        if (h.allowRegister === false) {
          $("#tab-auth-register").classList.add("hidden");
        }
      }
    } catch (_) {}
    setAuthMode("login");
    try {
      const resp = await fetch("/api/auth/me", { credentials: "same-origin" });
      if (resp.ok) {
        const me = await resp.json();
        state.user = me.user || null;
        showApp();
        switchTab("overview");
      } else {
        showLogin();
      }
    } catch (_) {
      showLogin();
    }
  }

  bootstrap();
})();
