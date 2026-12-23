// Smart Timetable AI — Notification Settings, Credentials, Preview & History
const NotificationsView = (() => {
  let historyCache = [];
  let statusFilter = "all";

  function syncDependentFields() {
    document.getElementById("per-class-mins-wrap").classList.toggle("hidden", !document.getElementById("cfg-per-class").checked);
    document.getElementById("tomorrow-time-wrap").classList.toggle("hidden", !document.getElementById("cfg-tomorrow-preview").checked);
  }

  async function loadPreview() {
    const el = document.getElementById("wa-message-preview");
    try {
      const p = await API.get("/api/notifications/preview");
      el.textContent = p.message;
      const t = document.getElementById("cfg-time").value || "07:00";
      document.getElementById("wa-preview-time").textContent = fmtTime12(t);
    } catch (err) {
      el.textContent = `Could not load preview: ${err.message}`;
    }
  }

  async function loadSettings() {
    try {
      const s = await API.get("/api/settings/notifications");
      document.getElementById("cfg-phone").value = s.phone_number || "";
      document.getElementById("cfg-time").value = s.notification_time || "07:00";
      document.getElementById("cfg-consent").checked = Boolean(s.whatsapp_consent);
      document.getElementById("cfg-enabled").checked = Boolean(s.whatsapp_enabled);
      document.getElementById("cfg-first-reminder").checked = Boolean(s.first_class_reminder_enabled);
      document.getElementById("cfg-per-class").checked = Boolean(s.per_class_reminder_enabled);
      document.getElementById("cfg-per-class-mins").value = s.per_class_reminder_minutes || 10;
      document.getElementById("cfg-change-alert").checked = Boolean(s.change_alert_enabled);
      document.getElementById("cfg-tomorrow-preview").checked = Boolean(s.tomorrow_preview_enabled);
      document.getElementById("cfg-tomorrow-time").value = s.tomorrow_preview_time || "21:00";
      document.getElementById("cfg-use-template").checked = Boolean(s.use_template);
      document.getElementById("cfg-tpl-name").value = s.template_name || "";
      document.getElementById("cfg-tpl-lang").value = s.template_language || "en_US";

      const modeBadge = document.getElementById("mode-indicator-badge");
      modeBadge.textContent = s.test_mode ? "Test Mode (Safe Simulation)" : "Live Meta Cloud API";
      modeBadge.className = `badge ${s.test_mode ? "badge-amber" : "badge-green"}`;

      const credBadge = document.getElementById("creds-status-badge");
      if (s.has_custom_credentials) {
        credBadge.textContent = `Custom (${s.whatsapp_phone_number_id_masked})`;
        credBadge.className = "badge badge-green";
      } else if (s.env_configured) {
        credBadge.textContent = "Using backend/.env";
        credBadge.className = "badge badge-blue";
      } else {
        credBadge.textContent = "Not configured";
        credBadge.className = "badge badge-neutral";
      }

      syncDependentFields();
      await loadPreview();
    } catch (err) {
      showToast(err.message || "Failed to load notification settings.", "error");
    }
  }

  function renderHistory() {
    const tbody = document.getElementById("history-tbody");
    const empty = document.getElementById("history-empty");
    const filtered = statusFilter === "all" ? historyCache : historyCache.filter((r) => r.status === statusFilter);

    if (!filtered.length) {
      tbody.innerHTML = "";
      empty.classList.remove("hidden");
      return;
    }
    empty.classList.add("hidden");

    const badgeClass = (st) =>
      st === "sent" ? "badge-green" : st === "simulated" ? "badge-blue" : st === "failed" ? "badge-red" : "badge-neutral";

    tbody.innerHTML = filtered
      .map(
        (r) => `
        <tr>
          <td class="tabular-nums" style="white-space:nowrap;">${fmtDateTimeIST(r.sent_at)}</td>
          <td><span class="badge badge-neutral">${escHtml(r.notification_type)}</span></td>
          <td class="tabular-nums">${escHtml(r.target_date || "—")}</td>
          <td><span class="badge ${badgeClass(r.status)}">${escHtml(r.status)}</span></td>
          <td style="max-width:260px;font-size:0.8rem;color:${r.error_message ? "var(--red)" : "var(--text-muted)"};">${escHtml(r.error_message || r.meta_message_id || "OK")}</td>
          <td><button type="button" class="btn btn-glass" style="padding:5px 12px;font-size:0.78rem;" data-view-msg="${r.id}">View</button></td>
        </tr>
      `
      )
      .join("");

    tbody.querySelectorAll("[data-view-msg]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const item = historyCache.find((x) => x.id === Number(btn.dataset.viewMsg));
        if (!item) return;
        document.getElementById("message-dialog-text").textContent = item.message;
        document.getElementById("message-dialog").showModal();
      });
    });
  }

  async function loadHistory() {
    try {
      historyCache = await API.get("/api/notifications/history?limit=100");
      renderHistory();
    } catch (err) {
      showToast(err.message || "Could not load notification history.", "error");
    }
  }

  function init() {
    document.getElementById("cfg-per-class").addEventListener("change", syncDependentFields);
    document.getElementById("cfg-tomorrow-preview").addEventListener("change", syncDependentFields);
    document.getElementById("cfg-time").addEventListener("change", () => {
      document.getElementById("wa-preview-time").textContent = fmtTime12(document.getElementById("cfg-time").value);
    });

    document.getElementById("notif-settings-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        const payload = {
          phone_number: document.getElementById("cfg-phone").value.trim(),
          notification_time: document.getElementById("cfg-time").value,
          whatsapp_consent: document.getElementById("cfg-consent").checked,
          whatsapp_enabled: document.getElementById("cfg-enabled").checked,
          first_class_reminder_enabled: document.getElementById("cfg-first-reminder").checked,
          reminder_enabled: document.getElementById("cfg-first-reminder").checked,
          per_class_reminder_enabled: document.getElementById("cfg-per-class").checked,
          per_class_reminder_minutes: Number(document.getElementById("cfg-per-class-mins").value || 10),
          change_alert_enabled: document.getElementById("cfg-change-alert").checked,
          tomorrow_preview_enabled: document.getElementById("cfg-tomorrow-preview").checked,
          tomorrow_preview_time: document.getElementById("cfg-tomorrow-time").value || "21:00",
          use_template: document.getElementById("cfg-use-template").checked,
          template_name: document.getElementById("cfg-tpl-name").value.trim(),
          template_language: document.getElementById("cfg-tpl-lang").value.trim() || "en_US",
        };
        await API.patch("/api/settings/notifications", payload);
        await App.refreshMe();
        showToast("Notification settings saved.", "success");
      } catch (err) {
        showToast(err.message || "Could not save settings.", "error");
      }
    });

    document.getElementById("wa-creds-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        await API.put("/api/settings/whatsapp-credentials", {
          whatsapp_phone_number_id: document.getElementById("cred-phone-id").value.trim(),
          whatsapp_business_account_id: document.getElementById("cred-waba-id").value.trim(),
          whatsapp_access_token: document.getElementById("cred-token").value.trim(),
        });
        document.getElementById("cred-token").value = "";
        showToast("WhatsApp credentials stored securely on server.", "success");
        await loadSettings();
      } catch (err) {
        showToast(err.message || "Failed to update credentials.", "error");
      }
    });

    document.getElementById("clear-creds-btn").addEventListener("click", async () => {
      try {
        await API.put("/api/settings/whatsapp-credentials", { clear_credentials: true });
        document.getElementById("cred-phone-id").value = "";
        document.getElementById("cred-waba-id").value = "";
        document.getElementById("cred-token").value = "";
        showToast("Custom credentials cleared.", "success");
        await loadSettings();
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.getElementById("send-test-btn").addEventListener("click", async () => {
      try {
        const res = await API.post("/api/notifications/test", { send_today_schedule: true });
        if (res.status === "sent" || res.status === "simulated") {
          showToast(
            res.status === "simulated"
              ? "Test message simulated & logged (Test Mode is active)."
              : "Test message sent via Meta WhatsApp Cloud API!",
            "success"
          );
        } else {
          showToast(res.error || `Status: ${res.status}`, "error");
        }
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.getElementById("send-daily-now-btn").addEventListener("click", async () => {
      try {
        const res = await API.post("/api/notifications/send-daily-now", {});
        if (res.status === "sent" || res.status === "simulated") {
          showToast(
            res.status === "simulated"
              ? "Today’s schedule simulated & recorded in History."
              : "Today’s schedule sent on WhatsApp!",
            "success"
          );
        } else if (res.status === "skipped") {
          showToast(res.error || "Already sent today (duplicate prevented).", "info");
        } else {
          showToast(res.error || "Send failed.", "error");
        }
      } catch (err) {
        showToast(err.message, "error");
      }
    });

    document.getElementById("refresh-preview-btn").addEventListener("click", loadPreview);
    document.getElementById("refresh-history-btn").addEventListener("click", loadHistory);

    document.querySelectorAll("#history-filters .day-pill").forEach((pill) => {
      pill.addEventListener("click", () => {
        statusFilter = pill.dataset.status;
        document.querySelectorAll("#history-filters .day-pill").forEach((p) => p.classList.toggle("active", p === pill));
        renderHistory();
      });
    });
  }

  return { init, loadSettings, loadHistory };
})();
