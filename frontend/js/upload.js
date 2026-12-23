// Smart Timetable AI — Drag-and-drop PDF Upload & Verification Editor
const UploadView = (() => {
  let currentDraftToken = "";
  let draftClasses = [];

  const DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
  const TYPES = ["lecture", "lab", "tutorial", "free", "break"];

  function setStep(activeStep) {
    const order = ["upload", "extract", "parse"];
    const activeIdx = order.indexOf(activeStep);
    document.querySelectorAll("#extract-progress .step-row").forEach((row) => {
      const idx = order.indexOf(row.dataset.step);
      row.classList.remove("active", "done");
      if (activeStep === "done" || idx < activeIdx) row.classList.add("done");
      else if (idx === activeIdx) row.classList.add("active");
    });
  }

  function renderVerifyTable() {
    const tbody = document.getElementById("verify-tbody");
    if (!draftClasses.length) {
      tbody.innerHTML = `<tr><td colspan="10" style="text-align:center;color:var(--text-muted);padding:24px;">No classes detected. Click "+ Add Class Row" or upload a clearer PDF.</td></tr>`;
      return;
    }

    tbody.innerHTML = draftClasses
      .map(
        (c, idx) => `
        <tr class="${c.needs_review ? "needs-review" : ""}" data-idx="${idx}" title="${escHtml(c.review_reason || "")}">
          <td>
            <select data-field="day">
              ${DAYS.map((d) => `<option ${d === c.day ? "selected" : ""}>${d}</option>`).join("")}
            </select>
            ${c.class_date ? `<div class="muted-text tabular-nums" style="font-size:0.72rem;margin-top:3px;">${escHtml(c.class_date)}</div>` : ""}
          </td>
          <td><input type="text" data-field="subject" value="${escHtml(c.subject)}" placeholder="Subject name" style="min-width:155px;"></td>
          <td><input type="text" data-field="subject_code" value="${escHtml(c.subject_code || "")}" placeholder="CS101" style="min-width:74px;"></td>
          <td><input type="time" data-field="start_time" value="${escHtml(c.start_time || "")}"></td>
          <td><input type="time" data-field="end_time" value="${escHtml(c.end_time || "")}"></td>
          <td><input type="text" data-field="classroom" value="${escHtml(c.classroom || "")}" placeholder="Room"></td>
          <td><input type="text" data-field="faculty" value="${escHtml(c.faculty || "")}" placeholder="Faculty"></td>
          <td>
            <select data-field="class_type">
              ${TYPES.map((t) => `<option value="${t}" ${t === (c.class_type || "lecture") ? "selected" : ""}>${t}</option>`).join("")}
            </select>
          </td>
          <td style="text-align:center;"><input type="checkbox" data-field="is_free" ${c.is_free ? "checked" : ""}></td>
          <td><button type="button" class="icon-btn icon-sm" data-remove-idx="${idx}" aria-label="Remove row">✕</button></td>
        </tr>
      `
      )
      .join("");

    tbody.querySelectorAll("input, select").forEach((el) => {
      el.addEventListener("change", (e) => {
        const tr = e.target.closest("tr");
        const i = Number(tr.dataset.idx);
        const f = e.target.dataset.field;
        draftClasses[i][f] = e.target.type === "checkbox" ? e.target.checked : e.target.value;
        if (f === "class_type" && (e.target.value === "free" || e.target.value === "break")) {
          draftClasses[i].is_free = true;
        }
        if (draftClasses[i].start_time && draftClasses[i].end_time && draftClasses[i].end_time > draftClasses[i].start_time) {
          draftClasses[i].needs_review = false;
          tr.classList.remove("needs-review");
        }
      });
    });

    tbody.querySelectorAll("[data-remove-idx]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const i = Number(btn.dataset.removeIdx);
        draftClasses.splice(i, 1);
        renderVerifyTable();
      });
    });
  }

  function showExtractionResult(res) {
    currentDraftToken = res.draft_token;
    draftClasses = (res.classes || []).map((c) => ({ ...c }));

    document.getElementById("verify-subtitle").textContent =
      `${res.filename} · ${res.pages_processed} page(s) · ${draftClasses.length} slot(s) extracted`;

    const badges = document.getElementById("verify-badges");
    badges.innerHTML = [
      `<span class="badge badge-blue">${escHtml(res.extraction_method)}</span>`,
      `<span class="badge badge-neutral">Layout: ${escHtml(res.layout_detected)}</span>`,
      res.ocr_used ? `<span class="badge badge-amber">OCR Used</span>` : "",
      res.ai_used ? `<span class="badge badge-green">AI Assisted</span>` : "",
    ].join("");

    const warningsEl = document.getElementById("verify-warnings");
    warningsEl.innerHTML = [
      ...(res.errors || []).map((e) => `<div class="alert-item alert-err">${escHtml(e)}</div>`),
      ...(res.warnings || []).map((w) => `<div class="alert-item alert-warn">${escHtml(w)}</div>`),
    ].join("");

    document.getElementById("raw-pdf-preview").textContent = res.raw_preview || "No text preview available.";
    document.getElementById("verify-panel").classList.remove("hidden");
    renderVerifyTable();
    document.getElementById("verify-panel").scrollIntoView({ behavior: "smooth", block: "start" });
  }

  async function handleFile(file) {
    if (!file) return;
    const lower = file.name.toLowerCase();
    if (!lower.endsWith(".pdf") && !lower.endsWith(".xlsx") && !lower.endsWith(".csv")) {
      showToast("Please select a valid PDF (.pdf), Excel (.xlsx), or CSV (.csv) file.", "error");
      return;
    }

    const dz = document.getElementById("dropzone");
    const prog = document.getElementById("extract-progress");
    const titleEl = document.getElementById("dropzone-title");
    dz.classList.add("scanning");
    prog.classList.remove("hidden");
    let elapsed = 0;
    titleEl.textContent = `Analyzing ${file.name}…`;
    setStep("upload");
    const elapsedTimer = setInterval(() => {
      elapsed += 1;
      titleEl.textContent = `Analyzing ${file.name}… (${elapsed}s)`;
    }, 1000);

    const formData = new FormData();
    formData.append("file", file);

    try {
      const t1 = setTimeout(() => setStep("extract"), 300);
      const t2 = setTimeout(() => setStep("parse"), 750);
      const res = await API.upload("/api/upload/extract", formData);
      clearTimeout(t1);
      clearTimeout(t2);
      setStep("done");
      showExtractionResult(res);
      showToast(`Extracted ${res.classes.length} timetable entries in ${elapsed || 1}s. Please verify before saving.`, "success");
    } catch (err) {
      showToast(err.message || "PDF extraction failed.", "error");
      prog.classList.add("hidden");
    } finally {
      clearInterval(elapsedTimer);
      dz.classList.remove("scanning");
      titleEl.textContent = "Drop your timetable PDF, Excel (.xlsx), or CSV here";
      document.getElementById("pdf-file-input").value = "";
    }
  }

  async function confirmSave() {
    if (!currentDraftToken) {
      showToast("Upload a timetable PDF first.", "error");
      return;
    }
    if (!draftClasses.length) {
      showToast("Add at least one class before saving.", "error");
      return;
    }

    const invalid = draftClasses.find((c) => !c.subject?.trim() || !c.start_time || !c.end_time || c.end_time <= c.start_time);
    if (invalid) {
      showToast("Every row needs a subject, start time, and an end time after start time.", "error");
      return;
    }

    const btn = document.getElementById("confirm-save-btn");
    btn.disabled = true;
    btn.textContent = "Saving…";
    try {
      const payload = {
        draft_token: currentDraftToken,
        replace_existing: document.getElementById("replace-existing-toggle").checked,
        notes: document.getElementById("verify-notes").value.trim(),
        classes: draftClasses.map((c) => ({
          day: c.day,
          class_date: c.class_date || "",
          subject: c.subject.trim(),
          subject_code: (c.subject_code || "").trim(),
          start_time: c.start_time,
          end_time: c.end_time,
          classroom: (c.classroom || "").trim(),
          faculty: (c.faculty || "").trim(),
          class_type: c.class_type || "lecture",
          is_free: Boolean(c.is_free),
        })),
      };
      const saved = await API.post("/api/upload/confirm", payload);
      showToast(`Saved timetable v${saved.version} with ${saved.class_count} entries!`, "success");
      currentDraftToken = "";
      draftClasses = [];
      document.getElementById("verify-panel").classList.add("hidden");
      document.getElementById("extract-progress").classList.add("hidden");
      document.getElementById("verify-notes").value = "";
      App.navigate("dashboard");
    } catch (err) {
      showToast(err.message || "Could not save timetable.", "error");
    } finally {
      btn.disabled = false;
      btn.textContent = "Confirm & Save Timetable";
    }
  }

  function init() {
    const dz = document.getElementById("dropzone");
    const input = document.getElementById("pdf-file-input");

    dz.addEventListener("click", () => input.click());
    dz.addEventListener("keydown", (e) => {
      if (e.key === "Enter" || e.key === " ") {
        e.preventDefault();
        input.click();
      }
    });
    input.addEventListener("change", () => handleFile(input.files[0]));

    ["dragenter", "dragover"].forEach((evt) => {
      dz.addEventListener(evt, (e) => {
        e.preventDefault();
        dz.classList.add("dragover");
      });
    });
    ["dragleave", "drop"].forEach((evt) => {
      dz.addEventListener(evt, (e) => {
        e.preventDefault();
        dz.classList.remove("dragover");
      });
    });
    dz.addEventListener("drop", (e) => handleFile(e.dataTransfer?.files?.[0]));

    document.getElementById("add-verify-row-btn").addEventListener("click", () => {
      draftClasses.push({
        day: "Monday",
        subject: "",
        subject_code: "",
        start_time: "09:00",
        end_time: "10:00",
        classroom: "",
        faculty: "",
        class_type: "lecture",
        is_free: false,
        needs_review: true,
        review_reason: "Manually added row",
      });
      renderVerifyTable();
    });

    document.getElementById("cancel-verify-btn").addEventListener("click", () => {
      currentDraftToken = "";
      draftClasses = [];
      document.getElementById("verify-panel").classList.add("hidden");
      document.getElementById("extract-progress").classList.add("hidden");
    });

    document.getElementById("confirm-save-btn").addEventListener("click", confirmSave);
  }

  return { init };
})();
