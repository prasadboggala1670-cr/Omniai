const NEXT_STATUS = {
  SUBMITTED: ["ASSIGNED"],
  ASSIGNED: ["IN_PROGRESS"],
  IN_PROGRESS: ["RESOLVED"],
  RESOLVED: ["CLOSED"],
  CLOSED: []
};

function renderBars(target, values) {
  target.replaceChildren();
  const entries = Object.entries(values || {});
  const max = Math.max(1, ...entries.map(([, count]) => Number(count)));
  entries.forEach(([label, count]) => {
    const row = document.createElement("div");
    row.className = "bar-row";
    const name = document.createElement("span");
    name.className = "bar-label";
    name.textContent = label.replaceAll("_", " ");
    const track = document.createElement("div");
    track.className = "bar-track";
    const fill = document.createElement("div");
    fill.className = "bar-fill";
    fill.style.width = `${Math.max(0, Number(count) / max * 100)}%`;
    track.append(fill);
    const value = document.createElement("span");
    value.className = "bar-value";
    value.textContent = String(count);
    row.append(name, track, value);
    target.append(row);
  });
}

function adminComplaintCard(complaint) {
  const card = document.createElement("article");
  card.className = "complaint-card";
  const top = document.createElement("div");
  top.className = "complaint-top";
  const heading = document.createElement("div");
  const title = document.createElement("h3");
  title.textContent = complaint.title;
  const reporter = document.createElement("p");
  reporter.textContent = `Reported by ${complaint.submittedBy}`;
  heading.append(title, reporter);
  const badge = document.createElement("span");
  badge.className = "badge";
  badge.textContent = complaint.status.replaceAll("_", " ");
  top.append(heading, badge);
  const description = document.createElement("p");
  description.textContent = complaint.description;
  const meta = document.createElement("div");
  meta.className = "complaint-meta";
  [`${complaint.category} · ${complaint.department}`, `Confidence: ${Math.round(complaint.confidence * 100)}%`]
    .forEach(text => {
      const item = document.createElement("span");
      item.textContent = text;
      meta.append(item);
    });
  card.append(top, description, meta);

  const nextStatuses = NEXT_STATUS[complaint.status] || [];
  if (nextStatuses.length) {
    const editor = document.createElement("form");
    editor.className = "status-editor";
    const select = document.createElement("select");
    select.setAttribute("aria-label", `Next status for complaint ${complaint.id}`);
    nextStatuses.forEach(status => {
      const option = document.createElement("option");
      option.value = status;
      option.textContent = status.replaceAll("_", " ");
      select.append(option);
    });
    const note = document.createElement("input");
    note.placeholder = "Optional update";
    note.maxLength = 500;
    note.setAttribute("aria-label", `Status update note for complaint ${complaint.id}`);
    const button = document.createElement("button");
    button.className = "button button-small";
    button.textContent = "Update";
    editor.append(select, note, button);
    editor.addEventListener("submit", async event => {
      event.preventDefault();
      button.disabled = true;
      try {
        await Omniai.request(`/api/admin/complaints/${complaint.id}/status`, {
          method: "PATCH",
          body: JSON.stringify({ status: select.value, note: note.value })
        });
        await loadAdminComplaints();
        await loadStats();
      } catch (error) {
        button.disabled = false;
        window.alert(error.message);
      }
    });
    card.append(editor);
  }
  return card;
}

async function loadStats() {
  const stats = await Omniai.request("/api/admin/stats");
  document.getElementById("total-count").textContent = String(stats.total);
  renderBars(document.getElementById("status-chart"), stats.byStatus);
  renderBars(document.getElementById("category-chart"), stats.byCategory);
}

async function loadAdminComplaints() {
  const target = document.getElementById("admin-complaints");
  const form = document.getElementById("complaint-filters");
  const values = new FormData(form);
  const params = new URLSearchParams();
  ["status", "category", "department"].forEach(key => {
    const value = String(values.get(key) || "").trim();
    if (value) params.set(key, value);
  });
  try {
    const complaints = await Omniai.request(`/api/admin/complaints${params.size ? `?${params}` : ""}`);
    target.replaceChildren();
    if (!complaints.length) {
      const empty = document.createElement("p");
      empty.className = "empty-state";
      empty.textContent = "No complaints match these filters.";
      target.append(empty);
      return;
    }
    complaints.forEach(item => target.append(adminComplaintCard(item)));
  } catch (error) {
    Omniai.showMessage(target, error.message, true);
  }
}

document.addEventListener("DOMContentLoaded", () => {
  if (!Omniai.requireRole("ADMIN")) return;
  Omniai.renderUserName();
  document.getElementById("complaint-filters").addEventListener("submit", async event => {
    event.preventDefault();
    await loadAdminComplaints();
  });
  loadStats().catch(error => Omniai.showMessage(document.getElementById("total-count"), error.message, true));
  loadAdminComplaints();
});