// Smart Timetable AI — Main App Shell, Router, Auth, Profile & Modern Web Progressive Enhancements
const App = (() => {
  let currentUser = null;

  function setUserUI(user) {
    currentUser = user;
    if (!user) {
      document.documentElement.dataset.role = "student";
      delete document.documentElement.dataset.themePreset;
      return;
    }
    document.documentElement.dataset.role = user.is_super_admin
      ? "super_admin"
      : user.is_admin
      ? "admin"
      : "student";
    const assignedTheme = (user.assigned_theme || "auto").toLowerCase();
    if (assignedTheme && assignedTheme !== "auto") {
      document.documentElement.dataset.themePreset = assignedTheme;
    } else {
      delete document.documentElement.dataset.themePreset;
    }
    API.setCachedUser(user);
    document.getElementById("sidebar-user-name").textContent = user.name;
    document.getElementById("sidebar-user-email").textContent = user.email;
    document.getElementById("sidebar-avatar").textContent = (user.name || "S").charAt(0).toUpperCase();
    document.getElementById("prof-name").value = user.name || "";
    document.getElementById("prof-email").value = user.email || "";
    document.getElementById("prof-phone").value = user.phone_number || "";
    document.getElementById("prof-tz").value = user.timezone || "Asia/Kolkata";
    document.getElementById("prof-consent").checked = Boolean(user.whatsapp_consent);
    const adminNav = document.getElementById("nav-super-admin");
    if (adminNav) {
      const canOpen = Boolean(user.is_super_admin || user.is_admin);
      adminNav.classList.toggle("hidden", !canOpen);
      const labelSpan = adminNav.querySelector("span");
      if (labelSpan) {
        labelSpan.textContent = user.is_super_admin ? "Super Admin" : "Share Timetable";
      }
    }
  }

  function showAuthPausedBanner(message) {
    const el = document.getElementById("auth-paused-banner");
    if (!el) return;
    if (message) {
      el.textContent = `⛔ ${message}`;
      el.classList.remove("hidden");
    } else {
      el.textContent = "";
      el.classList.add("hidden");
    }
  }

  function showAuthScreen(show, pausedMessage = null) {
    document.getElementById("auth-screen").classList.toggle("hidden", !show);
    document.getElementById("app-shell").classList.toggle("hidden", show);
    if (show) {
      if (pausedMessage) showAuthPausedBanner(pausedMessage);
    } else {
      showAuthPausedBanner("");
    }
  }

  window.onServicePausedLogout = (msg) => {
    currentUser = null;
    showAuthScreen(true, msg || "Your service has been stopped by the Super Admin. Please contact your administrator.");
    document.getElementById("tab-login")?.click();
  };

  function toggleMobileSidebar(open) {
    const sb = document.getElementById("sidebar");
    const bd = document.getElementById("sidebar-backdrop");
    sb.classList.toggle("open", open);
    bd.classList.toggle("hidden", !open);
    document.getElementById("mobile-menu-btn").setAttribute("aria-expanded", String(open));
  }

  function navigate(viewName) {
    document.querySelectorAll(".view").forEach((v) => v.classList.remove("active"));
    const target = document.getElementById(`view-${viewName}`);
    if (target) target.classList.add("active");

    document.querySelectorAll(".nav-item").forEach((n) => n.classList.toggle("active", n.dataset.nav === viewName));
    toggleMobileSidebar(false);

    if (viewName === "dashboard") Dashboard.load();
    else if (viewName === "weekly") TimetableView.load();
    else if (viewName === "notifications") NotificationsView.loadSettings();
    else if (viewName === "history") NotificationsView.loadHistory();
    else if (viewName === "profile") loadHealth();
    else if (viewName === "admin") AdminView.load();
  }

  async function loadHealth() {
    try {
      const h = await API.get("/api/health");
      const pillText = document.getElementById("system-status-text");
      if (h.scheduler?.running) {
        pillText.textContent = h.whatsapp_test_mode ? "Scheduler On · Test Mode" : "Scheduler Active · IST";
      } else {
        pillText.textContent = "Scheduler Paused";
      }

      const list = document.getElementById("health-status-list");
      if (list) {
        list.innerHTML = [
          ["API Server", `<span class="badge badge-green">Online</span>`],
          ["Timezone", `<strong>${escHtml(h.timezone)}</strong>`],
          ["Background Scheduler", h.scheduler?.running ? `<span class="badge badge-green">Running</span>` : `<span class="badge badge-amber">Stopped</span>`],
          ["WhatsApp Mode", h.whatsapp_test_mode ? `<span class="badge badge-amber">Test Mode (Simulated)</span>` : `<span class="badge badge-green">Live Cloud API</span>`],
          ["OCR (Tesseract)", h.ocr_available ? `<span class="badge badge-green">Available</span>` : `<span class="badge badge-neutral">Not Installed</span>`],
          ["AI Extraction Fallback", h.ai_extraction_configured ? `<span class="badge badge-green">Configured</span>` : `<span class="badge badge-neutral">Optional</span>`],
        ]
          .map(([k, v]) => `<div class="kv-row"><span>${k}</span><div>${v}</div></div>`)
          .join("");
      }
    } catch {
      /* ignore transient */
    }
  }

  async function refreshMe() {
    const me = await API.get("/api/auth/me");
    setUserUI(me);
    return me;
  }

  // Light-dismiss fallback for browsers without native <dialog closedby="any">
  function setupDialogFallbacks() {
    if ("closedBy" in HTMLDialogElement.prototype) return;
    const outside = (e, dialog) => {
      const r = dialog.getBoundingClientRect();
      return e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom;
    };
    document.querySelectorAll('dialog[closedby="any"]').forEach((dialog) => {
      let pressedOutside = false;
      dialog.addEventListener("pointerdown", (e) => { pressedOutside = outside(e, dialog); });
      dialog.addEventListener("pointerup", (e) => { if (pressedOutside && outside(e, dialog)) dialog.close(); });
    });
  }

  // Sync ARIA invalid/describedby with :user-invalid state (Modern Web Guidance)
  function setupAccessibleValidation() {
    const linkError = (el, shown) => {
      const errorId = el.dataset?.error;
      if (!errorId) return;
      const ids = (el.getAttribute("aria-describedby") || "").split(/\s+/).filter((id) => id && id !== errorId);
      if (shown) ids.push(errorId);
      if (ids.length) el.setAttribute("aria-describedby", ids.join(" "));
      else el.removeAttribute("aria-describedby");
    };
    const syncAria = (el) => {
      if (!el?.matches?.("input, select, textarea")) return;
      let invalid = false;
      try { invalid = el.matches(":user-invalid"); } catch { return; }
      el.setAttribute("aria-invalid", invalid ? "true" : "false");
      linkError(el, invalid);
    };
    document.querySelectorAll("input, select, textarea").forEach(syncAria);
    document.addEventListener("blur", (e) => syncAria(e.target), true);
    document.addEventListener("input", (e) => { if (e.target.hasAttribute("aria-invalid")) syncAria(e.target); });
    document.addEventListener("change", (e) => syncAria(e.target), true);
  }

  function initAuthForms() {
    document.querySelectorAll("[data-auth-tab]").forEach((tab) => {
      tab.addEventListener("click", () => {
        const mode = tab.dataset.authTab;
        document.querySelectorAll("[data-auth-tab]").forEach((t) => {
          const active = t === tab;
          t.classList.toggle("active", active);
          t.setAttribute("aria-selected", String(active));
        });
        document.getElementById("login-form").classList.toggle("hidden", mode !== "login");
        document.getElementById("register-form").classList.toggle("hidden", mode !== "register");
      });
    });

    document.getElementById("login-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      if (!e.target.checkValidity()) {
        e.target.reportValidity();
        return;
      }
      const btn = document.getElementById("login-submit-btn");
      btn.disabled = true;
      try {
        const res = await API.post("/api/auth/login", {
          email: document.getElementById("login-email").value.trim(),
          password: document.getElementById("login-password").value,
        });
        API.setToken(res.access_token);
        setUserUI(res.user);
        showAuthScreen(false);
        navigate("dashboard");
        loadHealth();
        showToast("Welcome back!", "success");
      } catch (err) {
        if (err.servicePaused) {
          showAuthPausedBanner(err.message);
        }
        showToast(err.message || "Sign in failed.", "error");
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById("register-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      if (!e.target.checkValidity()) {
        e.target.reportValidity();
        return;
      }
      const btn = document.getElementById("register-submit-btn");
      btn.disabled = true;
      try {
        const res = await API.post("/api/auth/register", {
          name: document.getElementById("reg-name").value.trim(),
          email: document.getElementById("reg-email").value.trim(),
          phone_number: document.getElementById("reg-phone").value.trim(),
          password: document.getElementById("reg-password").value,
        });
        API.setToken(res.access_token);
        setUserUI(res.user);
        showAuthScreen(false);
        navigate("upload");
        loadHealth();
        showToast("Account created! Upload your timetable PDF to get started.", "success");
      } catch (err) {
        showToast(err.message || "Registration failed.", "error");
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById("logout-btn").addEventListener("click", () => {
      API.setToken("");
      currentUser = null;
      showAuthScreen(true);
      showToast("Signed out.");
    });

    // Forgot Password 2-step OTP reset modal
    const forgotDlg = document.getElementById("forgot-dialog");
    const step1 = document.getElementById("forgot-step1-form");
    const step2 = document.getElementById("forgot-step2-form");
    const devNote = document.getElementById("forgot-dev-note");
    let resetEmail = "";

    document.getElementById("open-forgot-btn").addEventListener("click", () => {
      step1.classList.remove("hidden");
      step2.classList.add("hidden");
      devNote.classList.add("hidden");
      document.getElementById("forgot-email").value = document.getElementById("login-email").value.trim();
      document.getElementById("forgot-code").value = "";
      document.getElementById("forgot-new-pass").value = "";
      forgotDlg.showModal();
    });

    step1.addEventListener("submit", async (e) => {
      e.preventDefault();
      resetEmail = document.getElementById("forgot-email").value.trim();
      if (!resetEmail) return;
      const btn = document.getElementById("forgot-send-btn");
      btn.disabled = true;
      try {
        const res = await API.post("/api/auth/forgot-password/request", { email: resetEmail });
        step1.classList.add("hidden");
        step2.classList.remove("hidden");
        if (res.dev_otp) {
          devNote.textContent = `SMS Test Mode OTP: ${res.dev_otp}`;
          devNote.classList.remove("hidden");
          document.getElementById("forgot-code").value = res.dev_otp;
        }
        showToast(res.message || "Reset code sent.", "success");
      } catch (err) {
        showToast(err.message || "Could not send reset code.", "error");
      } finally {
        btn.disabled = false;
      }
    });

    step2.addEventListener("submit", async (e) => {
      e.preventDefault();
      const btn = document.getElementById("forgot-reset-btn");
      btn.disabled = true;
      try {
        const res = await API.post("/api/auth/forgot-password/reset", {
          email: resetEmail,
          code: document.getElementById("forgot-code").value.trim(),
          new_password: document.getElementById("forgot-new-pass").value,
        });
        forgotDlg.close();
        document.getElementById("login-email").value = resetEmail;
        showToast(res.message || "Password reset! You can now sign in.", "success");
      } catch (err) {
        showToast(err.message || "Invalid or expired reset code.", "error");
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById("profile-form").addEventListener("submit", async (e) => {
      e.preventDefault();
      try {
        const updated = await API.patch("/api/auth/me", {
          name: document.getElementById("prof-name").value.trim(),
          phone_number: document.getElementById("prof-phone").value.trim(),
          timezone: document.getElementById("prof-tz").value,
          whatsapp_consent: document.getElementById("prof-consent").checked,
        });
        setUserUI(updated);
        showToast("Profile updated.", "success");
      } catch (err) {
        showToast(err.message || "Failed to update profile.", "error");
      }
    });
  }

  async function bootstrap() {
    setupDialogFallbacks();
    setupAccessibleValidation();
    initAuthForms();
    UploadView.init();
    TimetableView.init();
    NotificationsView.init();
    AdminView.init();

    document.querySelectorAll("[data-nav]").forEach((el) => {
      el.addEventListener("click", () => navigate(el.dataset.nav));
    });
    document.getElementById("mobile-menu-btn").addEventListener("click", () => {
      const open = !document.getElementById("sidebar").classList.contains("open");
      toggleMobileSidebar(open);
    });
    document.getElementById("sidebar-backdrop").addEventListener("click", () => toggleMobileSidebar(false));

    if (API.getToken()) {
      // Restore cached session immediately so page reloads stay logged in even while Render wakes up
      const cached = API.getCachedUser();
      if (cached) {
        setUserUI(cached);
        showAuthScreen(false);
        navigate("dashboard");
      }
      try {
        await refreshMe();
        if (!cached) {
          showAuthScreen(false);
          navigate("dashboard");
        }
        loadHealth();
        return;
      } catch (err) {
        // ONLY clear login token on a genuine 401 (expired/invalid JWT), never on transient network/502 errors
        if (err && err.status === 401) {
          API.setToken("");
          showAuthScreen(true);
          return;
        }
        if (cached) {
          showToast("Server is waking up — keeping you signed in.", "info");
          return;
        }
      }
    }
    showAuthScreen(true);
  }

  document.addEventListener("DOMContentLoaded", bootstrap);

  return { navigate, refreshMe, getUser: () => currentUser };
})();
