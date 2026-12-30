// Smart Timetable AI — Weekly Timetable, Editor, Versions, Holidays & Overrides
const TimetableView = (() => {
  let weeklyData = {};
  let activeDayFilter = "ALL";
  let viewMode = "weekly"; // weekly | monthly
  let calYear = new Date().getFullYear();
  let calMonth = new Date().getMonth() + 1; // 1..12
  let selectedDate = "";
  let monthData = null;
  const COLLEGE_DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

  function flattenClasses() {
    const out = [];
    COLLEGE_DAYS.forEach((d) => {
      (weeklyData[d] || []).forEach((c) => out.push(c));
    });
    return out;
  }

  function renderGrid() {
    const grid = document.getElementById("weekly-grid");
    const days = activeDayFilter === "ALL" ? COLLEGE_DAYS : [activeDayFilter];

    const hasAny = flattenClasses().length > 0;
    if (!hasAny) {
      grid.innerHTML = `
        <div class="glass-card empty-inline" style="grid-column:1/-1;padding:42px;">
          No classes saved yet. Upload a timetable PDF or click <strong>+ Add Class</strong>.
        </div>
      `;
      return;
    }

    grid.innerHTML = days
      .map((day) => {
        const items = weeklyData[day] || [];
        const realCount = items.filter((x) => !x.is_free && x.class_type !== "break").length;
        const slotsHtml = items.length
          ? items
              .map(
                (c) => `
                <button type="button" class="class-slot ${c.class_type === "lab" ? "is-lab" : ""} ${c.is_free ? "is-free" : ""}" data-edit-id="${c.id}">
                  <div class="slot-time">${escHtml(c.start_display)} – ${escHtml(c.end_display)}</div>
                  <div class="slot-title">${escHtml(c.subject)}${c.subject_code ? ` <span class="muted-text" style="font-weight:400;">(${escHtml(c.subject_code)})</span>` : ""}</div>
                  <div class="slot-meta">${c.classroom ? `🏫 ${escHtml(c.classroom)}` : "Room: As assigned"}${c.faculty ? ` · ${escHtml(c.faculty)}` : ""}</div>
                </button>
              `
              )
              .join("")
          : `<div class="empty-inline" style="padding:18px 8px;">No classes</div>`;

        return `
          <div class="glass-card day-column">
            <div class="day-col-header">
              <h3>${day}</h3>
              <span class="badge badge-neutral">${realCount} class${realCount === 1 ? "" : "es"}</span>
            </div>
            ${slotsHtml}
          </div>
        `;
      })
      .join("");

    grid.querySelectorAll("[data-edit-id]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const id = Number(btn.dataset.editId);
        const cls = flattenClasses().find((x) => x.id === id);
        if (cls) openClassDialog(cls);
      });
    });
  }

  function openClassDialog(cls = null) {
    const dlg = document.getElementById("class-dialog");
    document.getElementById("class-dialog-title").textContent = cls ? "Edit Class" : "Add Class";
    document.getElementById("cls-id").value = cls ? cls.id : "";
    document.getElementById("cls-day").value = cls ? cls.day : "Monday";
    document.getElementById("cls-type").value = cls ? cls.class_type || "lecture" : "lecture";
    document.getElementById("cls-subject").value = cls ? cls.subject : "";
    document.getElementById("cls-code").value = cls ? cls.subject_code || "" : "";
    document.getElementById("cls-room").value = cls ? cls.classroom || "" : "";
    document.getElementById("cls-start").value = cls ? cls.start_time : "09:00";
    document.getElementById("cls-end").value = cls ? cls.end_time : "10:00";
    document.getElementById("cls-faculty").value = cls ? cls.faculty || "" : "";
    document.getElementById("cls-delete-btn").classList.toggle("hidden", !cls);
    document.getElementById("cls-cancel-today-btn").classList.toggle("hidden", !cls);
    dlg.showModal();
  }

  async function saveClassForm(e) {
    e.preventDefault();
    const id = document.getElementById("cls-id").value;
    const type = document.getElementById("cls-type").value;
    const payload = {
      day: document.getElementById("cls-day").value,
      class_type: type,
      is_free: type === "free" || type === "break",
      subject: document.getElementById("cls-subject").value.trim(),
      subject_code: document.getElementById("cls-code").value.trim(),
      classroom: document.getElementById("cls-room").value.trim(),
      start_time: document.getElementById("cls-start").value,
      end_time: document.getElementById("cls-end").value,
      faculty: document.getElementById("cls-faculty").value.trim(),
    };
    try {
      if (id) {
        await API.patch(`/api/timetable/classes/${id}`, payload);
        showToast("Class updated.", "success");
      } else {
        await API.post("/api/timetable/classes", payload);
        showToast("Class added.", "success");
      }
      document.getElementById("class-dialog").close();
      await load();
    } catch (err) {
      showToast(err.message || "Failed to save class.", "error");
    }
  }

  async function openVersionsDialog() {
    const dlg = document.getElementById("versions-dialog");
    const list = document.getElementById("versions-list");
    list.innerHTML = `<div class="empty-inline">Loading versions…</div>`;
    dlg.showModal();

    try {
      const versions = await API.get("/api/timetable/versions");
      if (!versions.length) {
        list.innerHTML = `<div class="empty-inline">No timetable versions saved yet.</div>`;
        return;
      }
      list.innerHTML = versions
        .map(
          (v) => `
          <div class="version-item">
            <div>
              <strong>v${v.version} — ${escHtml(v.filename)}</strong>
              <div class="muted-text">${fmtDateTimeIST(v.uploaded_at)} · ${v.class_count} entries · ${escHtml(v.extraction_method)}</div>
              ${v.notes ? `<div class="muted-text">${escHtml(v.notes)}</div>` : ""}
            </div>
            <div>
              ${
                v.is_active
                  ? `<span class="badge badge-green">Active</span>`
                  : `<button type="button" class="btn btn-glass" data-activate-id="${v.id}">Restore</button>`
              }
            </div>
          </div>
        `
        )
        .join("");
      list.querySelectorAll("[data-activate-id]").forEach((b) => {
        b.addEventListener("click", async () => {
          try {
            await API.post(`/api/timetable/versions/${b.dataset.activateId}/activate`, {});
            showToast("Timetable version restored.", "success");
            dlg.close();
            await load();
          } catch (err) {
            showToast(err.message, "error");
          }
        });
      });
    } catch (err) {
      list.innerHTML = `<div class="empty-inline">${escHtml(err.message)}</div>`;
    }
  }

  async function refreshManageLists() {
    const [holidays, specials, overrides] = await Promise.all([
      API.get("/api/timetable/holidays"),
      API.get("/api/timetable/special-days"),
      API.get("/api/timetable/overrides"),
    ]);

    document.getElementById("holidays-list").innerHTML = holidays.length
      ? holidays
          .map(
            (h) => `
            <div class="compact-item" style="display:flex;justify-content:space-between;align-items:center;">
              <div><strong>${escHtml(h.title)}</strong><span>${escHtml(h.date)}</span></div>
              <button type="button" class="icon-btn icon-sm" data-del-hol="${h.id}" aria-label="Delete holiday">✕</button>
            </div>
          `
          )
          .join("")
      : `<div class="empty-inline" style="padding:12px;">No holidays added.</div>`;

    document.getElementById("special-list").innerHTML = specials.length
      ? specials
          .map(
            (s) => `
            <div class="compact-item" style="display:flex;justify-content:space-between;align-items:center;">
              <div><strong>${escHtml(s.date)} → ${escHtml(s.follow_day)} schedule</strong><span>${escHtml(s.note || "Special working day")}</span></div>
              <button type="button" class="icon-btn icon-sm" data-del-sp="${s.id}" aria-label="Delete special working day">✕</button>
            </div>
          `
          )
          .join("")
      : `<div class="empty-inline" style="padding:12px;">No special working days added.</div>`;

    document.getElementById("overrides-list").innerHTML = overrides.length
      ? overrides
          .map(
            (o) => `
            <div class="compact-item" style="display:flex;justify-content:space-between;align-items:center;">
              <div><strong>${escHtml(o.date)} · ${escHtml(o.action.toUpperCase())} ${escHtml(o.subject || `Class #${o.class_id}`)}</strong><span>${escHtml(o.note || (o.start_time ? `${fmtTime12(o.start_time)}–${fmtTime12(o.end_time)}` : ""))}</span></div>
              <button type="button" class="icon-btn icon-sm" data-del-ov="${o.id}" aria-label="Delete override">✕</button>
            </div>
          `
          )
          .join("")
      : `<div class="empty-inline" style="padding:12px;">No date-specific overrides.</div>`;

    document.querySelectorAll("[data-del-hol]").forEach((b) =>
      b.addEventListener("click", async () => {
        await API.del(`/api/timetable/holidays/${b.dataset.delHol}`);
        await refreshManageLists();
      })
    );
    document.querySelectorAll("[data-del-sp]").forEach((b) =>
      b.addEventListener("click", async () => {
        await API.del(`/api/timetable/special-days/${b.dataset.delSp}`);
        await refreshManageLists();
      })
    );
    document.querySelectorAll("[data-del-ov]").forEach((b) =>
      b.addEventListener("click", async () => {
        await API.del(`/api/timetable/overrides/${b.dataset.delOv}`);
        await refreshManageLists();
      })
    );

    // Populate class picker for cancellation action
    const picker = document.getElementById("ov-class-id");
    picker.innerHTML = flattenClasses()
      .filter((c) => !c.is_free)
      .map((c) => `<option value="${c.id}">${escHtml(c.day)} · ${escHtml(c.start_display)} — ${escHtml(c.subject)}</option>`)
      .join("");
  }

  async function openManageDialog(defaultTab = "holidays") {
    document.getElementById("hol-date").value = todayISTISO();
    document.getElementById("sp-date").value = todayISTISO();
    document.getElementById("ov-date").value = todayISTISO();
    switchManageTab(defaultTab);
    document.getElementById("manage-dialog").showModal();
    await refreshManageLists();
  }

  function switchManageTab(tab) {
    document.querySelectorAll("[data-manage-tab]").forEach((b) => {
      b.classList.toggle("active", b.dataset.manageTab === tab);
    });
    document.getElementById("manage-holidays").classList.toggle("hidden", tab !== "holidays");
    document.getElementById("manage-special").classList.toggle("hidden", tab !== "special");
    document.getElementById("manage-overrides").classList.toggle("hidden", tab !== "overrides");
  }

  function switchMode(mode) {
    viewMode = mode;
    document.querySelectorAll("#timetable-mode-pills .day-pill").forEach((b) =>
      b.classList.toggle("active", b.dataset.ttMode === mode)
    );
    document.getElementById("timetable-weekly-pane").classList.toggle("hidden", mode !== "weekly");
    document.getElementById("timetable-monthly-pane").classList.toggle("hidden", mode !== "monthly");
    if (mode === "monthly") {
      loadMonth(calYear, calMonth, selectedDate || todayISTISO());
    }
  }

  async function loadMonth(year, month, focusDate = "") {
    calYear = year;
    calMonth = month;
    try {
      monthData = await API.get(`/api/timetable/month?year=${year}&month=${month}`);
      document.getElementById("month-cal-title").textContent = `${monthData.month_name} ${monthData.year}`;
      const sub = monthData.has_dated_timetable
        ? "Day-Order calendar dates · Click any date to jump to its schedule"
        : "Click any date to inspect its classes, holidays & overrides";
      document.getElementById("month-cal-sub").textContent = sub;

      if (!focusDate) {
        focusDate = monthData.today_iso.startsWith(`${year}-${String(month).padStart(2, "0")}`)
          ? monthData.today_iso
          : `${year}-${String(month).padStart(2, "0")}-01`;
      }
      selectedDate = focusDate;
      renderMonthGrid();
      await loadDateSchedule(focusDate, false);
    } catch (err) {
      showToast(err.message || "Could not load monthly timetable.", "error");
    }
  }

  function renderMonthGrid() {
    const grid = document.getElementById("month-cal-grid");
    if (!monthData) return;
    const blanks = Array.from({ length: monthData.first_weekday || 0 }, () => `<div class="month-cell-empty"></div>`);
    const cells = (monthData.days || []).map((d) => {
      const classes = ["month-day-btn"];
      if (d.date === monthData.today_iso) classes.push("is-today");
      if (d.date === selectedDate) classes.push("is-selected");
      if (d.is_holiday) classes.push("is-holiday");
      if (d.is_special_working_day) classes.push("is-special");

      let pill = "";
      if (d.is_holiday) {
        pill = `<span class="month-day-pill is-hol">Holiday</span>`;
      } else if (d.is_special_working_day) {
        pill = `<span class="month-day-pill is-sp">${d.total_classes} cls</span>`;
      } else if (d.total_classes > 0) {
        pill = `<span class="month-day-pill">${d.total_classes} cls</span>`;
      } else {
        pill = `<span class="month-day-pill is-zero">—</span>`;
      }

      return `
        <button type="button" class="${classes.join(" ")}" data-cal-date="${d.date}" aria-label="${d.date}, ${d.day_name}, ${d.is_holiday ? "Holiday" : `${d.total_classes} classes`}">
          <div class="month-day-top">
            <span class="month-day-num">${d.day}</span>
            ${d.has_overrides ? `<span class="month-ov-dot" title="Date override applied"></span>` : ""}
          </div>
          ${pill}
        </button>
      `;
    });

    grid.innerHTML = [...blanks, ...cells].join("");
    grid.querySelectorAll("[data-cal-date]").forEach((btn) => {
      btn.addEventListener("click", async () => {
        selectedDate = btn.dataset.calDate;
        renderMonthGrid();
        await loadDateSchedule(selectedDate, true);
      });
    });
  }

  async function loadDateSchedule(dateIso, scrollToCard = false) {
    const titleEl = document.getElementById("month-selected-title");
    const subEl = document.getElementById("month-selected-sub");
    const badgeEl = document.getElementById("month-selected-badge");
    const bannerEl = document.getElementById("month-selected-banner");
    const listEl = document.getElementById("month-selected-list");

    listEl.innerHTML = `<div class="empty-inline">Loading ${escHtml(dateIso)}…</div>`;
    try {
      const sched = await API.get(`/api/timetable/date?date=${encodeURIComponent(dateIso)}`);
      titleEl.textContent = `${sched.day_name} · ${sched.date}`;
      subEl.textContent = sched.is_special_working_day
        ? `Special working day — following ${sched.effective_day} timetable`
        : sched.is_holiday
        ? `Holiday: ${sched.holiday_title || "No classes"}`
        : `Effective schedule: ${sched.effective_day}`;
      badgeEl.textContent = `${sched.total_classes} class${sched.total_classes === 1 ? "" : "es"}`;

      if (sched.is_holiday && !sched.is_special_working_day) {
        bannerEl.textContent = `🎉 Holiday: ${sched.holiday_title || "College closed"}`;
        bannerEl.classList.remove("hidden");
      } else if (sched.is_special_working_day) {
        bannerEl.textContent = `📌 Special Working Day: Follows ${sched.effective_day} timetable${sched.special_note ? ` (${sched.special_note})` : ""}`;
        bannerEl.classList.remove("hidden");
      } else {
        bannerEl.classList.add("hidden");
      }

      const items = sched.classes || [];
      if (!items.length) {
        listEl.innerHTML = `<div class="empty-inline">No classes scheduled on ${escHtml(sched.date)}.</div>`;
      } else {
        listEl.innerHTML = items
          .map(
            (c) => `
            <div class="timeline-item ${c.class_type === "lab" ? "is-lab" : ""}">
              <div class="timeline-time">${escHtml(c.start_display)}<span>${escHtml(c.end_display)}</span></div>
              <div class="timeline-body">
                <strong>${escHtml(c.subject)}${c.subject_code ? ` <span class="muted-text" style="font-weight:400;">(${escHtml(c.subject_code)})</span>` : ""}</strong>
                <div class="timeline-meta">${c.classroom ? `🏫 ${escHtml(c.classroom)}` : "Room: As assigned"}${c.faculty ? ` · ${escHtml(c.faculty)}` : ""}</div>
                ${c.note ? `<div class="muted-text" style="font-size:0.78rem;">Note: ${escHtml(c.note)}</div>` : ""}
              </div>
              <span class="badge ${c.class_type === "lab" ? "badge-blue" : "badge-neutral"}">${escHtml(c.class_type || "lecture")}</span>
            </div>
          `
          )
          .join("");
      }

      if (scrollToCard) {
        document.getElementById("month-selected-card").scrollIntoView({ behavior: "smooth", block: "nearest" });
      }
    } catch (err) {
      listEl.innerHTML = `<div class="empty-inline">${escHtml(err.message)}</div>`;
    }
  }

  async function load() {
    try {
      const res = await API.get("/api/timetable/weekly");
      weeklyData = res.weekly || {};
      document.getElementById("weekly-version-label").textContent = res.timetable_version
        ? `Version v${res.timetable_version} · ${res.timetable_filename}`
        : "No active timetable";
      renderGrid();
      if (viewMode === "monthly") {
        await loadMonth(calYear, calMonth, selectedDate || todayISTISO());
      }
    } catch (err) {
      showToast(err.message || "Could not load weekly timetable.", "error");
    }
  }

  function init() {
    document.querySelectorAll("#timetable-mode-pills .day-pill").forEach((pill) => {
      pill.addEventListener("click", () => switchMode(pill.dataset.ttMode));
    });
    document.getElementById("month-prev-btn").addEventListener("click", () => {
      let y = calYear;
      let m = calMonth - 1;
      if (m < 1) { m = 12; y -= 1; }
      loadMonth(y, m);
    });
    document.getElementById("month-next-btn").addEventListener("click", () => {
      let y = calYear;
      let m = calMonth + 1;
      if (m > 12) { m = 1; y += 1; }
      loadMonth(y, m);
    });
    document.getElementById("month-today-btn").addEventListener("click", () => {
      const today = todayISTISO();
      const [y, m] = today.split("-").map(Number);
      loadMonth(y, m, today);
    });

    document.querySelectorAll("#weekly-day-pills .day-pill").forEach((pill) => {
      pill.addEventListener("click", () => {
        activeDayFilter = pill.dataset.day;
        document.querySelectorAll("#weekly-day-pills .day-pill").forEach((p) => p.classList.toggle("active", p === pill));
        renderGrid();
      });
    });

    document.getElementById("open-add-class-btn").addEventListener("click", () => openClassDialog(null));
    document.getElementById("open-versions-btn").addEventListener("click", openVersionsDialog);
    document.getElementById("open-manage-btn").addEventListener("click", () => openManageDialog("holidays"));
    document.getElementById("class-form").addEventListener("submit", saveClassForm);

    document.getElementById("cls-delete-btn").addEventListener("click", async () => {
      const id = document.getElementById("cls-id").value;
      if (!id) return;
      try {
        await API.del(`/api/timetable/classes/${id}`);
        document.getElementById("class-dialog").close();
        showToast("Class deleted.", "success");
        await load();
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.getElementById("cls-cancel-today-btn").addEventListener("click", async () => {
      const id = document.getElementById("cls-id").value;
      if (!id) return;
      try {
        await API.post("/api/timetable/overrides", {
          date: todayISTISO(),
          class_id: Number(id),
          action: "cancel",
          note: "Cancelled from Weekly Timetable",
        });
        document.getElementById("class-dialog").close();
        showToast("Class cancelled for today.", "success");
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.querySelectorAll("[data-manage-tab]").forEach((b) =>
      b.addEventListener("click", () => switchManageTab(b.dataset.manageTab))
    );

    document.getElementById("ov-action").addEventListener("change", (e) => {
      const isCancel = e.target.value === "cancel";
      document.getElementById("ov-class-picker-wrap").classList.toggle("hidden", !isCancel);
      document.getElementById("ov-extra-fields").classList.toggle("hidden", isCancel);
    });

    document.getElementById("holiday-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        await API.post("/api/timetable/holidays", {
          date: document.getElementById("hol-date").value,
          title: document.getElementById("hol-title").value.trim(),
        });
        document.getElementById("hol-title").value = "";
        showToast("Holiday added.", "success");
        await refreshManageLists();
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.getElementById("special-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        await API.post("/api/timetable/special-days", {
          date: document.getElementById("sp-date").value,
          follow_day: document.getElementById("sp-day").value,
          note: document.getElementById("sp-note").value.trim(),
        });
        document.getElementById("sp-note").value = "";
        showToast("Special working day saved.", "success");
        await refreshManageLists();
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.getElementById("override-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      const action = document.getElementById("ov-action").value;
      const body = {
        date: document.getElementById("ov-date").value,
        action,
        note: document.getElementById("ov-note").value.trim(),
      };
      if (action === "cancel") {
        body.class_id = Number(document.getElementById("ov-class-id").value);
      } else {
        body.subject = document.getElementById("ov-subject").value.trim();
        body.classroom = document.getElementById("ov-room").value.trim();
        body.start_time = document.getElementById("ov-start").value;
        body.end_time = document.getElementById("ov-end").value;
      }
      try {
        await API.post("/api/timetable/overrides", body);
        showToast("Schedule override applied.", "success");
        await refreshManageLists();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
  }

  return { init, load };
})();
