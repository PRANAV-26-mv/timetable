// Smart Timetable AI — Dashboard view controller
const Dashboard = (() => {
  let latestData = null;
  let alertTimer = null;
  const ALERT_DEDUPE_KEY = "st_ai_browser_alerts_sent";

  function getSentAlertSet() {
    try { return new Set(JSON.parse(localStorage.getItem(ALERT_DEDUPE_KEY) || "[]")); } catch { return new Set(); }
  }
  function markAlertSent(key) {
    const s = getSentAlertSet();
    s.add(key);
    try { localStorage.setItem(ALERT_DEDUPE_KEY, JSON.stringify([...s].slice(-120))); } catch {}
  }

  function updateBrowserAlertBtn() {
    const btn = document.getElementById("enable-browser-alerts-btn");
    if (!btn) return;
    if (!("Notification" in window)) {
      btn.classList.add("hidden");
      return;
    }
    if (Notification.permission === "granted") {
      btn.textContent = "Class Alerts On ✓";
    } else if (Notification.permission === "denied") {
      btn.textContent = "Alerts Blocked";
    } else {
      btn.textContent = "Enable Class Alerts";
    }
  }

  function fireClassNotification(title, body, key) {
    if (getSentAlertSet().has(key)) return;
    markAlertSent(key);
    showToast(`${title} — ${body}`, "info");
    if ("Notification" in window && Notification.permission === "granted") {
      try {
        new Notification(title, {
          body,
          icon: "/assets/favicon.svg",
          tag: key,
        });
      } catch { /* ignore notification restrictions */ }
    }
  }

  function checkUpcomingClassAlerts() {
    if (!latestData || !latestData.today || !Array.isArray(latestData.today.classes)) return;
    const nowIST = new Date(new Date().toLocaleString("en-US", { timeZone: "Asia/Kolkata" }));
    const nowMin = nowIST.getHours() * 60 + nowIST.getMinutes();
    const todayDate = latestData.today.date || todayISTISO();

    for (const c of latestData.today.classes) {
      if (c.is_free || !c.start_time) continue;
      const [h, m] = c.start_time.split(":").map((n) => parseInt(n, 10));
      if (Number.isNaN(h) || Number.isNaN(m)) continue;
      const diff = (h * 60 + m) - nowMin;
      const room = c.classroom || "As assigned";
      if (diff === 10) {
        fireClassNotification(
          `Next class in 10 min: ${c.subject}`,
          `${c.start_display}–${c.end_display} · Room: ${room}`,
          `pre10:${todayDate}:${c.id}:${c.start_time}`
        );
      } else if (diff === 0) {
        fireClassNotification(
          `Class Starting Now: ${c.subject}`,
          `${c.start_display}–${c.end_display} · Room: ${room}${c.faculty ? " · " + c.faculty : ""}`,
          `start:${todayDate}:${c.id}:${c.start_time}`
        );
      }
    }
  }

  function startAlertWatcher() {
    updateBrowserAlertBtn();
    const btn = document.getElementById("enable-browser-alerts-btn");
    if (btn && !btn.dataset.wired) {
      btn.dataset.wired = "1";
      btn.addEventListener("click", async () => {
        if (!("Notification" in window)) {
          showToast("Your browser does not support desktop notifications.", "error");
          return;
        }
        const perm = await Notification.requestPermission();
        updateBrowserAlertBtn();
        if (perm === "granted") {
          showToast("Live class alerts enabled for this browser!", "success");
          try {
            new Notification("Smart Timetable AI", {
              body: "You'll be alerted 10 minutes before and right when each class starts.",
              icon: "/assets/favicon.svg",
            });
          } catch {}
        } else {
          showToast("Browser notifications were denied.", "error");
        }
      });
    }
    if (!alertTimer) {
      alertTimer = setInterval(checkUpcomingClassAlerts, 30000);
    }
    checkUpcomingClassAlerts();
  }

  function renderNextClass(nextCls) {
    const badge = document.getElementById("next-class-badge");
    const countdown = document.getElementById("next-class-countdown");
    const body = document.getElementById("next-class-body");

    if (!nextCls) {
      badge.className = "badge badge-neutral";
      badge.textContent = "All Clear";
      countdown.textContent = "";
      body.innerHTML = `
        <h2>No remaining classes today</h2>
        <p>You’re done for the day. Check Tomorrow’s schedule or relax.</p>
      `;
      return;
    }

    if (nextCls.state === "ongoing") {
      badge.className = "badge badge-green";
      badge.textContent = "In Progress";
      countdown.textContent = `${nextCls.minutes_remaining} min remaining`;
    } else {
      const hrs = Math.floor(nextCls.minutes_until / 60);
      const mins = nextCls.minutes_until % 60;
      badge.className = "badge badge-blue";
      badge.textContent = "Up Next";
      countdown.textContent = hrs > 0 ? `Starts in ${hrs}h ${mins}m` : `Starts in ${mins} min`;
    }

    body.innerHTML = `
      <h2>${escHtml(nextCls.subject)}${nextCls.subject_code ? ` <span class="muted-text" style="font-weight:500;">(${escHtml(nextCls.subject_code)})</span>` : ""}</h2>
      <div class="next-meta-row">
        <span>🕒 ${escHtml(nextCls.start_display)} – ${escHtml(nextCls.end_display)}</span>
        <span>🏫 ${escHtml(nextCls.classroom || "As assigned")}</span>
        ${nextCls.faculty ? `<span>👨‍🏫 ${escHtml(nextCls.faculty)}</span>` : ""}
      </div>
    `;
  }

  function renderToday(today) {
    document.getElementById("today-status-badge").textContent = today.effective_day || today.day_name;
    const banner = document.getElementById("today-banner");
    const timeline = document.getElementById("today-timeline");

    if (today.is_holiday && !today.is_special_working_day) {
      banner.classList.remove("hidden");
      banner.textContent = `Holiday: ${today.holiday_title || "No scheduled classes today."}`;
    } else if (today.is_special_working_day) {
      banner.classList.remove("hidden");
      banner.textContent = `Special Working Day — Following ${today.effective_day} timetable${today.special_note ? ` (${today.special_note})` : ""}.`;
    } else {
      banner.classList.add("hidden");
    }

    if (!today.classes || today.classes.length === 0) {
      timeline.innerHTML = `
        <div class="empty-state-visual">
          <img src="/assets/images/empty_day.webp" alt="Calm desk — no classes today" width="720" height="540" loading="lazy" fetchpriority="low">
          <p>No classes scheduled today. Enjoy your day!</p>
        </div>
      `;
      return;
    }

    timeline.innerHTML = today.classes
      .map((c) => {
        const typeBadge = c.status === "rescheduled"
          ? `<span class="badge badge-amber">Rescheduled</span>`
          : c.status === "added"
          ? `<span class="badge badge-green">Extra</span>`
          : c.class_type === "lab"
          ? `<span class="badge badge-blue">Lab</span>`
          : `<span class="badge badge-neutral">${escHtml(c.class_type || "Lecture")}</span>`;

        return `
          <div class="timeline-item">
            <div class="tl-time">${escHtml(c.start_display)}<br><span class="muted-text" style="font-weight:400;">${escHtml(c.end_display)}</span></div>
            <div>
              <div class="tl-subject">${escHtml(c.subject)}${c.subject_code ? ` <span class="muted-text" style="font-weight:400;">· ${escHtml(c.subject_code)}</span>` : ""}</div>
              <div class="tl-meta">🏫 ${escHtml(c.classroom || "As assigned")}${c.faculty ? ` &nbsp;·&nbsp; 👨‍🏫 ${escHtml(c.faculty)}` : ""}</div>
            </div>
            <div>${typeBadge}</div>
          </div>
        `;
      })
      .join("");
  }

  function renderTomorrow(tmr) {
    document.getElementById("tomorrow-day-badge").textContent = tmr.day_name || "—";
    const list = document.getElementById("tomorrow-list");
    if (tmr.is_holiday && !tmr.is_special_working_day) {
      list.innerHTML = `<div class="compact-item"><strong>Holiday</strong><span>${escHtml(tmr.holiday_title || "No classes")}</span></div>`;
      return;
    }
    if (!tmr.classes || tmr.classes.length === 0) {
      list.innerHTML = `<div class="empty-inline" style="padding:18px 8px;">No classes scheduled tomorrow.</div>`;
      return;
    }
    list.innerHTML = tmr.classes
      .slice(0, 6)
      .map(
        (c) => `
        <div class="compact-item">
          <strong>${escHtml(c.subject)}</strong>
          <span>${escHtml(c.start_display)} – ${escHtml(c.end_display)} · ${escHtml(c.classroom || "As assigned")}</span>
        </div>
      `
      )
      .join("");
  }

  function renderFreePeriods(slots) {
    const el = document.getElementById("free-periods-list");
    if (!slots || slots.length === 0) {
      el.innerHTML = `<div class="empty-inline" style="padding:18px 8px;">No breaks or gaps detected today.</div>`;
      return;
    }
    el.innerHTML = slots
      .map(
        (s) => `
        <div class="compact-item">
          <strong>${escHtml(s.label || "Free Period")}</strong>
          <span>${escHtml(s.start_display || fmtTime12(s.start_time))} – ${escHtml(s.end_display || fmtTime12(s.end_time))} (${s.duration_minutes} min)</span>
        </div>
      `
      )
      .join("");
  }

  function renderSubjects(subjects) {
    const grid = document.getElementById("subjects-grid");
    document.getElementById("subjects-count-label").textContent = `${subjects.length} course(s)`;
    if (!subjects.length) {
      grid.innerHTML = `<div class="empty-inline">Upload a timetable to view your subject-wise schedule.</div>`;
      return;
    }
    grid.innerHTML = subjects
      .map((s) => {
        const dayChips = [...new Set(s.sessions.map((x) => x.day.slice(0, 3)))]
          .map((d) => `<span class="badge badge-neutral">${escHtml(d)}</span>`)
          .join("");
        return `
          <div class="subject-card">
            <h4>${escHtml(s.subject)}</h4>
            <div class="subject-meta">
              ${s.subject_code ? `${escHtml(s.subject_code)} · ` : ""}${s.weekly_count} session(s)/wk
              ${s.faculty ? `<br>👨‍🏫 ${escHtml(s.faculty)}` : ""}
            </div>
            <div class="subject-days">${dayChips}</div>
          </div>
        `;
      })
      .join("");
  }

  const DISMISSED_ANN_KEY = "st_ai_dismissed_announcements";

  function getDismissedAnns() {
    try { return new Set(JSON.parse(localStorage.getItem(DISMISSED_ANN_KEY) || "[]")); } catch { return new Set(); }
  }
  function saveDismissedAnn(id) {
    const s = getDismissedAnns();
    s.add(Number(id));
    try { localStorage.setItem(DISMISSED_ANN_KEY, JSON.stringify([...s].slice(-100))); } catch {}
  }

  async function loadAnnouncements() {
    const box = document.getElementById("dashboard-announcements");
    if (!box) return;
    try {
      const allItems = await API.get("/api/notifications/announcements");
      const dismissed = getDismissedAnns();
      const items = allItems.filter((a) => !dismissed.has(Number(a.id)));
      if (!items.length) {
        box.innerHTML = "";
        box.classList.add("hidden");
        return;
      }
      const user = App.getUser();
      const isSuper = Boolean(user && user.is_super_admin);
      box.classList.remove("hidden");
      box.innerHTML = items.slice(0, 3).map((a) => `
        <div class="glass-card" style="padding:14px 18px;margin-bottom:8px;border-left:4px solid var(--accent);display:flex;justify-content:space-between;align-items:flex-start;gap:12px;">
          <div>
            <strong>📢 ${escHtml(a.title)}</strong>
            <div class="muted-text" style="margin-top:2px;">${escHtml(a.message)}</div>
          </div>
          <div style="display:flex;gap:6px;flex-shrink:0;">
            ${isSuper ? `<button type="button" class="btn btn-danger" style="padding:4px 9px;font-size:0.74rem;" data-del-ann="${a.id}" title="Delete for everyone">Delete</button>` : ""}
            <button type="button" class="icon-btn icon-sm" data-dismiss-ann="${a.id}" aria-label="Dismiss announcement" title="Dismiss">✕</button>
          </div>
        </div>
      `).join("");
      box.querySelectorAll("[data-dismiss-ann]").forEach((btn) =>
        btn.addEventListener("click", () => {
          saveDismissedAnn(btn.dataset.dismissAnn);
          loadAnnouncements();
        })
      );
      box.querySelectorAll("[data-del-ann]").forEach((btn) =>
        btn.addEventListener("click", async () => {
          try {
            await API.del(`/api/admin/announcements/${btn.dataset.delAnn}`);
            saveDismissedAnn(btn.dataset.delAnn);
            showToast("Announcement removed for everyone.", "success");
            loadAnnouncements();
          } catch (err) {
            showToast(err.message, "error");
          }
        })
      );
    } catch {
      box.classList.add("hidden");
    }
  }

  async function showMeal(mealType) {
    const daySel = document.getElementById("mess-day-select");
    const resEl = document.getElementById("mess-menu-result");
    if (!daySel || !resEl) return;
    document.querySelectorAll("[data-meal-btn]").forEach((b) =>
      b.className = b.dataset.mealBtn === mealType ? "btn btn-primary" : "btn btn-glass"
    );
    resEl.innerHTML = `<div class="muted-text">Loading ${mealType}…</div>`;
    try {
      const data = await API.get(`/api/mess-menu?day=${encodeURIComponent(daySel.value)}&meal_type=${encodeURIComponent(mealType)}`);
      const m = (data.meals || [])[0];
      if (!m) {
        resEl.innerHTML = `<div class="muted-text">No ${escHtml(mealType)} menu uploaded for ${escHtml(data.day)}.</div>`;
        return;
      }
      const items = (m.items || "").split(",").map((x) => x.trim()).filter(Boolean);
      resEl.innerHTML = `
        <div class="mess-menu-banner-card">
          <img src="/assets/images/mess_menu_banner.webp" alt="" width="960" height="540" loading="lazy" fetchpriority="low" class="mess-menu-banner-img">
          <div class="mess-menu-banner-scrim">
            <div class="mess-menu-banner-head">
              <strong style="text-transform:capitalize;">${escHtml(m.meal_type)} · ${escHtml(m.day)}</strong>
              ${m.timing ? `<span class="mess-timing-pill">${escHtml(m.timing)}</span>` : ""}
            </div>
            <div class="mess-dish-chips">
              ${items.map((it) => `<span class="mess-dish-pill">${escHtml(it)}</span>`).join("")}
            </div>
          </div>
        </div>
      `;
    } catch (err) {
      resEl.innerHTML = `<div class="muted-text">${escHtml(err.message)}</div>`;
    }
  }

  let latestMessItemCount = 0;

  function wireDashboardMessUpload() {
    const fileInput = document.getElementById("dash-mess-file-input");
    const firstBtn = document.getElementById("dash-mess-upload-first-btn");
    const compactBtn = document.getElementById("dash-compact-mess-upload-btn");
    if (!fileInput || fileInput.dataset.wired) return;
    fileInput.dataset.wired = "1";
    const openPicker = () => {
      fileInput.value = "";
      fileInput.click();
    };
    firstBtn?.addEventListener("click", openPicker);
    compactBtn?.addEventListener("click", openPicker);
    fileInput.addEventListener("change", async () => {
      const f = fileInput.files && fileInput.files[0];
      if (!f) return;
      const fd = new FormData();
      fd.append("file", f);
      try {
        showToast("Uploading mess menu…", "info");
        const res = await API.upload("/api/mess-menu/upload", fd);
        showToast(`Uploaded ${res.saved_count} meal slots from ${res.filename}!`, "success");
        await loadMessMenuWidget();
      } catch (err) {
        showToast(err.message || "Mess menu upload failed.", "error");
      }
    });
  }

  function syncCompactUploadBar(hasTT) {
    const user = App.getUser();
    const isSuperAdmin = !!(user && user.is_super_admin);
    const bar = document.getElementById("dashboard-compact-uploads");
    const ttPill = document.getElementById("dash-compact-tt-upload-btn");
    const messPill = document.getElementById("dash-compact-mess-upload-btn");
    const showTT = !!hasTT;
    const showMess = isSuperAdmin && latestMessItemCount > 0;
    if (ttPill) ttPill.classList.toggle("hidden", !showTT);
    if (messPill) messPill.classList.toggle("hidden", !showMess);
    if (bar) bar.classList.toggle("hidden", !(showTT || showMess));
  }

  async function loadMessMenuWidget() {
    wireDashboardMessUpload();
    const card = document.getElementById("dashboard-mess-menu");
    const firstCard = document.getElementById("dashboard-mess-upload-first");
    if (!card) return;
    try {
      const st = await API.get("/api/mess-menu/status");
      const user = App.getUser();
      const isSuperAdmin = !!(user && user.is_super_admin);
      latestMessItemCount = Number(st.item_count || 0);

      // Show prominent Upload Mess Menu card FIRST only for Super Admin when nothing is uploaded yet
      if (firstCard) {
        firstCard.classList.toggle("hidden", !(isSuperAdmin && latestMessItemCount === 0));
      }

      if (!st.enabled || latestMessItemCount === 0) {
        card.classList.add("hidden");
      } else {
        card.classList.remove("hidden");
        const daySel = document.getElementById("mess-day-select");
        const todayName = new Intl.DateTimeFormat("en-US", { timeZone: "Asia/Kolkata", weekday: "long" }).format(new Date());
        if (daySel && !daySel.dataset.bound) {
          daySel.value = todayName;
          daySel.dataset.bound = "1";
          let activeMeal = "";
          daySel.addEventListener("change", () => {
            if (activeMeal) showMeal(activeMeal);
          });
          document.querySelectorAll("[data-meal-btn]").forEach((btn) =>
            btn.addEventListener("click", () => {
              activeMeal = btn.dataset.mealBtn;
              showMeal(activeMeal);
            })
          );
        }
        document.getElementById("mess-day-label").textContent = `${st.item_count} meal slots · Press Breakfast, Lunch or Dinner`;
      }
      syncCompactUploadBar(latestData && latestData.stats && latestData.stats.timetable_version > 0);
    } catch {
      card.classList.add("hidden");
      if (firstCard) firstCard.classList.add("hidden");
    }
  }

  function playWebCelebrateChime() {
    try {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      const ctx = new AC();
      const notes = [523.25, 659.25, 783.99, 1046.5];
      notes.forEach((freq, i) => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = "triangle";
        osc.frequency.value = freq;
        const start = ctx.currentTime + i * 0.08;
        gain.gain.setValueAtTime(0.001, start);
        gain.gain.exponentialRampToValueAtTime(0.14, start + 0.02);
        gain.gain.exponentialRampToValueAtTime(0.001, start + 0.28);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(start);
        osc.stop(start + 0.3);
      });
    } catch {}
  }

  function launchNewYearConfetti() {
    playWebCelebrateChime();
    const colors = ["#ffd670", "#ff8fa3", "#9b87ff", "#6ee7b7", "#ffffff", "#ffb703", "#60a5fa"];
    // 1. Falling celebration ribbons
    for (let i = 0; i < 42; i++) {
      const el = document.createElement("span");
      el.className = "ny-confetti-piece";
      el.style.left = `${Math.random() * 100}vw`;
      el.style.background = colors[i % colors.length];
      el.style.animationDelay = `${Math.random() * 0.45}s`;
      document.body.appendChild(el);
      setTimeout(() => el.remove(), 2500);
    }
    // 2. Triple radial firework bursts
    const centers = [
      [25, 26],
      [75, 22],
      [50, 38],
    ];
    centers.forEach(([cx, cy], bIdx) => {
      setTimeout(() => {
        for (let j = 0; j < 20; j++) {
          const angle = (j / 20) * Math.PI * 2;
          const dist = 65 + Math.random() * 95;
          const sp = document.createElement("span");
          sp.className = "ny-firework-spark";
          sp.style.left = `${cx}vw`;
          sp.style.top = `${cy}vh`;
          sp.style.background = colors[(j + bIdx) % colors.length];
          sp.style.setProperty("--dx", `${Math.cos(angle) * dist}px`);
          sp.style.setProperty("--dy", `${Math.sin(angle) * dist}px`);
          document.body.appendChild(sp);
          setTimeout(() => sp.remove(), 1250);
        }
      }, bIdx * 240);
    });
  }

  async function initNewYearBanner() {
    const banner = document.getElementById("new-year-banner");
    if (!banner) return;
    try {
      const res = await API.get("/api/festivals/active");
      const fest = res && res.festival;
      if (!fest) {
        banner.classList.add("hidden");
        return;
      }
      const key = `daymark_fest_dismissed_${fest.id}`;
      if (localStorage.getItem(key) === "1") {
        banner.classList.add("hidden");
        return;
      }
      banner.style.background = `linear-gradient(125deg, ${fest.primary_color} 0%, ${fest.secondary_color} 70%, ${fest.primary_color} 100%)`;
      document.getElementById("ny-year-badge").textContent = (fest.category || "fest").replace(/_/g, " ").toUpperCase();
      document.getElementById("ny-title").textContent = fest.wish_title || fest.name;
      const subSpan = banner.querySelector(".ny-copy span");
      if (subSpan && fest.wish_message) subSpan.textContent = fest.wish_message;
      banner.classList.remove("hidden");
      if (!banner.dataset.bound) {
        banner.dataset.bound = "1";
        document.getElementById("ny-celebrate-btn")?.addEventListener("click", launchNewYearConfetti);
        document.getElementById("ny-dismiss-btn")?.addEventListener("click", () => {
          localStorage.setItem(key, "1");
          banner.classList.add("hidden");
        });
      }

      // Auto-show centered Festival Poster Popup once per festival day when an image is posted!
      const todayIso = res.today_iso || new Date().toISOString().slice(0, 10);
      const popupKey = `daymark_fest_popup_${fest.id}_${todayIso}`;
      const dlg = document.getElementById("festival-popup-dialog");
      if (dlg && fest.banner_url && localStorage.getItem(popupKey) !== "1") {
        localStorage.setItem(popupKey, "1");
        const card = document.getElementById("fest-popup-card");
        if (card) card.style.background = `linear-gradient(155deg, ${fest.primary_color}, ${fest.secondary_color})`;
        document.getElementById("fest-popup-img").src = fest.banner_url;
        document.getElementById("fest-popup-title").textContent = fest.wish_title || fest.name;
        document.getElementById("fest-popup-msg").textContent = fest.wish_message || fest.greeting_card_body || "";
        const giftBtn = document.getElementById("fest-popup-gift");
        if (giftBtn) {
          giftBtn.classList.toggle("hidden", !(fest.gift_enabled && !fest.gift_claimed));
          giftBtn.onclick = async () => {
            try {
              const g = await API.post(`/api/festivals/${fest.id}/claim-gift`, {});
              showToast(`Gift opened! +${g.xp_awarded || fest.gift_reward_xp} XP`, "success");
              giftBtn.classList.add("hidden");
              launchNewYearConfetti();
            } catch (err) {
              showToast(err.message, "error");
            }
          };
        }
        document.getElementById("fest-popup-celebrate").onclick = launchNewYearConfetti;
        if (typeof dlg.showModal === "function" && !dlg.open) {
          dlg.showModal();
          launchNewYearConfetti();
        }
      }
    } catch {
      banner.classList.add("hidden");
    }
  }

  async function load() {
    initNewYearBanner();
    loadAnnouncements();
    loadMessMenuWidget();
    try {
      const data = await API.get("/api/timetable/dashboard");
      latestData = data;

      const user = App.getUser();
      const hour = new Date().toLocaleString("en-IN", { timeZone: "Asia/Kolkata", hour: "numeric", hour12: false });
      const h = parseInt(hour, 10);
      const greet = h < 12 ? "Good Morning" : h < 17 ? "Good Afternoon" : "Good Evening";
      document.getElementById("dash-heading").textContent = user ? `${greet}, ${user.name.split(" ")[0]}` : greet;

      const dateText = new Intl.DateTimeFormat("en-IN", {
        timeZone: "Asia/Kolkata",
        weekday: "long",
        day: "numeric",
        month: "long",
        year: "numeric",
      }).format(new Date(data.now_iso));
      document.getElementById("dash-date-label").textContent = `${dateText} · IST`;

      const hasTT = data.stats.timetable_version > 0;
      document.getElementById("dashboard-empty").classList.toggle("hidden", hasTT);
      document.getElementById("dashboard-content").classList.toggle("hidden", !hasTT);
      syncCompactUploadBar(hasTT);

      if (!hasTT) return;

      document.getElementById("kpi-today").textContent = data.stats.total_classes_today;
      document.getElementById("kpi-today-sub").textContent = data.today.is_holiday ? "Holiday" : `${data.today.effective_day} schedule`;
      document.getElementById("kpi-free").textContent = data.stats.free_periods_today;
      document.getElementById("kpi-subjects").textContent = data.stats.total_subjects;
      document.getElementById("kpi-weekly-sub").textContent = `${data.stats.weekly_classes} classes / week`;
      document.getElementById("kpi-version").textContent = `v${data.stats.timetable_version}`;
      document.getElementById("kpi-filename").textContent = data.stats.timetable_filename || "Active";

      renderNextClass(data.next_class);
      renderToday(data.today);
      renderTomorrow(data.tomorrow);
      renderFreePeriods(data.today.free_periods);
      renderSubjects(data.subject_wise);
      startAlertWatcher();
    } catch (err) {
      showToast(err.message || "Failed to load dashboard.", "error");
    }
  }

  return { load, getLatest: () => latestData };
})();
