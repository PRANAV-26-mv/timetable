// Smart Timetable AI — Centralized REST API client & shared helpers
const API = (() => {
  const TOKEN_KEY = "st_ai_token";
  const USER_KEY = "st_ai_user";

  const getToken = () => {
    try { return localStorage.getItem(TOKEN_KEY) || ""; } catch { return ""; }
  };
  const setToken = (t) => {
    try {
      if (t) localStorage.setItem(TOKEN_KEY, t);
      else {
        localStorage.removeItem(TOKEN_KEY);
        localStorage.removeItem(USER_KEY);
      }
    } catch { /* ignore storage restrictions */ }
  };
  const getCachedUser = () => {
    try {
      const raw = localStorage.getItem(USER_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch { return null; }
  };
  const setCachedUser = (u) => {
    try {
      if (u) localStorage.setItem(USER_KEY, JSON.stringify(u));
      else localStorage.removeItem(USER_KEY);
    } catch { /* ignore */ }
  };

  async function request(path, options = {}) {
    const headers = { ...(options.headers || {}) };
    const token = getToken();
    if (token) headers["Authorization"] = `Bearer ${token}`;

    const isFormData = options.body instanceof FormData;
    if (!isFormData && options.body && !headers["Content-Type"]) {
      headers["Content-Type"] = "application/json";
    }

    const timeoutMs = options.timeoutMs || (isFormData ? 90000 : 30000);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);

    let res;
    try {
      res = await fetch(path, {
        ...options,
        headers,
        signal: controller.signal,
        body: isFormData || typeof options.body === "string" ? options.body : options.body ? JSON.stringify(options.body) : undefined,
      });
    } catch (e) {
      if (e.name === "AbortError") {
        const err = new Error("Request timed out. If the server was waking up or processing a large PDF, please try again.");
        err.status = 0;
        throw err;
      }
      const err = new Error("Network error reaching server. Please check your connection and try again.");
      err.status = 0;
      throw err;
    } finally {
      clearTimeout(timer);
    }

    if (res.status === 204) return null;

    let data = null;
    const contentType = res.headers.get("content-type") || "";
    if (contentType.includes("application/json")) {
      data = await res.json();
    } else {
      data = await res.text();
    }

    if (!res.ok) {
      const msg =
        (data && typeof data === "object" && (data.detail || data.message)) ||
        (res.status === 502 || res.status === 503 || res.status === 504
          ? "Server is waking up or timed out. Please retry in a few seconds."
          : `Request failed (${res.status})`);
      const msgStr = typeof msg === "string" ? msg : JSON.stringify(msg);
      const isPaused =
        res.status === 403 &&
        (res.headers.get("X-Service-Paused") === "true" || /stopped by the super admin/i.test(msgStr));
      const err = new Error(msgStr);
      err.status = res.status;
      err.servicePaused = isPaused;
      if (isPaused && path !== "/api/auth/login" && typeof window.onServicePausedLogout === "function") {
        setToken("");
        window.onServicePausedLogout(msgStr);
      }
      throw err;
    }
    return data;
  }

  return {
    getToken,
    setToken,
    getCachedUser,
    setCachedUser,
    get: (p) => request(p, { method: "GET" }),
    post: (p, body) => request(p, { method: "POST", body }),
    patch: (p, body) => request(p, { method: "PATCH", body }),
    put: (p, body) => request(p, { method: "PUT", body }),
    del: (p) => request(p, { method: "DELETE" }),
    upload: (p, formData) => request(p, { method: "POST", body: formData, timeoutMs: 90000 }),
  };
})();

function escHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function showToast(message, type = "info") {
  const container = document.getElementById("toast-container");
  if (!container) return;
  const el = document.createElement("div");
  el.className = `toast ${type === "success" ? "toast-success" : type === "error" ? "toast-error" : ""}`;
  el.textContent = message;
  container.appendChild(el);
  setTimeout(() => {
    el.style.opacity = "0";
    el.style.transform = "translateY(8px)";
    el.style.transition = "opacity 0.25s, transform 0.25s";
    setTimeout(() => el.remove(), 260);
  }, 3800);
}

function fmtTime12(hhmm) {
  if (!hhmm || !/^\d{2}:\d{2}$/.test(hhmm)) return hhmm || "";
  const [hStr, mStr] = hhmm.split(":");
  let h = parseInt(hStr, 10);
  const suffix = h < 12 ? "AM" : "PM";
  h = h % 12 || 12;
  return `${h}:${mStr} ${suffix}`;
}

function fmtDateTimeIST(isoStr) {
  if (!isoStr) return "—";
  try {
    return new Intl.DateTimeFormat("en-IN", {
      timeZone: "Asia/Kolkata",
      day: "2-digit",
      month: "short",
      year: "numeric",
      hour: "numeric",
      minute: "2-digit",
      hour12: true,
    }).format(new Date(isoStr));
  } catch {
    return isoStr;
  }
}

function todayISTISO() {
  try {
    const parts = new Intl.DateTimeFormat("en-CA", {
      timeZone: "Asia/Kolkata",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).formatToParts(new Date());
    const y = parts.find((p) => p.type === "year")?.value;
    const m = parts.find((p) => p.type === "month")?.value;
    const d = parts.find((p) => p.type === "day")?.value;
    return `${y}-${m}-${d}`;
  } catch {
    return new Date().toISOString().slice(0, 10);
  }
}
