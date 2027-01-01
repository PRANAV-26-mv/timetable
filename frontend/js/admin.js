// Smart Timetable AI — Super Admin Panel
const AdminView = (() => {
  let activeTab = "users";
  let notifCache = [];
  let globalPaused = false;
  let messMenuEnabled = false;

  async function loadMessMenuAdmin() {
    const lbl = document.getElementById("admin-mess-status");
    const btn = document.getElementById("admin-toggle-mess-btn");
    if (!lbl || !btn) return;
    try {
      const st = await API.get("/api/mess-menu/status");
      messMenuEnabled = Boolean(st.enabled);
      lbl.textContent = `${messMenuEnabled ? "Enabled for all users" : "Disabled"} · ${st.item_count || 0} meal entries`;
      btn.textContent = messMenuEnabled ? "Disable Mess Menu" : "Enable for All Users";
      btn.className = `btn ${messMenuEnabled ? "btn-danger" : "btn-primary"}`;
    } catch { /* ignore */ }
  }

  function switchTab(tab) {
    activeTab = tab;
    document.querySelectorAll("#admin-tabs .day-pill").forEach((b) =>
      b.classList.toggle("active", b.dataset.adminTab === tab)
    );
    ["users", "timetables", "notifications", "system"].forEach((name) => {
      document.getElementById(`admin-pane-${name}`).classList.toggle("hidden", name !== tab);
    });
  }

  async function loadOverview() {
    const data = await API.get("/api/admin/overview");
    const s = data.stats;
    const sys = data.system;
    document.getElementById("adm-users").textContent = s.total_users;
    document.getElementById("adm-admins-sub").textContent = `${s.super_admins} super admin(s) · ${s.verified_phones} verified`;
    document.getElementById("adm-tt").textContent = s.active_timetables;
    document.getElementById("adm-classes-sub").textContent = `${s.total_classes} classes · ${s.total_timetables} versions`;
    document.getElementById("adm-notifs").textContent = s.total_notifications;
    document.getElementById("adm-notifs-sub").textContent = `${s.notifications_sent} sent · ${s.notifications_simulated} sim · ${s.notifications_failed} fail`;
    document.getElementById("adm-db").textContent = sys.database;
    document.getElementById("adm-ist").textContent = fmtDateTimeIST(sys.ist_now);

    globalPaused = Boolean(sys.global_service_paused);
    const svcBadge = document.getElementById("admin-global-service-badge");
    const svcBtn = document.getElementById("admin-toggle-global-btn");
    if (svcBadge && svcBtn) {
      svcBadge.textContent = globalPaused ? "Service Stopped" : "Service Active";
      svcBadge.className = `badge ${globalPaused ? "badge-red" : "badge-green"}`;
      svcBtn.textContent = globalPaused ? "Resume Service" : "Stop Service";
      svcBtn.className = `btn ${globalPaused ? "btn-primary" : "btn-danger"}`;
    }

    const sysList = document.getElementById("admin-system-list");
    sysList.innerHTML = [
      ["Database Engine", `<strong>${escHtml(sys.database)}</strong>`],
      ["Timezone", `<strong>${escHtml(sys.timezone)}</strong>`],
      ["Scheduler Running", sys.scheduler?.running ? `<span class="badge badge-green">Active</span>` : `<span class="badge badge-amber">Stopped</span>`],
      ["WhatsApp Mode", sys.whatsapp_test_mode ? `<span class="badge badge-amber">Test Mode</span>` : `<span class="badge badge-green">Live Cloud API</span>`],
      ["WhatsApp Env Configured", sys.whatsapp_env_configured ? `<span class="badge badge-green">Yes</span>` : `<span class="badge badge-neutral">No</span>`],
      ["SMS Mode", sys.sms_test_mode ? `<span class="badge badge-amber">Test Mode</span>` : `<span class="badge badge-green">Live SMS</span>`],
      ["SMS Provider Configured", sys.sms_configured ? `<span class="badge badge-green">Yes</span>` : `<span class="badge badge-neutral">No</span>`],
      ["Tesseract OCR", sys.ocr_available ? `<span class="badge badge-green">Installed</span>` : `<span class="badge badge-neutral">Missing</span>`],
      ["AI Extraction Key", sys.ai_configured ? `<span class="badge badge-green">Configured</span>` : `<span class="badge badge-neutral">Optional</span>`],
    ]
      .map(([k, v]) => `<div class="kv-row"><span>${k}</span><div>${v}</div></div>`)
      .join("");
  }

  async function loadUsers() {
    const q = document.getElementById("admin-user-search").value.trim();
    const users = await API.get(`/api/admin/users?search=${encodeURIComponent(q)}`);
    const me = App.getUser();
    const tbody = document.getElementById("admin-users-tbody");
    if (!users.length) {
      tbody.innerHTML = `<tr><td colspan="6" style="text-align:center;color:var(--text-muted);padding:20px;">No users found.</td></tr>`;
      return;
    }
    tbody.innerHTML = users
      .map((u) => {
        const isSelf = me && me.id === u.id;
        return `
          <tr>
            <td><strong>${escHtml(u.name)}</strong><div><button type="button" class="link-btn" style="background:none;border:none;padding:0;color:var(--accent);cursor:pointer;font-size:0.78rem;text-align:left;" data-apply-tt="${u.id}" data-apply-email="${escHtml(u.email)}" title="Click to apply your active timetable to ${escHtml(u.email)}">${escHtml(u.email)} ↗</button></div></td>
            <td>${escHtml(u.phone_number || "—")} ${u.phone_verified ? `<span class="badge badge-green">Verified</span>` : ""}</td>
            <td><span class="badge badge-neutral">${escHtml(u.delivery_mode)}</span> <span class="muted-text" style="font-size:0.78rem;">${escHtml(u.notification_time)}</span></td>
            <td style="font-size:0.8rem;">${escHtml(u.active_timetable)}</td>
            <td>
              ${
                u.is_super_admin
                  ? `<span class="badge badge-blue">Super Admin</span>`
                  : u.is_admin
                  ? `<span class="badge badge-green">Admin (Share Only)</span>`
                  : `<span class="badge badge-neutral">Student</span>`
              }
              ${u.service_paused ? `<span class="badge badge-red" style="margin-top:4px;">Paused</span>` : ""}
            </td>
            <td>
              <div style="display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
                <select aria-label="Assign colour theme for ${escHtml(u.email)}" data-theme-select="${u.id}" data-theme-email="${escHtml(u.email)}" style="padding:4px 8px;border-radius:10px;border:1px solid var(--border-ink);font-size:0.75rem;font-weight:600;">
                  ${["auto","daymark","ocean","emerald","rose","sunset"].map((t) => `<option value="${t}" ${(u.assigned_theme || "auto") === t ? "selected" : ""}>Theme: ${t.charAt(0).toUpperCase() + t.slice(1)}</option>`).join("")}
                </select>
                ${isSelf ? "" : `<button type="button" class="btn btn-primary" style="padding:5px 10px;font-size:0.75rem;" data-apply-tt="${u.id}" data-apply-email="${escHtml(u.email)}">Apply TT</button>`}
                <button type="button" class="btn btn-glass" style="padding:5px 10px;font-size:0.75rem;" data-reset-pw="${u.id}" data-reset-email="${escHtml(u.email)}">Reset PW</button>
                ${
                  isSelf || u.is_super_admin
                    ? ""
                    : `<button type="button" class="btn ${u.service_paused ? "btn-primary" : "btn-danger"}" style="padding:5px 10px;font-size:0.75rem;" data-toggle-svc="${u.id}" data-pause-svc="${!u.service_paused}">${u.service_paused ? "Resume" : "Stop"}</button>
                       <button type="button" class="btn btn-glass" style="padding:5px 10px;font-size:0.75rem;" data-toggle-role="${u.id}" data-make-admin="${!u.is_admin}">${u.is_admin ? "Remove Admin" : "Make Admin"}</button>
                       <button type="button" class="btn btn-danger" style="padding:5px 10px;font-size:0.75rem;" data-delete-user="${u.id}">Delete</button>`
                }
              </div>
            </td>
          </tr>
        `;
      })
      .join("");

    tbody.querySelectorAll("[data-theme-select]").forEach((sel) =>
      sel.addEventListener("change", async () => {
        const email = sel.dataset.themeEmail;
        try {
          await API.patch(`/api/admin/users/${sel.dataset.themeSelect}/theme`, { theme: sel.value });
          showToast(`Assigned '${sel.value}' theme to ${email}.`, "success");
          if (App.getUser()?.email?.toLowerCase() === email.toLowerCase()) {
            await App.refreshMe();
          }
        } catch (err) {
          showToast(err.message, "error");
        }
      })
    );

    tbody.querySelectorAll("[data-apply-tt]").forEach((btn) =>
      btn.addEventListener("click", async () => {
        const email = btn.dataset.applyEmail;
        if (!confirm(`Apply your active timetable to ${email}? Their previous timetable will be archived.`)) return;
        try {
          const res = await API.post(`/api/admin/users/${btn.dataset.applyTt}/apply-timetable`, {});
          showToast(`Applied ${res.filename} (${res.class_count} slots) to ${email}!`, "success");
          await loadAll();
        } catch (err) {
          showToast(err.message, "error");
        }
      })
    );

    tbody.querySelectorAll("[data-reset-pw]").forEach((btn) =>
      btn.addEventListener("click", async () => {
        const newPw = prompt(`Enter a new password (min 6 chars) for ${btn.dataset.resetEmail}:`);
        if (!newPw) return;
        if (newPw.length < 6) {
          showToast("Password must be at least 6 characters.", "error");
          return;
        }
        try {
          await API.patch(`/api/admin/users/${btn.dataset.resetPw}/reset-password`, { new_password: newPw });
          showToast(`Password reset for ${btn.dataset.resetEmail}.`, "success");
        } catch (err) {
          showToast(err.message, "error");
        }
      })
    );

    tbody.querySelectorAll("[data-toggle-svc]").forEach((btn) =>
      btn.addEventListener("click", async () => {
        try {
          const pause = btn.dataset.pauseSvc === "true";
          await API.patch(`/api/admin/users/${btn.dataset.toggleSvc}/service`, { paused: pause });
          showToast(pause ? "Service stopped for user." : "Service resumed for user.", "success");
          await loadAll();
        } catch (err) {
          showToast(err.message, "error");
        }
      })
    );

    tbody.querySelectorAll("[data-toggle-role]").forEach((btn) =>
      btn.addEventListener("click", async () => {
        try {
          await API.patch(`/api/admin/users/${btn.dataset.toggleRole}/role`, {
            is_admin: btn.dataset.makeAdmin === "true",
          });
          showToast("Admin (share-only) role updated.", "success");
          await loadAll();
        } catch (err) {
          showToast(err.message, "error");
        }
      })
    );

    tbody.querySelectorAll("[data-delete-user]").forEach((btn) =>
      btn.addEventListener("click", async () => {
        if (!confirm("Delete this user and all their timetables/history?")) return;
        try {
          await API.del(`/api/admin/users/${btn.dataset.deleteUser}`);
          showToast("User deleted.", "success");
          await loadAll();
        } catch (err) {
          showToast(err.message, "error");
        }
      })
    );
  }

  async function loadTimetables() {
    const rows = await API.get("/api/admin/timetables");
    const tbody = document.getElementById("admin-tt-tbody");
    if (!rows.length) {
      tbody.innerHTML = `<tr><td colspan="6" style="text-align:center;color:var(--text-muted);padding:20px;">No timetables uploaded yet.</td></tr>`;
      return;
    }
    tbody.innerHTML = rows
      .map(
        (r) => `
        <tr>
          <td><strong>${escHtml(r.user_name)}</strong><div class="muted-text" style="font-size:0.76rem;">${escHtml(r.user_email)}</div></td>
          <td>${escHtml(r.filename)}</td>
          <td>v${r.version}</td>
          <td>${r.class_count}</td>
          <td><span class="badge badge-neutral">${escHtml(r.extraction_method)}</span></td>
          <td>${r.is_active ? `<span class="badge badge-green">Active</span>` : `<span class="badge badge-neutral">Archived</span>`}</td>
        </tr>
      `
      )
      .join("");
  }

  async function loadNotifications() {
    const ch = document.getElementById("admin-notif-channel").value;
    const st = document.getElementById("admin-notif-status").value;
    notifCache = await API.get(`/api/admin/notifications?channel=${ch}&status=${st}&limit=100`);
    const tbody = document.getElementById("admin-notifs-tbody");
    if (!notifCache.length) {
      tbody.innerHTML = `<tr><td colspan="7" style="text-align:center;color:var(--text-muted);padding:20px;">No notifications matching filter.</td></tr>`;
      return;
    }
    const cls = (s) => (s === "sent" ? "badge-green" : s === "simulated" ? "badge-blue" : s === "failed" ? "badge-red" : "badge-neutral");
    tbody.innerHTML = notifCache
      .map(
        (n) => `
        <tr>
          <td class="tabular-nums" style="white-space:nowrap;">${fmtDateTimeIST(n.sent_at)}</td>
          <td><strong>${escHtml(n.user_name)}</strong><div class="muted-text" style="font-size:0.74rem;">${escHtml(n.user_email)}</div></td>
          <td><span class="badge badge-neutral">${escHtml(n.channel)}</span></td>
          <td>${escHtml(n.notification_type)}</td>
          <td><span class="badge ${cls(n.status)}">${escHtml(n.status)}</span></td>
          <td style="max-width:200px;font-size:0.78rem;color:${n.error_message ? "var(--red)" : "var(--text-muted)"};">${escHtml(n.error_message || "OK")}</td>
          <td><button type="button" class="btn btn-glass" style="padding:4px 10px;font-size:0.75rem;" data-adm-msg="${n.id}">View</button></td>
        </tr>
      `
      )
      .join("");
    tbody.querySelectorAll("[data-adm-msg]").forEach((b) =>
      b.addEventListener("click", () => {
        const item = notifCache.find((x) => x.id === Number(b.dataset.admMsg));
        if (!item) return;
        document.getElementById("message-dialog-text").textContent = item.message;
        document.getElementById("message-dialog").showModal();
      })
    );
  }

  async function loadShareOnlyUsers() {
    const q = (document.getElementById("share-only-search")?.value || "").trim();
    const listEl = document.getElementById("share-only-list");
    if (!listEl) return;
    try {
      const users = await API.get(`/api/admin/share-users?search=${encodeURIComponent(q)}`);
      if (!users.length) {
        listEl.innerHTML = `<div class="empty-inline" style="padding:18px;">No matching users found.</div>`;
        return;
      }
      listEl.innerHTML = users
        .map(
          (u) => `
          <div class="compact-item" style="display:flex;justify-content:space-between;align-items:center;gap:10px;">
            <div>
              <strong>${escHtml(u.name)}</strong>
              <span class="muted-text" style="display:block;font-size:0.8rem;">${escHtml(u.email)}</span>
            </div>
            <button type="button" class="btn btn-primary" style="padding:6px 12px;font-size:0.78rem;" data-share-uid="${u.id}" data-share-email="${escHtml(u.email)}">Share TT</button>
          </div>
        `
        )
        .join("");
      listEl.querySelectorAll("[data-share-uid]").forEach((btn) =>
        btn.addEventListener("click", async () => {
          const email = btn.dataset.shareEmail;
          if (!confirm(`Share your active timetable with ${email}?`)) return;
          try {
            const res = await API.post(`/api/admin/users/${btn.dataset.shareUid}/apply-timetable`, {});
            showToast(`Shared ${res.filename} (${res.class_count} slots) with ${email}!`, "success");
          } catch (err) {
            showToast(err.message, "error");
          }
        })
      );
    } catch (err) {
      listEl.innerHTML = `<div class="empty-inline">${escHtml(err.message)}</div>`;
    }
  }

  async function loadFestivalsAdmin() {
    const statusEl = document.getElementById("admin-fest-status");
    const listEl = document.getElementById("admin-fest-list");
    const modeBtn = document.getElementById("admin-fest-mode-btn");
    if (!listEl) return;
    try {
      const res = await API.get("/api/festivals/admin/all");
      const enabled = Boolean(res.mode_enabled);
      if (modeBtn) {
        modeBtn.dataset.enabled = String(enabled);
        modeBtn.textContent = enabled ? "Festival Mode: ON" : "Festival Mode: OFF";
      }
      if (statusEl) {
        statusEl.textContent = `${(res.festivals || []).length} festival(s) configured · Post an image to auto-pop up on Home.`;
      }
      listEl.innerHTML = (res.festivals || [])
        .map(
          (f) => `
          <span class="badge ${f.is_enabled ? "badge-green" : "badge-neutral"}" style="display:inline-flex;align-items:center;gap:6px;padding:6px 10px;">
            ${escHtml(f.name)} (${escHtml(f.start_date)} → ${escHtml(f.end_date)})${f.banner_url ? " 🖼" : ""}
            <button type="button" data-del-fest="${f.id}" style="border:none;background:transparent;color:inherit;cursor:pointer;font-weight:800;">✕</button>
          </span>`
        )
        .join("");
      listEl.querySelectorAll("[data-del-fest]").forEach((btn) =>
        btn.addEventListener("click", async () => {
          if (!confirm("Delete this festival?")) return;
          try {
            await API.del(`/api/festivals/admin/${btn.dataset.delFest}`);
            showToast("Festival deleted.", "success");
            await loadFestivalsAdmin();
          } catch (err) {
            showToast(err.message, "error");
          }
        })
      );
    } catch {
      /* ignore if admin view hidden */
    }
  }

  async function loadAll() {
    loadFestivalsAdmin();
    const me = App.getUser();
    const isSuper = Boolean(me && me.is_super_admin);
    document.getElementById("admin-eyebrow").textContent = isSuper ? "System Administration" : "Admin Timetable Sharing";
    document.getElementById("admin-heading").textContent = isSuper ? "Super Admin Panel" : "Share Timetable";
    document.getElementById("admin-super-controls").classList.toggle("hidden", !isSuper);
    document.getElementById("admin-super-body").classList.toggle("hidden", !isSuper);
    document.getElementById("admin-share-only-pane").classList.toggle("hidden", isSuper);

    if (!isSuper) {
      await loadShareOnlyUsers();
      return;
    }
    try {
      await Promise.all([loadOverview(), loadUsers(), loadTimetables(), loadNotifications(), loadMessMenuAdmin()]);
    } catch (err) {
      showToast(err.message || "Super Admin access required.", "error");
    }
  }

  function init() {
    document.getElementById("share-only-search")?.addEventListener("input", () => loadShareOnlyUsers());
    document.getElementById("share-only-email-form")?.addEventListener("submit", async (e) => {
      e.preventDefault();
      const email = document.getElementById("share-only-email").value.trim();
      if (!email) return;
      try {
        const res = await API.post("/api/admin/users/apply-timetable-by-email", { email });
        document.getElementById("share-only-email").value = "";
        showToast(`Shared ${res.filename} (${res.class_count} slots) with ${email}!`, "success");
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    async function downloadProtected(url, fallbackName) {
      const token = API.getToken();
      const resp = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
      if (!resp.ok) {
        const txt = await resp.text();
        throw new Error(txt || `Download failed (${resp.status})`);
      }
      const disp = resp.headers.get("Content-Disposition") || "";
      const match = disp.match(/filename="([^"]+)"/);
      const fname = match ? match[1] : fallbackName;
      const blob = await resp.blob();
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download = fname;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(a.href), 1500);
    }

    document.getElementById("admin-backup-json-btn")?.addEventListener("click", async () => {
      try {
        await downloadProtected("/api/admin/backup/export", "smart_time_backup.json");
        showToast("JSON backup downloaded!", "success");
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("admin-backup-mysql-btn")?.addEventListener("click", async () => {
      try {
        await downloadProtected("/api/admin/backup/export-mysql", "smart_time_mysql.sql");
        showToast("MySQL Workbench .sql backup downloaded!", "success");
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("admin-backup-restore-form")?.addEventListener("submit", async (e) => {
      e.preventDefault();
      const input = document.getElementById("admin-backup-file");
      if (!input.files.length) return;
      if (!confirm("Restore this JSON backup into the current database? Existing users/settings will be merged by email.")) return;
      const fd = new FormData();
      fd.append("file", input.files[0]);
      try {
        const res = await API.upload("/api/admin/backup/import", fd);
        input.value = "";
        showToast(`Backup restored! ${JSON.stringify(res.summary)}`, "success");
        await loadAll();
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.getElementById("admin-toggle-mess-btn")?.addEventListener("click", async () => {
      try {
        const res = await API.post("/api/mess-menu/toggle", { enabled: !messMenuEnabled });
        showToast(res.enabled ? "Mess Menu enabled for all users!" : "Mess Menu disabled.", "success");
        await loadMessMenuAdmin();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("admin-mess-upload-form")?.addEventListener("submit", async (e) => {
      e.preventDefault();
      const input = document.getElementById("admin-mess-file");
      if (!input.files.length) return;
      const fd = new FormData();
      fd.append("file", input.files[0]);
      try {
        const res = await API.upload("/api/mess-menu/upload", fd);
        input.value = "";
        showToast(`Saved ${res.saved_count} meal entries from ${res.filename}!`, "success");
        await loadMessMenuAdmin();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("bc-scope")?.addEventListener("change", (e) => {
      document.getElementById("bc-emails-wrap")?.classList.toggle("hidden", e.target.value !== "emails");
    });
    document.getElementById("admin-broadcast-form")?.addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        const res = await API.post("/api/admin/broadcast", {
          title: document.getElementById("bc-title").value.trim(),
          message: document.getElementById("bc-message").value.trim(),
          target_scope: document.getElementById("bc-scope").value,
          target_emails: document.getElementById("bc-emails").value.trim(),
          send_push: document.getElementById("bc-push").checked,
          send_whatsapp: document.getElementById("bc-wa").checked,
          send_sms: document.getElementById("bc-sms").checked,
        });
        document.getElementById("bc-title").value = "";
        document.getElementById("bc-message").value = "";
        showToast(`Broadcast sent to ${res.target_users} user(s) (WA: ${res.whatsapp_sent}, SMS: ${res.sms_sent}, Push: ${res.fcm_sent})`, "success");
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.querySelectorAll("#admin-tabs .day-pill").forEach((btn) =>
      btn.addEventListener("click", () => switchTab(btn.dataset.adminTab))
    );
    document.getElementById("admin-refresh-btn").addEventListener("click", loadAll);
    document.getElementById("admin-toggle-global-btn").addEventListener("click", async () => {
      try {
        const res = await API.post("/api/admin/service-control", { paused: !globalPaused });
        showToast(res.global_service_paused ? "Global notification service STOPPED." : "Global notification service RESUMED.", "success");
        await loadAll();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("admin-email-service-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      const email = document.getElementById("admin-service-email").value.trim();
      const action = e.submitter?.dataset.emailAction || "pause";
      if (!email) return;
      try {
        if (action === "apply-tt") {
          const res = await API.post("/api/admin/users/apply-timetable-by-email", { email });
          document.getElementById("admin-service-email").value = "";
          showToast(`Applied ${res.filename} (${res.class_count} slots) to ${email}!`, "success");
        } else {
          const pause = action !== "resume";
          await API.post("/api/admin/users/service-by-email", { email, paused: pause });
          document.getElementById("admin-service-email").value = "";
          showToast(pause ? `Service STOPPED for ${email}.` : `Service RESUMED for ${email}.`, "success");
        }
        await loadAll();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("admin-user-search").addEventListener("input", () => loadUsers());
    document.getElementById("admin-notif-channel").addEventListener("change", () => loadNotifications());
    document.getElementById("admin-notif-status").addEventListener("change", () => loadNotifications());
    loadFestivalsAdmin();
    document.getElementById("admin-fest-mode-btn")?.addEventListener("click", async (e) => {
      const cur = e.currentTarget.dataset.enabled === "true";
      try {
        await API.put("/api/festivals/admin/mode", { enabled: !cur });
        showToast(!cur ? "Festival Mode enabled!" : "Festival Mode paused.", "success");
        await loadFestivalsAdmin();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("admin-fest-create-form")?.addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        const created = await API.post("/api/festivals/admin", {
          name: document.getElementById("fest-name").value.trim(),
          wish_title: document.getElementById("fest-wish").value.trim(),
          start_date: document.getElementById("fest-start").value,
          end_date: document.getElementById("fest-end").value,
          is_enabled: true,
          effect_type: "fireworks",
          garden_decor: "lights",
          gift_enabled: true,
        });
        const fileEl = document.getElementById("fest-banner-file");
        if (fileEl?.files?.[0]) {
          const fd = new FormData();
          fd.append("file", fileEl.files[0]);
          const resp = await fetch(`/api/festivals/admin/${created.id}/banner`, {
            method: "POST",
            headers: { Authorization: `Bearer ${API.getToken()}` },
            body: fd,
          });
          if (!resp.ok) {
            const errJson = await resp.json().catch(() => ({}));
            throw new Error(errJson.detail || `Banner upload failed (HTTP ${resp.status}).`);
          }
        }
        e.target.reset();
        showToast("Festival poster saved & scheduled!", "success");
        await loadFestivalsAdmin();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
    document.getElementById("admin-run-scheduler-btn").addEventListener("click", async () => {
      try {
        const res = await API.post("/api/admin/run-scheduler-now", {});
        const s = res.summary || {};
        showToast(`Scheduler tick complete — daily: ${s.daily_sent || 0}, reminders: ${s.reminders_sent || 0}, errors: ${s.errors || 0}`, "success");
        await loadAll();
      } catch (err) {
        showToast(err.message, "error");
      }
    });
  }

  return { init, load: loadAll };
})();
